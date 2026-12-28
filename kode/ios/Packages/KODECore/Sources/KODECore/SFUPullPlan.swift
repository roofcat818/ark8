import Foundation

/// Decides which remote SFU tracks a participant must pull or close as the roster changes.
public enum SFUPullPlan {
    public struct TrackRef: Equatable, Sendable {
        public var sessionId: String
        public var trackName: String
        public var key: String { "\(sessionId)|\(trackName)" }

        public init(sessionId: String, trackName: String) {
            self.sessionId = sessionId
            self.trackName = trackName
        }
    }

    /// Shared Alan and group rooms derive one media key from the room secret.
    /// A roster join must not rotate that key: the new epoch cannot be delivered
    /// over the 1:1 call-signal path those rooms do not have.
    public static func rotatesMediaKeyOnRosterChange(contactID: String) -> Bool {
        !(contactID.hasPrefix("a:") || contactID.hasPrefix("g:"))
    }

    /// On 1:1 SFU calls, both peers already share a fresh per-call key at epoch 1.
    /// Rotating when the second peer joins causes an immediate key desync while
    /// media is starting; only rotate when a participant departs.
    public static func shouldRotateMediaKey(contactID: String, previousCount: Int, currentCount: Int) -> Bool {
        guard rotatesMediaKeyOnRosterChange(contactID: contactID) else { return false }
        return previousCount > 0 && currentCount < previousCount
    }

    public static func remoteTracks(in snapshot: SFURosterSnapshot, excluding identity: String) -> [TrackRef] {
        snapshot.remoteTracks(excluding: identity).map {
            TrackRef(sessionId: $0.sessionId, trackName: $0.track.trackName)
        }
    }

    public static func tracksToPull(
        snapshot: SFURosterSnapshot,
        localIdentity: String,
        alreadyPulled: Set<String>
    ) -> [TrackRef] {
        remoteTracks(in: snapshot, excluding: localIdentity).filter { !alreadyPulled.contains($0.key) }
    }

    public static func tracksToClose(
        snapshot: SFURosterSnapshot,
        localIdentity: String,
        alreadyPulled: Set<String>
    ) -> [TrackRef] {
        let live = Set(remoteTracks(in: snapshot, excluding: localIdentity).map(\.key))
        return alreadyPulled.subtracting(live).sorted().map { key in
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            return TrackRef(sessionId: parts.first ?? key, trackName: parts.count > 1 ? parts[1] : "")
        }
    }
}
