import Foundation

/// Selectable animated profile poses. Asset names live here so a later drawing swap is data-only.
public struct SparkProfilePose: Identifiable, Equatable, Hashable, Sendable {
    public let character: SparkCharacterID
    public let index: Int
    public let key: String
    public let title: String
    public let avatarAsset: String
    public let fullAsset: String
    public let isTemporary: Bool

    public var id: String { "\(character.rawValue):\(key)" }

    public static func all(for character: SparkCharacterID) -> [SparkProfilePose] {
        switch character {
        case .mistik:
            return [
                SparkProfilePose(character: .mistik, index: 0, key: "idle", title: "Kıvılcım", avatarAsset: "MistikAvatar_static", fullAsset: "MistikAvatar_0", isTemporary: true),
            ]
        case .duman:
            return [
                SparkProfilePose(character: .duman, index: 0, key: "match", title: "Kibrit", avatarAsset: "DumanAvatar_static", fullAsset: "DumanFull_0", isTemporary: true),
            ]
        case .pera:
            return [
                SparkProfilePose(character: .pera, index: 0, key: "swing", title: "Salıncak", avatarAsset: "PeraFull_swing", fullAsset: "PeraFull_swing", isTemporary: true),
                SparkProfilePose(character: .pera, index: 1, key: "handstand", title: "Tersyüz", avatarAsset: "PeraFull_handstand", fullAsset: "PeraFull_handstand", isTemporary: true),
            ]
        case .kaptan:
            return [
                SparkProfilePose(character: .kaptan, index: 0, key: "boat", title: "Kayık", avatarAsset: "KaptanFull_boat", fullAsset: "KaptanFull_boat", isTemporary: false),
                SparkProfilePose(character: .kaptan, index: 1, key: "piano", title: "Piyano", avatarAsset: "KaptanFull_piano", fullAsset: "KaptanFull_piano", isTemporary: false),
            ]
        case .lop:
            return [
                SparkProfilePose(character: .lop, index: 0, key: "dil", title: "Dil Çıkar", avatarAsset: "LopAvatar_dil", fullAsset: "LopFull_dil", isTemporary: true),
                SparkProfilePose(character: .lop, index: 1, key: "kahkaha", title: "Kahkaha", avatarAsset: "LopAvatar_kahkaha", fullAsset: "LopFull_kahkaha", isTemporary: true),
            ]
        case .minder:
            return [
                SparkProfilePose(character: .minder, index: 0, key: "otur", title: "Keyif", avatarAsset: "MinderAvatar_otur", fullAsset: "MinderFull_otur", isTemporary: true),
                SparkProfilePose(character: .minder, index: 1, key: "selam", title: "Zıpla", avatarAsset: "MinderAvatar_selam", fullAsset: "MinderFull_selam", isTemporary: true),
            ]
        case .sakal:
            return [
                SparkProfilePose(character: .sakal, index: 0, key: "kahve", title: "Sakal Örgüsü", avatarAsset: "SakalAvatar_kahve", fullAsset: "SakalFull_kahve", isTemporary: true),
                SparkProfilePose(character: .sakal, index: 1, key: "super", title: "Serinlik", avatarAsset: "SakalAvatar_super", fullAsset: "SakalFull_super", isTemporary: true),
            ]
        }
    }

    /// Invalid or missing index falls back to the first remaining pose.
    public static func resolved(_ index: Int?, for character: SparkCharacterID) -> SparkProfilePose? {
        let poses = all(for: character)
        guard !poses.isEmpty else { return nil }
        guard let index, poses.indices.contains(index) else { return poses[0] }
        return poses[index]
    }
}

/// Kept so existing ÖZEL call sites compile while the catalog moves to SparkProfilePose.
public typealias OzelSparkPose = SparkProfilePose

public extension SparkCharacterID {
    var ozelAssetPrefix: String? {
        switch self {
        case .lop: return "Lop"
        case .minder: return "Minder"
        case .sakal: return "Sakal"
        case .mistik, .duman, .pera, .kaptan: return nil
        }
    }

    var ozelTapEffectLabel: String? {
        switch self {
        case .lop: return "Dokununca dil uzar, kabarcıklar fışkırır"
        case .minder: return "Dokununca zıplar, küçük kalpler saçılır"
        case .sakal: return "Dokununca mandalina havaya fırlar, kahve buharı yükselir"
        case .mistik, .duman, .pera, .kaptan: return nil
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
