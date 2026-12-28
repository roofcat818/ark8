import Foundation

/// Purchasable animated Spark character bundles in KODE.
public enum SparkCharacterID: String, CaseIterable, Codable, Identifiable, Sendable {
    case mistik = "mistik"
    case duman = "duman"
    case pera = "pera"

    public var id: String { rawValue }

    public var storeItemID: String {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikAvatarItemID
        case .duman: return SparkStoreCatalog.dumanAvatarItemID
        case .pera: return SparkStoreCatalog.peraAvatarItemID
        }
    }

    public var displayName: String {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikCharacterName
        case .duman: return SparkStoreCatalog.dumanCharacterName
        case .pera: return SparkStoreCatalog.peraCharacterName
        }
    }

    public var tagline: String {
        switch self {
        case .mistik: return "Işıltılı prizma enerjisi ve hareketli kıvılcım"
        case .duman: return "Gece kabaresi, alevli kibrit ve yükselen mor duman"
        case .pera: return "Çift yüzlü sürreal oyuncak bebek, kurdele ve ayna büyüsü"
        }
    }

    public var alanIconStyle: String { rawValue }

    public var alanEmblemTitle: String {
        switch self {
        case .mistik: return "Kozmik Arma"
        case .duman: return "Alev Arması"
        case .pera: return "Porselen Ayna"
        }
    }

    public var bundleDetail: String {
        switch self {
        case .mistik:
            return "Büyük hareketli profil avatarı, özel profil kapağı (Kozmik Gece), ek özel hareketli Alan avatarı (Kozmik Arma), 6 özel çerçeve, 3 özel davet kartı, özel titreşim animasyonu, 10 çıkartma, hareketli arama ekranı + sabit arama duvar kâğıdı ve zil sesi"
        case .duman:
            return "Büyük alevli-dumanlı profil avatarı, özel profil kapağı (Gece Kabaresi), ek özel hareketli Alan avatarı (Alev Arması), 6 özel çerçeve, 3 kabare davet kartı, kibrit-duman titreşim animasyonu, 10 özgün çıkartma, hareketli arama sahnesi + sabit kabare duvar kâğıdı ve caz zil sesi"
        case .pera:
            return "Büyük çift yüz animasyonlu profil avatarı, özel profil kapağı (Ayna Rüyası), ek özel hareketli Alan avatarı (Porselen Ayna), 6 özel çerçeve, 3 kurdele davet kartı, tersyüz ayna titreşim animasyonu, 10 özgün çıkartma, hareketli salıncak sahnesi + sabit kurdele duvar kâğıdı ve müzik kutusu zil sesi"
        }
    }

    public var defaultCallWallpaperStyle: SparkCallWallpaperStyle {
        switch self {
        case .mistik: return .mistikCosmos
        case .duman: return .dumanCabaret
        case .pera: return .peraMirror
        }
    }

    public var defaultProfileCoverStyle: SparkProfileCoverStyle {
        switch self {
        case .mistik: return .mistikCosmos
        case .duman: return .dumanCabaret
        case .pera: return .peraMirror
        }
    }

    public var price: Int {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikAvatarPrice
        case .duman: return SparkStoreCatalog.dumanAvatarPrice
        case .pera: return SparkStoreCatalog.peraAvatarPrice
        }
    }

    public var finalPrice: Int {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikAvatarFinalPrice
        case .duman: return SparkStoreCatalog.dumanAvatarFinalPrice
        case .pera: return SparkStoreCatalog.peraAvatarFinalPrice
        }
    }

    public var avatarPresetRaw: String { rawValue }

    public var defaultFrameStyle: SparkFrameStyle {
        switch self {
        case .mistik: return .mistikPrismatic
        case .duman: return .dumanEmber
        case .pera: return .peraRibbon
        }
    }

    public var defaultInviteCardStyle: SparkInviteCardStyle {
        switch self {
        case .mistik: return .mistikPrism
        case .duman: return .dumanEmber
        case .pera: return .peraRibbon
        }
    }

    public var ringtoneFilename: String {
        switch self {
        case .mistik: return "mistik-ringtone.caf"
        case .duman: return "duman-ringtone.caf"
        case .pera: return "pera-ringtone.caf"
        }
    }

    public var effectSoundResource: String {
        switch self {
        case .mistik: return "fx-mistik"
        case .duman: return "fx-duman"
        case .pera: return "fx-pera"
        }
    }

    public var nudgeSoundResource: String {
        switch self {
        case .mistik: return "fx-mistik-nudge"
        case .duman: return "fx-duman-nudge"
        case .pera: return "fx-pera-nudge"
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

    public static let mistikCharacterName = "Sparkle Mıstık"
    public static let dumanCharacterName = "Kibritçi Duman"
    public static let peraCharacterName = "Tersyüz Pera"

    public static let sparkAvatarFinalPrice = 50
    public static let sparkAvatarTestPrice = 1
    /// Active price. Test builds spend 1 Spark; the shipping price is 50.
    public static let sparkAvatarPrice = sparkAvatarTestPrice

    public static let mistikAvatarFinalPrice = 50
    public static let mistikAvatarTestPrice = 1
    /// Active price for Mıstık bundle. Test builds spend 1 Spark; shipping price is 50.
    public static let mistikAvatarPrice = mistikAvatarTestPrice

    public static let dumanAvatarFinalPrice = 50
    public static let dumanAvatarTestPrice = 1
    /// Active price for Kibritçi Duman bundle. Test builds spend 1 Spark; shipping price is 50.
    public static let dumanAvatarPrice = dumanAvatarTestPrice

    public static let peraAvatarFinalPrice = 50
    public static let peraAvatarTestPrice = 1
    /// Active price for Tersyüz Pera bundle. Test builds spend 1 Spark; shipping price is 50.
    public static let peraAvatarPrice = peraAvatarTestPrice

    public static func requiredItemID(forAvatarPreset raw: String) -> String? {
        switch raw {
        case "spark": return sparkAvatarItemID
        case "mistik": return mistikAvatarItemID
        case "duman": return dumanAvatarItemID
        case "pera": return peraAvatarItemID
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
        SparkCharacterID.from(presetRaw: raw)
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

    public static func all(for character: SparkCharacterID) -> [SparkSticker] {
        switch character {
        case .mistik: return mistikAll
        case .duman: return dumanAll
        case .pera: return peraAll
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
        guard let character = SparkCharacterID(rawValue: pack) else { return false }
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

    public var id: String { rawValue }

    public var character: SparkCharacterID {
        switch self {
        case .mistikPrismatic, .mistikAurora, .mistikStarlight, .mistikNeonRose, .mistikNebula, .mistikSolarFlare:
            return .mistik
        case .dumanEmber, .dumanSmoke, .dumanLime, .dumanVelvet, .dumanInferno, .dumanCabaretGold:
            return .duman
        case .peraRibbon, .peraMirror, .peraPorcelain, .peraPrism, .peraTwinEclipse, .peraMusicBox:
            return .pera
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

    public var id: String { rawValue }

    public var ownerCharacter: SparkCharacterID? {
        switch self {
        case .classic: return nil
        case .mistikPrism, .mistikAurora, .mistikStardust: return .mistik
        case .dumanEmber, .dumanCabaret, .dumanVelvet: return .duman
        case .peraRibbon, .peraMirror, .peraPorcelain: return .pera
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
            if parsed.isPremium { return parsed }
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

    public var id: String { rawValue }

    public var character: SparkCharacterID {
        switch self {
        case .mistikCosmos: return .mistik
        case .dumanCabaret: return .duman
        case .peraMirror: return .pera
        }
    }

    public var title: String {
        switch self {
        case .mistikCosmos: return "Kozmik Gece"
        case .dumanCabaret: return "Gece Kabaresi"
        case .peraMirror: return "Ayna Rüyası"
        }
    }

    public var subtitle: String {
        switch self {
        case .mistikCosmos: return "Turkuaz aurora, turuncu nebula ve yıldız kıvılcımları"
        case .dumanCabaret: return "Bordo kadife sahne, kibrit alevi ve yükselen mor duman"
        case .peraMirror: return "Kızıl saten kurdele, pembe bulutlar ve porselen yıldızlar"
        }
    }

    public var assetName: String {
        switch self {
        case .mistikCosmos: return "MistikProfileCover"
        case .dumanCabaret: return "DumanProfileCover"
        case .peraMirror: return "PeraProfileCover"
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

    public var id: String { rawValue }

    public var character: SparkCharacterID {
        switch self {
        case .mistikCosmos: return .mistik
        case .dumanCabaret: return .duman
        case .peraMirror: return .pera
        }
    }

    public var title: String {
        switch self {
        case .mistikCosmos: return "Kozmik Prizma"
        case .dumanCabaret: return "Kabare Dumanı"
        case .peraMirror: return "Kurdele Rüyası"
        }
    }

    public var subtitle: String {
        switch self {
        case .mistikCosmos: return "Kuzey ışıkları ve yıldız tozu arama duvar kâğıdı"
        case .dumanCabaret: return "Kadife perde, kibrit koru ve mor duman duvar kâğıdı"
        case .peraMirror: return "Kızıl saten kurdele, pembe bulutlar ve yıldızlar"
        }
    }

    public var assetName: String {
        switch self {
        case .mistikCosmos: return "MistikCallWallpaper"
        case .dumanCabaret: return "DumanCallWallpaper"
        case .peraMirror: return "PeraCallWallpaper"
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
