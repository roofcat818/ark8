import Foundation
import Crypto

public enum MeetCode {
    public static let ttl: TimeInterval = 600
    private static let words = [
        "KIZIL", "KURT", "MUHUR", "KALE", "NEHIR", "YILDIZ", "PUSULA", "KULE",
        "CINAR", "LALE", "KALKAN", "KUZGUN", "DEFNE", "RUZGAR", "LIMAN", "ATLAS",
    ]

    public static func generate() -> String {
        let left = words.randomElement() ?? "KIZIL"
        let right = words.randomElement() ?? "KURT"
        let digits = String(format: "%03d", Int.random(in: 0...999))
        return "\(left)-\(digits)-\(right)"
    }

    public static func normalize(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let range = trimmed.range(of: "KODE://MEET/") {
            trimmed = String(trimmed[range.upperBound...])
        } else if let marker = trimmed.range(of: "/L/MEET/") {
            trimmed = String(trimmed[marker.upperBound...])
        }
        if let cut = trimmed.firstIndex(where: { $0 == "?" || $0 == "#" || $0 == "/" }) {
            trimmed = String(trimmed[..<cut])
        }
        return trimmed.replacingOccurrences(of: " ", with: "")
    }

    public static func isWellFormed(_ raw: String) -> Bool {
        let code = normalize(raw)
        let parts = code.split(separator: "-")
        guard parts.count == 3 else { return false }
        let digits = parts[1]
        return parts[0].allSatisfy(\.isLetter)
            && parts[2].allSatisfy(\.isLetter)
            && digits.count == 3
            && digits.allSatisfy(\.isNumber)
    }

    public static func qrPayload(for code: String) -> String {
        "kode://meet/\(normalize(code))"
    }

    public static func slotToken(for code: String) -> String {
        let digest = SHA256.hash(data: Data("kode-meet-v2|\(normalize(code))".utf8))
        return Hex.encode(Data(digest))
    }
}

public struct HandshakeCard: Codable, Equatable, Sendable {
    public var kodeID: String
    public var displayName: String
    public var avatarStyle: String
    public var agreementPub: Data
    public var signingPub: Data
    public var inboxToken: String
    public var bio: String?
    public var presence: String?
    public var photoJPEG: Data?
    public var avatarHidden: Bool
    public var aboutHidden: Bool

    public init(
        kodeID: String,
        displayName: String,
        avatarStyle: String,
        agreementPub: Data,
        signingPub: Data,
        inboxToken: String,
        bio: String? = nil,
        presence: String? = nil,
        photoJPEG: Data? = nil,
        avatarHidden: Bool = false,
        aboutHidden: Bool = false
    ) {
        self.kodeID = kodeID
        self.displayName = displayName
        self.avatarStyle = avatarStyle
        self.agreementPub = agreementPub
        self.signingPub = signingPub
        self.inboxToken = inboxToken
        self.bio = bio
        self.presence = presence
        self.photoJPEG = photoJPEG
        self.avatarHidden = avatarHidden
        self.aboutHidden = aboutHidden
    }

    public var sharedProfile: SharedProfile {
        SharedProfile(
            displayName: displayName,
            bio: bio,
            presence: presence,
            avatarStyle: avatarHidden ? nil : avatarStyle,
            photoJPEG: avatarHidden ? nil : photoJPEG,
            avatarHidden: avatarHidden,
            aboutHidden: aboutHidden
        )
    }

    enum CodingKeys: String, CodingKey {
        case kodeID, displayName, avatarStyle, agreementPub, signingPub, inboxToken
        case bio, presence, photoJPEG, avatarHidden, aboutHidden
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kodeID = try c.decode(String.self, forKey: .kodeID)
        displayName = try c.decode(String.self, forKey: .displayName)
        avatarStyle = try c.decodeIfPresent(String.self, forKey: .avatarStyle) ?? "anonim"
        agreementPub = try c.decode(Data.self, forKey: .agreementPub)
        signingPub = try c.decode(Data.self, forKey: .signingPub)
        inboxToken = try c.decode(String.self, forKey: .inboxToken)
        bio = try c.decodeIfPresent(String.self, forKey: .bio)
        presence = try c.decodeIfPresent(String.self, forKey: .presence)
        photoJPEG = try c.decodeIfPresent(Data.self, forKey: .photoJPEG)
        avatarHidden = try c.decodeIfPresent(Bool.self, forKey: .avatarHidden) ?? false
        aboutHidden = try c.decodeIfPresent(Bool.self, forKey: .aboutHidden) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kodeID, forKey: .kodeID)
        try c.encode(displayName, forKey: .displayName)
        try c.encode(avatarStyle, forKey: .avatarStyle)
        try c.encode(agreementPub, forKey: .agreementPub)
        try c.encode(signingPub, forKey: .signingPub)
        try c.encode(inboxToken, forKey: .inboxToken)
        try c.encodeIfPresent(bio, forKey: .bio)
        try c.encodeIfPresent(presence, forKey: .presence)
        try c.encodeIfPresent(photoJPEG, forKey: .photoJPEG)
        try c.encode(avatarHidden, forKey: .avatarHidden)
        try c.encode(aboutHidden, forKey: .aboutHidden)
    }

    public func sealedBlob() throws -> Data {
        let plain = try JSONEncoder().encode(self)
        return try PacketPadding.pad(plain)
    }

    public static func open(blob: Data) throws -> HandshakeCard {
        let plain = try PacketPadding.unpad(blob)
        return try JSONDecoder().decode(HandshakeCard.self, from: plain)
    }
}

public enum PairwiseRole {
    public static func isInitiator(localID: String, remoteID: String) -> Bool {
        localID < remoteID
    }
}

public enum OutboxRetry {
    public static let maxAttempts = 4

    public static func delaySeconds(afterAttempt attempt: Int) -> TimeInterval {
        switch attempt {
        case 1: return 0.35
        case 2: return 0.70
        case 3: return 1.10
        default: return 1.50
        }
    }

    public static func delayMilliseconds(afterAttempt attempt: Int) -> Int {
        Int((delaySeconds(afterAttempt: attempt) * 1000).rounded())
    }

    public static func shouldRetry(attempt: Int) -> Bool {
        attempt < maxAttempts
    }
}
