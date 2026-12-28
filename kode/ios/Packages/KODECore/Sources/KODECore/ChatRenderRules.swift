import Foundation

/// Chat bubbles follow the stored message kind or an explicit payload.
/// Plain text is never turned into a contact card by inspecting the words.
public enum ChatRenderRules {
    public static func isLegacyNudge(kind: String, text: String) -> Bool {
        if kind == "nudge" { return true }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "Titreşim" || trimmed == "Titreşim gönderdin" { return true }
        let lower = trimmed.lowercased()
        return lower.hasSuffix("titreşim gönderdi") || lower.hasSuffix("sana titreşim gönderdi")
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
    public static let destroyedCopy = "Telsiz mesajı imha edildi"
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
