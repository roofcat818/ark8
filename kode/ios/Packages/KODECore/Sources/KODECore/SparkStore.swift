import Foundation

/// One switch for a temporary store withdrawal. Ownership stays; the character simply stops appearing.
public enum SparkRelease {
    public static let maviYankiEnabled = false

    public static func isEnabled(_ character: SparkCharacterID) -> Bool {
        character != .yanki || maviYankiEnabled
    }
}

/// Purchasable animated Spark character bundles in KODE.
public enum SparkCharacterID: String, CaseIterable, Codable, Identifiable, Sendable {
    case mistik = "mistik"
    case duman = "duman"
    case pera = "pera"
    case kaptan = "kaptan"
    case yanki = "yanki"
    case lop = "lop"
    case minder = "minder"
    case sakal = "sakal"

    public var id: String { rawValue }

    /// Rare tier Spark characters with interactive scenes and multi-stage theatrical animations.
    public var isRare: Bool {
        switch self {
        case .kaptan, .yanki: return true
        case .mistik, .duman, .pera, .lop, .minder, .sakal: return false
        }
    }

    /// ÖZEL seviye: standart paketler ile NADİR paketler arasında.
    public var isOzel: Bool {
        switch self {
        case .lop, .minder, .sakal: return true
        case .mistik, .duman, .pera, .kaptan, .yanki: return false
        }
    }

    public var rarityLabel: String? {
        if isRare { return "NADİR" }
        if isOzel { return "ÖZEL" }
        return nil
    }

    public static var ozelCases: [SparkCharacterID] {
        allCases.filter(\.isOzel)
    }

    public static var rareCases: [SparkCharacterID] {
        allCases.filter { $0.isRare && SparkRelease.isEnabled($0) }
    }

    public static var standardCases: [SparkCharacterID] {
        allCases.filter { !$0.isRare && !$0.isOzel }
    }

    public static var availableCases: [SparkCharacterID] {
        allCases.filter(SparkRelease.isEnabled)
    }

