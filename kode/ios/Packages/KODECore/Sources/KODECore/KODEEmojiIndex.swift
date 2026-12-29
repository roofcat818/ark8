import Foundation

/// Unicode'da olmayan, yalnızca KODE'ye özel emojiler.
public enum KODECustomEmoji {
    /// KKTC bayrağı: 🏴 + "kktc" etiket harfleri + CANCEL TAG. Diğer platformlarda siyah bayrak görünür.
    public static let northernCyprusFlag = "\u{1F3F4}\u{E006B}\u{E006B}\u{E0074}\u{E0063}\u{E007F}"
    /// Paket anahtarı (`KODEEmojiIndex.key(for:)` ile aynı biçim).
    public static let northernCyprusFlagKey = "1f3f4_e006b_e006b_e0074_e0063_e007f"
}

/// KODE Emoji paketinin dizini ve metin ayrıştırma kuralları.
/// Ağdaki mesajlar her zaman düz Unicode kalır; bu tip yalnızca gösterim içindir.
public struct KODEEmojiIndex: Sendable {
    public struct Slice: Equatable, Sendable {
        public let offset: Int
        public let length: Int
        public init(offset: Int, length: Int) {
            self.offset = offset
            self.length = length
        }
    }

    public struct Group: Equatable, Sendable {
        public let title: String
        public let emoji: [String]
    }

    public enum Segment: Equatable, Sendable {
        case text(String)
        case emoji(String, key: String)
    }

    public let unicode: String
    public let size: Int
    public let largeSize: Int
    public let pack: String
    public let groups: [Group]
    private let small: [String: Slice]
    private let large: [String: Slice]

    private struct Raw: Decodable {
        struct RawGroup: Decodable { let title: String; let emoji: [String] }
        let unicode: String
        let size: Int
        let largeSize: Int
        let pack: String
        let emoji: [String: [Int]]
        let large: [String: [Int]]
        let groups: [RawGroup]
    }

    public init(json: Data) throws {
        let raw = try JSONDecoder().decode(Raw.self, from: json)
        func slices(_ input: [String: [Int]]) -> [String: Slice] {
            var out: [String: Slice] = [:]
            out.reserveCapacity(input.count)
            for (k, v) in input where v.count == 2 && v[0] >= 0 && v[1] > 0 {
                out[k] = Slice(offset: v[0], length: v[1])
            }
            return out
        }
        unicode = raw.unicode
        size = raw.size
        largeSize = raw.largeSize
        pack = raw.pack
        small = slices(raw.emoji)
        large = slices(raw.large)
        groups = raw.groups.map { Group(title: $0.title, emoji: $0.emoji) }
    }

    public var count: Int { small.count }
    public var largeCount: Int { large.count }
    public var allKeys: [String] { Array(small.keys) }

    public func slice(for key: String) -> Slice? { small[key] }
    public func largeSlice(for key: String) -> Slice? { large[key] }

    /// FE0F varyasyon seçicisi atılmış, küçük harfli onaltılık anahtar.
    public static func key(for character: Character) -> String {
        var out = ""
        for scalar in character.unicodeScalars where scalar.value != 0xFE0F {
            if !out.isEmpty { out.append("_") }
            out.append(String(scalar.value, radix: 16))
        }
        return out
    }

    public static func key(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 1, let character = trimmed.first else { return nil }
        return key(for: character)
    }

    /// Seçici ve tepkiler için: varyasyon seçicisi olmasa da paketteki emojiyi bulur.
    public func directKey(for text: String) -> String? {
        guard let k = Self.key(for: text), small[k] != nil else { return nil }
        return k
    }

    /// Metin içindeki bir grafem kümesinin emoji olarak çizilip çizilmeyeceği.
    public static func isEmojiCluster(_ character: Character) -> Bool {
        let scalars = character.unicodeScalars
        guard let first = scalars.first else { return false }
        let v = first.value
        if v < 0x80 {
            // Rakamlar, # ve * yalnızca tuş kapağı dizisinde emojidir.
            return scalars.contains { $0.value == 0x20E3 }
        }
        if v < 0xA9 { return false }
        var vs16 = false
        var joined = false
        for scalar in scalars {
            switch scalar.value {
            case 0xFE0E: return false
            case 0xFE0F: vs16 = true
            case 0x200D, 0x20E3, 0x1F3FB...0x1F3FF, 0xE0020...0xE007F: joined = true
            default: break
            }
        }
        let props = first.properties
        if props.isEmojiPresentation { return true }
        if vs16 || joined { return props.isEmoji || v >= 0x1F000 }
        // Çalışma zamanının henüz tanımadığı yeni emojiler.
        return !props.isEmoji && (0x1F000...0x1FAFF).contains(v)
    }

