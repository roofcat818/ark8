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
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed.hasPrefix("KODE://MEET/") {
            return String(trimmed.dropFirst("KODE://MEET/".count))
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

    public init(
        kodeID: String,
        displayName: String,
        avatarStyle: String,
        agreementPub: Data,
        signingPub: Data,
        inboxToken: String
    ) {
        self.kodeID = kodeID
        self.displayName = displayName
        self.avatarStyle = avatarStyle
        self.agreementPub = agreementPub
        self.signingPub = signingPub
        self.inboxToken = inboxToken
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
    public static let maxAttempts = 5

    public static func delaySeconds(afterAttempt attempt: Int) -> TimeInterval {
        switch attempt {
        case 1: return 1
        case 2: return 2
        case 3: return 3
        case 4: return 4
        default: return 5
        }
    }

    public static func shouldRetry(attempt: Int) -> Bool {
        attempt < maxAttempts
    }
}
