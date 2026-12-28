import Foundation

// MARK: - Polls (Groups & Alan)

public struct KodePollOption: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var text: String

    public init(id: String = UUID().uuidString.replacingOccurrences(of: "-", with: ""), text: String) {
        self.id = id
        self.text = text
    }
}

public struct KodePollWire: Codable, Equatable, Sendable {
    public var id: String
    public var question: String
    public var options: [KodePollOption]
    public var allowsMultiple: Bool
    public var closed: Bool

    public init(
        id: String,
        question: String,
        options: [KodePollOption],
        allowsMultiple: Bool = false,
        closed: Bool = false
    ) {
        self.id = id
        self.question = question
        self.options = options
        self.allowsMultiple = allowsMultiple
        self.closed = closed
    }

    public static let minOptions = 2
    public static let maxOptions = 6
    public static let maxQuestionLength = 140
    public static let maxOptionLength = 60

    public var isValid: Bool {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, q.count <= Self.maxQuestionLength else { return false }
        guard options.count >= Self.minOptions, options.count <= Self.maxOptions else { return false }
        return options.allSatisfy { opt in
            let t = opt.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return !t.isEmpty && t.count <= Self.maxOptionLength
        }
    }

    /// Graceful plain-text fallback shown on older app versions that ignore unknown wire keys.
    public func fallbackText() -> String {
        let bullets = options.map { "• \($0.text)" }.joined(separator: "\n")
        return "📊 Anket: \(question)\n\(bullets)"
    }
}

public struct KodePollVoteWire: Codable, Equatable, Sendable {
    public var pollID: String
    public var optionIDs: [String]
    public var voterID: String
    public var voterName: String
    public var closePoll: Bool?

    public init(
        pollID: String,
        optionIDs: [String],
        voterID: String,
        voterName: String,
        closePoll: Bool? = nil
    ) {
        self.pollID = pollID
        self.optionIDs = optionIDs
        self.voterID = voterID
        self.voterName = voterName
        self.closePoll = closePoll
    }
}

public struct KodePollOptionTally: Equatable, Sendable {
    public var optionID: String
    public var votes: Int
    public var fraction: Double
    public var selectedByMe: Bool

    public init(optionID: String, votes: Int, fraction: Double, selectedByMe: Bool) {
        self.optionID = optionID
        self.votes = votes
        self.fraction = fraction
        self.selectedByMe = selectedByMe
    }
}

public struct KodePollState: Codable, Equatable, Sendable {
    public var poll: KodePollWire
    public var threadID: String
    public var creatorID: String
    public var createdAt: Date
    public var expiresAt: Date
    /// voterID -> selected option IDs
    public var votes: [String: [String]]

    public init(
        poll: KodePollWire,
        threadID: String,
        creatorID: String,
        createdAt: Date = Date(),
        expiresAt: Date,
        votes: [String: [String]] = [:]
    ) {
        self.poll = poll
        self.threadID = threadID
        self.creatorID = creatorID
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.votes = votes
    }

    public var totalVoters: Int {
        votes.values.filter { !$0.isEmpty }.count
    }

    public var totalVotes: Int {
        votes.values.reduce(0) { $0 + $1.count }
    }

    public func applyingToggle(voterID: String, optionID: String) -> KodePollState {
        guard !poll.closed else { return self }
        let validIDs = Set(poll.options.map(\.id))
        guard validIDs.contains(optionID) else { return self }
        var copy = self
        var current = copy.votes[voterID] ?? []
        if poll.allowsMultiple {
            if let idx = current.firstIndex(of: optionID) {
                current.remove(at: idx)
            } else {
                current.append(optionID)
            }
        } else {
            if current == [optionID] {
                current = []
            } else {
                current = [optionID]
            }
        }
        if current.isEmpty {
            copy.votes.removeValue(forKey: voterID)
        } else {
            copy.votes[voterID] = current
        }
        return copy
    }

    public func applyingWireVote(_ vote: KodePollVoteWire) -> KodePollState {
        var copy = self
        if vote.closePoll == true {
            copy.poll.closed = true
            return copy
        }
        guard !copy.poll.closed else { return copy }
        let validIDs = Set(poll.options.map(\.id))
        var filtered = Array(NSOrderedSet(array: vote.optionIDs.filter { validIDs.contains($0) })) as? [String] ?? []
        if !poll.allowsMultiple && filtered.count > 1 {
            filtered = Array(filtered.prefix(1))
        }
        if filtered.isEmpty {
            copy.votes.removeValue(forKey: vote.voterID)
        } else {
            copy.votes[vote.voterID] = filtered
        }
        return copy
    }

