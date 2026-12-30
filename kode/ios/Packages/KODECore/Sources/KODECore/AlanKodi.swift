import Foundation

/// Alan Kodi commands. Separate from the personal Chat Kodi (`SparkHelper`).
/// These commands never read Alan chat contents. They only use the command text
/// and the Alan roster the caller is already allowed to see.
public enum AlanKodi {
    public static let botName = "Alan Kodi"
    /// Display-only roster id. Never stored in `KodeAlan.members`, circle membership, or keys.
    public static let memberID = "alan-kodi"
    public static let botLabel = "BOT"
    public static let defaultWelcome = "Hoş geldin @{ad}!"
    /// Removal stays in the code path and is rejected until this is turned on.
    public static let removalEnabled = false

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

    /// One registered slash command. Add a row here to expose a new Alan Kodi command.
    public struct Spec: Equatable, Sendable {
        public var names: [String]
        public var usage: String
        public var summary: String
        public var adminOnly: Bool
        public var argument: Argument

        public enum Argument: Equatable, Sendable {
            case none
            case optional
            case required
        }
    }

    public static let registry: [Spec] = [
        Spec(names: ["yardim", "komutlar", "help"], usage: "/yardim", summary: "bu liste", adminOnly: false, argument: .none),
        Spec(names: ["hosgeldin", "hos-geldin", "welcome"], usage: "/hosgeldin", summary: "karşılama metni", adminOnly: false, argument: .optional),
        Spec(names: ["uyeler", "uye", "members"], usage: "/uyeler", summary: "üye listesi", adminOnly: false, argument: .none),
        Spec(names: ["cevrimici", "online", "kim-cevrimici"], usage: "/cevrimici", summary: "çevrimiçi üyeler", adminOnly: false, argument: .none),
        Spec(names: ["davet", "davet-kodu", "invite"], usage: "/davet", summary: "davet kodu", adminOnly: true, argument: .none),
        Spec(names: ["duyuru", "announce"], usage: "/duyuru <metin>", summary: "ana sohbete duyuru", adminOnly: false, argument: .required),
        Spec(names: ["at", "cikar", "kick"], usage: "/at <ad>", summary: "üyeyi çıkar", adminOnly: false, argument: .required),
        Spec(names: ["sustur", "mute"], usage: "/sustur <ad>", summary: "masadaki kişiyi sustur", adminOnly: false, argument: .required),
    ]

    public static var commands: [(cmd: String, label: String)] {
        registry.map { ($0.usage, $0.summary) }
    }

    public static func parse(_ raw: String) -> Command {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .unknown }
        let folded = fold(trimmed)
        let body = folded.hasPrefix("/") ? String(folded.dropFirst()) : folded
        let head = body.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? ""
        guard let spec = registry.first(where: { $0.names.contains(head) }) else { return .unknown }
        let rest = argument(after: head, in: trimmed)
        if spec.argument == .required && rest.isEmpty { return .unknown }
        switch spec.names[0] {
        case "yardim": return .help
        case "hosgeldin": return rest.isEmpty ? .welcomeShow : .welcomeSet(rest)
        case "uyeler": return .members
        case "cevrimici": return .online
        case "davet": return .invite
        case "duyuru": return .announce(rest)
        case "at": return .kick(rest)
        case "sustur": return .mute(rest)
        default: return .unknown
        }
    }

    public static func helpText(isAdmin: Bool) -> String {
        var lines = ["Alan Kodi komutları:"]
        for spec in registry where isAdmin || !spec.adminOnly {
            lines.append("\(spec.usage) — \(spec.summary)")
            if spec.names[0] == "hosgeldin", isAdmin {
                lines.append("/hosgeldin <metin> — karşılamayı değiştir")
            }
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