    public var storeItemID: String {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikAvatarItemID
        case .duman: return SparkStoreCatalog.dumanAvatarItemID
        case .pera: return SparkStoreCatalog.peraAvatarItemID
        case .kaptan: return SparkStoreCatalog.kaptanAvatarItemID
        case .yanki: return SparkStoreCatalog.yankiAvatarItemID
        case .lop: return SparkStoreCatalog.lopAvatarItemID
        case .minder: return SparkStoreCatalog.minderAvatarItemID
        case .sakal: return SparkStoreCatalog.sakalAvatarItemID
        }
    }

    public var displayName: String {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikCharacterName
        case .duman: return SparkStoreCatalog.dumanCharacterName
        case .pera: return SparkStoreCatalog.peraCharacterName
        case .kaptan: return SparkStoreCatalog.kaptanCharacterName
        case .yanki: return SparkStoreCatalog.yankiCharacterName
        case .lop: return SparkStoreCatalog.lopCharacterName
        case .minder: return SparkStoreCatalog.minderCharacterName
        case .sakal: return SparkStoreCatalog.sakalCharacterName
        }
    }

    public var tagline: String {
        switch self {
        case .mistik: return "Işıltılı prizma enerjisi ve hareketli kıvılcım"
        case .duman: return "Gece kabaresi, alevli kibrit ve yükselen mor duman"
        case .pera: return "Çift yüzlü sürreal oyuncak bebek, kurdele ve ayna büyüsü"
        case .kaptan: return "Kâğıt kayık, bağımsız uçan eller ve çılgın piyano fırtınası"
        case .yanki: return "Mavi fırça darbesi, su aynası, siyah kedi ve kızıl yapraklar"
        case .lop: return "Turkuaz dokunaçlar, zikzak göz ve bitmeyen mor dil"
        case .minder: return "Kocaman ördek dudaklar, sarı kazak ve yumuşacık minder"
        case .sakal: return "Turuncu sakal, sıcak kahve ve havada dönen mandalina"
        }
    }

    public var alanIconStyle: String { rawValue }

    public var alanEmblemTitle: String {
        switch self {
        case .mistik: return "Kozmik Arma"
        case .duman: return "Alev Arması"
        case .pera: return "Porselen Ayna"
        case .kaptan: return "Kâğıt Kaptan Arması"
        case .yanki: return "Ayna Suyu Arması"
        case .lop: return "Mercan Arması"
        case .minder: return "Minder Arması"
        case .sakal: return "Mandalina Arması"
        }
    }

    public var bundleDetail: String {
        switch self {
        case .mistik:
            return "Büyük hareketli profil avatarı, özel profil kapağı (Kozmik Gece), ek özel hareketli Alan avatarı (Kozmik Arma), 6 özel çerçeve, 3 özel davet kartı çerçevesi, özel Lightning animasyonu, 10 çıkartma, hareketli arama ekranı + sabit arama duvar kâğıdı ve zil sesi"
        case .duman:
            return "Büyük alevli-dumanlı profil avatarı, özel profil kapağı (Gece Kabaresi), ek özel hareketli Alan avatarı (Alev Arması), 6 özel çerçeve, 3 kabare davet kartı çerçevesi, kibrit-duman Lightning animasyonu, 10 özgün çıkartma, hareketli arama sahnesi + sabit kabare duvar kâğıdı ve caz zil sesi"
        case .pera:
            return "Büyük çift yüz animasyonlu profil avatarı, özel profil kapağı (Ayna Rüyası), ek özel hareketli Alan avatarı (Porselen Ayna), 6 özel çerçeve, 3 kurdele davet kartı çerçevesi, tersyüz ayna Lightning animasyonu, 10 özgün çıkartma, hareketli salıncak sahnesi + sabit kurdele duvar kâğıdı ve müzik kutusu zil sesi"
        case .kaptan:
            return "NADİR PAKET · Dokununca kayıktan piyano sahnesine geçen büyük etkileşimli profil avatarı, özel profil kapağı (Kâğıt Liman), ek özel hareketli Alan avatarı (Kâğıt Kaptan Arması), 6 gösterişli çerçeve, 3 özel davet kartı çerçevesi, çok aşamalı uçan eller + kâğıt kayık + uzun dil Lightning şovu, 10 özgün çıkartma, tam ekran hareketli arama sahnesi + sabit Kâğıt Liman duvar kâğıdı ve çılgın piyano zil sesi"
        case .yanki:
            return "NADİR PAKET · Sürekli dalgalanan su yansımalı ve dokununca siyah kedinin gözlerini açtığı büyük etkileşimli profil avatarı, özel profil kapağı (Mavi Su Aynası), ek özel hareketli Alan avatarı (Ayna Suyu Arması), 6 gösterişli çerçeve, 3 özel davet kartı çerçevesi, çok aşamalı fırça darbesi + yürüyen siyah kedi + yükselen yansıma + kızıl yaprak Lightning şovu, 10 özgün çıkartma, tam ekran hareketli arama sahnesi + sabit Mavi Su Aynası duvar kâğıdı ve gizemli su-yaylı zil sesi"
        case .lop:
            return "ÖZEL PAKET · 3 seçilebilir profil pozu, dokununca dili uzayıp kabarcık fışkırtan avatar, hareketli profil kapağı (Mercan Lagünü), hareketli Alan arması (Mercan Arması), 3 özel çerçeve, 3 davet kartı çerçevesi, kabarcık Lightning şovu, 10 çıkartma, hareketli arama sahnesi + sabit Mercan Lagünü duvar kâğıdı ve kabarcıklı zil sesi"
        case .minder:
            return "ÖZEL PAKET · 3 seçilebilir profil pozu, dokununca zıplayıp kalp saçan avatar, hareketli profil kapağı (Akşam Minderi), hareketli Alan arması (Minder Arması), 3 özel çerçeve, 3 davet kartı çerçevesi, kalpli Lightning şovu, 10 çıkartma, hareketli arama sahnesi + sabit Akşam Minderi duvar kâğıdı ve neşeli zil sesi"
        case .sakal:
            return "ÖZEL PAKET · 3 seçilebilir profil pozu, dokununca mandalina fırlatıp buhar çıkaran avatar, hareketli profil kapağı (Mandalina Bahçesi), hareketli Alan arması (Mandalina Arması), 3 özel çerçeve, 3 davet kartı çerçevesi, mandalina Lightning şovu, 10 çıkartma, hareketli arama sahnesi + sabit Mandalina Bahçesi duvar kâğıdı ve marimba zil sesi"
        }
    }

    public var defaultCallWallpaperStyle: SparkCallWallpaperStyle {
        switch self {
        case .mistik: return .mistikCosmos
        case .duman: return .dumanCabaret
        case .pera: return .peraMirror
        case .kaptan: return .kaptanHarbor
        case .yanki: return .yankiMirror
        case .lop: return .lopLagoon
        case .minder: return .minderDusk
        case .sakal: return .sakalGrove
        }
    }

    public var defaultProfileCoverStyle: SparkProfileCoverStyle {
        switch self {
        case .mistik: return .mistikCosmos
        case .duman: return .dumanCabaret
        case .pera: return .peraMirror
        case .kaptan: return .kaptanHarbor
        case .yanki: return .yankiMirror
        case .lop: return .lopLagoon
        case .minder: return .minderDusk
        case .sakal: return .sakalGrove
        }
    }

    public var price: Int {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikAvatarPrice
        case .duman: return SparkStoreCatalog.dumanAvatarPrice
        case .pera: return SparkStoreCatalog.peraAvatarPrice
        case .kaptan: return SparkStoreCatalog.kaptanAvatarPrice
        case .yanki: return SparkStoreCatalog.yankiAvatarPrice
        case .lop: return SparkStoreCatalog.lopAvatarPrice
        case .minder: return SparkStoreCatalog.minderAvatarPrice
        case .sakal: return SparkStoreCatalog.sakalAvatarPrice
        }
    }

    public var finalPrice: Int {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikAvatarFinalPrice
        case .duman: return SparkStoreCatalog.dumanAvatarFinalPrice
        case .pera: return SparkStoreCatalog.peraAvatarFinalPrice
        case .kaptan: return SparkStoreCatalog.kaptanAvatarFinalPrice
        case .yanki: return SparkStoreCatalog.yankiAvatarFinalPrice
        case .lop: return SparkStoreCatalog.lopAvatarFinalPrice
        case .minder: return SparkStoreCatalog.minderAvatarFinalPrice
        case .sakal: return SparkStoreCatalog.sakalAvatarFinalPrice
        }
    }

    public var avatarPresetRaw: String { rawValue }

    public var defaultFrameStyle: SparkFrameStyle {
        switch self {
        case .mistik: return .mistikPrismatic
        case .duman: return .dumanEmber
        case .pera: return .peraRibbon
        case .kaptan: return .kaptanPaperGold
        case .yanki: return .yankiBrushStroke
        case .lop: return .lopTentacle
        case .minder: return .minderLips
        case .sakal: return .sakalMandarin
        }
    }

    public var defaultInviteCardStyle: SparkInviteCardStyle {
        switch self {
        case .mistik: return .mistikPrism
        case .duman: return .dumanEmber
        case .pera: return .peraRibbon
        case .kaptan: return .kaptanOrigami
        case .yanki: return .yankiMirror
        case .lop: return .lopLagoon
        case .minder: return .minderCushion
        case .sakal: return .sakalGrove
        }
    }

    public var ringtoneFilename: String {
        switch self {
        case .mistik: return "mistik-ringtone.caf"
        case .duman: return "duman-ringtone.caf"
        case .pera: return "pera-ringtone.caf"
        case .kaptan: return "kaptan-ringtone.caf"
        case .yanki: return "yanki-ringtone.caf"
        case .lop: return "lop-ringtone.caf"
        case .minder: return "minder-ringtone.caf"
        case .sakal: return "sakal-ringtone.caf"
        }
    }

    public var effectSoundResource: String {
        switch self {
        case .mistik: return "fx-mistik"
        case .duman: return "fx-duman"
        case .pera: return "fx-pera"
        case .kaptan: return "fx-kaptan"
        case .yanki: return "fx-yanki"
        case .lop: return "fx-lop"
        case .minder: return "fx-minder"
        case .sakal: return "fx-sakal"
        }
    }

    public var nudgeSoundResource: String {
        switch self {
        case .mistik: return "fx-mistik-nudge"
        case .duman: return "fx-duman-nudge"
        case .pera: return "fx-pera-nudge"
        case .kaptan: return "fx-kaptan-nudge"
        case .yanki: return "fx-yanki-nudge"
        case .lop: return "fx-lop-nudge"
        case .minder: return "fx-minder-nudge"
        case .sakal: return "fx-sakal-nudge"
        }
    }

    public static func from(presetRaw raw: String?) -> SparkCharacterID? {
        guard let raw else { return nil }
        return SparkCharacterID(rawValue: raw)
    }

    public static func from(itemID: String) -> SparkCharacterID? {
        allCases.first(where: { $0.storeItemID == itemID })
    }

    public static func from(frameID raw: String?) -> SparkCharacterID? {
        guard let raw else { return nil }
        if raw == "mistik" { return .mistik }
        if raw == "duman" { return .duman }
        if raw == "pera" { return .pera }
        if raw == "kaptan" { return .kaptan }
        if raw == "yanki" { return .yanki }
        if raw == "lop" { return .lop }
        if raw == "minder" { return .minder }
        if raw == "sakal" { return .sakal }
        return SparkFrameStyle(rawValue: raw)?.character
    }

    public static func from(cardStyleID raw: String?) -> SparkCharacterID? {
        guard let raw else { return nil }
        return SparkInviteCardStyle(rawValue: raw)?.ownerCharacter
    }
}

public enum SparkStoreCatalog {
    public static let sparkAvatarItemID = "spark_avatar"
    public static let mistikAvatarItemID = "spark_avatar_mistik"
    public static let dumanAvatarItemID = "spark_avatar_duman"
    public static let peraAvatarItemID = "spark_avatar_pera"
    public static let kaptanAvatarItemID = "spark_avatar_kaptan"
    public static let yankiAvatarItemID = "spark_avatar_yanki"
    public static let lopAvatarItemID = "spark_avatar_lop"
    public static let minderAvatarItemID = "spark_avatar_minder"
    public static let sakalAvatarItemID = "spark_avatar_sakal"

