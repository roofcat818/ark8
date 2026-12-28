import Foundation

public enum WorldStories {
    public static let ttl: TimeInterval = 12 * 60 * 60
    public static let dailyLimit = 10
    public static let hideAfterReports = 3
    public static let maxBytes = 1_200_000
    public static let pageSize = 8
    public static let reasons = ["uygunsuz", "taciz", "spam", "siddet", "diger"]

    public static func turkishReason(_ reason: String) -> String {
        switch reason {
        case "uygunsuz": return "Uygunsuz içerik"
        case "taciz": return "Taciz"
        case "spam": return "Spam"
        case "siddet": return "Şiddet"
        default: return "Diğer"
        }
    }

    public struct AuthorSlot: Equatable, Sendable {
        public let authorID: String
        public let storyIDs: [String]
        public init(authorID: String, storyIDs: [String]) {
            self.authorID = authorID
            self.storyIDs = storyIDs
        }
    }

    public struct Cursor: Equatable, Sendable {
        public let authorIndex: Int
        public let storyIndex: Int
        public init(authorIndex: Int, storyIndex: Int) {
            self.authorIndex = authorIndex
            self.storyIndex = storyIndex
        }
    }

    /// Groups stories by author preserving the first-seen author order (newest authors first),
    /// while ordering each author's stories chronologically (oldest -> newest) like Instagram Stories.
    public static func groupByAuthor(_ items: [(id: String, authorID: String, createdAt: Date)]) -> [AuthorSlot] {
        var order: [String] = []
        var grouped: [String: [(id: String, createdAt: Date)]] = [:]
        for item in items {
            if grouped[item.authorID] == nil {
                order.append(item.authorID)
                grouped[item.authorID] = []
            }
            grouped[item.authorID]?.append((item.id, item.createdAt))
        }
        return order.map { authorID in
            let sorted = (grouped[authorID] ?? []).sorted { $0.createdAt < $1.createdAt }
            return AuthorSlot(authorID: authorID, storyIDs: sorted.map(\.id))
        }
    }

    public static func stepNext(from cursor: Cursor, in slots: [AuthorSlot]) -> Cursor? {
        guard cursor.authorIndex >= 0, cursor.authorIndex < slots.count else { return nil }
        let currentCount = slots[cursor.authorIndex].storyIDs.count
        if cursor.storyIndex + 1 < currentCount {
            return Cursor(authorIndex: cursor.authorIndex, storyIndex: cursor.storyIndex + 1)
        }
        if cursor.authorIndex + 1 < slots.count {
            return Cursor(authorIndex: cursor.authorIndex + 1, storyIndex: 0)
        }
        return nil
    }

    public static func stepPrevious(from cursor: Cursor, in slots: [AuthorSlot]) -> Cursor {
        guard !slots.isEmpty else { return Cursor(authorIndex: 0, storyIndex: 0) }
        let clampedAuthor = min(max(0, cursor.authorIndex), slots.count - 1)
        if cursor.storyIndex > 0 {
            return Cursor(authorIndex: clampedAuthor, storyIndex: cursor.storyIndex - 1)
        }
        if clampedAuthor > 0 {
            let prevAuthor = clampedAuthor - 1
            let lastIdx = max(0, slots[prevAuthor].storyIDs.count - 1)
            return Cursor(authorIndex: prevAuthor, storyIndex: lastIdx)
        }
        return Cursor(authorIndex: 0, storyIndex: 0)
    }

    public static func relativeAgeTurkish(createdAt: Date, now: Date = Date()) -> String {
        let elapsed = max(0, Int(now.timeIntervalSince(createdAt)))
        if elapsed < 60 { return "Az önce" }
        let mins = elapsed / 60
        if mins < 60 { return "\(mins) dk" }
        let hours = mins / 60
        return "\(hours) sa"
    }

    public static func normalizedIdentity(_ id: String) -> String {
        id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Reliably recognizes whether a story belongs to the current user, using
    /// case-insensitive normalized IDs and an optional server-verified flag.
    public static func isOwnStory(authorID: String, ownIdentity: String, serverIsOwn: Bool? = nil) -> Bool {
        if serverIsOwn == true { return true }
        let author = normalizedIdentity(authorID)
        let own = normalizedIdentity(ownIdentity)
        guard !author.isEmpty, !own.isEmpty else { return false }
        return author == own
    }

    /// Users may only send Spark to other people's stories and at most once.
    public static func canSpark(authorID: String, ownIdentity: String, sparkedByMe: Bool, serverIsOwn: Bool? = nil) -> Bool {
        guard !sparkedByMe else { return false }
        return !isOwnStory(authorID: authorID, ownIdentity: ownIdentity, serverIsOwn: serverIsOwn)
    }
}