    public func tallies(selfID: String) -> [KodePollOptionTally] {
        let total = max(1, totalVoters)
        let mySelection = Set(votes[selfID] ?? [])
        return poll.options.map { opt in
            let count = votes.values.filter { $0.contains(opt.id) }.count
            let frac = totalVoters == 0 ? 0.0 : Double(count) / Double(total)
            return KodePollOptionTally(
                optionID: opt.id,
                votes: count,
                fraction: min(1.0, max(0.0, frac)),
                selectedByMe: mySelection.contains(opt.id)
            )
        }
    }
}

// MARK: - Pinned Messages

public enum PinnedMessageRules {
    public static func preview(text: String, maxChars: Int = 90) -> String {
        let cleaned = text
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return "Sabitlenmiş mesaj" }
        if cleaned.count <= maxChars { return cleaned }
        return String(cleaned.prefix(maxChars - 1)) + "…"
    }

    /// Removes pins pointing to messages that have expired or been deleted.
    public static func prune(pins: [String: String], liveMessageIDs: Set<String>) -> [String: String] {
        pins.filter { liveMessageIDs.contains($0.value) }
    }
}

// MARK: - Story Emoji Reactions

public struct StoryEmojiEntry: Equatable, Sendable {
    public var authorID: String
    public var authorName: String
    public var emoji: String
    public var createdAt: Date?

    public init(authorID: String, authorName: String, emoji: String, createdAt: Date? = nil) {
        self.authorID = authorID
        self.authorName = authorName
        self.emoji = emoji
        self.createdAt = createdAt
    }
}

public struct StoryEmojiSummary: Identifiable, Equatable, Sendable {
    public var id: String { emoji }
    public var emoji: String
    public var count: Int
    public var reactedByMe: Bool

    public init(emoji: String, count: Int, reactedByMe: Bool) {
        self.emoji = emoji
        self.count = count
        self.reactedByMe = reactedByMe
    }
}

public enum StoryEmojiReactionRules {
    public static let defaultEmojis = ["😍", "🔥", "😂", "❤️", "👏", "😮"]

    /// Keeps each author's latest reaction per story (or deduplicates author+emoji) and summarizes counts.
    public static func aggregate(
        _ entries: [StoryEmojiEntry],
        selfID: String
    ) -> (latestPerAuthor: [StoryEmojiEntry], summaries: [StoryEmojiSummary]) {
        var byAuthor: [String: StoryEmojiEntry] = [:]
        var order: [String] = []
        for entry in entries {
            let trimmed = entry.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = entry.authorID.lowercased()
            if byAuthor[key] == nil { order.append(key) }
            byAuthor[key] = StoryEmojiEntry(
                authorID: entry.authorID,
                authorName: entry.authorName,
                emoji: trimmed,
                createdAt: entry.createdAt
            )
        }
        let latest = order.compactMap { byAuthor[$0] }
        let normSelf = selfID.lowercased()
        var counts: [String: Int] = [:]
        var myEmojis = Set<String>()
        var emojiOrder: [String] = []
        for item in latest {
            if counts[item.emoji] == nil { emojiOrder.append(item.emoji) }
            counts[item.emoji, default: 0] += 1
            if item.authorID.lowercased() == normSelf {
                myEmojis.insert(item.emoji)
            }
        }
        let summaries = emojiOrder
            .map { emoji in
                StoryEmojiSummary(
                    emoji: emoji,
                    count: counts[emoji] ?? 0,
                    reactedByMe: myEmojis.contains(emoji)
                )
            }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.emoji < rhs.emoji
            }
        return (latest, summaries)
    }
}

// MARK: - Close-Friends Stories

public enum StoryAudienceKind: String, Codable, Equatable, Sendable, CaseIterable {
    case friends
    case closeFriends
    case world
}

public enum CloseFriendsStoryRules {
    public static let closeFriendsTag = "closeFriends"

    /// Only selected close friends who are still current unblocked mutual friends receive the per-story key.
    public static func eligibleRecipients(
        closeFriendIDs: Set<String>,
        peers: [FeedVisibility.Peer]
    ) -> [String] {
        let mutual = Set(FeedVisibility.fanOutIDs(peers))
        return peers
            .map(\.id)
            .filter { closeFriendIDs.contains($0) && mutual.contains($0) }
    }

    public static func isCloseFriendsAudience(_ raw: String?) -> Bool {
        raw == closeFriendsTag
    }

    /// Resolves the symmetric key for a feed/story item: per-item close-friends key takes precedence over author's general feed key.
    public static func resolveKey(
        itemID: String,
        authorID: String,
        itemKeys: [String: Data],
        authorKey: Data?
    ) -> Data? {
        if let perItem = itemKeys[itemID] { return perItem }
        return authorKey
    }
}
