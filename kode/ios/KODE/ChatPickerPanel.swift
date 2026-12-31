import SwiftUI
import UIKit
import KODECore

/// Shared sizing for chat emoji and sticker pickers.
enum ChatPickerMetrics {
    static let tap: CGFloat = 44
    static let emojiGlyph: CGFloat = 32
    static let conversationSticker: CGFloat = 168
    static let mistikConversationSticker: CGFloat = 176
    static let jumbo: CGFloat = 58

    static func defaultHeight(screenHeight: CGFloat, keyboardHeight: CGFloat) -> CGFloat {
        let keyboard = keyboardHeight > 120 ? keyboardHeight : min(336, max(260, screenHeight * 0.38))
        let ceiling = max(240, screenHeight - 220)
        return min(max(keyboard, 260), ceiling)
    }

    static func expandedHeight(screenHeight: CGFloat) -> CGFloat {
        max(300, screenHeight * 0.78)
    }

    static func emojiColumns(width: CGFloat) -> Int {
        if width >= 700 { return 8 }
        if width >= 430 { return 7 }
        return 6
    }

    static func stickerColumns(width: CGFloat) -> Int {
        if width >= 700 { return 5 }
        if width >= 500 { return 4 }
        return 3
    }
}

/// Remembers the last keyboard height so the picker can replace it at the same size.
@MainActor
final class ChatKeyboardHeight: ObservableObject {
    static let shared = ChatKeyboardHeight()
    @Published private(set) var lastHeight: CGFloat = 320
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
                Task { @MainActor in self?.apply(note) }
            },
            center.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main) { [weak self] note in
                Task { @MainActor in self?.apply(note) }
            },
        ]
    }

    private func apply(_ note: Notification) {
        guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let overlap = max(0, UIScreen.main.bounds.maxY - frame.minY)
        if overlap > 120 { lastHeight = overlap }
    }
}

/// Drag handle, close control, and keyboard-sized body shared by emoji, sticker, and GIF pickers.
struct ChatPickerChrome<Content: View>: View {
    var title: String
    var onClose: () -> Void
    @ViewBuilder var content: () -> Content
    @ObservedObject private var keyboard = ChatKeyboardHeight.shared
    @State private var expanded = false

    var body: some View {
        let screen = UIScreen.main.bounds.height
        let height = expanded
            ? ChatPickerMetrics.expandedHeight(screenHeight: screen)
            : ChatPickerMetrics.defaultHeight(screenHeight: screen, keyboardHeight: keyboard.lastHeight)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Capsule()
                    .fill(Koz.lineStrong)
                    .frame(width: 42, height: 5)
                    .frame(maxWidth: .infinity)
                    .frame(height: ChatPickerMetrics.tap)
                    .contentShape(Rectangle())
                    .gesture(drag)
                    .accessibilityLabel(expanded ? "Paneli küçült" : "Paneli büyüt")
                Text(title)
                    .font(KozFont.body(15, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Koz.paper)
                        .frame(width: ChatPickerMetrics.tap, height: ChatPickerMetrics.tap)
                        .background(Circle().fill(Koz.raised))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Kapat")
            }
            .padding(.horizontal, 10)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(height: height)
        .background(Koz.surface)
        .accessibilityIdentifier(title == "Çıkartmalar" ? "chat.stickerPanel" : "chat.emojiPanel")
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onEnded { value in
                if value.translation.height < -36 {
                    expanded = true
                } else if value.translation.height > 36 {
                    if expanded {
                        expanded = false
                    } else {
                        onClose()
                    }
                }
            }
    }
}

/// Opening a picker drops the keyboard; focusing the field closes the picker.
struct ChatPickerKeyboardSwap: ViewModifier {
    @Binding var showEmoji: Bool
    @Binding var showStickers: Bool
    @Binding var showGIF: Bool
    var composerFocused: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        content
            .onChange(of: showEmoji) { _, open in
                if open { dismissKeyboard() }
            }
            .onChange(of: showStickers) { _, open in
                if open { dismissKeyboard() }
            }
            .onChange(of: showGIF) { _, open in
                if open { dismissKeyboard() }
            }
            .onChange(of: composerFocused.wrappedValue) { _, focused in
                if focused {
                    showEmoji = false
                    showStickers = false
                    showGIF = false
                }
            }
    }

    private func dismissKeyboard() {
        composerFocused.wrappedValue = false
        KODEKeyboard.dismiss()
    }
}

extension View {
    func chatPickerKeyboardSwap(
        showEmoji: Binding<Bool>,
        showStickers: Binding<Bool>,
        showGIF: Binding<Bool>,
        composerFocused: FocusState<Bool>.Binding
    ) -> some View {
        modifier(ChatPickerKeyboardSwap(
            showEmoji: showEmoji,
            showStickers: showStickers,
            showGIF: showGIF,
            composerFocused: composerFocused
        ))
    }
}

struct EmojiStickerDrawer: View {
    @Environment(\.kodeEmoji) private var emojiPrefs
    var onEmoji: (String) -> Void
    var onClose: (() -> Void)? = nil
    @State private var query = ""
    @State private var category = "Yüzler"
    @State private var recents: [String] = UserDefaults.standard.stringArray(forKey: "kode.emoji.recents") ?? []