    public static let mistikCharacterName = "Sparkle Mıstık"
    public static let dumanCharacterName = "Kibritçi Duman"
    public static let peraCharacterName = "Tersyüz Pera"
    public static let kaptanCharacterName = "Kaptan Tuş"
    public static let yankiCharacterName = "Mavi Yankı"
    public static let lopCharacterName = "Dilbaz Löp"
    public static let minderCharacterName = "Minder Bey"
    public static let sakalCharacterName = "Keyifçi Sakal"

    public static let sparkAvatarFinalPrice = 50
    public static let sparkAvatarTestPrice = 3
    /// Active price. Test builds spend 3 Spark; the shipping price is 50.
    public static let sparkAvatarPrice = sparkAvatarTestPrice

    public static let mistikAvatarFinalPrice = 50
    public static let mistikAvatarTestPrice = 3
    /// Active price for Mıstık bundle. Test builds spend 3 Spark; shipping price is 50.
    public static let mistikAvatarPrice = mistikAvatarTestPrice

    public static let dumanAvatarFinalPrice = 50
    public static let dumanAvatarTestPrice = 3
    /// Active price for Kibritçi Duman bundle. Test builds spend 3 Spark; shipping price is 50.
    public static let dumanAvatarPrice = dumanAvatarTestPrice

    public static let peraAvatarFinalPrice = 50
    public static let peraAvatarTestPrice = 3
    /// Active price for Tersyüz Pera bundle. Test builds spend 3 Spark; shipping price is 50.
    public static let peraAvatarPrice = peraAvatarTestPrice

    public static let kaptanAvatarFinalPrice = 100
    public static let kaptanAvatarTestPrice = 3
    /// Active price for rare Kaptan Tuş bundle. Test builds spend 3 Spark; shipping price is 100.
    public static let kaptanAvatarPrice = kaptanAvatarTestPrice

    public static let yankiAvatarFinalPrice = 100
    public static let yankiAvatarTestPrice = 3
    /// Active price for rare Mavi Yankı bundle. Test builds spend 3 Spark; shipping price is 100.
    public static let yankiAvatarPrice = yankiAvatarTestPrice

    public static let lopAvatarFinalPrice = 75
    public static let lopAvatarTestPrice = 3
    /// ÖZEL Dilbaz Löp paketi. Test sürümlerinde 3 Spark; yayın fiyatı 75.
    public static let lopAvatarPrice = lopAvatarTestPrice

    public static let minderAvatarFinalPrice = 75
    public static let minderAvatarTestPrice = 3
    /// ÖZEL Minder Bey paketi. Test sürümlerinde 3 Spark; yayın fiyatı 75.
    public static let minderAvatarPrice = minderAvatarTestPrice

    public static let sakalAvatarFinalPrice = 75
    public static let sakalAvatarTestPrice = 3
    /// ÖZEL Keyifçi Sakal paketi. Test sürümlerinde 3 Spark; yayın fiyatı 75.
    public static let sakalAvatarPrice = sakalAvatarTestPrice

    public static func requiredItemID(forAvatarPreset raw: String) -> String? {
        switch raw {
        case "spark": return sparkAvatarItemID
        case "mistik": return mistikAvatarItemID
        case "duman": return dumanAvatarItemID
        case "pera": return peraAvatarItemID
        case "kaptan": return kaptanAvatarItemID
        case "yanki": return yankiAvatarItemID
        case "lop": return lopAvatarItemID
        case "minder": return minderAvatarItemID
        case "sakal": return sakalAvatarItemID
        default: return nil
        }
    }

    public static func isSparkPremiumPreset(_ raw: String) -> Bool {
        raw == "spark" || SparkCharacterID.from(presetRaw: raw) != nil
    }

    public static func isSparkCharacterPreset(_ raw: String) -> Bool {
        SparkCharacterID.from(presetRaw: raw) != nil
    }

    public static func isMistikPreset(_ raw: String) -> Bool {
        raw == "mistik"
    }

    public static func character(forPreset raw: String?) -> SparkCharacterID? {
        guard let character = SparkCharacterID.from(presetRaw: raw), SparkRelease.isEnabled(character) else { return nil }
        return character
    }

    public static func character(forItemID itemID: String) -> SparkCharacterID? {
        SparkCharacterID.from(itemID: itemID)
    }
}

public struct MistikSticker: Identifiable, Equatable, Hashable, Sendable {
    public static let packID = "mistik"

    public let id: String
    public let caption: String
    public let assetName: String

    public init(id: String, caption: String, assetName: String) {
        self.id = id
        self.caption = caption
        self.assetName = assetName
    }

    public static let all: [MistikSticker] = [
        MistikSticker(id: "selam", caption: "Selam!", assetName: "MistikPose_selam"),
        MistikSticker(id: "naber", caption: "Naber?", assetName: "MistikPose_naber"),
        MistikSticker(id: "kahve", caption: "Kahve?", assetName: "MistikPose_kahve"),
        MistikSticker(id: "oley", caption: "Oley!", assetName: "MistikPose_oley"),
        MistikSticker(id: "hahaha", caption: "Hahaha!", assetName: "MistikPose_hahaha"),
        MistikSticker(id: "bayildim", caption: "Bayıldım!", assetName: "MistikPose_bayildim"),
        MistikSticker(id: "yokartik", caption: "Yok artık!", assetName: "MistikPose_yokartik"),
        MistikSticker(id: "tamamdir", caption: "Tamamdır!", assetName: "MistikPose_tamamdir"),
        MistikSticker(id: "geliyorum", caption: "Geliyorum!", assetName: "MistikPose_geliyorum"),
        MistikSticker(id: "hazir", caption: "Hazırım!", assetName: "MistikPose_hazir"),
    ]

    public static func find(id: String) -> MistikSticker? {
        all.first(where: { $0.id == id })
    }
}

/// Unified sticker model covering all Spark character packs (Mıstık, Kibritçi Duman, Tersyüz Pera).
public struct SparkSticker: Identifiable, Equatable, Hashable, Sendable {
    public let character: SparkCharacterID
    public let stickerID: String
    public let caption: String
    public let assetName: String

    public var id: String { "\(character.rawValue):\(stickerID)" }
    public var packID: String { character.rawValue }

    public init(character: SparkCharacterID, stickerID: String, caption: String, assetName: String) {
        self.character = character
        self.stickerID = stickerID
        self.caption = caption
        self.assetName = assetName
    }

    public init(mistik: MistikSticker) {
        self.character = .mistik
        self.stickerID = mistik.id
        self.caption = mistik.caption
        self.assetName = mistik.assetName
    }

    public static let mistikAll: [SparkSticker] = MistikSticker.all.map(SparkSticker.init(mistik:))

