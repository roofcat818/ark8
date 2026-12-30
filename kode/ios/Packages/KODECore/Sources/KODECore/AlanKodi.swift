import Foundation

/// Alan Kodi commands. Separate from the personal Chat Kodi (`SparkHelper`).
/// These commands never read Alan chat contents. They only use the command text
/// and the Alan roster the caller is already allowed to see.
public enum AlanKodi {
    public static let botName = "Alan Kodi"
    public static let defaultWelcome = "Hoş geldin @{ad}!"

    public static let commands: [(cmd: String, label: String)] = [
        ("/yardim", "Yardım"),
        ("/hosgeldin", "Hoş geldin"),
        ("/uyeler", "Üyeler"),
        ("/cevrimici", "Çevrimiçi"),
        ("/davet", "Davet"),
        ("/duyuru", "Duyuru"),
        ("/at", "Üye çıkar"),
        ("/sustur", "Sustur"),
    ]

    public enum Command: Equatable, Sendable {
        case help
        case welcomeShow
        case welcomeSet(String)
        case members
        case online
        case invite
        case announce(String)
        case kick(String)
        case mute(String)
        case unknown
    }

    public static func parse(_ raw: String) -> Command {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .unknown }
        let folded = fold(trimmed)
        let body = folded.hasPrefix("/") ? String(folded.dropFirst()) : folded
        let parts = body.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true).map(String.init)
        let head = parts.first ?? ""
        let rest = argument(after: head, in: trimmed)
        switch head {
        case "yardim", "komutlar", "help":
            return .help
        case "hosgeldin", "hos-geldin", "welcome":
            return rest.isEmpty ? .welcomeShow : .welcomeSet(rest)
        case "uyeler", "uye", "members":
            return .members
        case "cevrimici", "online", "kim-cevrimici":
            return .online
        case "davet", "davet-kodu", "invite":
            return .invite
        case "duyuru", "announce":
            return rest.isEmpty ? .unknown : .announce(rest)
        case "at", "cikar", "kick":
            return rest.isEmpty ? .unknown : .kick(rest)
        case "sustur", "mute":
            return rest.isEmpty ? .unknown : .mute(rest)
        default:
            return .unknown
        }
    }

    public static func helpText(isAdmin: Bool) -> String {
        var lines = [
            "Alan Kodi komutları:",
            "/yardim — bu liste",
            "/hosgeldin — karşılama metni",
            "/uyeler — üye listesi",
            "/cevrimici — çevrimiçi üyeler",
            "/duyuru <metin> — ana sohbete duyuru",
            "/at <ad> — üyeyi çıkar",
            "/sustur <ad> — masadaki kişiyi sustur",
        ]
        if isAdmin {
            lines.insert("/hosgeldin <metin> — karşılamayı değiştir", at: 3)
            lines.insert("/davet — davet kodu", at: 6)
        }
        lines.append("Karşılamada {ad} yeni üyenin adıyla değişir.")
        return lines.joined(separator: "\n")
    }

    public static func renderWelcome(_ template: String, name: String) -> String {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let mention = cleanName.isEmpty ? "@üye" : "@\(cleanName)"
        let source = template.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = source.isEmpty ? defaultWelcome : source
        if base.contains("@{ad}") {
            return base.replacingOccurrences(of: "@{ad}", with: mention)
        }
        if base.contains("{ad}") {
            return base.replacingOccurrences(of: "{ad}", with: mention)
        }
        if base.contains("@") { return base }
        return "\(base) \(mention)"
    }

    public static func sanitizedWelcome(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 180 else { return nil }
        if trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) { return nil }
        return trimmed
    }

    private static func argument(after head: String, in raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let withoutSlash = trimmed.hasPrefix("/") ? String(trimmed.dropFirst()) : trimmed
        guard let space = withoutSlash.firstIndex(of: " ") else { return "" }
        let token = String(withoutSlash[..<space])
        guard fold(token) == head else { return "" }
        return String(withoutSlash[withoutSlash.index(after: space)...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fold(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "ı", with: "i")
            .lowercased()
    }
}
