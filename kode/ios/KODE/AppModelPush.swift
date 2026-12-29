import Foundation
import SwiftUI
import Combine
import LocalAuthentication
import UserNotifications
import UIKit
import AVFoundation
import ActivityKit
import CryptoKit
import KODECore
import WebRTC

extension AppModel {
    func refreshAppBadge() {
        let total = chatsUnreadTotal + alanUnreadTotal
        UNUserNotificationCenter.current().setBadgeCount(total)
    }

    func registerVoIPTokenIfNeeded() {
        guard !voipToken.isEmpty else { return }
        Task { await relay.registerVoIP(token: voipToken) }
    }

    func registerAPNsTokenIfNeeded() {
        guard onboarded, !apnsToken.isEmpty else { return }
        let token = apnsToken
        let prefs = currentPushPrefsPayload()
        Task { await relay.registerPushToken(token, prefs: prefs) }
    }

    func syncPushPreferencesIfNeeded() {
        guard onboarded else { return }
        let prefs = currentPushPrefsPayload()
        if !apnsToken.isEmpty {
            let token = apnsToken
            Task { await relay.registerPushToken(token, prefs: prefs) }
        } else {
            Task { await relay.updatePushPrefs(prefs) }
        }
    }

    func handlePushNotificationTap(kind: String?) {
        relay.ensureConnected()
        showFeedActivity = false
        incomingBanner = nil
        pendingOpenChatID = nil
        pendingOpenGroupID = nil
        pendingOpenAlanID = nil
        pendingOpenRoomID = nil
        switch kind {
        case PushNotificationKind.story.rawValue, PushNotificationKind.spark.rawValue:
            selectedTab = 2
        case PushNotificationKind.alan.rawValue:
            selectedTab = 3
        case PushNotificationKind.friendRequest.rawValue, PushNotificationKind.friendAccept.rawValue:
            selectedTab = 1
        case PushNotificationKind.dm.rawValue, PushNotificationKind.voice.rawValue,
             PushNotificationKind.nudge.rawValue, PushNotificationKind.group.rawValue,
             PushNotificationKind.mention.rawValue, PushNotificationKind.invite.rawValue:
            chatsHubSection = .messages
            selectedTab = 0
        default:
            break
        }
    }

    private func currentPushPrefsPayload() -> [String: Any] {
        let now = Date()
        var blockedSenders: [String] = []
        var mutedSenders: [String: Int64] = [:]
        var nudgeMutedSenders: [String] = []
        for contact in contacts {
            guard let id = relayIdentity(for: contact.signingPub) else { continue }
            if contact.blocked {
                blockedSenders.append(id)
            }
            if let expiry = PushNotificationRules.encodedMuteExpiryMs(until: mutedUntil[contact.id], now: now) {
                mutedSenders[id] = expiry
            }
            if nudgeMutedChatIDs.contains(contact.id) {
                nudgeMutedSenders.append(id)
            }
        }
        var mutedThreads: [String: Int64] = [:]
        for (threadID, until) in mutedUntil where threadID.hasPrefix("g:") || threadID.hasPrefix("a:") {
            if let expiry = PushNotificationRules.encodedMuteExpiryMs(until: until, now: now) {
                mutedThreads[threadID] = expiry
            }
        }
        return [
            "enabled": PresenceRules.shouldNotify(local: profile.presence.kind),
            "quietHours": settings.quietHours,
            "notifyLikes": settings.notifyLikes,
            "notifyMentions": settings.notifyMentions,
            "nudgeEnabled": settings.nudgeEnabled,
            "blockedSenders": blockedSenders,
            "mutedSenders": mutedSenders,
            "nudgeMutedSenders": nudgeMutedSenders,
            "mutedThreads": mutedThreads,
        ]
    }

    private func notify(body: String) {
        guard PresenceRules.shouldNotify(local: profile.presence.kind) else { return }
        let content = UNMutableNotificationContent()
        content.title = "KODE"
        content.body = body
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