    public static let dumanAll: [SparkSticker] = [
        SparkSticker(character: .duman, stickerID: "ates", caption: "Ateşin var mı?", assetName: "DumanPose_ates"),
        SparkSticker(character: .duman, stickerID: "duman", caption: "Duman altı", assetName: "DumanPose_duman"),
        SparkSticker(character: .duman, stickerID: "selam", caption: "Selam gençlik", assetName: "DumanPose_selam"),
        SparkSticker(character: .duman, stickerID: "havali", caption: "Çok havalı", assetName: "DumanPose_havali"),
        SparkSticker(character: .duman, stickerID: "eyvah", caption: "Yandık!", assetName: "DumanPose_eyvah"),
        SparkSticker(character: .duman, stickerID: "kahkaha", caption: "Hahaha!", assetName: "DumanPose_kahkaha"),
        SparkSticker(character: .duman, stickerID: "keyif", caption: "Keyfim yerinde", assetName: "DumanPose_keyif"),
        SparkSticker(character: .duman, stickerID: "bekle", caption: "Az bekle", assetName: "DumanPose_bekle"),
        SparkSticker(character: .duman, stickerID: "efsane", caption: "Efsane!", assetName: "DumanPose_efsane"),
        SparkSticker(character: .duman, stickerID: "kactim", caption: "Kaçtım ben", assetName: "DumanPose_kactim"),
    ]

    public static let peraAll: [SparkSticker] = [
        SparkSticker(character: .pera, stickerID: "tersyuz", caption: "Tersyüz oldum!", assetName: "PeraPose_tersyuz"),
        SparkSticker(character: .pera, stickerID: "sallan", caption: "Sallanıyorum", assetName: "PeraPose_sallan"),
        SparkSticker(character: .pera, stickerID: "dusun", caption: "Düşünüyorum…", assetName: "PeraPose_dusun"),
        SparkSticker(character: .pera, stickerID: "selam", caption: "Selam!", assetName: "PeraPose_selam"),
        SparkSticker(character: .pera, stickerID: "dortgoz", caption: "Dört gözle!", assetName: "PeraPose_dortgoz"),
        SparkSticker(character: .pera, stickerID: "hih", caption: "Hıh!", assetName: "PeraPose_hih"),
        SparkSticker(character: .pera, stickerID: "tatli", caption: "Çok tatlı!", assetName: "PeraPose_tatli"),
        SparkSticker(character: .pera, stickerID: "hazir", caption: "Hazırım!", assetName: "PeraPose_hazir"),
        SparkSticker(character: .pera, stickerID: "saka", caption: "Şaka mı?", assetName: "PeraPose_saka"),
        SparkSticker(character: .pera, stickerID: "bayildim", caption: "Bayıldım!", assetName: "PeraPose_bayildim"),
    ]

    public static let kaptanAll: [SparkSticker] = [
        SparkSticker(character: .kaptan, stickerID: "kaptan", caption: "Kaptan geldi!", assetName: "KaptanPose_kaptan"),
        SparkSticker(character: .kaptan, stickerID: "piyano", caption: "Nota zamanı!", assetName: "KaptanPose_piyano"),
        SparkSticker(character: .kaptan, stickerID: "alkis", caption: "Seksek!", assetName: "KaptanPose_alkis"),
        SparkSticker(character: .kaptan, stickerID: "dalgali", caption: "Dalgalandık!", assetName: "KaptanPose_dalgali"),
        SparkSticker(character: .kaptan, stickerID: "sok", caption: "Uçuyorum!", assetName: "KaptanPose_sok"),
        SparkSticker(character: .kaptan, stickerID: "dil", caption: "Şaheser", assetName: "KaptanPose_dil"),
        SparkSticker(character: .kaptan, stickerID: "selam", caption: "Hazırlanıyorum", assetName: "KaptanPose_selam"),
        SparkSticker(character: .kaptan, stickerID: "kahkaha", caption: "Gölgem bile keyifte", assetName: "KaptanPose_kahkaha"),
        SparkSticker(character: .kaptan, stickerID: "bekle", caption: "Limandayım", assetName: "KaptanPose_bekle"),
        SparkSticker(character: .kaptan, stickerID: "kactim", caption: "Açıldım ben!", assetName: "KaptanPose_kactim"),
    ]

    public static let yankiAll: [SparkSticker] = [
        SparkSticker(character: .yanki, stickerID: "yanki", caption: "Suda yankı...", assetName: "YankiPose_yanki"),
        SparkSticker(character: .yanki, stickerID: "kedi", caption: "Miyav?", assetName: "YankiPose_kedi"),
        SparkSticker(character: .yanki, stickerID: "selam", caption: "Selam", assetName: "YankiPose_selam"),
        SparkSticker(character: .yanki, stickerID: "dusun", caption: "Su kenarı", assetName: "YankiPose_dusun"),
        SparkSticker(character: .yanki, stickerID: "firca", caption: "Kedi bakışı", assetName: "YankiPose_firca"),
        SparkSticker(character: .yanki, stickerID: "cicek", caption: "Sana çiçek", assetName: "YankiPose_cicek"),
        SparkSticker(character: .yanki, stickerID: "gece", caption: "Miyav uykusu", assetName: "YankiPose_gece"),
        SparkSticker(character: .yanki, stickerID: "sakin", caption: "Akışına bırak", assetName: "YankiPose_sakin"),
        SparkSticker(character: .yanki, stickerID: "hayran", caption: "Miyav?", assetName: "YankiPose_hayran"),
        SparkSticker(character: .yanki, stickerID: "gorusuruz", caption: "Geriniyorum", assetName: "YankiPose_gorusuruz"),
    ]

    public static func all(for character: SparkCharacterID) -> [SparkSticker] {
        switch character {
        case .mistik: return mistikAll
        case .duman: return dumanAll
        case .pera: return peraAll
        case .kaptan: return kaptanAll
        case .yanki: return yankiAll
        case .lop: return lopAll
        case .minder: return minderAll
        case .sakal: return sakalAll
        }
    }

    public static func find(pack: String, id: String) -> SparkSticker? {
        guard let character = SparkCharacterID(rawValue: pack) else { return nil }
        return all(for: character).first(where: { $0.stickerID == id })
    }
}

public enum KODEStickerWire {
    private static let prefix = "[[kode:sticker:"
    private static let suffix = "]]"

    public static func encode(_ sticker: MistikSticker) -> String {
        encode(pack: MistikSticker.packID, id: sticker.id)
    }

    public static func encode(_ sticker: SparkSticker) -> String {
        encode(pack: sticker.packID, id: sticker.stickerID)
    }

    public static func encode(pack: String, id: String) -> String {
        "\(prefix)\(pack):\(id)\(suffix)"
    }

    public static func parse(_ text: String) -> MistikSticker? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(prefix), trimmed.hasSuffix(suffix) else { return nil }
        let inner = trimmed.dropFirst(prefix.count).dropLast(suffix.count)
        let parts = inner.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == Substring(MistikSticker.packID) else { return nil }
        return MistikSticker.find(id: String(parts[1]))
    }

    public static func parseAny(_ text: String) -> SparkSticker? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(prefix), trimmed.hasSuffix(suffix) else { return nil }
        let inner = trimmed.dropFirst(prefix.count).dropLast(suffix.count)
        let parts = inner.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        return SparkSticker.find(pack: String(parts[0]), id: String(parts[1]))
    }

    public static func previewText(for text: String) -> String? {
        guard let sticker = parseAny(text) else { return nil }
        return "\(sticker.character.displayName) · \(sticker.caption)"
    }

    public static func canSend(pack: String, ownedItems: Set<String>) -> Bool {
        guard let character = SparkCharacterID(rawValue: pack), SparkRelease.isEnabled(character) else { return false }
        return ownedItems.contains(character.storeItemID)
    }
}

