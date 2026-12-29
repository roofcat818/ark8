import Foundation

public struct EmojiEntry: Equatable, Sendable {
    public var emoji: String
    public var keywords: [String]

    public init(_ emoji: String, _ keywords: [String]) {
        self.emoji = emoji
        self.keywords = keywords
    }
}

public enum EmojiSearch {
    public static let catalog: [EmojiEntry] = [
        EmojiEntry("😀", ["grin", "gülümse", "mutlu", "yüz"]),
        EmojiEntry("😂", ["joy", "kahkaha", "gülmek"]),
        EmojiEntry("🤣", ["rofl", "kahkaha"]),
        EmojiEntry("😍", ["love", "aşık", "kalp"]),
        EmojiEntry("🥰", ["love", "sevgi"]),
        EmojiEntry("😘", ["kiss", "öpücük"]),
        EmojiEntry("😎", ["cool", "havalı"]),
        EmojiEntry("😭", ["cry", "ağla"]),
        EmojiEntry("😡", ["angry", "kızgın"]),
        EmojiEntry("👍", ["thumbs", "tamam", "like"]),
        EmojiEntry("👎", ["dislike", "olmaz"]),
        EmojiEntry("👏", ["clap", "alkış"]),
        EmojiEntry("🙏", ["pray", "lütfen", "teşekkür"]),
        EmojiEntry("🔥", ["fire", "ateş", "lit"]),
        EmojiEntry("❤️", ["heart", "kalp", "aşk"]),
        EmojiEntry("💔", ["heartbreak", "kırık"]),
        EmojiEntry("🎉", ["party", "kutlama"]),
        EmojiEntry("✨", ["sparkle", "parıltı"]),
        EmojiEntry("😮", ["wow", "şaşkın"]),
        EmojiEntry("😢", ["sad", "üzgün"]),
        EmojiEntry("🤔", ["think", "düşün"]),
        EmojiEntry("😴", ["sleep", "uyu"]),
        EmojiEntry("🤝", ["handshake", "anlaşma"]),
        EmojiEntry("💯", ["hundred", "yüz"]),
        EmojiEntry("👀", ["eyes", "bak"]),
        EmojiEntry("💪", ["strong", "güç"]),
        EmojiEntry("🎂", ["cake", "pasta"]),
        EmojiEntry("🌹", ["rose", "gül"]),
        EmojiEntry("☀️", ["sun", "güneş"]),
        EmojiEntry("🌧️", ["rain", "yağmur"]),
        EmojiEntry("🇹🇷", ["türkiye", "turkey", "bayrak", "bayrağı", "flag"]),
        EmojiEntry(KODECustomEmoji.northernCyprusFlag,
                   ["kktc", "kıbrıs", "kibris", "kuzey kıbrıs", "kuzey kibris", "cyprus", "north cyprus", "bayrak", "bayrağı", "flag"]),
    ]

    public static func search(_ query: String, in entries: [EmojiEntry] = catalog) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return entries.map(\.emoji) }
        return entries.compactMap { entry in
            if entry.emoji.contains(q) { return entry.emoji }
            if entry.keywords.contains(where: { $0.contains(q) }) { return entry.emoji }
            return nil
        }
    }

    public static func isReaction(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 16 else { return false }
        return trimmed.unicodeScalars.contains { $0.properties.isEmoji }
    }
}
