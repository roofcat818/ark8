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
}
