import Foundation

/// Pure, testable rules for on-device E2EE notification formatting and quick reply routing.
public enum NotificationContentRules {
    public static let quickReplyCategoryID = "KODE_QUICK_REPLY"
    public static let quickReplyActionID = "KODE_ACTION_REPLY"
    public static let messageCategoryID = "KODE_MESSAGE"

    public enum TargetKind: String, Codable, Equatable, Sendable {
        case dm
        case group
        case alan
    }

    public struct QuickReplyTarget: Equatable, Sendable {
        public var kind: TargetKind
        public var contactID: String?
        public var groupID: String?
        public var alanID: String?
        public var roomID: String?

        public init(
            kind: TargetKind,
            contactID: String? = nil,
            groupID: String? = nil,
            alanID: String? = nil,
            roomID: String? = nil
        ) {
            self.kind = kind
            self.contactID = contactID
            self.groupID = groupID
            self.alanID = alanID
            self.roomID = roomID
        }
    }

    public struct DecryptedContent: Equatable, Sendable {
        public var title: String
        public var subtitle: String?
        public var body: String
        public var threadIdentifier: String
        public var categoryIdentifier: String

        public init(
            title: String,
            subtitle: String? = nil,
            body: String,
            threadIdentifier: String,
            categoryIdentifier: String
        ) {
            self.title = title
            self.subtitle = subtitle
            self.body = body
            self.threadIdentifier = threadIdentifier
            self.categoryIdentifier = categoryIdentifier
        }
    }

    public struct PolicyInput: Equatable, Sendable {
        public var notificationsEnabled: Bool
        public var quietHoursEnabled: Bool
        public var hidePreview: Bool
        public var isBlocked: Bool
        public var isMuted: Bool
        public var isMention: Bool
        public var notifyMentions: Bool
        public var now: Date

        public init(
            notificationsEnabled: Bool = true,
            quietHoursEnabled: Bool = false,
            hidePreview: Bool = false,
            isBlocked: Bool = false,
            isMuted: Bool = false,
            isMention: Bool = false,
            notifyMentions: Bool = true,
            now: Date = Date()
        ) {
            self.notificationsEnabled = notificationsEnabled
            self.quietHoursEnabled = quietHoursEnabled
            self.hidePreview = hidePreview
            self.isBlocked = isBlocked
            self.isMuted = isMuted
            self.isMention = isMention
            self.notifyMentions = notifyMentions
            self.now = now
        }
    }

    /// Quiet hours in Europe/Istanbul (UTC+3): 23:00–07:00 local time.
    public static func isIstanbulQuietHours(now: Date = Date()) -> Bool {
        let istanbulSeconds = Int(now.timeIntervalSince1970) + 3 * 3600
        let secondsInDay = ((istanbulSeconds % 86400) + 86400) % 86400
        let hour = secondsInDay / 3600
        return hour >= 23 || hour < 7
    }

    /// Builds an on-device decrypted notification payload, or returns nil if suppressed by user settings/mute/block.
    public static func buildContent(
        target: TargetKind,
        senderName: String,
        threadTitle: String? = nil,
        messageBody: String,
        threadIdentifier: String,
        allowQuickReply: Bool = true,
        policy: PolicyInput
    ) -> DecryptedContent? {
        guard policy.notificationsEnabled else { return nil }
        guard !policy.isBlocked else { return nil }
        if policy.quietHoursEnabled && isIstanbulQuietHours(now: policy.now) {
            return nil
        }
        if policy.isMuted && !(policy.isMention && policy.notifyMentions) {
            return nil
        }

        if policy.hidePreview {
            return DecryptedContent(
                title: "KODE",
                subtitle: nil,
                body: "Yeni şifreli mesaj",
                threadIdentifier: threadIdentifier,
                categoryIdentifier: messageCategoryID
            )
        }

        let cleanSender = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let displaySender = cleanSender.isEmpty ? "KODE" : cleanSender
        let cleanBody = sanitizePreview(messageBody)
        let category = allowQuickReply ? quickReplyCategoryID : messageCategoryID

        switch target {
        case .dm:
            return DecryptedContent(
                title: displaySender,
                subtitle: nil,
                body: cleanBody,
                threadIdentifier: threadIdentifier,
                categoryIdentifier: category
            )
        case .group, .alan:
            let cleanThread = (threadTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return DecryptedContent(
                title: cleanThread.isEmpty ? displaySender : cleanThread,
                subtitle: cleanThread.isEmpty ? nil : displaySender,
                body: cleanBody,
                threadIdentifier: threadIdentifier,
                categoryIdentifier: category
            )
        }
    }

    public static func sanitizePreview(_ raw: String, maxChars: Int = 180) -> String {
        let collapsed = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if collapsed.isEmpty { return "Yeni mesaj" }
        if collapsed.count <= maxChars { return collapsed }
        return String(collapsed.prefix(maxChars - 1)) + "…"
    }

    /// Maximum age (seconds) for a drained message to trigger a new on-device local notification.
    /// Prevents old/replayed messages from shared or un-acked mailboxes from flooding the user.
    public static let maxLocalNotificationAge: TimeInterval = 300

    public static func shouldPostLocalNotification(
        messageID: String,
        createdAt: Date,
        alreadyNotifiedIDs: Set<String>,
        now: Date = Date(),
        maxAge: TimeInterval = maxLocalNotificationAge
    ) -> Bool {
        let trimmed = messageID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if alreadyNotifiedIDs.contains(trimmed) { return false }
        let age = now.timeIntervalSince(createdAt)
        if age > maxAge { return false }
        return true
    }

    public static func parseQuickReplyTarget(userInfo: [AnyHashable: Any]) -> QuickReplyTarget? {
        guard let rawKind = userInfo["kodeTargetType"] as? String,
              let kind = TargetKind(rawValue: rawKind) else {
            return nil
        }
        switch kind {
        case .dm:
            guard let contactID = userInfo["kodeContactID"] as? String, !contactID.isEmpty else { return nil }
            return QuickReplyTarget(kind: .dm, contactID: contactID)
        case .group:
            guard let groupID = userInfo["kodeGroupID"] as? String, !groupID.isEmpty else { return nil }
            return QuickReplyTarget(kind: .group, groupID: groupID)
        case .alan:
            guard let alanID = userInfo["kodeAlanID"] as? String, !alanID.isEmpty,
                  let roomID = userInfo["kodeRoomID"] as? String, !roomID.isEmpty else { return nil }
            return QuickReplyTarget(kind: .alan, alanID: alanID, roomID: roomID)
        }
    }
}
