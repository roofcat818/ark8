import Foundation

/// Chat bubbles follow the stored message kind or an explicit payload.
/// Plain text is never turned into a contact card by inspecting the words.
public enum ChatRenderRules {
    public static func isLegacyNudge(kind: String, text: String) -> Bool {
        if kind == "nudge" { return true }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "Titreşim" || trimmed == "Titreşim gönderdin" { return true }
        if trimmed == "Spark titreşim" || trimmed == "Spark titreşim gönderdin" { return true }
        if trimmed == "Lightning" || trimmed == "Lightning gönderdin" || trimmed == "Lightning gönderdi" { return true }
        let lower = trimmed.lowercased()
        return lower.hasSuffix("titreşim gönderdi") || lower.hasSuffix("sana titreşim gönderdi") || lower.contains("spark titreşim") || lower.hasSuffix("lightning gönderdi") || lower.hasSuffix("lightning gönderdin") || lower == "lightning"
    }

    /// Contact cards render only when the payload itself is a contact card.
    public static func contactCardUsername(kind: String, payloadJSON: String?) -> String? {
        guard kind == "invite" || kind == "contact" || kind == "profile" else { return nil }
        guard let payloadJSON, let data = payloadJSON.data(using: .utf8) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let marker = (json["card"] as? String) ?? (json["kind"] as? String) ?? ""
        guard marker == "contact" || marker == "profile" else { return nil }
        let username = (json["username"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return username.isEmpty ? nil : username
    }

    public static func inviteCode(kind: String, payloadJSON: String?) -> String? {
        guard kind == "invite" else { return nil }
        guard let payloadJSON, let data = payloadJSON.data(using: .utf8) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let code = (json["code"] as? String) ?? (json["alan"] as? String) ?? ""
        return code.isEmpty ? nil : code
    }

    public enum MediaDisplay: String, Equatable, Sendable {
        case voice
        case photo
        case video
        case file
    }

    /// How a stored payload must appear. `kode-media` cards never render as plain text.
    public static func mediaDisplay(text: String) -> MediaDisplay? {
        guard let card = MediaCard.parse(text) else { return nil }
        let name = card.name.lowercased()
        if name.contains("voice") || name.hasSuffix(".m4a") || name.hasSuffix(".aac") || name.hasSuffix(".caf") {
            return .voice
        }
        if name.hasSuffix(".mp4") || name.hasSuffix(".mov") || name.hasSuffix(".m4v") {
            return .video
        }
        if name.hasSuffix(".jpg") || name.hasSuffix(".jpeg") || name.hasSuffix(".png") || name.hasSuffix(".heic") || name.hasSuffix(".webp") {
            return .photo
        }
        return .file
    }

    public static func isVoiceMedia(_ text: String) -> Bool {
        mediaDisplay(text: text) == .voice
    }

    /// Plain-text bubbles are only for ordinary words. Media cards, nudges, and deleted rows are excluded.
    public static func showsAsPlainText(kind: String, text: String) -> Bool {
        if mediaDisplay(text: text) != nil { return false }
        if isLegacyNudge(kind: kind, text: text) { return false }
        if kind == "voice" || kind == "destructedVoice" || kind == "nudge" || kind == "system" { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("kode-media:") { return false }
        return kind == "text" || kind.isEmpty
    }
}

public enum TelsizLifecycle {
    public static let maxDuration: TimeInterval = 120
    public static let replayWindow: TimeInterval = 5
    public static let destroyedCopy = "Ses İzi mesajı imha edildi"
    public static let listenedCopy = "Dinlendi"

    public static func shouldAutoStop(duration: TimeInterval) -> Bool {
        duration >= maxDuration
    }

    /// Receiver copy vanishes when playback has ended and the replay window passed without another play.
    public static func shouldDestructAfterPlayback(
        playbackEndedAt: Date,
        lastReplayAt: Date?,
        now: Date
    ) -> Bool {
        if let lastReplayAt, lastReplayAt >= playbackEndedAt { return false }
        return now.timeIntervalSince(playbackEndedAt) >= replayWindow
    }
}

public enum CallTimelineCopy {
    public static func line(missed: Bool, outgoing: Bool, duration: TimeInterval) -> String {
        if missed { return "Cevapsız arama" }
        let title = outgoing ? "Giden arama" : "Gelen arama"
        guard duration >= 1 else { return title }
        if duration < 60 {
            return "\(title) · \(Int(duration.rounded())) sn"
        }
        let minutes = max(1, Int((duration / 60).rounded()))
        return "\(title) · \(minutes) dk"
    }

    public static func icon(missed: Bool, outgoing: Bool) -> String {
        if missed { return "phone.down.fill" }
        return outgoing ? "phone.arrow.up.right" : "phone.arrow.down.left"
    }
}

public enum ScreenShareSafety {
    public static let fallbackFolder = "kode-screenshare-fallback"

    /// Screen share must start even when Live Activity or the App Group container is unavailable.
    public static func shareContinues(liveActivityStarted: Bool, appGroupAvailable: Bool) -> Bool {
        _ = liveActivityStarted
        _ = appGroupAvailable
        return true
    }

    public static func resolvedContainer(groupURL: URL?, fallbackRoot: URL) -> URL {
        if let groupURL { return groupURL }
        return fallbackRoot.appendingPathComponent(fallbackFolder, isDirectory: true)
    }
}

public enum NotificationCopy {
    /// Group and Alan invites live only as 1:1 chat cards, never in Bildirimler.
    public static func belongsInInbox(kind: String) -> Bool {
        kind != "groupInvite" && kind != "alanInvite"
    }

    public static func action(kind: String, text: String) -> String {
        switch kind {
        case "spark", "like":
            return "Spark gönderdi ✨"
        case "groupInvite":
            return "Gruba davet etti · \(inviteTitle(text, fallback: "Grup"))"
        case "alanInvite":
            return "Alana davet etti · \(inviteTitle(text, fallback: "Alan"))"
        case "nudge":
            return "Lightning gönderdi ⚡"
        case "missed":
            return "Cevapsız arama"
        case "friend":
            return "Arkadaşlık isteği"
        case "mention":
            return "Senden bahsetti"
        case "comment":
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "Yorum yaptı" : trimmed
        default:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.localizedCaseInsensitiveContains("titreşim") { return "Lightning gönderdi ⚡" }
            if trimmed.localizedCaseInsensitiveContains("lightning") { return "Lightning gönderdi ⚡" }
            if trimmed.localizedCaseInsensitiveContains("spark") { return "Spark gönderdi ✨" }
            return trimmed.isEmpty ? "Bildirim" : trimmed
        }
    }

    public static func relativeTime(from date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "şimdi" }
        if seconds < 3600 { return "\(seconds / 60) dk" }
        if seconds < 86_400 { return "\(seconds / 3600) sa" }
        return "\(seconds / 86_400) g"
    }

    private static func inviteTitle(_ text: String, fallback: String) -> String {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in [" grup daveti", " Alan daveti", " alan daveti", " Grup daveti"] {
            if value.hasSuffix(suffix) {
                value = String(value.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return value.isEmpty ? fallback : value
    }
}

/// Pure display and sizing rules for Alan / group invite cards in chat timelines.
public enum InviteCardDisplay {
    /// Max byte size for an Alan icon JPEG so double-base64 sealed invites stay well within PacketBucket limits.
    public static let maxAlanIconBytes = 80_000
    /// Cover photos share the invite packet, so they stay near the icon budget.
    public static let maxAlanCoverBytes = 70_000

    /// Infers "alan" or "group" when the PendingInvite record is missing.
    public static func inferredKind(inviteKind: String?, messageText: String) -> String {
        if let inviteKind, inviteKind == "alan" || inviteKind == "group" {
            return inviteKind
        }
        let lower = messageText.lowercased()
        if lower.contains("grup") && !lower.contains("alan") {
            return "group"
        }
        return "alan"
    }

    /// Strips the synthetic " Alan daveti" / " grup daveti" suffix when falling back to message.text.
    public static func cleanTitle(explicitTitle: String?, messageText: String) -> String {
        if let explicitTitle {
            let trimmed = explicitTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        var value = messageText.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in [" Alan daveti", " alan daveti", " Grup daveti", " grup daveti"] {
            if value.hasSuffix(suffix) {
                value = String(value.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        return value.isEmpty ? messageText : value
    }

    public static func detail(kind: String, memberCount: Int?, maxMembers: Int) -> String {
        if let memberCount {
            return "\(memberCount)/\(maxMembers) üye"
        }
        return kind == "group" ? "Grup daveti" : "Alan daveti"
    }

    public static func statusText(
        outgoing: Bool,
        messageStatus: String,
        inviteStatus: String?,
        alreadyMember: Bool
    ) -> String? {
        let resolved = inviteStatus ?? "pending"
        if outgoing {
            if messageStatus == "failed" { return "Gönderilemedi" }
            if messageStatus == "sending" { return "Gönderiliyor..." }
            switch resolved {
            case "accepted": return "Kabul edildi"
            case "declined": return "Reddedildi"
            case "expired": return "Süresi doldu"
            case "superseded": return "Yenisi gönderildi"
            case "pending": return "Yanıt bekleniyor"
            default: return "Kapatıldı"
            }
        }
        if alreadyMember {
            return resolved == "accepted" ? "Katıldın" : "Zaten üyesin"
        }
        switch resolved {
        case "accepted": return "Katıldın"
        case "declined": return "Reddedildi"
        case "expired": return "Süresi doldu"
        case "superseded": return "Geçersiz"
        case "pending": return nil
        default: return "Kapatıldı"
        }
    }

    public static func showsActions(
        outgoing: Bool,
        inviteStatus: String?,
        hasInvite: Bool,
        alreadyMember: Bool
    ) -> Bool {
        !outgoing && hasInvite && !alreadyMember && (inviteStatus ?? "pending") == "pending"
    }

    /// Status text for a shared Alan link card embedded in a text message.
    public static func linkCardStatusText(
        outgoing: Bool,
        messageStatus: String,
        resolvedStatus: String?,
        alreadyMember: Bool
    ) -> String? {
        if outgoing {
            if messageStatus == "failed" { return "Gönderilemedi" }
            if messageStatus == "sending" { return "Gönderiliyor..." }
            return "Davet bağlantısı"
        }
        if alreadyMember {
            return resolvedStatus == "accepted" ? "Katıldın" : "Zaten üyesin"
        }
        if resolvedStatus == "accepted" { return "Katıldın" }
        if resolvedStatus == "declined" { return "Reddedildi" }
        return nil
    }
}
