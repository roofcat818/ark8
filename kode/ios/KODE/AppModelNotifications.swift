import CryptoKit
import Foundation
import KODECore
import UIKit
import UserNotifications

/// On-device E2EE notification decryption, generic APNs banner replacement, and quick reply handling.
extension AppModel {
    func wireRichNotificationCallbacks() {
        PushNotificationBridge.shared.onTapUserInfo = { [weak self] userInfo in
            Task { @MainActor in
                self?.handlePushNotificationUserInfoTap(userInfo)
            }
        }
        PushNotificationBridge.shared.onQuickReply = { [weak self] userInfo, replyText, completion in
            Task { @MainActor in
                guard let self else {
                    completion()
                    return
                }
                await self.handleQuickReply(userInfo: userInfo, text: replyText)
                completion()
            }
        }
        PushNotificationBridge.shared.onBackgroundPush = { [weak self] userInfo, completion in
            Task { @MainActor in
                guard let self else {
                    completion(.noData)
                    return
                }
                let result = await self.handleBackgroundPushWake(userInfo: userInfo)
                completion(result)
            }
        }
    }

    func handleBackgroundPushWake(userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard onboarded else { return .noData }
        pendingBackgroundPushEventID = userInfo["eventId"] as? String
        pendingBackgroundPushKind = userInfo["kodeKind"] as? String
        defer {
            pendingBackgroundPushEventID = nil
            pendingBackgroundPushKind = nil
        }
        // Make sure all group/Alan mailboxes are registered before draining.
        watchSocialMailboxes()
        let delivered = await relay.drainAllMailboxesOnce(fallbackURLString: settings.relayURL, maxPasses: 2)
        if delivered {
            persist()
            refreshAppBadge()
            return .newData
        }
        return .noData
    }

    func handlePushNotificationUserInfoTap(_ userInfo: [AnyHashable: Any]) {
        relay.ensureConnected()
        if let target = NotificationContentRules.parseQuickReplyTarget(userInfo: userInfo) {
            switch target.kind {
            case .dm:
                if let contactID = target.contactID {
                    selectedTab = 0
                    pendingOpenGroupID = nil
                    pendingOpenChatID = contactID
                    return
                }
            case .group:
                if let groupID = target.groupID {
                    selectedTab = 0
                    pendingOpenChatID = nil
                    pendingOpenGroupID = groupID
                    return
                }
            case .alan:
                selectedTab = 3
                pendingOpenAlanID = target.alanID
                pendingOpenRoomID = target.roomID
                return
            }
        }
        let kind = userInfo["kodeKind"] as? String
        handlePushNotificationTap(kind: kind)
    }

    func handleQuickReply(userInfo: [AnyHashable: Any], text: String) async {
        guard onboarded else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let target = NotificationContentRules.parseQuickReplyTarget(userInfo: userInfo) else { return }

        var bgTask: UIBackgroundTaskIdentifier = .invalid
        bgTask = UIApplication.shared.beginBackgroundTask(withName: "KODEQuickReply") {
            if bgTask != .invalid {
                UIApplication.shared.endBackgroundTask(bgTask)
                bgTask = .invalid
            }
        }
        defer {
            if bgTask != .invalid {
                UIApplication.shared.endBackgroundTask(bgTask)
                bgTask = .invalid
            }
        }

        relay.ensureConnected()
        switch target.kind {
        case .dm:
            guard let contactID = target.contactID,
                  let contact = contacts.first(where: { $0.id == contactID }),
                  !contact.blocked else { return }
            sendText(trimmed, to: contact, replyTo: nil)
        case .group:
            guard let groupID = target.groupID,
                  let group = groups.first(where: { $0.id == groupID }) else { return }
            sendGroupText(trimmed, group: group)
        case .alan:
            guard let alanID = target.alanID,
                  let roomID = target.roomID,
                  let alan = alanlar.first(where: { $0.id == alanID }),
                  let room = alan.rooms.first(where: { $0.id == roomID }) else { return }
            sendAlanRoomText(trimmed, alan: alan, room: room)
        }
        // Allow the outgoing HTTPS/WebSocket relay put to complete before background suspension.
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        persist()
    }

