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

/// Everything the helper is allowed to know. Deliberately contains no message,
/// chat or table-conversation content.
public struct SparkHelperContext: Equatable, Sendable {
    public var remainingQuestTitles: [String]
    public var claimableQuestCount: Int
    public var sparkBalanceText: String
    public var alanlar: [SparkHelperAlanSnapshot]
    public var ownedAlanCount: Int
    public var invitableAlanCount: Int?
    public var onlineFriendCount: Int
    public var newStoryCount: Int
    public var statusNote: String

    public init(
        remainingQuestTitles: [String] = [],
        claimableQuestCount: Int = 0,
        sparkBalanceText: String = "0",
        alanlar: [SparkHelperAlanSnapshot] = [],
        ownedAlanCount: Int = 0,
        invitableAlanCount: Int? = nil,
        onlineFriendCount: Int = 0,
        newStoryCount: Int = 0,
        statusNote: String = ""
    ) {
        self.remainingQuestTitles = remainingQuestTitles
        self.claimableQuestCount = claimableQuestCount
        self.sparkBalanceText = sparkBalanceText
        self.alanlar = alanlar
        self.ownedAlanCount = ownedAlanCount
        self.invitableAlanCount = invitableAlanCount
        self.onlineFriendCount = onlineFriendCount
        self.newStoryCount = newStoryCount
        self.statusNote = statusNote
    }
}

/// Local, zero-cost command helper.
///
/// PRIVACY: The Spark helper must never read, summarize or forward the contents of
/// users' messages (direct chats, groups, Alan rooms or Canlı Masa chat). The only
/// text it inspects is the command the user types into the Spark chat itself.
/// Replies are built solely from on-device state: quests, Alans, presence,
/// story availability, the Spark store and the user's own status note.
/// Do not add message contents to `SparkHelperContext` or to the helper's data sources.
public enum SparkHelper {
    /// Sohbet botunun görünen adı. Değiştirmek için yalnızca bu satırı düzenle.
    public static let botName = "Kodi"

    public static let commands: [(cmd: String, label: String)] = [
        ("/gorevler", "Görevler"),
        ("/alan-davet", "Alan Daveti"),
        ("/masa-durumu", "Masa Durumu"),
        ("/kim-cevrimici", "Kim Çevrimiçi"),
        ("/magaza", "Mağaza"),
        ("/hikaye", "Hikâyeler"),
        ("/durum", "Durumum"),
        ("/pre-ilani", "Pre İlanı"),
        ("/spark-ipucu", "Spark İpucu"),
    ]

    /// Commands that only make sense for Alan admins.
    public static let adminCommands: [(cmd: String, label: String)] = [
        ("/oda-ac", "Oda Aç"),
        ("/yonetici-yap", "Yönetici Yap"),
    ]

    public static let privacyLine = "Masa özeti olmaz. Biz özet tutmuyoruz."

    public static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func canonicalCommand(_ raw: String) -> String? {
        let folded = SparkHelperIntent.fold(raw)
        let key = folded.hasPrefix("/") ? String(folded.dropFirst()) : folded
        switch key {
        case "gorevler", "gorev", "gorevlerim": return "/gorevler"
        case "alan-davet", "duyuru", "davet": return "/alan-davet"
        case "masa-durumu", "masa-ac", "masa", "masalar": return "/masa-durumu"
        case "pre-ilani", "pre-bul", "pre", "ilan": return "/pre-ilani"
        case "spark-ipucu", "ipucu": return "/spark-ipucu"
        case "kim-cevrimici", "cevrimici", "online": return "/kim-cevrimici"
        case "magaza", "market": return "/magaza"
        case "hikaye", "hikayeler", "story": return "/hikaye"
        case "durum", "durumum": return "/durum"
        case "oda-ac": return "/oda-ac"
        case "yonetici-yap": return "/yonetici-yap"
        case "yardim", "komutlar", "help": return "/yardim"
        default: return nil
        }
    }

    public static func asksForSummary(_ raw: String) -> Bool {
        let text = SparkHelperIntent.fold(raw)
        if text.contains("ozet") { return true }
        let needles = ["mesajlari oku", "mesajlarimi oku", "mesajlari ozetle", "ne yazmis", "ne yazdi", "ne konusuldu", "ne konustuk", "sohbeti oku", "sohbetimi oku"]
        return needles.contains { text.contains($0) }
    }

