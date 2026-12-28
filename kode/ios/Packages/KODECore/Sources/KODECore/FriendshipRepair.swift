import Foundation

/// Recovers a one-sided friendship after one device loses its contact or keys.
public enum FriendshipRepair {
    public static let ackTimeout: TimeInterval = 20
    public static let introCooldown: TimeInterval = 30
    public static let healBannerDelay: TimeInterval = 12

    public enum Incoming: Equatable, Sendable {
        case deliver
        case pendingRequest
        case retryAfterIntro
        case drop
    }

    /// A sealed chat blob cannot name its sender until it decrypts.
    /// An intro can, so an unknown or undecryptable blob waits for that intro
    /// instead of being acknowledged and discarded.
    public static func incoming(decrypted: Bool, knownContact: Bool, openedIntro: Bool) -> Incoming {
        if decrypted { return .deliver }
        if openedIntro { return .pendingRequest }
        if !knownContact { return .retryAfterIntro }
        return .retryAfterIntro
    }

    public static func senderNeedsRepair(
        friendship: String,
        oldestUnackedSend: Date?,
        now: Date = Date(),
        timeout: TimeInterval = ackTimeout
    ) -> Bool {
        guard friendship == "friends" || friendship == "pendingOut" else { return false }
        guard let oldestUnackedSend else { return false }
        return now.timeIntervalSince(oldestUnackedSend) >= timeout
    }

    /// Acceptance is visible only after the contact row is stored.
    public static func canShowAccepted(persistedFriendship: String?) -> Bool {
        persistedFriendship == "friends"
    }

    public static func shouldSendIntro(
        lastSent: Date?,
        now: Date = Date(),
        cooldown: TimeInterval = introCooldown
    ) -> Bool {
        guard let lastSent else { return true }
        return now.timeIntervalSince(lastSent) >= cooldown
    }

    /// Banner stays hidden while a silent re-intro is in flight.
    /// Surface it only when decrypt still fails and the chat is not actually working.
    public static func shouldShowRepairBanner(
        introSent: Bool,
        keysUpdated: Bool,
        decryptStillFailing: Bool,
        messagingWorks: Bool = false
    ) -> Bool {
        introSent && decryptStillFailing && !keysUpdated && !messagingWorks
    }

    /// A working chat never shows the repair banner, even if an older envelope failed.
    public static func shouldSurfaceRepair(decryptStillFailing: Bool, messagingWorks: Bool) -> Bool {
        decryptStillFailing && !messagingWorks
    }

    /// Repair stays silent: no lock-screen or in-app notification while healing.
    public static func shouldNotifyRepair() -> Bool {
        false
    }

    public static func shouldClearRepair(keysUpdated: Bool, decrypted: Bool) -> Bool {
        keysUpdated || decrypted
    }
}
