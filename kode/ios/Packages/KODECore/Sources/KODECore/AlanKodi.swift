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
        case warn(String)
        case ban(String)
        case unban(String)
        case bans
        case poll(String)
        case save(String)
        case saved
        case deleteSaved(String)
        case giveaway(String)
        case giveawayEnd
        case event(String)
        case level
        case leaderboard
        case rules(String)
        case autoReply(String)
        case autoReplies
        case autoReplyDelete(String)
        case filter(String)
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
        Spec(names: ["sustur", "mute"], usage: "/sustur <ad> <süre>", summary: "süreli sustur, örn. 10dk", adminOnly: false, argument: .required),
        Spec(names: ["uyar", "warn"], usage: "/uyar <ad>", summary: "üyeyi uyar", adminOnly: false, argument: .required),
        Spec(names: ["yasakla", "ban"], usage: "/yasakla <ad>", summary: "üyeyi yasakla", adminOnly: false, argument: .required),
        Spec(names: ["yasak-kaldir", "unban"], usage: "/yasak-kaldir <ad veya kimlik>", summary: "yasağı kaldır", adminOnly: false, argument: .required),
        Spec(names: ["yasaklar", "bans"], usage: "/yasaklar", summary: "yasak listesi", adminOnly: false, argument: .none),
        Spec(names: ["anket", "poll"], usage: "/anket Soru | seçenek | seçenek", summary: "ana sohbete anket", adminOnly: false, argument: .required),
        Spec(names: ["sakla", "save"], usage: "/sakla <metin>", summary: "özel panele kaydet", adminOnly: false, argument: .required),
        Spec(names: ["saklananlar", "saved"], usage: "/saklananlar", summary: "kaydedilenler", adminOnly: false, argument: .none),
        Spec(names: ["sil", "delete"], usage: "/sil <no>", summary: "kaydı sil", adminOnly: false, argument: .required),
        Spec(names: ["cekilis", "giveaway"], usage: "/cekilis <ödül>", summary: "çekiliş başlat", adminOnly: false, argument: .required),
        Spec(names: ["cekilis-bitir"], usage: "/cekilis-bitir", summary: "kazananı açıkla", adminOnly: false, argument: .none),
        Spec(names: ["etkinlik", "event"], usage: "/etkinlik <süre> <başlık>", summary: "etkinlik hatırlatması", adminOnly: false, argument: .required),
        Spec(names: ["seviye", "level"], usage: "/seviye", summary: "aktivite seviyesi", adminOnly: false, argument: .none),
        Spec(names: ["siralama", "leaderboard"], usage: "/siralama", summary: "aktivite sıralaması", adminOnly: false, argument: .none),
        Spec(names: ["kurallar", "rules"], usage: "/kurallar <metin>", summary: "kural kapısı", adminOnly: true, argument: .required),
        Spec(names: ["yanit", "reply"], usage: "/yanit tetik | cevap", summary: "otomatik yanıt", adminOnly: true, argument: .required),
        Spec(names: ["yanitlar"], usage: "/yanitlar", summary: "otomatik yanıtlar", adminOnly: true, argument: .none),
        Spec(names: ["yanit-sil"], usage: "/yanit-sil <tetik>", summary: "otomatik yanıtı sil", adminOnly: true, argument: .required),
        Spec(names: ["filtre", "filter"], usage: "/filtre ac|kapat|kelime", summary: "spam ve yasak kelime", adminOnly: true, argument: .required),
    ]

    public static var commands: [(cmd: String, label: String)] {
        registry.map { ($0.usage, $0.summary) }
    }

    /// Picker chips. The slash name is what the card runs; the label is the summary.
    public static func pickerCommands(isAdmin: Bool) -> [(cmd: String, label: String, argument: Spec.Argument)] {
        registry
            .filter { isAdmin || !$0.adminOnly }
            .map { ("/" + ($0.names.first ?? ""), $0.summary, $0.argument) }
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
        case "uyar": return .warn(rest)
        case "yasakla": return .ban(rest)
        case "yasak-kaldir": return .unban(rest)
        case "yasaklar": return .bans
        case "anket": return .poll(rest)
        case "sakla": return .save(rest)
        case "saklananlar": return .saved
        case "sil": return .deleteSaved(rest)
        case "cekilis": return .giveaway(rest)
        case "cekilis-bitir": return .giveawayEnd
        case "etkinlik": return .event(rest)
        case "seviye": return .level
        case "siralama": return .leaderboard
        case "kurallar": return .rules(rest)
        case "yanit": return .autoReply(rest)
        case "yanitlar": return .autoReplies
        case "yanit-sil": return .autoReplyDelete(rest)
        case "filtre": return .filter(rest)
        default: return .unknown
        }
    }

    public static func activityLevel(count: Int) -> Int {
        if count >= 80 { return 5 }
        if count >= 40 { return 4 }
        if count >= 20 { return 3 }
        if count >= 8 { return 2 }
        if count >= 1 { return 1 }
        return 0
    }

    public static func looksLikeSpam(_ text: String, recent: [String]) -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !clean.isEmpty else { return false }
        if recent.filter({ $0 == clean }).count >= 2 { return true }
        if clean.count >= 12, Set(clean).count <= 2 { return true }
        return recent.count >= 6
    }

    public static func matchedAutoReply(_ text: String, replies: [(trigger: String, reply: String)]) -> String? {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "tr_TR")).lowercased()
        return replies.first(where: { folded.contains($0.trigger.lowercased()) })?.reply
    }

    public static func containsBannedWord(_ text: String, words: [String]) -> Bool {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "tr_TR")).lowercased()
        return words.contains { !$0.isEmpty && folded.contains($0.lowercased()) }
    }

    /// Splits `Ayşe 10dk` into a name and a mute length. Default is 10 minutes.
    public static func splitMute(_ raw: String) -> (name: String, seconds: TimeInterval) {
        let parts = raw.split(separator: " ").map(String.init)
        guard let last = parts.last, let seconds = muteSeconds(last), parts.count >= 2 else {
            return (raw.trimmingCharacters(in: .whitespacesAndNewlines), 10 * 60)
        }
        return (parts.dropLast().joined(separator: " "), seconds)
    }

    public static func muteSeconds(_ token: String) -> TimeInterval? {
        let folded = fold(token)
        let digits = folded.prefix(while: { $0.isNumber })
        guard let value = Double(digits), value > 0 else { return nil }
        let unit = String(folded.dropFirst(digits.count))
        switch unit {
        case "dk", "dakika", "m", "min": return min(value, 24 * 60) * 60
        case "s", "sa", "saat", "h": return min(value, 24) * 3600
        default: return nil
        }
    }

    public static func pollParts(_ raw: String) -> (question: String, options: [String])? {
        let parts = raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard parts.count >= 3 else { return nil }
        return (parts[0], Array(parts.dropFirst().prefix(6)))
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