    private static let notifiedMessageIDsKey = "kode.notifiedMessageIDs.v1"
    private static let maxPersistedNotifiedIDs = 500

    private func claimLocalNotificationSlot(messageID: String, createdAt: Date) -> Bool {
        let defaults = UserDefaults.standard
        var ordered = defaults.stringArray(forKey: Self.notifiedMessageIDsKey) ?? []
        let existing = Set(ordered)
        guard NotificationContentRules.shouldPostLocalNotification(
            messageID: messageID,
            createdAt: createdAt,
            alreadyNotifiedIDs: existing
        ) else {
            return false
        }
        let trimmed = messageID.trimmingCharacters(in: .whitespacesAndNewlines)
        ordered.append(trimmed)
        if ordered.count > Self.maxPersistedNotifiedIDs {
            ordered.removeFirst(ordered.count - Self.maxPersistedNotifiedIDs)
        }
        defaults.set(ordered, forKey: Self.notifiedMessageIDsKey)
        return true
    }

    /// Posts a decrypted on-device local notification when the app is not active, replacing the generic APNs banner.
    func postDecryptedDMNotification(from contact: Contact, messageID: String, preview: String, isMention: Bool, allowQuickReply: Bool = true, createdAt: Date = Date()) {
        guard UIApplication.shared.applicationState != .active else { return }
        guard claimLocalNotificationSlot(messageID: messageID, createdAt: createdAt) else { return }
        let policy = NotificationContentRules.PolicyInput(
            notificationsEnabled: PresenceRules.shouldNotify(local: profile.presence.kind),
            quietHoursEnabled: settings.quietHours,
            hidePreview: settings.hideNotificationPreview,
            isBlocked: contact.blocked,
            isMuted: isChatMuted(contact.id),
            isMention: isMention,
            notifyMentions: settings.notifyMentions
        )
        guard let built = NotificationContentRules.buildContent(
            target: .dm,
            senderName: contact.shownName,
            messageBody: preview,
            threadIdentifier: "dm:\(contact.id)",
            allowQuickReply: allowQuickReply,
            policy: policy
        ) else { return }

        let userInfo: [AnyHashable: Any] = [
            "kodeLocal": true,
            "kodeKind": PushNotificationKind.dm.rawValue,
            "kodeTargetType": NotificationContentRules.TargetKind.dm.rawValue,
            "kodeContactID": contact.id,
            "eventId": messageID,
        ]
        scheduleDecryptedLocalNotification(identifier: "kode-msg-\(messageID)", built: built, userInfo: userInfo)
    }

    func postDecryptedThreadNotification(
        threadID: String,
        messageID: String,
        senderID: String?,
        senderName: String,
        preview: String,
        isMention: Bool,
        createdAt: Date = Date()
    ) {
        guard UIApplication.shared.applicationState != .active else { return }
        guard claimLocalNotificationSlot(messageID: messageID, createdAt: createdAt) else { return }
        if let senderID, senderID == kodeID { return }
        let senderBlocked = senderID.flatMap { sid in contacts.first(where: { $0.id == sid })?.blocked } ?? false

        var target: NotificationContentRules.TargetKind = .group
        var threadTitle = ""
        var isMuted = isChatMuted(threadID)
        var userInfo: [AnyHashable: Any] = [
            "kodeLocal": true,
            "eventId": messageID,
        ]

        if threadID.hasPrefix("g:") {
            let groupID = String(threadID.dropFirst(2))
            guard let group = groups.first(where: { $0.id == groupID }) else { return }
            target = .group
            threadTitle = group.name
            userInfo["kodeKind"] = PushNotificationKind.group.rawValue
            userInfo["kodeTargetType"] = NotificationContentRules.TargetKind.group.rawValue
            userInfo["kodeGroupID"] = group.id
        } else if threadID.hasPrefix("a:") {
            let parts = threadID.split(separator: ":").map(String.init)
            guard parts.count >= 3,
                  let alan = alanlar.first(where: { $0.id == parts[1] }),
                  let room = alan.rooms.first(where: { $0.id == parts[2] }) else { return }
            target = .alan
            threadTitle = "\(alan.name) • \(alanRoomDisplayName(room.name))"
            isMuted = isMuted || isChatMuted("a:\(alan.id)")
            userInfo["kodeKind"] = PushNotificationKind.alan.rawValue
            userInfo["kodeTargetType"] = NotificationContentRules.TargetKind.alan.rawValue
            userInfo["kodeAlanID"] = alan.id
            userInfo["kodeRoomID"] = room.id
        } else {
            return
        }

        let policy = NotificationContentRules.PolicyInput(
            notificationsEnabled: PresenceRules.shouldNotify(local: profile.presence.kind),
            quietHoursEnabled: settings.quietHours,
            hidePreview: settings.hideNotificationPreview,
            isBlocked: senderBlocked,
            isMuted: isMuted,
            isMention: isMention,
            notifyMentions: settings.notifyMentions
        )
        guard let built = NotificationContentRules.buildContent(
            target: target,
            senderName: senderName,
            threadTitle: threadTitle,
            messageBody: preview,
            threadIdentifier: threadID,
            allowQuickReply: true,
            policy: policy
        ) else { return }

        scheduleDecryptedLocalNotification(identifier: "kode-msg-\(messageID)", built: built, userInfo: userInfo)
    }

