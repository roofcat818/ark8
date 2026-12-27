import Foundation

/// MSN-style nudge limits: 15s cooldown per chat, at most 3 nudges per minute.
public enum NudgePolicy {
    public static let cooldown: TimeInterval = 15
    public static let window: TimeInterval = 60
    public static let maxPerWindow = 3

    public struct Decision: Equatable, Sendable {
        public var allowed: Bool
        public var retryAfter: TimeInterval

        public init(allowed: Bool, retryAfter: TimeInterval) {
            self.allowed = allowed
            self.retryAfter = retryAfter
        }
    }

    public static func evaluate(sentAt: [Date], now: Date = Date()) -> Decision {
        let recent = sentAt
            .filter { now.timeIntervalSince($0) < window && now.timeIntervalSince($0) >= 0 }
            .sorted()
        if let last = recent.last {
            let elapsed = now.timeIntervalSince(last)
            if elapsed < cooldown {
                return Decision(allowed: false, retryAfter: cooldown - elapsed)
            }
        }
        if recent.count >= maxPerWindow, let oldest = recent.first {
            let retry = window - now.timeIntervalSince(oldest)
            return Decision(allowed: false, retryAfter: max(0, retry))
        }
        return Decision(allowed: true, retryAfter: 0)
    }

    public static func countdownLabel(_ retryAfter: TimeInterval) -> String {
        let seconds = max(1, Int(ceil(retryAfter)))
        return "\(seconds)"
    }
}