/// Exclusive circular avatar frames included with Sparkle Mıstık (kept for backward compatibility).
public enum MistikFrameStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case prismatic = "mistik_orbit"
    case aurora = "mistik_aurora"
    case starlight = "mistik_starlight"
    case neonRose = "mistik_rose"
    case nebula = "mistik_nebula"
    case solarFlare = "mistik_solar"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .prismatic: return "Prizma Yörünge"
        case .aurora: return "Gece Aurora"
        case .starlight: return "Yıldız Tozu"
        case .neonRose: return "Neon Pembe"
        case .nebula: return "Kozmik Nebula"
        case .solarFlare: return "Güneş Tacı"
        }
    }

    public var subtitle: String {
        switch self {
        case .prismatic: return "Gökkuşağı prizma halkası ve dönen kıvılcımlar"
        case .aurora: return "KODE Gece zümrüt-nane aurora ışıltısı"
        case .starlight: return "Altın ve kehribar yıldız tozu çerçevesi"
        case .neonRose: return "Pembe-mor elektrikli çift halka"
        case .nebula: return "Çift katmanlı turkuaz-eflatun nebula halkası ve yörüngeli yıldızlar"
        case .solarFlare: return "Altın-mercan korona taç halkası ve kıvılcım parıltıları"
        }
    }

    public static func resolved(_ raw: String?) -> MistikFrameStyle {
        guard let raw, let match = MistikFrameStyle(rawValue: raw) else { return .prismatic }
        return match
    }
}

