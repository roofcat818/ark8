import KODECore
import SwiftUI
import UIKit

// MARK: - Ortam

struct KODEEmojiPreferences: Equatable {
    var enabled: Bool = true
    var motion: Bool = true
}

private struct KODEEmojiPreferencesKey: EnvironmentKey {
    static let defaultValue = KODEEmojiPreferences()
}

extension EnvironmentValues {
    var kodeEmoji: KODEEmojiPreferences {
        get { self[KODEEmojiPreferencesKey.self] }
        set { self[KODEEmojiPreferencesKey.self] = newValue }
    }
}

// MARK: - Paket ve önbellek

/// Paketlenmiş KODE Emoji görsellerini yükler ve önbelleğe alır.
final class KODEEmojiStore: @unchecked Sendable {
    static let shared = KODEEmojiStore()

    let index: KODEEmojiIndex?
    private let pack: Data
    private let decoded = NSCache<NSString, UIImage>()
    private let sized = NSCache<NSString, UIImage>()
    private let lock = NSLock()
    private var segmentCache: [String: [KODEEmojiIndex.Segment]] = [:]

    private init() {
        let root = Bundle.main.resourceURL?.appendingPathComponent("KODEEmoji", isDirectory: true)
        var loaded: KODEEmojiIndex?
        var data = Data()
        if let root,
           let json = try? Data(contentsOf: root.appendingPathComponent("index.json")),
           let parsed = try? KODEEmojiIndex(json: json),
           let blob = try? Data(contentsOf: root.appendingPathComponent(parsed.pack), options: .alwaysMapped) {
            loaded = parsed
            data = blob
        }
        index = loaded
        pack = data
        decoded.countLimit = 600
        sized.countLimit = 900
    }

    /// Açılışta dizini arka planda hazırlar.
    static func preload() {
        DispatchQueue.global(qos: .utility).async { _ = KODEEmojiStore.shared }
    }

    func segments(_ text: String) -> [KODEEmojiIndex.Segment] {
        guard let index, KODEEmojiIndex.mayContainEmoji(text) else { return [.text(text)] }
        lock.lock()
        if let hit = segmentCache[text] {
            lock.unlock()
            return hit
        }
        lock.unlock()
        let parts = index.containsEmoji(text) ? index.segments(text) : [.text(text)]
        lock.lock()
        if segmentCache.count > 800 { segmentCache.removeAll(keepingCapacity: true) }
        segmentCache[text] = parts
        lock.unlock()
        return parts
    }

    func hasEmoji(_ text: String) -> Bool {
        segments(text).contains { if case .emoji = $0 { return true } else { return false } }
    }

    func key(for emoji: String) -> String? { index?.directKey(for: emoji) }

    func image(forKey key: String, large: Bool = false) -> UIImage? {
        guard let index else { return nil }
        let big = large ? index.largeSlice(for: key) : nil
        guard let slice = big ?? index.slice(for: key) else { return nil }
        let cacheKey = (big == nil ? key : "L" + key) as NSString
        if let hit = decoded.object(forKey: cacheKey) { return hit }
        let end = slice.offset + slice.length
        guard end <= pack.count else { return nil }
        let start = pack.startIndex + slice.offset
        guard let raw = UIImage(data: pack.subdata(in: start..<(start + slice.length))) else { return nil }
        let image = raw.preparingForDisplay() ?? raw
        decoded.setObject(image, forKey: cacheKey)
        return image
    }

    func image(for emoji: String, large: Bool = false) -> UIImage? {
        guard let key = key(for: emoji) else { return nil }
        return image(forKey: key, large: large)
    }

    /// Metin satırı içinde verilen punto boyutunda çizilecek görsel.
    func inlineImage(forKey key: String, side: CGFloat) -> UIImage? {
        let rounded = (side * 2).rounded() / 2
        guard rounded > 0 else { return nil }
        let cacheKey = "\(key)@\(rounded)" as NSString
        if let hit = sized.object(forKey: cacheKey) { return hit }
        guard let base = image(forKey: key, large: rounded > 30), let cg = base.cgImage else { return nil }
        let image = UIImage(cgImage: cg, scale: CGFloat(cg.width) / rounded, orientation: .up)
        sized.setObject(image, forKey: cacheKey)
        return image
    }
}

// MARK: - Metin oluşturma

enum KODEEmojiRenderer {
    /// Görselin içindeki boşluk payı nedeniyle emoji kutusu yazı boyutundan biraz büyüktür.
    static func side(for fontSize: CGFloat) -> CGFloat { fontSize * 1.34 }
    static func baseline(for fontSize: CGFloat) -> CGFloat { -fontSize * 0.36 }

    static func join(_ lhs: Text, _ rhs: Text) -> Text {
        Text("\(lhs)\(rhs)")
    }

    static func glyph(_ image: UIImage, emoji: String, fontSize: CGFloat) -> Text {
        let picture: Image
        if let cg = image.cgImage {
            picture = Image(cg, scale: image.scale, label: Text(emoji))
        } else {
            picture = Image(uiImage: image)
        }
        return Text(picture.renderingMode(.original))
            .baselineOffset(baseline(for: fontSize))
    }

    static func text(_ string: String, fontSize: CGFloat, enabled: Bool = true) -> Text {
        guard enabled else { return Text(string) }
        let store = KODEEmojiStore.shared
        let parts = store.segments(string)
        if parts.count <= 1, case .text = parts.first ?? .text("") { return Text(string) }
        let side = side(for: fontSize)
        var result: Text?
        for part in parts {
            let piece: Text
            switch part {
            case .text(let s):
                piece = Text(s)
            case .emoji(let s, let key):
                if let image = store.inlineImage(forKey: key, side: side) {
                    piece = glyph(image, emoji: s, fontSize: fontSize)
                } else {
                    piece = Text(s)
                }
            }
            result = result.map { join($0, piece) } ?? piece
        }
        return result ?? Text(string)
    }

