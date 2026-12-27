import Foundation

/// Group call ringing: one ring per call, and a local stop on join, decline, or end.
/// Alan voice rooms are hangouts. Joining one never rings other members.
public enum SharedCallRing {
    public static func ringsOnJoin(contactID: String) -> Bool {
        contactID.hasPrefix("g:")
    }

    public static func announcesJoin(contactID: String) -> Bool {
        ringsOnJoin(contactID: contactID)
    }

    public enum Event: String, Sendable {
        case ring
        case end
    }

    public static func shouldPresent(
        event: Event,
        callID: String,
        seen: Set<String>,
        alreadyInCall: Bool,
        alreadyRinging: Bool,
        contactID: String = "g:"
    ) -> Bool {
        guard ringsOnJoin(contactID: contactID) else { return false }
        guard event == .ring, !callID.isEmpty else { return false }
        if seen.contains(callID) || alreadyInCall || alreadyRinging { return false }
        return true
    }

    public static func shouldStopRinging(event: Event, callID: String, ringingCallID: String?) -> Bool {
        event == .end && !callID.isEmpty && ringingCallID == callID
    }

    public static func playsRingback(shared: Bool) -> Bool {
        !shared
    }

    public static func stopsToneOnConnect() -> Bool { true }
}

/// In-memory stand-in for the SFU roster used by pull/close tests.
public struct FakeSFURoom: Sendable {
    public private(set) var snapshot: SFURosterSnapshot
    public private(set) var pulled: [String: Set<String>] = [:]
    public private(set) var closed: [String: Set<String>] = [:]

    public init(room: String) {
        snapshot = SFURosterSnapshot(room: room, participants: [], cameras: 0, epoch: 1)
    }

    public mutating func join(identity: String, sessionId: String, trackName: String = "kode-audio") {
        var participants = snapshot.participants.filter { $0.identity != identity }
        participants.append(
            SFURosterParticipant(
                identity: identity,
                sessionId: sessionId,
                cameraOn: false,
                screenShare: false,
                tracks: [SFURosterTrack(trackName: trackName, kind: "audio")]
            )
        )
        snapshot.participants = participants
        snapshot.epoch += 1
        syncPulls()
    }

    public mutating func leave(identity: String) {
        snapshot.participants.removeAll { $0.identity == identity }
        snapshot.epoch += 1
        syncPulls()
    }

    public func pulledKeys(for identity: String) -> Set<String> {
        pulled[identity] ?? []
    }

    public func closedKeys(for identity: String) -> Set<String> {
        closed[identity] ?? []
    }

    private mutating func syncPulls() {
        for participant in snapshot.participants {
            let current = pulled[participant.identity] ?? []
            let next = SFUPullPlan.tracksToPull(snapshot: snapshot, localIdentity: participant.identity, alreadyPulled: current)
            var updated = current
            next.forEach { updated.insert($0.key) }
            let gone = SFUPullPlan.tracksToClose(snapshot: snapshot, localIdentity: participant.identity, alreadyPulled: updated)
            var closedNow = closed[participant.identity] ?? []
            for track in gone {
                updated.remove(track.key)
                closedNow.insert(track.key)
            }
            pulled[participant.identity] = updated
            closed[participant.identity] = closedNow
        }
        let live = Set(snapshot.participants.map(\.identity))
        for identity in pulled.keys where !live.contains(identity) {
            pulled[identity] = []
        }
    }
}
