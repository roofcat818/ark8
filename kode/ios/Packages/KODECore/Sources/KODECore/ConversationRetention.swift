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
    /// Direct chats stay until the user deletes them. Call logs keep their own rule.
    public static let directCeiling: TimeInterval = .greatestFiniteMagnitude
    /// History lives on the server, so a device that was offline for a day still catches up.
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
            if directTTL.isFinite, directTTL > 0, directTTL < 50 * 365 * 24 * 3600 {
                return createdAt.addingTimeInterval(directTTL)
            }
            return Date.distantFuture
        }
        guard let seconds = retention.seconds else { return Date.distantFuture }
        return createdAt.addingTimeInterval(seconds)
    }

    /// Chat messages persist. The old 24-hour device ceiling is no longer applied.
    public static func persistentChatExpiry() -> Date {
        .distantFuture
    }

    public static func isExpired(expiresAt: Date, now: Date = Date()) -> Bool {
        now >= expiresAt
    }

    public static func needsHistorySync(lastLocalMessageAt: Date?, now: Date = Date()) -> Bool {
        _ = lastLocalMessageAt
        _ = now
        // Server history is the source of truth after launch, reinstall, or a second device.
        return true
    }

    public static func visibleToNewMember(
        messageAt: Date,
        joinedAt: Date,
        shareHistory: Bool
    ) -> Bool {
        shareHistory || messageAt >= joinedAt
    }
}
