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
}
