import Foundation

/// ÖZEL seviye Spark karakterlerinin seçilebilir profil pozları.
public struct OzelSparkPose: Identifiable, Equatable, Hashable, Sendable {
    public let character: SparkCharacterID
    public let index: Int
    public let key: String
    public let title: String
    public let avatarAsset: String
    public let fullAsset: String

    public var id: String { "\(character.rawValue):\(key)" }

    public static func all(for character: SparkCharacterID) -> [OzelSparkPose] {
        switch character {
        case .lop: return lopPoses
        case .minder: return minderPoses
        case .sakal: return sakalPoses
        case .mistik, .duman, .pera, .kaptan, .yanki: return []
        }
    }

    /// Geçersiz veya eksik indeks ilk poza düşer.
    public static func resolved(_ index: Int?, for character: SparkCharacterID) -> OzelSparkPose? {
        let poses = all(for: character)
        guard !poses.isEmpty else { return nil }
        guard let index, poses.indices.contains(index) else { return poses[0] }
        return poses[index]
    }

    private static let lopPoses: [OzelSparkPose] = [
        OzelSparkPose(character: .lop, index: 0, key: "dil", title: "Dil Çıkar", avatarAsset: "LopAvatar_dil", fullAsset: "LopFull_dil"),
        OzelSparkPose(character: .lop, index: 1, key: "selam", title: "Selam", avatarAsset: "LopAvatar_selam", fullAsset: "LopFull_selam"),
        OzelSparkPose(character: .lop, index: 2, key: "kahkaha", title: "Kahkaha", avatarAsset: "LopAvatar_kahkaha", fullAsset: "LopFull_kahkaha"),
    ]

    private static let minderPoses: [OzelSparkPose] = [
        OzelSparkPose(character: .minder, index: 0, key: "otur", title: "Keyif", avatarAsset: "MinderAvatar_otur", fullAsset: "MinderFull_otur"),
        OzelSparkPose(character: .minder, index: 1, key: "selam", title: "Zıpla", avatarAsset: "MinderAvatar_selam", fullAsset: "MinderFull_selam"),
        OzelSparkPose(character: .minder, index: 2, key: "gozkirp", title: "Sürüklen", avatarAsset: "MinderAvatar_gozkirp", fullAsset: "MinderFull_gozkirp"),
    ]

    private static let sakalPoses: [OzelSparkPose] = [
        OzelSparkPose(character: .sakal, index: 0, key: "kahve", title: "Sakal Örgüsü", avatarAsset: "SakalAvatar_kahve", fullAsset: "SakalFull_kahve"),
        OzelSparkPose(character: .sakal, index: 1, key: "mandalina", title: "Sandalye Keyfi", avatarAsset: "SakalAvatar_mandalina", fullAsset: "SakalFull_mandalina"),
        OzelSparkPose(character: .sakal, index: 2, key: "super", title: "Serinlik", avatarAsset: "SakalAvatar_super", fullAsset: "SakalFull_super"),
    ]
}

public extension SparkCharacterID {
    /// ÖZEL karakterlerin görsel ad öneki.
    var ozelAssetPrefix: String? {
        switch self {
        case .lop: return "Lop"
        case .minder: return "Minder"
        case .sakal: return "Sakal"
        case .mistik, .duman, .pera, .kaptan, .yanki: return nil
        }
    }

    var ozelTapEffectLabel: String? {
        switch self {
        case .lop: return "Dokununca dil uzar, kabarcıklar fışkırır"
        case .minder: return "Dokununca zıplar, küçük kalpler saçılır"
        case .sakal: return "Dokununca mandalina havaya fırlar, kahve buharı yükselir"
        case .mistik, .duman, .pera, .kaptan, .yanki: return nil
        }
    }
}

public extension SparkInviteCardStyle {
    /// ÖZEL davet kartlarının arka plan görseli.
    var ozelBackgroundAsset: String? {
        switch self {
        case .lopLagoon: return "LopInviteCard_0"
        case .lopTongue: return "LopInviteCard_1"
        case .lopZigzag: return "LopInviteCard_2"
        case .minderCushion: return "MinderInviteCard_0"
        case .minderLips: return "MinderInviteCard_1"
        case .minderDusk: return "MinderInviteCard_2"
        case .sakalGrove: return "SakalInviteCard_0"
        case .sakalCoffee: return "SakalInviteCard_1"
        case .sakalPurple: return "SakalInviteCard_2"
        case .kaptanOrigami: return "KaptanInviteCard_0"
        case .kaptanPiano: return "KaptanInviteCard_1"
        case .kaptanTide: return "KaptanInviteCard_2"
        case .yankiMirror: return "YankiInviteCard_0"
        case .yankiCat: return "YankiInviteCard_1"
        case .yankiPetals: return "YankiInviteCard_2"
        default: return nil
        }
    }
}

