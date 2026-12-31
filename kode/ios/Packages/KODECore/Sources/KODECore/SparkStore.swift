import Foundation

/// Catalog and ownership rules for Spark avatar packs.
/// Unknown owned item ids stay outside the live catalog and must be ignored by callers.
public enum SparkRelease {
    public static func isRemovedItem(_ itemID: String) -> Bool {
        !SparkStoreCatalog.isLiveItem(itemID)
    }

    public static func isEnabled(_ character: SparkCharacterID) -> Bool {
        _ = character
        return true
    }
}

/// Purchasable animated Spark character bundles in KODE.
public enum SparkCharacterID: String, CaseIterable, Codable, Identifiable, Sendable {
    case mistik = "mistik"
    case duman = "duman"
    case pera = "pera"
    case kaptan = "kaptan"
    case lop = "lop"
    case minder = "minder"
    case sakal = "sakal"

    public var id: String { rawValue }

    public var isRare: Bool {
        self == .kaptan
    }

    public var isOzel: Bool {
        switch self {
        case .lop, .minder, .sakal: return true
        case .mistik, .duman, .pera, .kaptan: return false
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
        allCases.filter(\.isRare)
    }

    public static var standardCases: [SparkCharacterID] {
        allCases.filter { !$0.isRare && !$0.isOzel }
    }

    public static var availableCases: [SparkCharacterID] {
        allCases
    }

    public var storeItemID: String {
        switch self {
        case .mistik: return SparkStoreCatalog.mistikAvatarItemID
        case .duman: return SparkStoreCatalog.dumanAvatarItemID
        case .pera: return SparkStoreCatalog.peraAvatarItemID
        case .kaptan: return SparkStoreCatalog.kaptanAvatarItemID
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
        case .lop: return "Turkuaz dokunaçlar, zikzak göz ve bitmeyen mor dil"
        case .minder: return "Kocaman ördek dudaklar, sarı kazak ve yumuşacık minder"
        case .sakal: return "Turuncu sakal, sıcak kahve ve havada dönen mandalina"
        }
    }

    public var bundleDetail: String {
        let poses = SparkProfilePose.all(for: self)
        let poseText = poses.count >= 2
            ? "2 animasyonlu profil pozu"
            : "1 mevcut animasyonlu profil pozu (ikinci poz sonra gelecek)"
        let covers = SparkProfileCoverStyle.covers(for: self)
        let coverText: String
        if self == .kaptan {
            coverText = "1 kalıcı animasyonlu profil kapağı"
        } else if covers.count >= 2 {
            coverText = "2 animasyonlu profil kapağı"
        } else {
            coverText = "2 animasyonlu profil kapağı (şimdilik 1 geçici kapak)"
        }
        let frameCount = SparkFrameStyle.styles(for: self).count
        return "10 çıkartma, \(poseText), seviye rozetli \(frameCount) çerçeve, \(coverText) ve Lightning animasyonu"
    }

    public var defaultProfileCoverStyle: SparkProfileCoverStyle {
        switch self {
        case .mistik: return .mistikCosmos
        case .duman: return .dumanCabaret
        case .pera: return .peraMirror
        case .kaptan: return .kaptanHarbor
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
        case .kaptan: return .kaptanPaperGoldYeni
        case .lop: return .lopTentacle
        case .minder: return .minderLips
        case .sakal: return .sakalMandarin
        }
    }

    public var effectSoundResource: String {
        switch self {
        case .mistik: return "fx-mistik"
        case .duman: return "fx-duman"
        case .pera: return "fx-pera"
        case .kaptan: return "fx-kaptan"
        case .lop: return "fx-lop"
        case .minder: return "fx-minder"
        case .sakal: return "fx-sakal"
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
        if let character = SparkCharacterID(rawValue: raw) { return character }
        return SparkFrameStyle(rawValue: raw)?.character
    }
}

public enum SparkStoreCatalog {
    public static let sparkAvatarItemID = "spark_avatar"
    public static let mistikAvatarItemID = "spark_avatar_mistik"
    public static let dumanAvatarItemID = "spark_avatar_duman"
    public static let peraAvatarItemID = "spark_avatar_pera"
    public static let kaptanAvatarItemID = "spark_avatar_kaptan"
    public static let lopAvatarItemID = "spark_avatar_lop"
    public static let minderAvatarItemID = "spark_avatar_minder"
    public static let sakalAvatarItemID = "spark_avatar_sakal"

    public static let mistikCharacterName = "Sparkle Mıstık"
    public static let dumanCharacterName = "Kibritçi Duman"
    public static let peraCharacterName = "Tersyüz Pera"
    public static let kaptanCharacterName = "Kaptan Tuş"
    public static let lopCharacterName = "Dilbaz Löp"
    public static let minderCharacterName = "Çorapzade"
    public static let sakalCharacterName = "Keyifçi Sakal"

    public static let sparkAvatarFinalPrice = 50
    public static let sparkAvatarTestPrice = 3
    public static let sparkAvatarPrice = sparkAvatarTestPrice

    public static let mistikAvatarFinalPrice = 50
    public static let mistikAvatarTestPrice = 3
    public static let mistikAvatarPrice = mistikAvatarTestPrice

    public static let dumanAvatarFinalPrice = 50
    public static let dumanAvatarTestPrice = 3
    public static let dumanAvatarPrice = dumanAvatarTestPrice

    public static let peraAvatarFinalPrice = 50
    public static let peraAvatarTestPrice = 3
    public static let peraAvatarPrice = peraAvatarTestPrice

    public static let kaptanAvatarFinalPrice = 100
    public static let kaptanAvatarTestPrice = 3
    public static let kaptanAvatarPrice = kaptanAvatarTestPrice

    public static let lopAvatarFinalPrice = 75
    public static let lopAvatarTestPrice = 3
    public static let lopAvatarPrice = lopAvatarTestPrice

    public static let minderAvatarFinalPrice = 75
    public static let minderAvatarTestPrice = 3
    public static let minderAvatarPrice = minderAvatarTestPrice

    public static let sakalAvatarFinalPrice = 75
    public static let sakalAvatarTestPrice = 3
    public static let sakalAvatarPrice = sakalAvatarTestPrice

    public static let liveItemIDs: Set<String> = [
        sparkAvatarItemID,
        mistikAvatarItemID,
        dumanAvatarItemID,
        peraAvatarItemID,
        kaptanAvatarItemID,
        lopAvatarItemID,
        minderAvatarItemID,
        sakalAvatarItemID,
    ]

    public static func isLiveItem(_ itemID: String) -> Bool {
        liveItemIDs.contains(itemID)
    }

    public static func sanitizedOwnedItems(_ owned: some Sequence<String>) -> Set<String> {
        Set(owned.filter(isLiveItem))
    }

    /// Server ownership wins for every item the live catalog lists.
    /// A locally owned live item stays owned when that catalog has not published the item yet,
    /// so a stale store response cannot lock Kaptan Tuş frames the account already bought.
    public static func mergedOwnedItems(
        local: some Sequence<String>,
        serverOwned: some Sequence<String>,
        catalogIDs: some Sequence<String>
    ) -> Set<String> {
        let catalog = Set(catalogIDs)
        var merged = sanitizedOwnedItems(serverOwned)
        guard !catalog.isEmpty else {
            return merged.union(sanitizedOwnedItems(local))
        }
        for item in sanitizedOwnedItems(local) where !catalog.contains(item) {
            merged.insert(item)
        }
        return merged
    }

    public static func requiredItemID(forAvatarPreset raw: String) -> String? {
        switch raw {
        case "spark": return sparkAvatarItemID
        case "mistik": return mistikAvatarItemID
        case "duman": return dumanAvatarItemID
        case "pera": return peraAvatarItemID
        case "kaptan": return kaptanAvatarItemID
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
        SparkCharacterID.from(presetRaw: raw)
    }

    public static func character(forItemID itemID: String) -> SparkCharacterID? {
        SparkCharacterID.from(itemID: itemID)
    }
}

/// Temporary art stays until Kaan sends the replacement drawings.
/// Swapping a drawing is an asset-name change in this catalog.
public enum SparkPackArt {
    public static func framesAreTemporary(for character: SparkCharacterID) -> Bool {
        _ = character
        return false
    }

    public static func coverIsTemporary(for character: SparkCharacterID) -> Bool {
        _ = character
        return false
    }

    public static func posesAreTemporary(for character: SparkCharacterID) -> Bool {
        _ = character
        return false
    }

    public static func missingPoseCount(for character: SparkCharacterID) -> Int {
        max(0, 2 - SparkProfilePose.all(for: character).count)
    }

    /// Non-Kaptan packs are specified for two covers. The catalog lists only covers that have art.
    public static func coverSlotCount(for character: SparkCharacterID) -> Int {
        character == .kaptan ? 1 : 2
    }

    public static func missingCoverCount(for character: SparkCharacterID) -> Int {
        max(0, coverSlotCount(for: character) - SparkProfileCoverStyle.covers(for: character).count)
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

    /// Build 49 sonrası paket. Ayrı 10 dosya.
    public static let current: [MistikSticker] = [
        MistikSticker(id: "01-selam", caption: "Selam!", assetName: "MistikSticker_01-selam"),
        MistikSticker(id: "02-kahkaha", caption: "Hahaha!", assetName: "MistikSticker_02-kahkaha"),
        MistikSticker(id: "03-ask", caption: "Kalbim eridi!", assetName: "MistikSticker_03-ask"),
        MistikSticker(id: "04-sok", caption: "Hoop!", assetName: "MistikSticker_04-sok"),
        MistikSticker(id: "05-kizgin", caption: "Küstüm!", assetName: "MistikSticker_05-kizgin"),
        MistikSticker(id: "06-uzgun", caption: "Üzüldüm...", assetName: "MistikSticker_06-uzgun"),
        MistikSticker(id: "07-tamam", caption: "Süper!", assetName: "MistikSticker_07-tamam"),
        MistikSticker(id: "08-uyku", caption: "İyi geceler", assetName: "MistikSticker_08-uyku"),
        MistikSticker(id: "09-kutlama", caption: "Dans vakti!", assetName: "MistikSticker_09-kutlama"),
        MistikSticker(id: "10-gag", caption: "Kafam karıştı!", assetName: "MistikSticker_10-gag"),
    ]

    /// Build 46–48 paketi. Kaynak dosyalar birebir: MistikPose_*.png. Başka eski çıkartma yok.
    public static let legacy: [MistikSticker] = [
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

    public static let all: [MistikSticker] = current + legacy

    public static func find(id: String) -> MistikSticker? {
        if let hit = all.first(where: { $0.id == id }) { return hit }
        if id.hasPrefix("eski-") {
            return legacy.first(where: { $0.id == String(id.dropFirst(5)) })
        }
        return nil
    }
}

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
        SparkSticker(character: .duman, stickerID: "01-selam", caption: "Selam!", assetName: "DumanSticker_01-selam"),
        SparkSticker(character: .duman, stickerID: "02-kahkaha", caption: "Hahaha!", assetName: "DumanSticker_02-kahkaha"),
        SparkSticker(character: .duman, stickerID: "03-ask", caption: "Alev alev!", assetName: "DumanSticker_03-ask"),
        SparkSticker(character: .duman, stickerID: "04-sok", caption: "Dumanım çıktı!", assetName: "DumanSticker_04-sok"),
        SparkSticker(character: .duman, stickerID: "05-kizgin", caption: "Yakacağım!", assetName: "DumanSticker_05-kizgin"),
        SparkSticker(character: .duman, stickerID: "06-uzgun", caption: "Söndüm...", assetName: "DumanSticker_06-uzgun"),
        SparkSticker(character: .duman, stickerID: "07-tamam", caption: "Aynen!", assetName: "DumanSticker_07-tamam"),
        SparkSticker(character: .duman, stickerID: "08-uyku", caption: "Uykum geldi", assetName: "DumanSticker_08-uyku"),
        SparkSticker(character: .duman, stickerID: "09-kutlama", caption: "Oley!", assetName: "DumanSticker_09-kutlama"),
        SparkSticker(character: .duman, stickerID: "10-gag", caption: "Yandım!", assetName: "DumanSticker_10-gag"),
    ]

    public static let peraAll: [SparkSticker] = [
        SparkSticker(character: .pera, stickerID: "01-selam", caption: "Selam!", assetName: "PeraSticker_01-selam"),
        SparkSticker(character: .pera, stickerID: "02-kahkaha", caption: "Hihihi!", assetName: "PeraSticker_02-kahkaha"),
        SparkSticker(character: .pera, stickerID: "03-ask", caption: "Çok zarif!", assetName: "PeraSticker_03-ask"),
        SparkSticker(character: .pera, stickerID: "04-sok", caption: "Aaa?!", assetName: "PeraSticker_04-sok"),
        SparkSticker(character: .pera, stickerID: "05-kizgin", caption: "Kızdım!", assetName: "PeraSticker_05-kizgin"),
        SparkSticker(character: .pera, stickerID: "06-uzgun", caption: "Üzüldüm...", assetName: "PeraSticker_06-uzgun"),
        SparkSticker(character: .pera, stickerID: "07-tamam", caption: "Tamam!", assetName: "PeraSticker_07-tamam"),
        SparkSticker(character: .pera, stickerID: "08-uyku", caption: "Uykum geldi", assetName: "PeraSticker_08-uyku"),
        SparkSticker(character: .pera, stickerID: "09-kutlama", caption: "Yaşasın!", assetName: "PeraSticker_09-kutlama"),
        SparkSticker(character: .pera, stickerID: "10-gag", caption: "Tepetaklak!", assetName: "PeraSticker_10-gag"),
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

    public static func all(for character: SparkCharacterID) -> [SparkSticker] {
        switch character {
        case .mistik: return mistikAll
        case .duman: return dumanAll
        case .pera: return peraAll
        case .kaptan: return kaptanAll
        case .lop: return lopAll
        case .minder: return minderAll
        case .sakal: return sakalAll
        }
    }

    public static func find(pack: String, id: String) -> SparkSticker? {
        guard let character = SparkCharacterID(rawValue: pack) else { return nil }
        let packStickers = all(for: character)
        if let hit = packStickers.first(where: { $0.stickerID == id }) { return hit }
        if let mapped = legacyStickerID(character: character, id: id),
           let hit = packStickers.first(where: { $0.stickerID == mapped }) {
            return hit
        }
        if character == .lop || character == .minder {
            return packStickers.first
        }
        return nil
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

/// Remaining Mıstık frames. Extra historic ids resolve to the default.
public enum MistikFrameStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case prismatic = "mistik_orbit"
    case aurora = "mistik_aurora"
    case solarFlare = "mistik_solar"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .prismatic: return "Prizma Yörünge"
        case .aurora: return "Gece Aurora"
        case .solarFlare: return "Güneş Tacı"
        }
    }

    public var subtitle: String {
        switch self {
        case .prismatic: return "Gökkuşağı prizma halkası ve dönen kıvılcımlar"
        case .aurora: return "KODE Gece zümrüt-nane aurora ışıltısı"
        case .solarFlare: return "Altın-mercan korona taç halkası ve kıvılcım parıltıları"
        }
    }

    public static func resolved(_ raw: String?) -> MistikFrameStyle {
        guard let raw, let match = MistikFrameStyle(rawValue: raw) else { return .prismatic }
        return match
    }
}

/// Four circular avatar frames per Spark character: two for each profile pose.
/// Parked Kaptan ids stay in the enum so old profiles still decode, then resolve to a live painted frame.
public enum SparkFrameStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case mistikPrismatic = "mistik_orbit"
    case mistikAurora = "mistik_aurora"
    case mistikSolarFlare = "mistik_solar"
    case mistikHammock = "mistik_hammock"

    case dumanEmber = "duman_ember"
    case dumanSmoke = "duman_smoke"
    case dumanCabaretGold = "duman_cabaret_gold"
    case dumanNightClaw = "duman_night_claw"

    case peraRibbon = "pera_ribbon"
    case peraMirror = "pera_mirror"
    case peraPorcelain = "pera_porcelain"
    case peraSwing = "pera_swing"

    /// Parked filled Tuş frames. Kept for decode; live catalog uses the painted frames.
    case kaptanPaperGold = "kaptan_paper_gold"
    case kaptanPianoKeys = "kaptan_piano_keys"
    case kaptanMaestro = "kaptan_maestro"
    case kaptanPaperGoldYeni = "kaptan_paper_gold_yeni"
    case kaptanPianoKeysYeni = "kaptan_piano_keys_yeni"
    case kaptanMaestroYeni = "kaptan_maestro_yeni"
    case kaptanHarborWave = "kaptan_harbor_wave"

    case lopTentacle = "lop_tentacle"
    case lopBubble = "lop_bubble"
    case lopZigzag = "lop_zigzag"
    case lopNight = "lop_night"
    case minderLips = "minder_lips"
    case minderKnit = "minder_knit"
    case minderInk = "minder_ink"
    case minderWave = "minder_wave"
    case sakalMandarin = "sakal_mandarin"
    case sakalCoffee = "sakal_coffee"
    case sakalBeard = "sakal_beard"
    case sakalLantern = "sakal_lantern"

    public var id: String { rawValue }

    public var character: SparkCharacterID {
        switch self {
        case .mistikPrismatic, .mistikAurora, .mistikSolarFlare, .mistikHammock: return .mistik
        case .dumanEmber, .dumanCabaretGold, .dumanNightClaw: return .duman
        case .dumanSmoke: return .lop
        case .peraRibbon, .peraMirror, .peraPorcelain, .peraSwing: return .pera
        case .kaptanPaperGold, .kaptanPianoKeys, .kaptanMaestro,
             .kaptanPaperGoldYeni, .kaptanPianoKeysYeni, .kaptanMaestroYeni, .kaptanHarborWave: return .kaptan
        case .lopTentacle, .lopBubble, .lopZigzag, .lopNight: return .lop
        case .minderLips, .minderKnit, .minderInk, .minderWave: return .minder
        case .sakalMandarin, .sakalCoffee, .sakalBeard, .sakalLantern: return .sakal
        }
    }

    public var title: String {
        switch self {
        case .mistikPrismatic: return "Prizma Yörünge"
        case .mistikAurora: return "Gece Aurora"
        case .mistikSolarFlare: return "Güneş Tacı"
        case .mistikHammock: return "Hamak Bahçesi"
        case .dumanEmber: return "Kibrit Alevi"
        case .dumanSmoke: return "Mor Akıntı"
        case .dumanCabaretGold: return "Sahne Işığı"
        case .dumanNightClaw: return "Gece Pençesi"
        case .peraRibbon: return "Kızıl Kurdele"
        case .peraMirror: return "Tersyüz Ayna"
        case .peraPorcelain: return "Porselen İnci"
        case .peraSwing: return "Salıncak Bahçesi"
        case .kaptanPaperGold: return "Kâğıt Altın"
        case .kaptanPianoKeys: return "Piyano Tuşları"
        case .kaptanMaestro: return "Çılgın Maestro"
        case .kaptanPaperGoldYeni: return "Origami Kayık"
        case .kaptanPianoKeysYeni: return "Piyano Çemberi"
        case .kaptanMaestroYeni: return "Maestro Çelengi"
        case .kaptanHarborWave: return "Liman Dalgası"
        case .lopTentacle: return "Dokunaç Halkası"
        case .lopBubble: return "Kabarcık Akını"
        case .lopZigzag: return "Zikzak Göz"
        case .lopNight: return "Gece Mercanı"
        case .minderLips: return "Ördek Dudak"
        case .minderKnit: return "Örgü Kazak"
        case .minderInk: return "Mürekkep Çizgi"
        case .minderWave: return "Fırtına Dalgası"
        case .sakalMandarin: return "Mandalina Dilimi"
        case .sakalCoffee: return "Kahve Köpüğü"
        case .sakalBeard: return "Sakal Örgüsü"
        case .sakalLantern: return "Fener Bahçesi"
        }
    }

    public var subtitle: String {
        switch self {
        case .mistikPrismatic: return "Gökkuşağı prizma halkası ve dönen kıvılcımlar"
        case .mistikAurora: return "KODE Gece zümrüt-nane aurora ışıltısı"
        case .mistikSolarFlare: return "Altın-mercan korona taç halkası ve kıvılcım parıltıları"
        case .mistikHammock: return "Hamak pozu için bahçe yaprakları, çiçekler ve seviye yuvası"
        case .dumanEmber: return "Dans eden kehribar alev halkası ve kibrit kıvılcımları"
        case .dumanSmoke: return "Mor-turkuaz süzülen duman halkası ve çift sis izi"
        case .dumanCabaretGold: return "Altın kabare ampulleri, bordo kadife ve mor sahne sis halkası"
        case .dumanNightClaw: return "Canavar pozu için dolunay, mor duman ve pençe izleri"
        case .peraRibbon: return "Kızıl saten kurdele, fiyonk ve pamuk şeker pembe halka"
        case .peraMirror: return "Gök mavisi ve kehribar çift göz ayna halkası"
        case .peraPorcelain: return "Porselen krem ve pembe altın inci taç çerçeve"
        case .peraSwing: return "Salıncak pozu için turkuaz dallar, bordo kurdele ve güller"
        case .kaptanPaperGold: return "Altın origami kayık kıvrımları, turkuaz su halkası ve yörüngeli notalar"
        case .kaptanPianoKeys: return "Siyah-beyaz piyano tuş çemberi ve vuran altın ritim dalgaları"
        case .kaptanMaestro: return "Bordo kravat, altın nota yayları ve çift dönen sahne halkası"
        case .kaptanPaperGoldYeni: return "Çizilmiş altın kayık, turkuaz dalga ve seviye rozetli yuva"
        case .kaptanPianoKeysYeni: return "Ahşap piyano tuş çemberi, nota yaprakları ve seviye rozetli yuva"
        case .kaptanMaestroYeni: return "Bordo fiyonk, nota çelengi ve seviye rozetli yuva"
        case .kaptanHarborWave: return "Kayık pozu için kâğıt kayık, pusula ve turkuaz liman dalgası"
        case .lopTentacle: return "Dönen turkuaz-mor halka ve salınan dört dokunaç"
        case .lopBubble: return "Noktalı su halkası ve etrafında dönen kabarcıklar"
        case .lopZigzag: return "Pastel zikzak halka ve göz kırpan taç göz"
        case .lopNight: return "Gece pozu için hilal, yüzen adalar ve turkuaz mercan"
        case .minderLips: return "Parlak kırmızı dudak halkası ve kıpırdayan dudak arması"
        case .minderKnit: return "Hardal örgü halka, kırmızı kenarlar ve dönen düğmeler"
        case .minderInk: return "El çizimi mürekkep halka, salınan saç telleri ve minik gözler"
        case .minderWave: return "Lacivert poz için mürekkep dalga, köpük ve martılar"
        case .sakalMandarin: return "Dönen mandalina dilimleri ve yeşil yaprak tacı"
        case .sakalCoffee: return "Krem köpük dalgası, yükselen buhar ve dönen kahve çekirdekleri"
        case .sakalBeard: return "Mor-yeşil zemin üzerinde örgülü turuncu sakal dalgaları"
        case .sakalLantern: return "Mandalina pozu için fenerler, yapraklar ve seviye yuvası"
        }
    }

    public var asMistikStyle: MistikFrameStyle {
        MistikFrameStyle.resolved(rawValue)
    }

    /// Live frames are painted PNGs with a transparent centre and a level well.
    /// Parked filled Tuş ids stay false so old drawing code can still be compiled aside.
    public var usesPaintedFrame: Bool {
        switch self {
        case .kaptanPaperGold, .kaptanPianoKeys, .kaptanMaestro: return false
        default: return true
        }
    }

    public var isParkedKaptanFrame: Bool {
        switch self {
        case .kaptanPaperGold, .kaptanPianoKeys, .kaptanMaestro: return true
        default: return false
        }
    }

    /// Pose theme: 0 = first profile pose, 1 = second profile pose.
    public var poseTheme: Int {
        switch self {
        case .mistikPrismatic, .mistikSolarFlare: return 0
        case .mistikAurora, .mistikHammock: return 1
        case .dumanEmber, .dumanCabaretGold: return 0
        case .dumanNightClaw: return 1
        case .dumanSmoke: return 0
        case .peraRibbon, .peraPorcelain: return 0
        case .peraMirror, .peraSwing: return 1
        case .kaptanPaperGold, .kaptanPaperGoldYeni, .kaptanHarborWave: return 0
        case .kaptanPianoKeys, .kaptanMaestro, .kaptanPianoKeysYeni, .kaptanMaestroYeni: return 1
        case .lopTentacle, .lopZigzag: return 0
        case .lopBubble, .lopNight: return 1
        case .minderLips, .minderKnit: return 0
        case .minderInk, .minderWave: return 1
        case .sakalCoffee, .sakalBeard: return 0
        case .sakalMandarin, .sakalLantern: return 1
        }
    }

    /// Hidden from store and studio. Saved ids stay decodable and fall back to the character default.
    public var isRetired: Bool {
        switch self {
        case .lopNight, .minderInk, .dumanNightClaw: return true
        default: return false
        }
    }

    public static func styles(for character: SparkCharacterID) -> [SparkFrameStyle] {
        allCases.filter { $0.character == character && !$0.isParkedKaptanFrame && !$0.isRetired }
    }

    public static func resolved(_ raw: String?, for character: SparkCharacterID) -> SparkFrameStyle {
        if let raw, let match = SparkFrameStyle(rawValue: raw) {
            let live = match.liveEquivalent
            if live.character == character, !live.isRetired {
                return live
            }
        }
        switch raw {
        case "kaptan_hands", "kaptan_tide", "kaptan_origami":
            return character == .kaptan ? .kaptanPaperGoldYeni : character.defaultFrameStyle
        default:
            return character.defaultFrameStyle
        }
    }

    public var liveEquivalent: SparkFrameStyle {
        switch self {
        case .kaptanPaperGold: return .kaptanPaperGoldYeni
        case .kaptanPianoKeys: return .kaptanPianoKeysYeni
        case .kaptanMaestro: return .kaptanMaestroYeni
        default: return self
        }
    }
}

/// Alan invites no longer carry Spark card art. Historic premium ids decode as classic.
public enum MistikInviteCardStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case classic = "classic"

    public var id: String { rawValue }
    public var title: String { "Klasik" }
    public var isPremium: Bool { false }

    public static func resolved(_ raw: String?) -> MistikInviteCardStyle {
        _ = raw
        return .classic
    }

    public static func effectiveForSender(
        selected: String?,
        ownsMistik: Bool,
        alanUsesMistikAvatar: Bool
    ) -> MistikInviteCardStyle {
        _ = selected
        _ = ownsMistik
        _ = alanUsesMistikAvatar
        return .classic
    }

    public static func resolvedForDisplay(cardStyle: String?, alanUsesMistikAvatar: Bool) -> MistikInviteCardStyle {
        _ = cardStyle
        _ = alanUsesMistikAvatar
        return .classic
    }
}

public enum SparkInviteCardStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case classic = "classic"

