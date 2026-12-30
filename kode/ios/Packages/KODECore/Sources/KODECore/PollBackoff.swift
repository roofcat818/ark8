import Foundation

/// Keeps the mailbox poll loop from spinning when the relay returns mail
/// the client has already seen or already failed to decrypt.
public enum PollBackoff {
    public static let minimumInterval: TimeInterval = 1
    public static let defaultLongPoll: TimeInterval = 8

    public enum Outcome: Equatable, Sendable {
        case deliveredNew
        case seenOnly
        case empty
        case failed
    }

    /// Seconds to wait before the next poll cycle.
    /// Seen-only results and errors wait the long-poll interval.
    /// Every outcome still respects the one-second floor.
    public static func delayAfterCycle(
        outcome: Outcome,
        elapsed: TimeInterval,
        longPoll: TimeInterval = defaultLongPoll
    ) -> TimeInterval {
        let waited = max(0, elapsed)
        let floor = max(0, minimumInterval - waited)
        let interval = max(longPoll, minimumInterval)
        switch outcome {
        case .seenOnly, .failed:
            return max(interval, floor)
        case .deliveredNew, .empty:
            return floor
        }
    }

    public static func repollsImmediately(outcome: Outcome, elapsed: TimeInterval, longPoll: TimeInterval = defaultLongPoll) -> Bool {
        delayAfterCycle(outcome: outcome, elapsed: elapsed, longPoll: longPoll) < 0.001
    }

    /// 429 and transport failures wait longer each time, with jitter, capped at 30 seconds.
    public static func failureDelay(attempt: Int, jitter: Double = 0.2) -> TimeInterval {
        let capped = min(max(attempt, 0), 4)
        let base = min(30.0, pow(2.0, Double(capped)))
        let spread = min(max(jitter, 0), 0.4)
        return min(30, base + spread * base)
    }
}
