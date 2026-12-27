import Foundation

/// Who receives a post, and when a missing or unreadable item should trigger friendship repair.
public enum FeedVisibility {
    public struct Peer: Equatable, Sendable {
        public var id: String
        public var friendship: String
        public var blocked: Bool

        public init(id: String, friendship: String, blocked: Bool) {
            self.id = id
            self.friendship = friendship
            self.blocked = blocked
        }
    }

    /// Posts and stories fan out only to current mutual friends.
    public static func fanOutIDs(_ peers: [Peer]) -> [String] {
        peers.filter { $0.friendship == "friends" && !$0.blocked }.map(\.id)
    }

    public static func canShow(authorID: String, viewerID: String, friendship: String?, blocked: Bool) -> Bool {
        if authorID == viewerID { return true }
        return friendship == "friends" && !blocked
    }

    /// A missing feed key or a failed decrypt is a stale friendship, not an empty feed.
    public static func needsRepair(hasKey: Bool, decrypted: Bool) -> Bool {
        !hasKey || !decrypted
    }
}