    public static func reply(command raw: String, voice: SparkHelperVoice, context: SparkHelperContext) -> String {
        if asksForSummary(raw) {
            return privacyReply(voice)
        }
        guard let intent = SparkHelperIntent.resolve(raw) else {
            return unknownReply(voice)
        }
        return reply(for: intent.command, voice: voice, context: context)
    }

    public static func reply(for command: String, voice: SparkHelperVoice, context: SparkHelperContext) -> String {
        switch command {
        case "/gorevler": return questsReply(voice, context)
        case "/alan-davet": return alanInviteReply(voice, context)
        case "/masa-durumu": return masaReply(voice, context)
        case "/pre-ilani": return preReply(voice, context)
        case "/spark-ipucu": return tipReply(voice, context)
        case "/kim-cevrimici": return onlineReply(voice, context)
        case "/magaza": return storeReply(voice, context)
        case "/hikaye": return storyReply(voice, context)
        case "/durum": return statusReply(voice, context)
        case "/oda-ac":
            return say(voice, mistik: "Yeni bir oda açalım. Hangi Alan'a ekleyeyim?", other: "Hangi Alan'a yeni oda açalım?")
        case "/yonetici-yap":
            return say(voice, mistik: "Bir yönetici seçelim. Önce Alan'ı göster.", other: "Önce Alan'ı, sonra yönetici olacak kişiyi seç.")
        case "/yardim": return helpReply(voice)
        default: return unknownReply(voice)
        }
    }

    public static func welcome(_ voice: SparkHelperVoice) -> String {
        say(voice,
            mistik: "Selam! Ben \(botName). Bir komuta dokun ya da aklındakini yaz.",
            other: "Selam! Ben \(botName). Bir komuta dokun ya da aklındakini yaz.")
    }

    public static func statusSaved(_ note: String, voice: SparkHelperVoice) -> String {
        if note.isEmpty {
            return say(voice, mistik: "Durum mesajını temizledim.", other: "Durum mesajını temizledim.")
        }
        return say(voice, mistik: "Durum mesajın artık \"\(note)\".", other: "Tamamdır, durum mesajın artık \"\(note)\".")
    }

    public static func noAdminReply(_ voice: SparkHelperVoice) -> String {
        say(voice, mistik: "Bunun için bir Alan'ın yöneticisi olman gerekiyor.", other: "Bunun için bir Alan'ın yöneticisi olman gerekiyor.")
    }

    /// Applies the character voice to a short helper line.
    public static func line(_ text: String, voice: SparkHelperVoice) -> String {
        say(voice, mistik: text, other: text)
    }

    private static func privacyReply(_ voice: SparkHelperVoice) -> String {
        switch voice {
        case .mistik: return "Pırıl pırıl kural: \(privacyLine)"
        case .kaptan: return "Kaptan kaydı tutmaz. \(privacyLine)"
        case .yanki: return "Yankı özet taşımaz. \(privacyLine)"
        case .lop: return "Löp bu konuda susar. \(privacyLine)"
        case .minder: return "Minder Bey sır saklar. \(privacyLine)"
        case .sakal: return "Sakal dedikodu yapmaz. \(privacyLine)"
        default: return privacyLine
        }
    }

    private static var commandList: String {
        commands.map(\.cmd).joined(separator: ", ")
    }

    private static func unknownReply(_ voice: SparkHelperVoice) -> String {
        say(voice,
            mistik: "Bunu tam anlayamadım. Şunlarla yardımcı olabilirim: \(commandList).",
            other: "Bunu tam anlayamadım. Şunlarla yardımcı olabilirim: \(commandList).")
    }

    private static func helpReply(_ voice: SparkHelperVoice) -> String {
        say(voice,
            mistik: "İşte yapabildiklerim: \(commandList).",
            other: "İşte yapabildiklerim: \(commandList).")
    }

