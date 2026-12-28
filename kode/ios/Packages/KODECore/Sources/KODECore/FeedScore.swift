import Foundation

/// Friends-only Spark total: one Spark per unique liker or story Spark per item.
public enum FeedScore {
    public static func sparkCount(from points: Int) -> Int {
        max(0, points)
    }

    public static func awardsPoint(kind: String) -> Bool {
        kind == "like" || kind == "spark"
    }
}

/// One Spark per person per item. Self-sparks and repeats are rejected. Likes count as Sparks.
public enum SparkRules {
    public enum Decision: Equatable, Sendable {
        case accepted
        case selfSpark
        case duplicate
        case ignored
    }

    public static func isSparkKind(_ kind: String) -> Bool {
        kind == "like" || kind == "spark"
    }

    public static func decide(actor: String, author: String, kind: String, alreadySparked: Bool) -> Decision {
        guard isSparkKind(kind) else { return .ignored }
        if actor.isEmpty || author.isEmpty { return .ignored }
        if actor == author { return .selfSpark }
        if alreadySparked { return .duplicate }
        return .accepted
    }
}

public enum FeedReactionMath {
    public struct Event: Equatable, Sendable {
        public var authorID: String
        public var authorName: String
        public var kind: String
        public var createdAt: Date?

        public init(authorID: String, authorName: String, kind: String, createdAt: Date? = nil) {
            self.authorID = authorID
            self.authorName = authorName
            self.kind = kind
            self.createdAt = createdAt
        }
    }

    public struct Snapshot: Equatable, Sendable {
        public var likeCount: Int
        public var sparkCount: Int
        public var likedBySelf: Bool
        public var sparkedBySelf: Bool
        public var likers: [String]
        public var sparkerIDs: [String]
        public var viewerIDs: [String]
        public var viewers: [String]
        public var likerIDs: [String]
    }

    public struct MergedItemReactions: Equatable, Sendable {
        public var liked: Bool
        public var likeCount: Int
        public var viewCount: Int

        public init(liked: Bool, likeCount: Int, viewCount: Int) {
            self.liked = liked
            self.likeCount = likeCount
            self.viewCount = viewCount
        }
    }

    public enum MessageAuthorDecision: Equatable, Sendable {
        case allowed
        case selfPost
        case blocked
        case notFriends
    }

    public static func normalizedID(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Likes and Sparks are the same signal. The first valid Spark from a person stays; unlike does not undo it.
    public static func aggregate(_ events: [Event], selfID: String) -> Snapshot {
        var sparkState: [String: Event] = [:]
        var viewers: [String: String] = [:]
        let normSelf = normalizedID(selfID)
        for event in events {
            let rawID = event.authorID.isEmpty ? event.authorName : event.authorID
            let key = normalizedID(rawID)
            guard !key.isEmpty else { continue }
            switch event.kind {
            case "like", "spark":
                if sparkState[key] == nil { sparkState[key] = event }
            case "view":
                viewers[key] = event.authorName
            default:
                break
            }
        }
        let sparkers = Array(sparkState.values)
        let sparked = !normSelf.isEmpty && sparkState[normSelf] != nil
        return Snapshot(
            likeCount: sparkers.count,
            sparkCount: sparkers.count,
            likedBySelf: sparked,
            sparkedBySelf: sparked,
            likers: sparkers.map(\.authorName).sorted(),
            sparkerIDs: sparkers.map(\.authorID).sorted(),
            viewerIDs: viewers.keys.sorted(),
            viewers: viewers.values.sorted(),
            likerIDs: sparkers.map(\.authorID).sorted()
        )
    }

    /// Merges a freshly fetched reaction snapshot into an existing feed item without losing
    /// an already-confirmed Spark or flashing the count down to 0 during R2 list lag.
    public static func mergeItemReactions(
        existingLiked: Bool,
        existingLikeCount: Int?,
        existingViewCount: Int,
        snapshot: Snapshot
    ) -> MergedItemReactions {
        let mergedLiked = snapshot.sparkedBySelf || existingLiked
        let floorCount = mergedLiked ? max(1, existingLikeCount ?? 0) : 0
        let mergedLikeCount = max(snapshot.sparkCount, floorCount)
        let mergedViewCount = max(snapshot.viewers.count, existingViewCount)
        return MergedItemReactions(liked: mergedLiked, likeCount: mergedLikeCount, viewCount: mergedViewCount)
    }

    /// Preserves local reaction state when re-fetching an encrypted feed item blob from the relay.
    public static func preserveReactions(
        incomingLiked: Bool,
        incomingLikeCount: Int?,
        incomingViewCount: Int,
        existingLiked: Bool,
        existingLikeCount: Int?,
        existingViewCount: Int
    ) -> MergedItemReactions {
        let mergedLiked = incomingLiked || existingLiked
        let baseCount = max(incomingLikeCount ?? 0, existingLikeCount ?? 0)
        let mergedLikeCount = mergedLiked ? max(1, baseCount) : baseCount
        let mergedViewCount = max(incomingViewCount, existingViewCount)
        return MergedItemReactions(liked: mergedLiked, likeCount: mergedLikeCount, viewCount: mergedViewCount)
    }

    /// Determines whether the current user can open a direct chat with a feed item's author.
    public static func canMessageAuthor(
        authorID: String,
        ownIdentity: String,
        contactFriendship: String?,
        contactBlocked: Bool
    ) -> MessageAuthorDecision {
        if WorldStories.isOwnStory(authorID: authorID, ownIdentity: ownIdentity) {
            return .selfPost
        }
        guard let friendship = contactFriendship else { return .notFriends }
        if contactBlocked { return .blocked }
        if friendship == "friends" || friendship.isEmpty { return .allowed }
        return .notFriends
    }
}

public struct FeedQuoteWire: Codable, Equatable, Sendable {
    public var quote: String
    public var body: String
    public var postID: String
    public var caption: String
    public var story: Bool
    public var spark: Bool
    public var thumbB64: String?

