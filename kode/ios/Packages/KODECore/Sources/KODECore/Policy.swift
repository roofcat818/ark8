import Foundation
import Crypto

public enum DestructInterval: String, Codable, CaseIterable, Sendable {
    case fiveMinutes = "5dk"
    case oneHour = "1sa"
    case twelveHours = "12sa"
    case twentyFourHours = "24sa"

    public var seconds: TimeInterval {
        switch self {
        case .fiveMinutes: return 5 * 60
        case .oneHour: return 60 * 60
        case .twelveHours: return 12 * 60 * 60
        case .twentyFourHours: return 24 * 60 * 60
        }
    }

    public var turkishLabel: String {
        switch self {
        case .fiveMinutes: return "5 dakika"
        case .oneHour: return "1 saat"
        case .twelveHours: return "12 saat"
        case .twentyFourHours: return "24 saat"
        }
    }
}

public enum VoiceDestructRule: String, Codable, CaseIterable, Sendable {
    case afterListenThenReply
    case immediatelyAfterListen
    case standardTTL

    public var turkishLabel: String {
        switch self {
        case .afterListenThenReply: return "Dinlenip yanıta geçince"
        case .immediatelyAfterListen: return "Dinlenir dinlenmez"
        case .standardTTL: return "Standart 24 saat"
        }
    }
}

public enum CallLogDestructRule: String, Codable, CaseIterable, Sendable {
    case twentyFourHours
    case immediatelyWhenCallEnds

    public var turkishLabel: String {
        switch self {
        case .twentyFourHours: return "24 saat"
        case .immediatelyWhenCallEnds: return "Arama bitince hemen sil"
        }
    }
}

public enum VoiceNoteLifecycle {
    /// Returns true when a listened inbound voice note must vanish now.
    public static func shouldDestruct(
        rule: VoiceDestructRule,
        isInbound: Bool,
        listened: Bool,
        userStartedReply: Bool
    ) -> Bool {
        guard isInbound, listened else { return false }
        switch rule {
        case .afterListenThenReply: return userStartedReply
        case .immediatelyAfterListen: return true
        case .standardTTL: return false
        }
    }
}

public enum PINHasher {
    public static func hash(pin: String, salt: Data) -> Data {
        let input = salt + Data(pin.utf8)
        return Data(SHA256.hash(data: input))
    }

    public static func randomSalt() -> Data {
        Data((0..<16).map { _ in UInt8.random(in: 0...255) })
    }
}

public enum DuressDecision: Equatable, Sendable {
    case unlock
    case silentWipe
    case reject
}

public enum DuressPIN {
    public static func evaluate(
        entered: String,
        unlockHash: Data?,
        unlockSalt: Data?,
        duressHash: Data?,
        duressSalt: Data?
    ) -> DuressDecision {
        if let duressHash, let duressSalt {
            let candidate = PINHasher.hash(pin: entered, salt: duressSalt)
            if ConstantTime.equal(candidate, duressHash) {
                return .silentWipe
            }
        }
        if let unlockHash, let unlockSalt {
            let candidate = PINHasher.hash(pin: entered, salt: unlockSalt)
            if ConstantTime.equal(candidate, unlockHash) {
                return .unlock
            }
        }
        return .reject
    }
}

public enum CoverTraffic {
    public static func nextDelay(base: TimeInterval = 18, jitter: TimeInterval = 11) -> TimeInterval {
        base + TimeInterval.random(in: 0...jitter)
    }
}

public struct TimedRecord: Equatable, Sendable {
    public var id: String
    public var createdAt: Date
    public var expiresAt: Date

    public init(id: String, createdAt: Date, expiresAt: Date) {
        self.id = id
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }
}

/// 24-hour (or shorter) auto-destruct engine used by messages, voice notes, and call logs.
public enum AutoDestructEngine {
    public static let hardCeiling: TimeInterval = 24 * 60 * 60

    public static func expiry(createdAt: Date, interval: DestructInterval) -> Date {
        let ttl = min(interval.seconds, hardCeiling)
        return createdAt.addingTimeInterval(ttl)
    }

    public static func isExpired(_ record: TimedRecord, now: Date = Date()) -> Bool {
        now >= record.expiresAt
    }

    public static func remaining(_ record: TimedRecord, now: Date = Date()) -> TimeInterval {
        max(0, record.expiresAt.timeIntervalSince(now))
    }

    public static func purge(_ records: [TimedRecord], now: Date = Date()) -> (kept: [TimedRecord], removed: [TimedRecord]) {
        var kept: [TimedRecord] = []
        var removed: [TimedRecord] = []
        for record in records {
            if isExpired(record, now: now) {
                removed.append(record)
            } else {
                kept.append(record)
            }
        }
        return (kept, removed)
    }

    public static func countdownLabel(remaining: TimeInterval) -> String {
        let total = Int(remaining.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%dsa %02ddk", hours, minutes)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

public enum KODEFeatureFlags {
    /// Screen sharing is temporarily disabled across all call types until rebuilt.
    public static let screenSharingEnabled = false
}