    public var id: String { rawValue }
    public var ownerCharacter: SparkCharacterID? { nil }
    public var isPremium: Bool { false }
    public var title: String { "Klasik" }
    public var badgeLabel: String { "Alan Daveti" }

    public static func styles(for character: SparkCharacterID) -> [SparkInviteCardStyle] {
        _ = character
        return [.classic]
    }

    public static func resolved(_ raw: String?) -> SparkInviteCardStyle {
        _ = raw
        return .classic
    }

    public static func effectiveForSender(
        selected: String?,
        ownedItems: Set<String>,
        alanCharacter: SparkCharacterID?
    ) -> SparkInviteCardStyle {
        _ = selected
        _ = ownedItems
        _ = alanCharacter
        return .classic
    }

    public static func resolvedForDisplay(
        cardStyle: String?,
        alanCharacter: SparkCharacterID?
    ) -> SparkInviteCardStyle {
        _ = cardStyle
        _ = alanCharacter
        return .classic
    }
}

/// Character-specific profile cover art. Active only while an owned Spark avatar is worn.
public enum SparkProfileCoverStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case mistikCosmos = "mistik_cosmos"
    case mistikHamak = "mistik_hamak"
    case dumanCabaret = "duman_cabaret"
    case dumanCanavar = "duman_canavar"
    case peraMirror = "pera_mirror"
    case peraSalincak = "pera_salincak"
    case kaptanHarbor = "kaptan_harbor"
    case lopLagoon = "lop_lagoon"
    case lopLagoonB = "lop_lagoon_b"
    case minderDusk = "minder_dusk"
    case minderDalga = "minder_dalga"
    case sakalGrove = "sakal_grove"
    case sakalMandalina = "sakal_mandalina"

    public var id: String { rawValue }

    public var character: SparkCharacterID {
        switch self {
        case .mistikCosmos, .mistikHamak: return .mistik
        case .dumanCabaret, .dumanCanavar: return .duman
        case .peraMirror, .peraSalincak: return .pera
        case .kaptanHarbor: return .kaptan
        case .lopLagoon, .lopLagoonB: return .lop
        case .minderDusk, .minderDalga: return .minder
        case .sakalGrove, .sakalMandalina: return .sakal
        }
    }

    public var title: String {
        switch self {
        case .mistikCosmos: return "Disko"
        case .mistikHamak: return "Hamak"
        case .dumanCabaret: return "İnsan"
        case .dumanCanavar: return "Canavar"
        case .peraMirror: return "Amut"
        case .peraSalincak: return "Salıncak"
        case .kaptanHarbor: return "Kâğıt Liman"
        case .lopLagoon: return "Lagün"
        case .lopLagoonB: return "Derinlik"
        case .minderDusk: return "Sıçrama"
        case .minderDalga: return "Dalga"
        case .sakalGrove: return "Kahve"
        case .sakalMandalina: return "Mandalina"
        }
    }

    public var subtitle: String {
        switch self {
        case .mistikCosmos: return "Sparkle Mıstık, disko"
        case .mistikHamak: return "Sparkle Mıstık, hamak"
        case .dumanCabaret: return "Kibritçi Duman, insan pozu"
        case .dumanCanavar: return "Kibritçi Duman, canavar pozu"
        case .peraMirror: return "Tersyüz Pera, amut"
        case .peraSalincak: return "Tersyüz Pera, salıncak"
        case .kaptanHarbor: return "Altın piyano ufku, kâğıt kayık ve turkuaz dalgalar"
        case .lopLagoon: return "Löp, su altı bakışı"
        case .lopLagoonB: return "Löp, ikinci kapak"
        case .minderDusk: return "Çorapzade, sarı sıçrama"
        case .minderDalga: return "Çorapzade, lacivert dalga"
        case .sakalGrove: return "Keyifçi Sakal, kahve"
        case .sakalMandalina: return "Keyifçi Sakal, mandalina"
        }
    }

    public var assetName: String {
        switch self {
        case .mistikCosmos: return "MistikProfileCover"
        case .mistikHamak: return "MistikProfileCoverHamak"
        case .dumanCabaret: return "DumanProfileCover"
        case .dumanCanavar: return "DumanProfileCoverCanavar"
        case .peraMirror: return "PeraProfileCover"
        case .peraSalincak: return "PeraProfileCoverSalincak"
        case .kaptanHarbor: return "KaptanProfileCover"
        case .lopLagoon: return "LopProfileCover"
        case .lopLagoonB: return "LopProfileCoverB"
        case .minderDusk: return "MinderProfileCover"
        case .minderDalga: return "MinderProfileCoverDalga"
        case .sakalGrove: return "SakalProfileCover"
        case .sakalMandalina: return "SakalProfileCoverMandalina"
        }
    }

    public var videoResource: String? {
        switch self {
        case .mistikCosmos: return "mistik-kapak1"
        case .mistikHamak: return "mistik-kapak2"
        case .dumanCabaret: return "duman-kapak1"
        case .dumanCanavar: return "duman-kapak2"
        case .peraMirror: return "pera-kapak1"
        case .peraSalincak: return "pera-kapak2"
        case .lopLagoon: return "lop-kapak1"
        case .lopLagoonB: return "lop-kapak2"
        case .minderDusk: return "minder-kapak1"
        case .minderDalga: return "minder-kapak2"
        case .sakalGrove: return "sakal-kapak1"
        case .sakalMandalina: return "sakal-kapak2"
        case .kaptanHarbor: return nil
        }
    }

    public var isTemporaryArt: Bool {
        SparkPackArt.coverIsTemporary(for: character)
    }

    public static func style(for character: SparkCharacterID) -> SparkProfileCoverStyle {
        character.defaultProfileCoverStyle
    }

    /// Covers that currently have art. A pack with one cover does not expose an empty second slot.
    public var isRetired: Bool { self == .dumanCanavar }

    public static func covers(for character: SparkCharacterID) -> [SparkProfileCoverStyle] {
        allCases.filter { $0.character == character && !$0.isRetired }
    }

    public static func resolved(_ raw: String?) -> SparkProfileCoverStyle? {
        guard let raw else { return nil }
        return SparkProfileCoverStyle(rawValue: raw)
    }

    /// Any owned cover can sit behind any avatar, including a plain profile photo.
    /// The avatar, not the cover, decides which character is shown.
    public static func effectiveForOwner(
        selected: String?,
        enabled: Bool,
        activeCharacter: SparkCharacterID?,
        ownedItems: Set<String>
    ) -> SparkProfileCoverStyle? {
        guard enabled else { return nil }
        if let chosen = resolved(selected), !chosen.isRetired, ownedItems.contains(chosen.character.storeItemID) {
            return chosen
        }
        if let activeCharacter, ownedItems.contains(activeCharacter.storeItemID) {
            return activeCharacter.defaultProfileCoverStyle
        }
        return nil
    }

    public static func resolvedForPeer(
        selected: String?,
        enabled: Bool?,
        peerCharacter: SparkCharacterID?
    ) -> SparkProfileCoverStyle? {
        if enabled == false { return nil }
        if let chosen = resolved(selected), !chosen.isRetired {
            return chosen
        }
        guard let peerCharacter else { return nil }
        return peerCharacter.defaultProfileCoverStyle
    }
}
