import Foundation
import Crypto

/// Per-call media key for SFrame-style frame encryption over the SFU.
/// The SFU only forwards ciphertext; keys travel inside the existing E2EE channel.
public enum CallMediaKey {
    public static let ratchetSalt = Data("kode-sfu-media-v1".utf8)

    public static func derive(callKey: Data, room: String, epoch: UInt32) -> Data {
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: callKey),
            salt: Data(room.utf8),
            info: Data("kode-sfu-media-v1|\(epoch)".utf8),
            outputByteCount: 32
        )
        return derived.withUnsafeBytes { Data($0) }
    }

    public static func rotate(callKey: Data, room: String, epoch: UInt32) -> (epoch: UInt32, key: Data) {
        let next = epoch &+ 1
        return (next, derive(callKey: callKey, room: room, epoch: next))
    }

    /// Maps a media epoch to a distinct key-ring slot so rotations do not overwrite
    /// the in-flight key slot used by packets still traversing the SFU.
    public static func keyIndex(for epoch: UInt32, ringSize: Int = 16) -> Int32 {
        let size = UInt32(max(1, ringSize))
        let zeroBased = epoch > 0 ? epoch - 1 : 0
        return Int32(zeroBased % size)
    }
}

public enum CallTransportChoice: String, Equatable, Sendable {
    case sfu
    case p2p
}

public enum CallTransportPolicy {
    /// SFU is primary only when the Worker has SFU secrets and frame E2EE is ready.
    /// Unencrypted SFU media is never selected.
    public static func choose(sfuAvailable: Bool, frameE2EEReady: Bool, preferSFU: Bool = true) -> CallTransportChoice {
        if preferSFU && sfuAvailable && frameE2EEReady { return .sfu }
        return .p2p
    }
}

public struct SFURosterTrack: Codable, Equatable, Sendable {
    public var trackName: String
    public var kind: String
    public var mid: String?

    public init(trackName: String, kind: String, mid: String? = nil) {
        self.trackName = trackName
        self.kind = kind
        self.mid = mid
    }
}

public struct SFURosterParticipant: Codable, Equatable, Sendable {
    public var identity: String
    public var sessionId: String
    public var cameraOn: Bool
    public var screenShare: Bool
    public var tracks: [SFURosterTrack]

    public init(identity: String, sessionId: String, cameraOn: Bool, screenShare: Bool, tracks: [SFURosterTrack]) {
        self.identity = identity
        self.sessionId = sessionId
        self.cameraOn = cameraOn
        self.screenShare = screenShare
        self.tracks = tracks
    }
}

public struct SFURosterSnapshot: Codable, Equatable, Sendable {
    public var room: String
    public var participants: [SFURosterParticipant]
    public var cameras: Int
    public var epoch: Int
    public var muted: [String]
    public var selfMuted: [String]

    public init(room: String, participants: [SFURosterParticipant], cameras: Int, epoch: Int, muted: [String] = [], selfMuted: [String] = []) {
        self.room = room
        self.participants = participants
        self.cameras = cameras
        self.epoch = epoch
        self.muted = muted
        self.selfMuted = selfMuted
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        room = try c.decode(String.self, forKey: .room)
        participants = try c.decode([SFURosterParticipant].self, forKey: .participants)
        cameras = try c.decode(Int.self, forKey: .cameras)
        epoch = try c.decode(Int.self, forKey: .epoch)
        muted = try c.decodeIfPresent([String].self, forKey: .muted) ?? []
        selfMuted = try c.decodeIfPresent([String].self, forKey: .selfMuted) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(room, forKey: .room)
        try c.encode(participants, forKey: .participants)
        try c.encode(cameras, forKey: .cameras)
        try c.encode(epoch, forKey: .epoch)
        try c.encode(muted, forKey: .muted)
        try c.encode(selfMuted, forKey: .selfMuted)
    }

    private enum CodingKeys: String, CodingKey {
        case room, participants, cameras, epoch, muted, selfMuted
    }

    public func remoteTracks(excluding identity: String) -> [(sessionId: String, track: SFURosterTrack)] {
        participants
            .filter { $0.identity != identity }
            .flatMap { participant in participant.tracks.map { (participant.sessionId, $0) } }
    }

    public var cameraSlotsFree: Bool {
        cameras < KodeLimits.simultaneousCamerasMax
    }
}
