import Foundation
import Crypto

public enum GroupRole: String, Codable, Sendable {
    case admin
    case moderator
    case member

    public var turkishLabel: String {
        switch self {
        case .admin: return "Yönetici"
        case .moderator: return "Moderatör"
        case .member: return "Üye"
        }
    }

    /// Build 36 clients only know admin and member. Anything else is a member.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = GroupRole(rawValue: raw) ?? .member
    }

    public var canAdministerAlan: Bool { self == .admin }
    public var canModerateAlan: Bool { self == .admin || self == .moderator }
}

public struct GroupMember: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var role: GroupRole
    public var displayName: String
    public var signingPub: Data?

    public init(id: String, role: GroupRole, displayName: String, signingPub: Data? = nil) {
        self.id = id
        self.role = role
        self.displayName = displayName
        self.signingPub = signingPub
    }
}

public enum GroupCrypto {
    public static func freshKey() -> Data {
        var rng = SystemRandomNumberGenerator()
        return Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &rng) })
    }

    public static func mailboxToken(groupKey: Data, epochHour: Int64 = Int64(Date().timeIntervalSince1970 / 3600)) -> String {
        let key = SymmetricKey(data: groupKey)
        let mac = HMAC<SHA256>.authenticationCode(for: Data("kode-group-box|\(epochHour)".utf8), using: key)
        return mac.map { String(format: "%02x", $0) }.joined()
    }

    public static func seal(_ plain: Data, groupKey: Data) throws -> Data {
        let padded = try PacketPadding.pad(plain)
        return try sealRaw(padded, groupKey: groupKey)
    }

    /// AES-GCM without packet-bucket padding. Used for Alan cover objects stored in R2,
    /// where a 700 KB JPEG would otherwise pad to 1 MB and miss the upload limit.
    public static func sealRaw(_ plain: Data, groupKey: Data) throws -> Data {
        let box = try AES.GCM.seal(plain, using: SymmetricKey(data: groupKey))
        guard let combined = box.combined else { throw KODECryptoError.decryptFailed }
        return combined
    }

    public static func open(_ blob: Data, groupKey: Data) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: blob)
        let opened = try AES.GCM.open(box, using: SymmetricKey(data: groupKey))
        if let plain = try? PacketPadding.unpad(opened) {
            return plain
        }
        return opened
    }

    public static func canAddMember(currentCount: Int) -> Bool {
        currentCount < KodeLimits.groupMembersMax
    }

    public static func alanRoomKey(alanKey: Data, roomID: String) -> Data {
        let mac = HMAC<SHA256>.authenticationCode(
            for: Data("kode-alan-room|\(roomID)".utf8),
            using: SymmetricKey(data: alanKey)
        )
        return Data(mac)
    }
}

public enum AlanInvite {
    public static func normalize(_ raw: String) -> String {
        raw.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    public static func isWellFormed(_ raw: String) -> Bool {
        let code = normalize(raw)
        return code.count >= 4 && code.count <= 16
    }

    public static func link(for code: String) -> String {
        "kode://a/\(normalize(code))"
    }

    public static func httpsLink(for code: String, base: String) -> String {
        "\(base.trimmingCharacters(in: CharacterSet(charactersIn: "/")))/a/\(normalize(code).lowercased())"
    }

    public static func code(from url: String) -> String? {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.hasPrefix("kode://a/") || lower.hasPrefix("kode://alan/") || lower.hasPrefix("kode://group/") {
            let code = normalize(String(trimmed.split(separator: "/").last ?? ""))
            return isWellFormed(code) ? code : nil
        }
        if let marker = lower.range(of: "/a/") ?? lower.range(of: "/l/alan/") ?? lower.range(of: "/l/group/") {
            let code = normalize(String(trimmed[marker.upperBound...]).split(separator: "/").first.map(String.init) ?? "")
            return isWellFormed(code) ? code : nil
        }
        if let marker = lower.range(of: "/a/") {
            let slug = String(trimmed[marker.upperBound...]).split(separator: "/").first.map(String.init) ?? ""
            let code = normalize(slug)
            return isWellFormed(code) ? code : nil
        }
        return isWellFormed(trimmed) ? normalize(trimmed) : nil
    }
}

public enum FeedTTL {
    public static let story: TimeInterval = 12 * 60 * 60
    public static let post: TimeInterval = 24 * 60 * 60

    public static func expiry(kind: String, createdAt: Date = Date()) -> Date {
        createdAt.addingTimeInterval(kind == "story" ? story : post)
    }
}

public enum FeedCrypto {
    public static func seal(_ plain: Data, feedKey: Data) throws -> Data {
        try GroupCrypto.seal(plain, groupKey: feedKey)
    }

    public static func open(_ blob: Data, feedKey: Data) throws -> Data {
        try GroupCrypto.open(blob, groupKey: feedKey)
    }
}
