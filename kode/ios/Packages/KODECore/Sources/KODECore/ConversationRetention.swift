import Foundation

public enum ConversationRetention: String, Codable, Sendable, CaseIterable {
    case hours24
    case days7
    case days30
    case forever

    public var turkishLabel: String {
        switch self {
        case .hours24: return "24 saat"
        case .days7: return "7 gün"
        case .days30: return "30 gün"
        case .forever: return "Silinmesin"
        }
    }

    public var seconds: TimeInterval? {
        switch self {
        case .hours24: return 24 * 60 * 60
        case .days7: return 7 * 24 * 60 * 60
        case .days30: return 30 * 24 * 60 * 60
        case .forever: return nil
        }
    }
}

public enum ConversationRetentionPolicy {
    public static let directCeiling: TimeInterval = 24 * 60 * 60
    public static let serverHold: TimeInterval = 24 * 60 * 60

    public static func isSharedThread(_ contactID: String) -> Bool {
        contactID.hasPrefix("g:") || contactID.hasPrefix("a:")
    }

    public static func expiry(
        createdAt: Date,
        retention: ConversationRetention,
        sharedThread: Bool,
        directTTL: TimeInterval = directCeiling
    ) -> Date {
        if !sharedThread {
            let ttl = min(directTTL, directCeiling)
            return createdAt.addingTimeInterval(ttl)
        }
        guard let seconds = retention.seconds else { return Date.distantFuture }
        return createdAt.addingTimeInterval(seconds)
    }

    public static func isExpired(expiresAt: Date, now: Date = Date()) -> Bool {
        now >= expiresAt
    }

    public static func needsHistorySync(lastLocalMessageAt: Date?, now: Date = Date()) -> Bool {
        guard let lastLocalMessageAt else { return true }
        return now.timeIntervalSince(lastLocalMessageAt) > serverHold
    }

    public static func visibleToNewMember(
        messageAt: Date,
        joinedAt: Date,
        shareHistory: Bool
    ) -> Bool {
        shareHistory || messageAt >= joinedAt
    }
}
