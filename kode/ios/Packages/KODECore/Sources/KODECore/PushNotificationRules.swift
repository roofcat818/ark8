import Foundation

/// Standard APNs notification kinds delivered by the relay without plaintext content.
public enum PushNotificationKind: String, Codable, Equatable, Sendable, CaseIterable {
    case dm
    case voice
    case nudge
    case group
    case alan
    case mention
    case friendRequest = "friend_request"
    case friendAccept = "friend_accept"
    case invite
    case story
    case spark
}

/// Pure, testable rules for mapping KODE events to E2EE-safe APNs alert pushes.
public enum PushNotificationRules {
    /// Maps a 1:1 inner payload kind to its APNs push kind, or nil for silent/control frames.
    public static func kind(for payloadKind: PayloadKind, suppress: Bool = false) -> PushNotificationKind? {
        if suppress { return nil }
        switch payloadKind {
        case .text, .viewOnce, .videoNote, .feedVideo, .reaction:
            return .dm
        case .voice:
            return .voice
        case .nudge:
            return .nudge
        case .friendRequest:
            return .friendRequest
        case .friendAccept:
            return .friendAccept
        case .receipt, .typing, .screenshotAlert, .callSignal, .profile, .intro,
             .voiceListened, .dummy, .destructNotice, .accountDestroyed,
             .viewOnceOpened, .group, .feed, .alan:
            return nil
        }
    }

    /// Maps a group or Alan room message to its APNs push kind.
    public static func threadKind(isGroup: Bool, messageKind: String, text: String) -> PushNotificationKind {
        if messageKind == "voice" || ChatRenderRules.isVoiceMedia(text) {
            return .voice
        }
        return isGroup ? .group : .alan
    }

    /// Splits non-self thread members into mentioned vs regular relay identities without overlap.
    public static func partitionThreadRecipients(
        members: [GroupMember],
        selfID: String,
        text: String,
        identityForMember: (GroupMember) -> String?
    ) -> (mentioned: [String], regular: [String]) {
        var mentioned: [String] = []
        var regular: [String] = []
        var seenMentioned = Set<String>()
        var seenRegular = Set<String>()
        for member in members where member.id != selfID {
            guard let identity = identityForMember(member)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  !identity.isEmpty else { continue }
            if MentionParse.mentioned(text: text, myName: member.displayName) {
                if seenMentioned.insert(identity).inserted {
                    mentioned.append(identity)
                }
            } else if seenRegular.insert(identity).inserted {
                regular.append(identity)
            }
        }
        regular.removeAll { seenMentioned.contains($0) }
        return (mentioned, regular)
    }

    /// Avoids duplicate system banners while the app is open in the foreground (in-app banner handles it).
    public static func shouldPresentSystemBanner(isAppActive: Bool) -> Bool {
        !isAppActive
    }

    /// Encodes a mute expiry date for relay storage: 0 means forever, >0 means epoch ms.
    public static func encodedMuteExpiryMs(until: Date?, now: Date = Date()) -> Int64? {
        guard let until else { return nil }
        if until == .distantFuture { return 0 }
        guard until > now else { return nil }
        return Int64((until.timeIntervalSince1970 * 1000.0).rounded())
    }
}