/// All 18 exclusive circular avatar frames across the 3 Spark characters (6 per character).
public enum SparkFrameStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    // Sparkle Mıstık (6)
    case mistikPrismatic = "mistik_orbit"
    case mistikAurora = "mistik_aurora"
    case mistikStarlight = "mistik_starlight"
    case mistikNeonRose = "mistik_rose"
    case mistikNebula = "mistik_nebula"
    case mistikSolarFlare = "mistik_solar"

    // Kibritçi Duman (6)
    case dumanEmber = "duman_ember"
    case dumanSmoke = "duman_smoke"
    case dumanLime = "duman_lime"
    case dumanVelvet = "duman_velvet"
    case dumanInferno = "duman_inferno"
    case dumanCabaretGold = "duman_cabaret_gold"

    // Tersyüz Pera (6)
    case peraRibbon = "pera_ribbon"
    case peraMirror = "pera_mirror"
    case peraPorcelain = "pera_porcelain"
    case peraPrism = "pera_prism"
    case peraTwinEclipse = "pera_eclipse"
    case peraMusicBox = "pera_musicbox"

    // Kaptan Tuş — Nadir (6)
    case kaptanPaperGold = "kaptan_paper_gold"
    case kaptanPianoKeys = "kaptan_piano_keys"
    case kaptanFloatingHands = "kaptan_hands"
    case kaptanTurquoiseTide = "kaptan_tide"
    case kaptanOrigamiCrown = "kaptan_origami"
    case kaptanMaestro = "kaptan_maestro"

    // Mavi Yankı — Nadir (6)
    case yankiWaterMirror = "yanki_mirror"
    case yankiBrushStroke = "yanki_brush"
    case yankiBlackCat = "yanki_cat"
    case yankiCrimsonPetals = "yanki_petals"
    case yankiSpiralTide = "yanki_spiral"
    case yankiMidnightInk = "yanki_ink"

    // ÖZEL (3'er)
    case lopTentacle = "lop_tentacle"
    case lopBubble = "lop_bubble"
    case lopZigzag = "lop_zigzag"
    case minderLips = "minder_lips"
    case minderKnit = "minder_knit"
    case minderInk = "minder_ink"
    case sakalMandarin = "sakal_mandarin"
    case sakalCoffee = "sakal_coffee"
    case sakalBeard = "sakal_beard"

    public var id: String { rawValue }

    public var character: SparkCharacterID {
        switch self {
        case .mistikPrismatic, .mistikAurora, .mistikStarlight, .mistikNeonRose, .mistikNebula, .mistikSolarFlare:
            return .mistik
        case .dumanEmber, .dumanSmoke, .dumanLime, .dumanVelvet, .dumanInferno, .dumanCabaretGold:
            return .duman
        case .peraRibbon, .peraMirror, .peraPorcelain, .peraPrism, .peraTwinEclipse, .peraMusicBox:
            return .pera
        case .kaptanPaperGold, .kaptanPianoKeys, .kaptanFloatingHands, .kaptanTurquoiseTide, .kaptanOrigamiCrown, .kaptanMaestro:
            return .kaptan
        case .yankiWaterMirror, .yankiBrushStroke, .yankiBlackCat, .yankiCrimsonPetals, .yankiSpiralTide, .yankiMidnightInk:
            return .yanki
        case .lopTentacle, .lopBubble, .lopZigzag: return .lop
        case .minderLips, .minderKnit, .minderInk: return .minder
        case .sakalMandarin, .sakalCoffee, .sakalBeard: return .sakal
        }
    }

    public var title: String {
        switch self {
        case .mistikPrismatic: return "Prizma Yörünge"
        case .mistikAurora: return "Gece Aurora"
        case .mistikStarlight: return "Yıldız Tozu"
        case .mistikNeonRose: return "Neon Pembe"
        case .mistikNebula: return "Kozmik Nebula"
        case .mistikSolarFlare: return "Güneş Tacı"
        case .dumanEmber: return "Kibrit Alevi"
        case .dumanSmoke: return "Mor Duman"
        case .dumanLime: return "Asit Kıvılcım"
        case .dumanVelvet: return "Bordo Kadife"
        case .dumanInferno: return "Kor Çemberi"
        case .dumanCabaretGold: return "Sahne Işığı"
        case .peraRibbon: return "Kızıl Kurdele"
        case .peraMirror: return "Tersyüz Ayna"
        case .peraPorcelain: return "Porselen İnci"
        case .peraPrism: return "Şeker Rüyası"
        case .peraTwinEclipse: return "İkiz Tutulma"
        case .peraMusicBox: return "Müzik Kutusu"
        case .kaptanPaperGold: return "Kâğıt Altın"
        case .kaptanPianoKeys: return "Piyano Tuşları"
        case .kaptanFloatingHands: return "Uçan Eller"
        case .kaptanTurquoiseTide: return "Turkuaz Gelgit"
        case .kaptanOrigamiCrown: return "Origami Taç"
        case .kaptanMaestro: return "Çılgın Maestro"
        case .yankiWaterMirror: return "Su Aynası"
        case .yankiBrushStroke: return "Mavi Fırça"
        case .yankiBlackCat: return "Siyah Kedi"
        case .yankiCrimsonPetals: return "Kızıl Yapraklar"
        case .yankiSpiralTide: return "Spiral Yankı"
        case .yankiMidnightInk: return "Gece Mürekkebi"
        case .lopTentacle: return "Dokunaç Halkası"
        case .lopBubble: return "Kabarcık Akını"
        case .lopZigzag: return "Zikzak Göz"
        case .minderLips: return "Ördek Dudak"
        case .minderKnit: return "Örgü Kazak"
        case .minderInk: return "Mürekkep Çizgi"
        case .sakalMandarin: return "Mandalina Dilimi"
        case .sakalCoffee: return "Kahve Köpüğü"
        case .sakalBeard: return "Sakal Örgüsü"
        }
    }

    public var subtitle: String {
        switch self {
        case .mistikPrismatic: return "Gökkuşağı prizma halkası ve dönen kıvılcımlar"
        case .mistikAurora: return "KODE Gece zümrüt-nane aurora ışıltısı"
        case .mistikStarlight: return "Altın ve kehribar yıldız tozu çerçevesi"
        case .mistikNeonRose: return "Pembe-mor elektrikli çift halka"
        case .mistikNebula: return "Çift katmanlı turkuaz-eflatun nebula halkası ve yörüngeli yıldızlar"
        case .mistikSolarFlare: return "Altın-mercan korona taç halkası ve kıvılcım parıltıları"
        case .dumanEmber: return "Dans eden kehribar alev halkası ve kibrit kıvılcımları"
        case .dumanSmoke: return "Mor-turkuaz süzülen duman halkası ve çift sis izi"
        case .dumanLime: return "Neon lime ve bordo gece kabaresi çift elektrik halkası"
        case .dumanVelvet: return "Altın düğmeli bordo kadife ve hardal sahne ışıltısı"
        case .dumanInferno: return "Çift katmanlı kor alev halkası, dönen köz kıvılcımları ve sıcak hale"
        case .dumanCabaretGold: return "Altın kabare ampulleri, bordo kadife ve mor sahne sis halkası"
        case .peraRibbon: return "Kızıl saten kurdele, fiyonk ve pamuk şeker pembe halka"
        case .peraMirror: return "Gök mavisi ve kehribar çift göz ayna halkası"
        case .peraPorcelain: return "Porselen krem ve pembe altın inci taç çerçeve"
        case .peraPrism: return "Pembe, fuşya ve su yeşili sürreal sarkaç halkası"
        case .peraTwinEclipse: return "Gündüz-gece tersyüz yarım ay halkası ve ikiz yıldız yörüngesi"
        case .peraMusicBox: return "Pembe altın kurma çentikleri, inci halka ve kızıl kurdele fiyongu"
        case .kaptanPaperGold: return "Altın origami kayık kıvrımları, turkuaz su halkası ve yörüngeli notalar"
        case .kaptanPianoKeys: return "Siyah-beyaz piyano tuş çemberi ve vuran altın ritim dalgaları"
        case .kaptanFloatingHands: return "Çift katmanlı zümrüt-altın halka ve etrafında dönen ritim kıvılcımları"
        case .kaptanTurquoiseTide: return "Sıçrayan turkuaz dalga halkası ve mercan köpük parıltıları"
        case .kaptanOrigamiCrown: return "Katlı altın karton prizma halka ve parlayan zümrüt ışıltı"
        case .kaptanMaestro: return "Bordo kravat, altın nota yayları ve çift dönen sahne halkası"
        case .yankiWaterMirror: return "Sürekli dalgalanan kobalt su halkası ve yansıyan ışık halkaları"
        case .yankiBrushStroke: return "Pembe ve kobalt kuru fırça darbeleriyle dokulu sanatçı çerçevesi"
        case .yankiBlackCat: return "Gece siyahı kadife halka ve parlayan altın kedi gözü kıvılcımları"
        case .yankiCrimsonPetals: return "Süzülen kırmızı çiçek yaprakları ve pembe mürekkep haleli çerçeve"
        case .yankiSpiralTide: return "Spiral kolye enerjisiyle dönen çift katmanlı gümüş-kobalt halka"
        case .yankiMidnightInk: return "Derin gece çini mavisi, gül pembe sızıntı ve su damlası halkası"
        case .lopTentacle: return "Dönen turkuaz-mor halka ve salınan dört dokunaç"
        case .lopBubble: return "Noktalı su halkası ve etrafında dönen kabarcıklar"
        case .lopZigzag: return "Pastel zikzak halka ve göz kırpan taç göz"
        case .minderLips: return "Parlak kırmızı dudak halkası ve kıpırdayan dudak arması"
        case .minderKnit: return "Hardal örgü halka, kırmızı kenarlar ve dönen düğmeler"
        case .minderInk: return "El çizimi mürekkep halka, salınan saç telleri ve minik gözler"
        case .sakalMandarin: return "Dönen mandalina dilimleri ve yeşil yaprak tacı"
        case .sakalCoffee: return "Krem köpük dalgası, yükselen buhar ve dönen kahve çekirdekleri"
        case .sakalBeard: return "Mor-yeşil zemin üzerinde örgülü turuncu sakal dalgaları"
        }
    }

    public var asMistikStyle: MistikFrameStyle {
        MistikFrameStyle.resolved(rawValue)
    }

    public static func styles(for character: SparkCharacterID) -> [SparkFrameStyle] {
        allCases.filter { $0.character == character }
    }

    public static func resolved(_ raw: String?, for character: SparkCharacterID) -> SparkFrameStyle {
        if let raw, let match = SparkFrameStyle(rawValue: raw), match.character == character {
            return match
        }
        return character.defaultFrameStyle
    }
}

/// Exclusive Alan invitation card designs included with Sparkle Mıstık (kept for backward compatibility).
public enum MistikInviteCardStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case classic = "classic"
    case prism = "mistik_prism"
    case aurora = "mistik_aurora"
    case stardust = "mistik_stardust"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .classic: return "Klasik"
        case .prism: return "Prizma Işıltı"
        case .aurora: return "Gece Aurora"
        case .stardust: return "Yıldız Tozu"
        }
    }

    public var isPremium: Bool { self != .classic }

    public static func resolved(_ raw: String?) -> MistikInviteCardStyle {
        guard let raw, let match = MistikInviteCardStyle(rawValue: raw) else { return .classic }
        return match
    }

    public static func effectiveForSender(
        selected: String?,
        ownsMistik: Bool,
        alanUsesMistikAvatar: Bool
    ) -> MistikInviteCardStyle {
        guard ownsMistik else { return .classic }
        let chosen = resolved(selected)
        if chosen.isPremium { return chosen }
        return alanUsesMistikAvatar ? .prism : .classic
    }

    public static func resolvedForDisplay(cardStyle: String?, alanUsesMistikAvatar: Bool) -> MistikInviteCardStyle {
        if let cardStyle {
            let parsed = resolved(cardStyle)
            if parsed.isPremium { return parsed }
            if cardStyle == MistikInviteCardStyle.classic.rawValue {
                return alanUsesMistikAvatar ? .prism : .classic
            }
        }
        return alanUsesMistikAvatar ? .prism : .classic
    }
}