    private static let localNotifDedupKey = "kode.notifiedLocalIDs.v1"
    private static let localNotifDedupTTL: TimeInterval = 14 * 24 * 3600
    private static let localNotifDedupCap = 500

    private static func claimLocalNotificationID(_ identifier: String) -> Bool {
        let digest = SHA256.hash(data: Data(identifier.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        let now = Date().timeIntervalSince1970
        let cutoff = now - localNotifDedupTTL
        let defaults = UserDefaults.standard
        var stored = (defaults.dictionary(forKey: localNotifDedupKey) as? [String: TimeInterval]) ?? [:]
        stored = stored.filter { $0.value >= cutoff }
        if stored[digest] != nil {
            return false
        }
        stored[digest] = now
        if stored.count > localNotifDedupCap {
            let trimmed = stored.sorted { $0.value > $1.value }.prefix(localNotifDedupCap)
            stored = Dictionary(uniqueKeysWithValues: trimmed.map { ($0.key, $0.value) })
        }
        defaults.set(stored, forKey: localNotifDedupKey)
        return true
    }

    private func scheduleDecryptedLocalNotification(
        identifier: String,
        built: NotificationContentRules.DecryptedContent,
        userInfo: [AnyHashable: Any]
    ) {
        guard Self.claimLocalNotificationID(identifier) else { return }
        let center = UNUserNotificationCenter.current()
        let expectedEventID = (userInfo["eventId"] as? String) ?? pendingBackgroundPushEventID
        let expectedKind = (userInfo["kodeKind"] as? String) ?? pendingBackgroundPushKind
        center.getDeliveredNotifications { delivered in
            var toRemove: [String] = []
            for notif in delivered {
                let info = notif.request.content.userInfo
                if (info["kodeLocal"] as? Bool) == true { continue }
                let notifEvent = info["eventId"] as? String
                let notifKind = info["kodeKind"] as? String
                if let expectedEventID, !expectedEventID.isEmpty, notifEvent == expectedEventID {
                    toRemove.append(notif.request.identifier)
                } else if let expectedKind, notifKind == expectedKind, Date().timeIntervalSince(notif.date) < 20 {
                    toRemove.append(notif.request.identifier)
                }
            }
            if !toRemove.isEmpty {
                center.removeDeliveredNotifications(withIdentifiers: toRemove)
            }
            let content = UNMutableNotificationContent()
            content.title = built.title
            if let subtitle = built.subtitle, !subtitle.isEmpty {
                content.subtitle = subtitle
            }
            content.body = built.body
            content.threadIdentifier = built.threadIdentifier
            content.categoryIdentifier = built.categoryIdentifier
            content.userInfo = userInfo
            // Avoid double chime if the generic APNs banner already played a sound.
            content.sound = toRemove.isEmpty ? .default : nil
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            center.add(request, withCompletionHandler: nil)
        }
    }
}
