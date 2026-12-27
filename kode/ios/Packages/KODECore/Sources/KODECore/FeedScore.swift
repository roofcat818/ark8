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

    /// Last like/unlike/spark from each person wins. Views stay unique.
    public static func aggregate(_ events: [Event], selfID: String) -> Snapshot {
        var likeState: [String: Event] = [:]
        var sparkState: [String: Event] = [:]
        var viewers: [String: String] = [:]
        for event in events {
            let id = event.authorID.isEmpty ? event.authorName : event.authorID
            guard !id.isEmpty else { continue }
            switch event.kind {
            case "like", "unlike":
                likeState[id] = event
            case "spark":
                sparkState[id] = event
            case "view":
                viewers[id] = event.authorName
            default:
                break
            }
        }
        let likers = likeState.values.filter { $0.kind == "like" }
        let sparkers = Array(sparkState.values)
        return Snapshot(
            likeCount: likers.count,
            sparkCount: sparkers.count,
            likedBySelf: likeState[selfID]?.kind == "like",
            sparkedBySelf: sparkState[selfID] != nil,
            likers: likers.map(\.authorName).sorted(),
            sparkerIDs: sparkers.map(\.authorID).sorted(),
            viewerIDs: viewers.keys.sorted(),
            viewers: viewers.values.sorted(),
            likerIDs: likers.map(\.authorID).sorted()
        )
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