/// Unified Alan invitation card styles across all Spark characters (.classic + 3 per character).
public enum SparkInviteCardStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case classic = "classic"

    // Sparkle Mıstık
    case mistikPrism = "mistik_prism"
    case mistikAurora = "mistik_aurora"
    case mistikStardust = "mistik_stardust"

    // Kibritçi Duman
    case dumanEmber = "duman_ember"
    case dumanCabaret = "duman_cabaret"
    case dumanVelvet = "duman_velvet"

    // Tersyüz Pera
    case peraRibbon = "pera_ribbon"
    case peraMirror = "pera_mirror"
    case peraPorcelain = "pera_porcelain"

    // Kaptan Tuş — Nadir
    case kaptanOrigami = "kaptan_origami"
    case kaptanPiano = "kaptan_piano"
    case kaptanTide = "kaptan_tide"

    // Mavi Yankı — Nadir
    case yankiMirror = "yanki_mirror"
    case yankiCat = "yanki_cat"
    case yankiPetals = "yanki_petals"

    // ÖZEL
    case lopLagoon = "lop_lagoon"
    case lopTongue = "lop_tongue"
    case lopZigzag = "lop_zigzag"
    case minderCushion = "minder_cushion"
    case minderLips = "minder_lips"
    case minderDusk = "minder_dusk"
    case sakalGrove = "sakal_grove"
    case sakalCoffee = "sakal_coffee"
    case sakalPurple = "sakal_purple"

    public var id: String { rawValue }

    public var ownerCharacter: SparkCharacterID? {
        switch self {
        case .classic: return nil
        case .mistikPrism, .mistikAurora, .mistikStardust: return .mistik
        case .dumanEmber, .dumanCabaret, .dumanVelvet: return .duman
        case .peraRibbon, .peraMirror, .peraPorcelain: return .pera
        case .kaptanOrigami, .kaptanPiano, .kaptanTide: return .kaptan
        case .yankiMirror, .yankiCat, .yankiPetals: return .yanki
        case .lopLagoon, .lopTongue, .lopZigzag: return .lop
        case .minderCushion, .minderLips, .minderDusk: return .minder
        case .sakalGrove, .sakalCoffee, .sakalPurple: return .sakal
        }
    }

    public var isPremium: Bool { self != .classic }

    public var title: String {
        switch self {
        case .classic: return "Klasik"
        case .mistikPrism: return "Prizma Işıltı"
        case .mistikAurora: return "Gece Aurora"
        case .mistikStardust: return "Yıldız Tozu"
        case .dumanEmber: return "Alevli Kibrit"
        case .dumanCabaret: return "Gece Kabare"
        case .dumanVelvet: return "Mor Duman"
        case .peraRibbon: return "Kızıl Kurdele"
        case .peraMirror: return "Tersyüz Ayna"
        case .peraPorcelain: return "Porselen Rüya"
        case .kaptanOrigami: return "Kâğıt Kayık"
        case .kaptanPiano: return "Altın Piyano"
        case .kaptanTide: return "Turkuaz Liman"
        case .yankiMirror: return "Su Aynası"
        case .yankiCat: return "Siyah Kedi"
        case .yankiPetals: return "Kızıl Yaprak"
        case .lopLagoon: return "Mercan Lagünü"
        case .lopTongue: return "Mor Dil"
        case .lopZigzag: return "Zikzak Göz"
        case .minderCushion: return "Sarı Minder"
        case .minderLips: return "Ördek Dudak"
        case .minderDusk: return "Akşam Işığı"
        case .sakalGrove: return "Mandalina Bahçesi"
        case .sakalCoffee: return "Kahve Molası"
        case .sakalPurple: return "Mor Mandalina"
        }
    }

    public var badgeLabel: String {
        ownerCharacter?.displayName ?? "Alan Daveti"
    }

    public static func styles(for character: SparkCharacterID) -> [SparkInviteCardStyle] {
        [.classic] + allCases.filter { $0.ownerCharacter == character }
    }

    public static func resolved(_ raw: String?) -> SparkInviteCardStyle {
        guard let raw, let match = SparkInviteCardStyle(rawValue: raw) else { return .classic }
        return match
    }

    /// Only owners of a card's Spark character can send that premium invite card.
    public static func effectiveForSender(
        selected: String?,
        ownedItems: Set<String>,
        alanCharacter: SparkCharacterID?
    ) -> SparkInviteCardStyle {
        let chosen = resolved(selected)
        if let owner = chosen.ownerCharacter, ownedItems.contains(owner.storeItemID) {
            return chosen
        }
        if let alanCharacter, ownedItems.contains(alanCharacter.storeItemID) {
            return alanCharacter.defaultInviteCardStyle
        }
        return .classic
    }

    /// Resolves the card style to render for an Alan invite or shared Alan link card.
    public static func resolvedForDisplay(
        cardStyle: String?,
        alanCharacter: SparkCharacterID?
    ) -> SparkInviteCardStyle {
        if let cardStyle {
            let parsed = resolved(cardStyle)
            if parsed.isPremium {
                if let owner = parsed.ownerCharacter, !SparkRelease.isEnabled(owner) {
                    return alanCharacter?.defaultInviteCardStyle ?? .classic
                }
                return parsed
            }
            if cardStyle == SparkInviteCardStyle.classic.rawValue {
                return alanCharacter?.defaultInviteCardStyle ?? .classic
            }
        }
        return alanCharacter?.defaultInviteCardStyle ?? .classic
    }
}