extension SparkSticker {
    public static let lopAll: [SparkSticker] = [
        SparkSticker(character: .lop, stickerID: "dil", caption: "Löp!", assetName: "LopPose_dil"),
        SparkSticker(character: .lop, stickerID: "selam", caption: "Selam!", assetName: "LopPose_selam"),
        SparkSticker(character: .lop, stickerID: "kahkaha", caption: "Hahaha!", assetName: "LopPose_kahkaha"),
        SparkSticker(character: .lop, stickerID: "sok", caption: "Yok artık!", assetName: "LopPose_sok"),
        SparkSticker(character: .lop, stickerID: "uyku", caption: "Uykum geldi", assetName: "LopPose_uyku"),
        SparkSticker(character: .lop, stickerID: "ask", caption: "Bayıldım!", assetName: "LopPose_ask"),
        SparkSticker(character: .lop, stickerID: "kizgin", caption: "Grrr!", assetName: "LopPose_kizgin"),
        SparkSticker(character: .lop, stickerID: "tamam", caption: "Tamamdır!", assetName: "LopPose_tamam"),
        SparkSticker(character: .lop, stickerID: "agla", caption: "Hı hıı...", assetName: "LopPose_agla"),
        SparkSticker(character: .lop, stickerID: "dans", caption: "Parti zamanı!", assetName: "LopPose_dans"),
    ]

    public static let minderAll: [SparkSticker] = [
        SparkSticker(character: .minder, stickerID: "keyif", caption: "Keyfim yerinde", assetName: "MinderPose_keyif"),
        SparkSticker(character: .minder, stickerID: "selam", caption: "Merhaba!", assetName: "MinderPose_selam"),
        SparkSticker(character: .minder, stickerID: "gozkirp", caption: "Sürükleniyorum", assetName: "MinderPose_gozkirp"),
        SparkSticker(character: .minder, stickerID: "sok", caption: "Ne?!", assetName: "MinderPose_sok"),
        SparkSticker(character: .minder, stickerID: "uyku", caption: "Esneme vakti", assetName: "MinderPose_uyku"),
        SparkSticker(character: .minder, stickerID: "opucuk", caption: "Muck!", assetName: "MinderPose_opucuk"),
        SparkSticker(character: .minder, stickerID: "kus", caption: "Küstüm", assetName: "MinderPose_kus"),
        SparkSticker(character: .minder, stickerID: "tamam", caption: "Süpersin!", assetName: "MinderPose_tamam"),
        SparkSticker(character: .minder, stickerID: "agla", caption: "Çok üzüldüm", assetName: "MinderPose_agla"),
        SparkSticker(character: .minder, stickerID: "cay", caption: "Çay koyayım mı?", assetName: "MinderPose_cay"),
    ]

    public static let sakalAll: [SparkSticker] = [
        SparkSticker(character: .sakal, stickerID: "kahve", caption: "Kahve keyfi", assetName: "SakalPose_kahve"),
        SparkSticker(character: .sakal, stickerID: "mandalina", caption: "Mandalina?", assetName: "SakalPose_mandalina"),
        SparkSticker(character: .sakal, stickerID: "super", caption: "Süper!", assetName: "SakalPose_super"),
        SparkSticker(character: .sakal, stickerID: "sok", caption: "Bir dakika!", assetName: "SakalPose_sok"),
        SparkSticker(character: .sakal, stickerID: "uyku", caption: "Sakalımı örüyorum", assetName: "SakalPose_uyku"),
        SparkSticker(character: .sakal, stickerID: "kahkaha", caption: "Serinliyorum", assetName: "SakalPose_kahkaha"),
        SparkSticker(character: .sakal, stickerID: "kizgin", caption: "Hıh!", assetName: "SakalPose_kizgin"),
        SparkSticker(character: .sakal, stickerID: "jonglor", caption: "Hallederim!", assetName: "SakalPose_jonglor"),
        SparkSticker(character: .sakal, stickerID: "selam", caption: "Hoş geldin!", assetName: "SakalPose_selam"),
        SparkSticker(character: .sakal, stickerID: "dusun", caption: "Bir düşüneyim", assetName: "SakalPose_dusun"),
    ]
}