    public init(
        quote: String = "feed",
        body: String,
        postID: String,
        caption: String,
        story: Bool,
        spark: Bool = false,
        thumbB64: String? = nil
    ) {
        self.quote = quote
        self.body = body
        self.postID = postID
        self.caption = caption
        self.story = story
        self.spark = spark
        self.thumbB64 = thumbB64
    }

    public static func unpack(_ data: Data) -> FeedQuoteWire? {
        guard let wire = try? JSONDecoder().decode(FeedQuoteWire.self, from: data),
              wire.quote == "feed",
              !wire.postID.isEmpty else { return nil }
        return wire
    }

    public func pack() -> Data? {
        try? JSONEncoder().encode(self)
    }
}

public enum FeedAuthorName {
    public static func shown(
        authorID: String,
        storedName: String,
        localID: String,
        localDisplayName: String,
        localUsername: String,
        contactName: String?
    ) -> String {
        if authorID == localID {
            return ContactDisplayName.shown(
                nickname: "",
                displayName: localDisplayName,
                username: localUsername,
                id: localID
            )
        }
        if let contactName, !contactName.isEmpty { return contactName }
        return ContactDisplayName.shown(
            nickname: "",
            displayName: storedName,
            username: "",
            id: authorID
        )
    }
}

/// Spark point totals kept in fifths of a point.
/// Friends-feed Sparks are worth 5 fifths (1 point); KODE World story Sparks are worth 1 fifth (0.2 point).
/// Remainders carry over: 7 World Sparks = 1 full point + 2/5 toward the next.
public enum SparkPoints {
    public static let fifthsPerPoint = 5
    public static let worldSparksPerPoint = 5

    public static func earnedFifths(feedSparks: Int, worldSparks: Int) -> Int {
        max(0, feedSparks) * fifthsPerPoint + max(0, worldSparks)
    }

    public static func balanceFifths(earnedFifths: Int, spent: Int) -> Int {
        max(0, earnedFifths - max(0, spent) * fifthsPerPoint)
    }

    /// Whole points only; used for spending and for older displays.
    public static func wholePoints(fifths: Int) -> Int {
        max(0, fifths) / fifthsPerPoint
    }

    /// Progress (0..<5 fifths) toward the next whole point.
    public static func remainderFifths(fifths: Int) -> Int {
        max(0, fifths) % fifthsPerPoint
    }

    public static func progressFraction(fifths: Int) -> Double {
        Double(remainderFifths(fifths: fifths)) / Double(fifthsPerPoint)
    }

    public static func canSpend(balanceFifths: Int, price: Int) -> Bool {
        price >= 0 && max(0, balanceFifths) >= price * fifthsPerPoint
    }

    /// Turkish display: "3" for whole totals, "1,4" when a World remainder exists.
    public static func displayText(fifths: Int) -> String {
        let safe = max(0, fifths)
        let whole = safe / fifthsPerPoint
        let rest = safe % fifthsPerPoint
        return rest == 0 ? "\(whole)" : "\(whole),\(rest * 2)"
    }
}