/// Exclusive character-specific profile cover art included in each Spark character bundle.
/// Active only for users whose current profile avatar is an owned Spark character.
public enum SparkProfileCoverStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case mistikCosmos = "mistik_cosmos"
    case dumanCabaret = "duman_cabaret"
    case peraMirror = "pera_mirror"
    case kaptanHarbor = "kaptan_harbor"
    case yankiMirror = "yanki_mirror"
    case lopLagoon = "lop_lagoon"
    case minderDusk = "minder_dusk"
    case sakalGrove = "sakal_grove"

    public var id: String { rawValue }

    public var character: SparkCharacterID {
        switch self {
        case .mistikCosmos: return .mistik
        case .dumanCabaret: return .duman
        case .peraMirror: return .pera
        case .kaptanHarbor: return .kaptan
        case .yankiMirror: return .yanki
        case .lopLagoon: return .lop
        case .minderDusk: return .minder
        case .sakalGrove: return .sakal
        }
    }

    public var title: String {
        switch self {
        case .mistikCosmos: return "Kozmik Gece"
        case .dumanCabaret: return "Gece Kabaresi"
        case .peraMirror: return "Ayna Rüyası"
        case .kaptanHarbor: return "Kâğıt Liman"
        case .yankiMirror: return "Mavi Su Aynası"
        case .lopLagoon: return "Mercan Lagünü"
        case .minderDusk: return "Akşam Minderi"
        case .sakalGrove: return "Mandalina Bahçesi"
        }
    }

    public var subtitle: String {
        switch self {
        case .mistikCosmos: return "Turkuaz aurora, turuncu nebula ve yıldız kıvılcımları"
        case .dumanCabaret: return "Bordo kadife sahne, kibrit alevi ve yükselen mor duman"
        case .peraMirror: return "Kızıl saten kurdele, pembe bulutlar ve porselen yıldızlar"
        case .kaptanHarbor: return "Altın piyano ufku, kâğıt kayık ve turkuaz dalgalar"
        case .yankiMirror: return "Kobalt-pembe fırça darbeleri, su yansıması ve kızıl yapraklar"
        case .lopLagoon: return "Işıldayan mercanlar, yükselen kabarcıklar ve su altı ışıkları"
        case .minderDusk: return "Hardal duvarlar, sıcak lamba ışığı ve gün batımı"
        case .sakalGrove: return "Altın saat, mandalina ağaçları ve tüten kahve"
        }
    }

    public var assetName: String {
        switch self {
        case .mistikCosmos: return "MistikProfileCover"
        case .dumanCabaret: return "DumanProfileCover"
        case .peraMirror: return "PeraProfileCover"
        case .kaptanHarbor: return "KaptanProfileCover"
        case .yankiMirror: return "YankiProfileCover"
        case .lopLagoon: return "LopProfileCover"
        case .minderDusk: return "MinderProfileCover"
        case .sakalGrove: return "SakalProfileCover"
        }
    }

    public static func style(for character: SparkCharacterID) -> SparkProfileCoverStyle {
        character.defaultProfileCoverStyle
    }

    public static func resolved(_ raw: String?) -> SparkProfileCoverStyle? {
        guard let raw else { return nil }
        return SparkProfileCoverStyle(rawValue: raw)
    }

    /// Resolves the active profile cover for the local user.
    /// Non-Spark avatar users and users who disabled their cover always receive `nil`.
    public static func effectiveForOwner(
        selected: String?,
        enabled: Bool,
        activeCharacter: SparkCharacterID?,
        ownedItems: Set<String>
    ) -> SparkProfileCoverStyle? {
        guard enabled,
              let activeCharacter,
              ownedItems.contains(activeCharacter.storeItemID) else {
            return nil
        }
        if let chosen = resolved(selected), ownedItems.contains(chosen.character.storeItemID) {
            return chosen
        }
        return activeCharacter.defaultProfileCoverStyle
    }

    /// Resolves the profile cover to show for a peer contact.
    /// Non-Spark contacts or contacts who explicitly turned off their cover receive `nil`.
    public static func resolvedForPeer(
        selected: String?,
        enabled: Bool?,
        peerCharacter: SparkCharacterID?
    ) -> SparkProfileCoverStyle? {
        guard let peerCharacter else { return nil }
        if enabled == false { return nil }
        if let chosen = resolved(selected) {
            return chosen
        }
        return peerCharacter.defaultProfileCoverStyle
    }
}


/// Exclusive character-specific call screen animation + settled wallpaper included in each Spark bundle.
/// Users who own multiple Spark characters can freely pick any owned character's call screen in Stüdyom.
public enum SparkCallWallpaperStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case mistikCosmos = "mistik_call_cosmos"
    case dumanCabaret = "duman_call_cabaret"
    case peraMirror = "pera_call_mirror"
    case kaptanHarbor = "kaptan_call_harbor"
    case yankiMirror = "yanki_call_mirror"
    case lopLagoon = "lop_call_lagoon"
    case minderDusk = "minder_call_dusk"
    case sakalGrove = "sakal_call_grove"

    public var id: String { rawValue }

    public var character: SparkCharacterID {
        switch self {
        case .mistikCosmos: return .mistik
        case .dumanCabaret: return .duman
        case .peraMirror: return .pera
        case .kaptanHarbor: return .kaptan
        case .yankiMirror: return .yanki
        case .lopLagoon: return .lop
        case .minderDusk: return .minder
        case .sakalGrove: return .sakal
        }
    }

    public var title: String {
        switch self {
        case .mistikCosmos: return "Kozmik Prizma"
        case .dumanCabaret: return "Kabare Dumanı"
        case .peraMirror: return "Kurdele Rüyası"
        case .kaptanHarbor: return "Kâğıt Liman"
        case .yankiMirror: return "Mavi Su Aynası"
        case .lopLagoon: return "Mercan Lagünü"
        case .minderDusk: return "Akşam Minderi"
        case .sakalGrove: return "Mandalina Bahçesi"
        }
    }

    public var subtitle: String {
        switch self {
        case .mistikCosmos: return "Kuzey ışıkları ve yıldız tozu arama duvar kâğıdı"
        case .dumanCabaret: return "Kadife perde, kibrit koru ve mor duman duvar kâğıdı"
        case .peraMirror: return "Kızıl saten kurdele, pembe bulutlar ve yıldızlar"
        case .kaptanHarbor: return "Kâğıt kayık, altın piyano ve turkuaz dalgalı arama duvar kâğıdı"
        case .yankiMirror: return "Su yansıması, siyah kedi ve kızıl yapraklı arama duvar kâğıdı"
        case .lopLagoon: return "Işıldayan mercanlar ve kabarcıklarla su altı arama duvar kâğıdı"
        case .minderDusk: return "Sıcak lamba ışıklı retro oturma odası arama duvar kâğıdı"
        case .sakalGrove: return "Altın saatli mandalina bahçesi arama duvar kâğıdı"
        }
    }

    public var assetName: String {
        switch self {
        case .mistikCosmos: return "MistikCallWallpaper"
        case .dumanCabaret: return "DumanCallWallpaper"
        case .peraMirror: return "PeraCallWallpaper"
        case .kaptanHarbor: return "KaptanCallWallpaper"
        case .yankiMirror: return "YankiCallWallpaper"
        case .lopLagoon: return "LopCallWallpaper"
        case .minderDusk: return "MinderCallWallpaper"
        case .sakalGrove: return "SakalCallWallpaper"
        }
    }

    public static func style(for character: SparkCharacterID) -> SparkCallWallpaperStyle {
        character.defaultCallWallpaperStyle
    }

    public static func resolved(_ raw: String?) -> SparkCallWallpaperStyle? {
        guard let raw else { return nil }
        return SparkCallWallpaperStyle(rawValue: raw)
    }

    /// Resolves the local user's chosen call screen theme/wallpaper.
    /// Allows choosing any owned Spark character's call screen in Stüdyom.
    public static func effectiveForOwner(
        selected: String?,
        enabled: Bool,
        activeCharacter: SparkCharacterID?,
        ownedItems: Set<String>
    ) -> SparkCallWallpaperStyle? {
        guard enabled else { return nil }
        if let chosen = resolved(selected), ownedItems.contains(chosen.character.storeItemID) {
            return chosen
        }
        if let activeCharacter, ownedItems.contains(activeCharacter.storeItemID) {
            return activeCharacter.defaultCallWallpaperStyle
        }
        return nil
    }

    /// Resolves the call screen theme/wallpaper that the remote peer selected for their calls.
    /// Shown to the local user both when calling that peer and when receiving a call from them.
    public static func resolvedForPeer(
        selected: String?,
        enabled: Bool?,
        peerCharacter: SparkCharacterID?
    ) -> SparkCallWallpaperStyle? {
        if enabled == false { return nil }
        if let chosen = resolved(selected) {
            return chosen
        }
        return peerCharacter?.defaultCallWallpaperStyle
    }
}