    /// Bağlantı ve bahsetme biçimlerini koruyarak emojileri değiştirir.
    static func text(_ attributed: AttributedString, source: String, fontSize: CGFloat, enabled: Bool = true) -> Text {
        guard enabled else { return Text(attributed) }
        let store = KODEEmojiStore.shared
        let parts = store.segments(source)
        if parts.count <= 1, case .text = parts.first ?? .text("") { return Text(attributed) }
        let side = side(for: fontSize)
        let chars = attributed.characters
        var cursor = chars.startIndex
        var result: Text?
        for part in parts {
            let piece: Text
            switch part {
            case .text(let s):
                let end = chars.index(cursor, offsetBy: s.count, limitedBy: chars.endIndex) ?? chars.endIndex
                piece = Text(AttributedString(attributed[cursor..<end]))
                cursor = end
            case .emoji(let s, let key):
                let end = chars.index(cursor, offsetBy: 1, limitedBy: chars.endIndex) ?? chars.endIndex
                if let image = store.inlineImage(forKey: key, side: side) {
                    piece = glyph(image, emoji: s, fontSize: fontSize)
                } else {
                    piece = cursor < end ? Text(AttributedString(attributed[cursor..<end])) : Text(s)
                }
                cursor = end
            }
            result = result.map { join($0, piece) } ?? piece
        }
        return result ?? Text(attributed)
    }

    /// UIKit çizimi (hikâye dışa aktarma) için NSTextAttachment'lı metin.
    static func attributedString(_ string: String, attributes: [NSAttributedString.Key: Any], fontSize: CGFloat, enabled: Bool) -> NSAttributedString {
        guard enabled else { return NSAttributedString(string: string, attributes: attributes) }
        let store = KODEEmojiStore.shared
        let out = NSMutableAttributedString()
        let side = side(for: fontSize)
        for part in store.segments(string) {
            switch part {
            case .text(let s):
                out.append(NSAttributedString(string: s, attributes: attributes))
            case .emoji(let s, let key):
                guard let image = store.image(forKey: key, large: true) else {
                    out.append(NSAttributedString(string: s, attributes: attributes))
                    continue
                }
                let attachment = NSTextAttachment()
                attachment.image = image
                attachment.bounds = CGRect(x: 0, y: baseline(for: fontSize), width: side, height: side)
                let piece = NSMutableAttributedString(attachment: attachment)
                piece.addAttributes(attributes, range: NSRange(location: 0, length: piece.length))
                out.append(piece)
            }
        }
        return out
    }
}

// MARK: - Görünümler

/// Emojileri KODE görselleriyle çizen metin. Yazı tipi ve renk dışarıdan verilir.
struct KODEEmojiText: View {
    @Environment(\.kodeEmoji) private var prefs
    @ScaledMetric private var size: CGFloat
    private let string: String
    private let fixed: Bool
    private let base: CGFloat

    /// - Parameters:
    ///   - size: Çevreleyen yazının punto boyutu.
    ///   - relativeTo: Dinamik yazı boyutu ölçeği; nil ise sabit boyut.
    init(_ string: String, size: CGFloat, relativeTo style: Font.TextStyle? = .body) {
        self.string = string
        self.base = size
        self.fixed = style == nil
        _size = ScaledMetric(wrappedValue: size, relativeTo: style ?? .body)
    }

    var body: some View {
        let fontSize = fixed ? base : size
        KODEEmojiRenderer.text(string, fontSize: fontSize, enabled: prefs.enabled)
    }
}

/// Tek bir emoji (seçici, tepki, çıkartma).
struct KODEEmojiGlyph: View {
    @Environment(\.kodeEmoji) private var prefs
    let emoji: String
    let size: CGFloat

    var body: some View {
        if prefs.enabled, let image = KODEEmojiStore.shared.image(for: emoji, large: size > 30) {
            Image(uiImage: image)
                .renderingMode(.original)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size * 1.25, height: size * 1.25)
                .accessibilityLabel(Text(emoji))
        } else {
            Text(emoji).font(.system(size: size))
        }
    }
}

/// Mesaj altındaki tepki: kısa bir zıplamayla belirir.
struct KODEEmojiReaction: View {
    @Environment(\.kodeEmoji) private var prefs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let reaction: String
    var id: String = ""
    @State private var started: Date?

    private var animated: Bool { prefs.enabled && prefs.motion && !reduceMotion }

    var body: some View {
        Group {
            if prefs.enabled, KODEEmojiStore.shared.key(for: reaction) != nil {
                KODEEmojiGlyph(emoji: reaction, size: 13)
            } else {
                KODEEmojiText(reaction, size: 12, relativeTo: .caption).font(.caption)
            }
        }
        .modifier(KODEEmojiPop(started: started))
        .onAppear { pop() }
        .onChange(of: reaction) { _, _ in pop() }
    }

    private func pop() {
        guard animated, KODEEmojiPlayback.claim("r:" + id + ":" + reaction) else { return }
        let now = Date()
        started = now
        DispatchQueue.main.asyncAfter(deadline: .now() + KODEEmojiPop.duration) {
            if started == now { started = nil }
        }
    }
}

private struct KODEEmojiPop: ViewModifier {
    static let duration: Double = 0.45
    let started: Date?

    func body(content: Content) -> some View {
        if let started {
            TimelineView(.animation) { timeline in
                content.scaleEffect(CGFloat(KODEEmojiMotion.pop(at: timeline.date.timeIntervalSince(started) / Self.duration)))
            }
        } else {
            content
        }
    }
}
