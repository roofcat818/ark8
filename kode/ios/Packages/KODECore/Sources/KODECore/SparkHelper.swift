import Foundation

public enum SparkHelperVoice: String, Sendable, Equatable {
    case klasik
    case mistik
    case kaptan
    case yanki
    case duman
    case pera
    case lop
    case minder
    case sakal

    public static func from(character: SparkCharacterID?) -> SparkHelperVoice {
        switch character {
        case .mistik: return .mistik
        case .kaptan: return .kaptan
        case .yanki: return .yanki
        case .duman: return .duman
        case .pera: return .pera
        case .lop: return .lop
        case .minder: return .minder
        case .sakal: return .sakal
        case .none: return .klasik
        }
    }
}

public struct SparkHelperAlanSnapshot: Equatable, Sendable {
    public var name: String
    public var memberCount: Int
    public var roomCount: Int
    public var seatedCount: Int
    public var seatMax: Int

    public init(name: String, memberCount: Int, roomCount: Int, seatedCount: Int, seatMax: Int = 8) {
        self.name = name
        self.memberCount = memberCount
        self.roomCount = roomCount
        self.seatedCount = seatedCount
        self.seatMax = seatMax
    }
}

public struct SparkHelperContext: Equatable, Sendable {
    public var remainingQuestTitles: [String]
    public var claimableQuestCount: Int
    public var sparkBalanceText: String
    public var alanlar: [SparkHelperAlanSnapshot]
    public var ownedAlanCount: Int

    public init(
        remainingQuestTitles: [String] = [],
        claimableQuestCount: Int = 0,
        sparkBalanceText: String = "0",
        alanlar: [SparkHelperAlanSnapshot] = [],
        ownedAlanCount: Int = 0
    ) {
        self.remainingQuestTitles = remainingQuestTitles
        self.claimableQuestCount = claimableQuestCount
        self.sparkBalanceText = sparkBalanceText
        self.alanlar = alanlar
        self.ownedAlanCount = ownedAlanCount
    }
}

/// Local, zero-cost command helper. Never summarizes messages or table chat.
public enum SparkHelper {
    public static let commands: [(cmd: String, label: String)] = [
        ("/gorevler", "Görev Hatırlat"),
        ("/alan-davet", "Alan Daveti"),
        ("/masa-durumu", "Masa Durumu"),
        ("/pre-ilani", "Pre İlanı"),
        ("/spark-ipucu", "Spark İpucu"),
    ]

    public static let privacyLine = "Masa özeti olmaz. Biz özet tutmuyoruz."

    public static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func canonicalCommand(_ raw: String) -> String? {
        switch normalize(raw) {
        case "/gorevler", "/gorev", "gorevler", "gorev": return "/gorevler"
        case "/alan-davet", "/duyuru", "alan-davet", "duyuru": return "/alan-davet"
        case "/masa-durumu", "/masa-ac", "masa-durumu", "masa-ac": return "/masa-durumu"
        case "/pre-ilani", "/pre-bul", "pre-ilani", "pre-bul": return "/pre-ilani"
        case "/spark-ipucu", "spark-ipucu": return "/spark-ipucu"
        default: return nil
        }
    }

    public static func asksForSummary(_ raw: String) -> Bool {
        let text = normalize(raw)
        let needles = ["özet", "ozet", "masa özeti", "masa ozeti", "mesaj özeti", "mesaj ozeti", "sohbet özeti", "sohbet ozeti"]
        return needles.contains { text.contains($0) }
    }

    public static func reply(command raw: String, voice: SparkHelperVoice, context: SparkHelperContext) -> String {
        if asksForSummary(raw) {
            return privacyReply(voice)
        }
        guard let command = canonicalCommand(raw) else {
            return unknownReply(voice)
        }
        switch command {
        case "/gorevler": return questsReply(voice, context)
        case "/alan-davet": return alanInviteReply(voice, context)
        case "/masa-durumu": return masaReply(voice, context)
        case "/pre-ilani": return preReply(voice, context)
        default: return tipReply(voice, context)
        }
    }

    private static func privacyReply(_ voice: SparkHelperVoice) -> String {
        switch voice {
        case .mistik: return "Pırıl pırıl kural: \(privacyLine)"
        case .kaptan: return "Kaptan kaydı tutmaz. \(privacyLine)"
        case .yanki: return "Yankı özet taşımaz. \(privacyLine)"
        default: return privacyLine
        }
    }

    private static func unknownReply(_ voice: SparkHelperVoice) -> String {
        let list = commands.map(\.cmd).joined(separator: ", ")
        switch voice {
        case .mistik: return "Bu komutu tanımıyorum. Dene: \(list)."
        default: return "Komutlar: \(list)."
        }
    }

    private static func questsReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        if context.claimableQuestCount > 0 {
            return voiced(voice, mistik: "Pırıl pırıl haber: \(context.claimableQuestCount) görev ödülü seni bekliyor.", other: "\(context.claimableQuestCount) görev ödülü hazır.")
        }
        if let next = context.remainingQuestTitles.first {
            return voiced(voice, mistik: "Sıradaki kıvılcım: \(next).", other: "Sıradaki görev: \(next).")
        }
        return voiced(voice, mistik: "Bugünkü görevler tamam. Yeni kıvılcım yarın gelir.", other: "Açık görev kalmadı.")
    }

    private static func alanInviteReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        if let alan = context.alanlar.first {
            return voiced(
                voice,
                mistik: "\(alan.name) için Alan Daveti kartı hazır. \(alan.memberCount) üye · \(alan.roomCount) oda.",
                other: "Alan Daveti: \(alan.name) · \(alan.memberCount) üye · \(alan.roomCount) oda."
            )
        }
        return voiced(voice, mistik: "Önce bir Alan aç, sonra davet kartını KODE World'e bırakırım.", other: "Davet için önce bir Alan gerekli.")
    }

    private static func masaReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        if let alan = context.alanlar.first {
            let line = "\(alan.name) · \(alan.seatedCount)/\(alan.seatMax) koltuk dolu."
            return voiced(voice, mistik: "Canlı Masa: \(line) Tek dokunuşla zıplayabilirsin.", other: line)
        }
        return voiced(voice, mistik: "Açık masa yok. Bir Alan masası açınca koltuk sayısını söylerim.", other: "Açık masa yok.")
    }

    private static func preReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        _ = context
        return voiced(
            voice,
            mistik: "Oyun ekibi toplanıyor! Pre kartına oyun, rütbe ve açık slot yaz, KODE World'e bırakalım.",
            other: "Pre ilanı hazır. Oyun, rütbe ve açık slot yeterli."
        )
    }

    private static func tipReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        voiced(
            voice,
            mistik: "Spark bakiyen \(context.sparkBalanceText). Arkadaş Spark +1, KODE World Spark +0,2.",
            other: "Bakiye \(context.sparkBalanceText) Spark. Arkadaşlar +1, KODE World +0,2."
        )
    }

    private static func voiced(_ voice: SparkHelperVoice, mistik: String, other: String) -> String {
        switch voice {
        case .mistik: return mistik
        case .kaptan: return "Kaptan notu: \(other)"
        case .yanki: return "Yankı: \(other)"
        case .duman: return "Duman: \(other)"
        case .pera: return "Pera: \(other)"
        case .lop: return "Löp: \(other)"
        case .minder: return "Minder Bey: \(other)"
        case .sakal: return "Sakal: \(other)"
        case .klasik: return other
        }
    }
}