    private static func questsReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        if context.claimableQuestCount > 0 {
            return say(voice, mistik: "Pırıl pırıl haber: \(context.claimableQuestCount) görev ödülü seni bekliyor.", other: "Harika! \(context.claimableQuestCount) görev ödülün hazır.")
        }
        if let next = context.remainingQuestTitles.first {
            return say(voice, mistik: "Sıradaki kıvılcım: \(next).", other: "Bitirmeye en yakın görevin: \(next).")
        }
        return say(voice, mistik: "Bugünkü görevler tamam. Yeni kıvılcım yarın gelir.", other: "Şu an açık görevin yok, hepsi tamam!")
    }

    private static func alanInviteReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        if context.alanlar.isEmpty {
            return say(voice, mistik: "Önce bir Alan aç, sonra davet kartını hazırlarım.", other: "Davet için önce bir Alan'ın olmalı.")
        }
        let invitable = context.invitableAlanCount ?? context.alanlar.count
        if invitable == 0 {
            return say(voice, mistik: "Davet gönderebileceğin bir Alan yok. Daveti yalnızca yöneticiler gönderebilir.", other: "Davet gönderebileceğin bir Alan yok. Daveti yalnızca yöneticiler gönderebilir.")
        }
        return say(voice, mistik: "Hangi Alan'a davet edelim?", other: "Hangi Alan'a davet edelim?")
    }

    private static func masaReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        let occupied = context.alanlar.filter { $0.seatedCount > 0 }
        if occupied.isEmpty {
            if context.alanlar.isEmpty {
                return say(voice, mistik: "Açık masa yok. Bir Alan'a katılınca masaları söylerim.", other: "Henüz bir Alan'ın yok, o yüzden masa da yok.")
            }
            return say(voice, mistik: "Şu an masalar boş. İlk oturan sen ol!", other: "Şu an dolu masa yok. İlk oturan sen olabilirsin!")
        }
        let lines = occupied.map { "\($0.name) · \($0.seatedCount)/\($0.seatMax) koltuk dolu." }.joined(separator: "\n")
        return say(voice, mistik: "Canlı Masa: \(lines)", other: "Dolu masalar:\n\(lines)")
    }

    private static func preReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        _ = context
        return say(
            voice,
            mistik: "Oyun ekibi toplanıyor! Pre kartına oyun, rütbe ve açık slot yaz, KODE World'e bırakalım.",
            other: "Oyun ekibi mi arıyorsun? Oyunu, rütbeni ve kaç kişi aradığını yazıp KODE World'de paylaşabilirsin."
        )
    }

    private static func tipReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        say(
            voice,
            mistik: "Spark bakiyen \(context.sparkBalanceText). Arkadaş Spark +1, KODE World Spark +0,2.",
            other: "Bakiyende \(context.sparkBalanceText) Spark var. Arkadaşlarından gelen Spark +1, KODE World'den gelen +0,2 kazandırır."
        )
    }

    private static func onlineReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        if context.onlineFriendCount == 0 {
            return say(voice, mistik: "Şu an çevrimiçi arkadaşın yok. Birazdan yine bakarız.", other: "Şu an çevrimiçi arkadaşın yok. Birazdan yine bakarız.")
        }
        return say(voice, mistik: "\(context.onlineFriendCount) arkadaşın çevrimiçi.", other: "Şu an \(context.onlineFriendCount) arkadaşın çevrimiçi.")
    }

    private static func storeReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        say(voice, mistik: "Bakiyende \(context.sparkBalanceText) Spark var.", other: "Bakiyende \(context.sparkBalanceText) Spark var.")
    }

    private static func storyReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        if context.newStoryCount == 0 {
            return say(voice, mistik: "Yeni hikâye yok, hepsini gördün.", other: "Şu an arkadaşlarından yeni hikâye yok.")
        }
        return say(voice, mistik: "\(context.newStoryCount) yeni hikâye seni bekliyor.", other: "Arkadaşlarından \(context.newStoryCount) yeni hikâye var.")
    }

    private static func statusReply(_ voice: SparkHelperVoice, _ context: SparkHelperContext) -> String {
        let note = context.statusNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if note.isEmpty {
            return say(voice, mistik: "Henüz bir durum mesajın yok. Ne yazalım?", other: "Henüz bir durum mesajın yok. Ne yazalım?")
        }
        return say(voice, mistik: "Durum mesajın \"\(note)\". Değiştirelim mi?", other: "Durum mesajın \"\(note)\". Değiştirelim mi?")
    }

    private static func say(_ voice: SparkHelperVoice, mistik: String, other: String) -> String {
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
