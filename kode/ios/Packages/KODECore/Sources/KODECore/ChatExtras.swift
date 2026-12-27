import Foundation

public enum ChatScrollPolicy {
    public static let nearBottom: Double = 120

    public static func isNearBottom(distanceFromBottom: Double) -> Bool {
        distanceFromBottom <= nearBottom
    }

    public static func shouldFollowIncoming(distanceFromBottom: Double) -> Bool {
        isNearBottom(distanceFromBottom: distanceFromBottom)
    }

    public static func pillLabel(count: Int) -> String {
        "↓ \(max(0, count)) yeni mesaj"
    }

    public static func openingAnchor(firstUnreadID: String?, lastID: String?) -> String? {
        firstUnreadID ?? lastID
    }
}

public enum ChatPinPolicy {
    public static let maxPinned = 3

    public static func canPin(currentCount: Int, alreadyPinned: Bool) -> Bool {
        alreadyPinned || currentCount < maxPinned
    }
}

public enum ChatMute {
    public static func isMuted(until: Date?, forever: Bool, now: Date = Date()) -> Bool {
        if forever { return true }
        guard let until else { return false }
        return until > now
    }

    public static func until(option: String, now: Date = Date()) -> (until: Date?, forever: Bool) {
        switch option {
        case "1h": return (now.addingTimeInterval(3600), false)
        case "8h": return (now.addingTimeInterval(8 * 3600), false)
        case "1w": return (now.addingTimeInterval(7 * 24 * 3600), false)
        case "forever": return (nil, true)
        default: return (nil, false)
        }
    }
}

public enum MentionParse {
    public static func query(in draft: String) -> String? {
        guard let at = draft.lastIndex(of: "@") else { return nil }
        let tail = draft[draft.index(after: at)...]
        if tail.contains(where: { $0.isWhitespace }) { return nil }
        return String(tail)
    }

    public static func suggestions(query: String, names: [String]) -> [String] {
        let q = query.lowercased()
        return names.filter { q.isEmpty || $0.lowercased().contains(q) }.prefix(6).map { $0 }
    }

    public static func mentioned(text: String, myName: String) -> Bool {
        let needle = "@" + myName
        return text.range(of: needle, options: [.caseInsensitive]) != nil
    }
}

public enum LinkPreviewDraft {
    public static func firstURL(in text: String) -> String? {
        let pattern = #"https?://[^\s]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let swiftRange = Range(match.range, in: text) else { return nil }
        return String(text[swiftRange])
    }
}

public enum MediaSendLimits {
    public static let videoMaxBytes = 100 * 1024 * 1024
    public static let fileMaxBytes = 50 * 1024 * 1024

    public static func allows(bytes: Int, video: Bool) -> Bool {
        bytes > 0 && bytes <= (video ? videoMaxBytes : fileMaxBytes)
    }
}

public enum DeliveryDedup {
    public static func shouldStore(existingIDs: Set<String>, incomingID: String) -> Bool {
        !existingIDs.contains(incomingID)
    }
}

public enum MessageEditAuth {
    public static func canEdit(outgoing: Bool, senderID: String, localID: String) -> Bool {
        outgoing || senderID == localID
    }
}

public enum MessageControl {
    public static let prefix = "kode-ctrl:"

    public struct Body: Codable, Equatable, Sendable {
        public var op: String
        public var id: String
        public var text: String?
        public var emoji: String?

        public init(op: String, id: String, text: String? = nil, emoji: String? = nil) {
            self.op = op
            self.id = id
            self.text = text
            self.emoji = emoji
        }
    }

    public static func encode(_ body: Body) -> Data? {
        guard let json = try? JSONEncoder().encode(body),
              let text = String(data: json, encoding: .utf8) else { return nil }
        return Data((prefix + text).utf8)
    }

    public static func decode(_ data: Data) -> Body? {
        guard let text = String(data: data, encoding: .utf8), text.hasPrefix(prefix) else { return nil }
        let json = Data(text.dropFirst(prefix.count).utf8)
        return try? JSONDecoder().decode(Body.self, from: json)
    }
}

public enum PrivacyShare {
    /// WhatsApp-style reciprocity: hiding your own receipts or last seen also hides the other person's.
    public static func canSeePeer(localEnabled: Bool) -> Bool { localEnabled }
    public static func shouldPublish(localEnabled: Bool) -> Bool { localEnabled }
}

public enum RadioChrome {
    public static func state(recording: Bool, listening: Bool, connecting: Bool) -> String {
        if recording { return "Konuşuyor" }
        if listening { return "Dinliyor" }
        if connecting { return "Bağlanıyor" }
        return "Kapalı"
    }
}

public enum LinkPreviewWire {
    public struct Card: Codable, Equatable, Sendable {
        public var url: String
        public var title: String
        public var imageJPEG: Data?

        public init(url: String, title: String, imageJPEG: Data? = nil) {
            self.url = url
            self.title = title
            self.imageJPEG = imageJPEG
        }
    }

    public struct Envelope: Codable, Equatable, Sendable {
        public var text: String
        public var preview: Card
    }

    public static func pack(text: String, preview: Card) -> Data? {
        try? JSONEncoder().encode(Envelope(text: text, preview: preview))
    }

    public static func unpack(_ data: Data) -> Envelope? {
        try? JSONDecoder().decode(Envelope.self, from: data)
    }
}

public enum MediaCard {
    public static func parse(_ text: String) -> (id: String, key: Data, name: String)? {
        guard text.hasPrefix("kode-media:") else { return nil }
        let parts = text.split(separator: ":", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 4, let key = Data(base64Encoded: parts[2]), key.count == 32 else { return nil }
        return (parts[1], key, parts[3])
    }
}