    var body: some View {
        ChatPickerChrome(title: "Emojiler", onClose: { onClose?() }) {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Emoji ara", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(KozFont.body(16))
                    .padding(.horizontal, 12)
                    .frame(minHeight: ChatPickerMetrics.tap)
                    .background(Koz.layer)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 12)
                if emojiPrefs.enabled {
                    Text("KODE Hareketli Emojiler")
                        .font(KozFont.body(13, weight: .semibold))
                        .foregroundStyle(Koz.muted)
                        .padding(.horizontal, 12)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(KODEEmojiAnimation.emojis, id: \.self) { item in
                                Button { onEmoji(item) } label: {
                                    KODEEmojiGlyph(emoji: item, size: ChatPickerMetrics.emojiGlyph)
                                        .frame(width: ChatPickerMetrics.tap, height: ChatPickerMetrics.tap)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("Son Kullanılanlar")
                        ForEach(EmojiCatalog.categories, id: \.0) { item in
                            chip(item.0)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                GeometryReader { geo in
                    let columns = ChatPickerMetrics.emojiColumns(width: geo.size.width)
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 4) {
                            ForEach(visibleEmojis, id: \.self) { item in
                                Button {
                                    remember(item)
                                    onEmoji(item)
                                } label: {
                                    KODEEmojiGlyph(emoji: item, size: ChatPickerMetrics.emojiGlyph)
                                        .frame(maxWidth: .infinity, minHeight: ChatPickerMetrics.tap)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(item)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 12)
                    }
                }
            }
        }
    }

    private var visibleEmojis: [String] {
        if !query.isEmpty { return EmojiCatalog.search(query) }
        if category == "Son Kullanılanlar" { return recents }
        return EmojiCatalog.categories.first(where: { $0.0 == category })?.1 ?? []
    }

    private func chip(_ title: String) -> some View {
        Button(title) { category = title }
            .font(KozFont.body(14, weight: .semibold))
            .foregroundStyle(category == title ? Koz.ink : Koz.paper)
            .padding(.horizontal, 14)
            .frame(minHeight: ChatPickerMetrics.tap)
            .background(category == title ? Koz.apricot : Koz.layer)
            .clipShape(Capsule())
    }

    private func remember(_ emoji: String) {
        recents.removeAll { $0 == emoji }
        recents.insert(emoji, at: 0)
        recents = Array(recents.prefix(24))
        UserDefaults.standard.set(recents, forKey: "kode.emoji.recents")
    }
}

struct SparkStickerPickerDrawer: View {
    @EnvironmentObject var model: AppModel
    var onSparkSticker: (SparkSticker) -> Void
    var onMistikSticker: ((MistikSticker) -> Void)? = nil
    var onClose: (() -> Void)? = nil
    @State private var detailCharacter: SparkCharacterID?
    @State private var buying = false
    @State private var selected: SparkCharacterID = .mistik

    private var ownedPacks: [SparkCharacterID] {
        SparkCharacterID.availableCases.filter { model.ownsSparkCharacter($0) }
    }

    var body: some View {
        ChatPickerChrome(title: "Çıkartmalar", onClose: { onClose?() }) {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(SparkCharacterID.availableCases) { character in
                            let owned = model.ownsSparkCharacter(character)
                            Button {
                                selected = character
                            } label: {
                                VStack(spacing: 4) {
                                    SparkCharacterBadge(character: character, size: 44, animated: false, interactive: false)
                                        .opacity(owned ? 1 : 0.45)
                                        .overlay(alignment: .bottomTrailing) {
                                            if !owned {
                                                Image(systemName: "lock.fill")
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundStyle(Koz.spark)
                                                    .padding(3)
                                                    .background(Circle().fill(Koz.surface))
                                            }
                                        }
                                    Text(character.displayName)
                                        .font(KozFont.body(11, weight: .semibold, relativeTo: .caption2))
                                        .foregroundStyle(selected == character ? Koz.paper : Koz.muted)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .frame(width: 76)
                                .padding(.vertical, 4)
                                .background(selected == character ? Koz.layer : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(character.displayName)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .frame(minHeight: 72)

                ScrollView {
                    packBody(selected)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
            }
        }
        .onAppear {
            if let first = ownedPacks.first {
                selected = first
            }
        }
        .sheet(item: $detailCharacter) { character in
            SparkPackDetailSheet(
                character: character,
                busy: buying,
                onBuy: {
                    buying = true
                    Task {
                        _ = await model.purchaseSparkItem(character.storeItemID)
                        buying = false
                        detailCharacter = nil
                    }
                },
                onStudio: {
                    detailCharacter = nil
                    model.openSparkHub(studio: true)
                }
            )
            .environmentObject(model)
        }
    }

    @ViewBuilder
    private func packBody(_ character: SparkCharacterID) -> some View {
        if !model.ownsSparkCharacter(character) {
            VStack(spacing: 12) {
                SparkCharacterBadge(character: character, size: 74, animated: !model.pausesAmbientMotion)
                Text("\(character.displayName) çıkartmaları kilitli")
                    .font(KozFont.body(16, weight: .bold))
                    .foregroundStyle(Koz.paper)
                Text("Bu çıkartmaları göndermek için paketi Spark sekmesinden açabilirsin.")
                    .font(KozFont.body(14))
                    .foregroundStyle(Koz.muted)
                    .multilineTextAlignment(.center)
                Button {
                    detailCharacter = character
                } label: {
                    Text("Paketi incele")
                        .font(KozFont.body(15, weight: .bold))
                        .foregroundStyle(Koz.ink)
                        .frame(maxWidth: .infinity, minHeight: ChatPickerMetrics.tap)
                        .background(Capsule().fill(Koz.apricot))
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        } else if character == .mistik, let onMistikSticker {
            MistikStickerPackGrid(onSelect: onMistikSticker)
        } else {
            SparkStickerPackGrid(character: character, onSelect: onSparkSticker)
        }
    }
}