    public func inlineKey(for character: Character) -> String? {
        guard Self.isEmojiCluster(character) else { return nil }
        let k = Self.key(for: character)
        return small[k] != nil ? k : nil
    }

    public static func mayContainEmoji(_ text: String) -> Bool {
        for byte in text.utf8 where byte >= 0xC2 { return true }
        return false
    }

    public func containsEmoji(_ text: String) -> Bool {
        guard Self.mayContainEmoji(text) else { return false }
        for character in text where inlineKey(for: character) != nil { return true }
        return false
    }

    /// Metni düz parçalara ve paketteki emojilere böler. Parçalar birleşince özgün metni verir.
    public func segments(_ text: String) -> [Segment] {
        guard Self.mayContainEmoji(text) else { return text.isEmpty ? [] : [.text(text)] }
        var out: [Segment] = []
        var run = ""
        for character in text {
            if let k = inlineKey(for: character) {
                if !run.isEmpty { out.append(.text(run)); run = "" }
                out.append(.emoji(String(character), key: k))
            } else {
                run.append(character)
            }
        }
        if !run.isEmpty { out.append(.text(run)) }
        return out
    }

    /// Yalnızca 1–3 emojiden oluşan mesajlar büyük çizilir.
    public static func jumboClusters(_ text: String) -> [String]? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 256 else { return nil }
        var out: [String] = []
        for character in trimmed {
            if character.isWhitespace { continue }
            guard isEmojiCluster(character) else { return nil }
            out.append(String(character))
            if out.count > 3 { return nil }
        }
        return out.isEmpty ? nil : out
    }

    /// Tepki gibi kısa dizgiler için: emoji dışındaki parçalar metin olarak kalır.
    public func reactionSegments(_ text: String) -> [Segment] {
        if let k = directKey(for: text) { return [.emoji(text.trimmingCharacters(in: .whitespacesAndNewlines), key: k)] }
        return segments(text)
    }
}

/// KODE'ye özel emoji animasyonlarının kataloğu.
public enum KODEEmojiAnimation: String, CaseIterable, Sendable {
    case laugh, heartbeat, swoon, roll, sway, bow, sob, kiss, thumbsUp, sweat
    case clap, grin, flame, crack, tear, cool, wink, ponder, eyeRoll, flex
    case party, twinkle, stamp, bloom, rattle, shake, shock, hug

    public static let catalog: [(emoji: String, animation: KODEEmojiAnimation)] = [
        ("😂", .laugh),
        ("❤️", .heartbeat),
        ("😍", .swoon),
        ("🤣", .roll),
        ("😊", .sway),
        ("🙏", .bow),
        ("😭", .sob),
        ("😘", .kiss),
        ("👍", .thumbsUp),
        ("😅", .sweat),
        ("👏", .clap),
        ("😁", .grin),
        ("🔥", .flame),
        ("🥰", .swoon),
        ("💔", .crack),
        ("😢", .tear),
        ("😎", .cool),
        ("😆", .laugh),
        ("😉", .wink),
        ("🤔", .ponder),
        ("🙄", .eyeRoll),
        ("💪", .flex),
        ("🎉", .party),
        ("✨", .twinkle),
        ("💯", .stamp),
        ("🌹", .bloom),
        ("💀", .rattle),
        ("🤝", .shake),
        ("😱", .shock),
        ("🤗", .hug),
    ]

    public static let emojis: [String] = catalog.map { $0.emoji }

    private static let table: [String: KODEEmojiAnimation] = {
        var out: [String: KODEEmojiAnimation] = [:]
        for entry in catalog {
            if let k = KODEEmojiIndex.key(for: entry.emoji) { out[k] = entry.animation }
        }
        return out
    }()

    /// Ten tonlu sürümler de aynı animasyonu kullanır.
    public static func animation(for emoji: String) -> KODEEmojiAnimation? {
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 1, let character = trimmed.first else { return nil }
        let base = character.unicodeScalars
            .filter { $0.value != 0xFE0F && !(0x1F3FB...0x1F3FF).contains($0.value) }
            .map { String($0.value, radix: 16) }
            .joined(separator: "_")
        return table[base]
    }

    public var duration: Double {
        switch self {
        case .heartbeat, .flame, .party, .sob: return 1.6
        case .stamp, .shock, .wink: return 1.0
        default: return 1.3
        }
    }
}
