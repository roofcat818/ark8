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
    /// Bundle file name without extension, inside `SparkVideo/`. Nil keeps the still drawing.
    public let videoResource: String?

    public var id: String { "\(character.rawValue):\(key)" }

    public init(
        character: SparkCharacterID,
        index: Int,
        key: String,
        title: String,
        avatarAsset: String,
        fullAsset: String,
        isTemporary: Bool,
        videoResource: String? = nil
    ) {
        self.character = character
        self.index = index
        self.key = key
        self.title = title
        self.avatarAsset = avatarAsset
        self.fullAsset = fullAsset
        self.isTemporary = isTemporary
        self.videoResource = videoResource
    }

    public static func all(for character: SparkCharacterID) -> [SparkProfilePose] {
        switch character {
        case .mistik:
            return [
                SparkProfilePose(character: .mistik, index: 0, key: "disko", title: "Disko", avatarAsset: "MistikPoseStill_disko", fullAsset: "MistikPoseStill_disko", isTemporary: false, videoResource: "mistik-poz1"),
                SparkProfilePose(character: .mistik, index: 1, key: "hamak", title: "Hamak", avatarAsset: "MistikPoseStill_hamak", fullAsset: "MistikPoseStill_hamak", isTemporary: false, videoResource: "mistik-poz2"),
            ]
        case .duman:
            return [
                SparkProfilePose(character: .duman, index: 0, key: "insan", title: "İnsan", avatarAsset: "DumanPoseStill_insan", fullAsset: "DumanPoseStill_insan", isTemporary: false, videoResource: "duman-poz1"),
                SparkProfilePose(character: .duman, index: 1, key: "canavar", title: "Canavar", avatarAsset: "DumanPoseStill_canavar", fullAsset: "DumanPoseStill_canavar", isTemporary: false, videoResource: "duman-poz2"),
            ]
        case .pera:
            return [
                SparkProfilePose(character: .pera, index: 0, key: "swing", title: "Salıncak", avatarAsset: "PeraPoseStill_salincak", fullAsset: "PeraPoseStill_salincak", isTemporary: false, videoResource: "pera-poz2"),
                SparkProfilePose(character: .pera, index: 1, key: "handstand", title: "Tersyüz", avatarAsset: "PeraPoseStill_amut", fullAsset: "PeraPoseStill_amut", isTemporary: false, videoResource: "pera-poz1"),
            ]
        case .kaptan:
            return [
                SparkProfilePose(character: .kaptan, index: 0, key: "boat", title: "Kayık", avatarAsset: "KaptanFull_boat", fullAsset: "KaptanFull_boat", isTemporary: false),
                SparkProfilePose(character: .kaptan, index: 1, key: "piano", title: "Piyano", avatarAsset: "KaptanFull_piano", fullAsset: "KaptanFull_piano", isTemporary: false),
            ]
        case .lop:
            return [
                SparkProfilePose(character: .lop, index: 0, key: "bakis", title: "Bakış", avatarAsset: "LopPoseStill_1", fullAsset: "LopPoseStill_1", isTemporary: false, videoResource: "lop-poz1"),
                SparkProfilePose(character: .lop, index: 1, key: "nese", title: "Neşe", avatarAsset: "LopPoseStill_2", fullAsset: "LopPoseStill_2", isTemporary: false, videoResource: "lop-poz2"),
            ]
        case .minder:
            return [
                SparkProfilePose(character: .minder, index: 0, key: "sari", title: "Sarı", avatarAsset: "MinderPoseStill_sari", fullAsset: "MinderPoseStill_sari", isTemporary: false, videoResource: "minder-poz1"),
                SparkProfilePose(character: .minder, index: 1, key: "lacivert", title: "Lacivert", avatarAsset: "MinderPoseStill_lacivert", fullAsset: "MinderPoseStill_lacivert", isTemporary: false, videoResource: "minder-poz2"),
            ]
        case .sakal:
            return [
                SparkProfilePose(character: .sakal, index: 0, key: "kahve", title: "Kahve", avatarAsset: "SakalPoseStill_kahve", fullAsset: "SakalPoseStill_kahve", isTemporary: false, videoResource: "sakal-poz1"),
                SparkProfilePose(character: .sakal, index: 1, key: "mandalina", title: "Mandalina", avatarAsset: "SakalPoseStill_mandalina", fullAsset: "SakalPoseStill_mandalina", isTemporary: false, videoResource: "sakal-poz2"),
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
        SparkSticker(character: .lop, stickerID: "01-selam", caption: "Selam!", assetName: "LopSticker_01-selam"),
        SparkSticker(character: .lop, stickerID: "02-kahkaha", caption: "Hahaha!", assetName: "LopSticker_02-kahkaha"),
        SparkSticker(character: .lop, stickerID: "03-ask", caption: "Bayıldım!", assetName: "LopSticker_03-ask"),
        SparkSticker(character: .lop, stickerID: "04-sok", caption: "Yok artık!", assetName: "LopSticker_04-sok"),
        SparkSticker(character: .lop, stickerID: "05-kizgin", caption: "Grrr!", assetName: "LopSticker_05-kizgin"),
        SparkSticker(character: .lop, stickerID: "06-uzgun", caption: "Hı hıı...", assetName: "LopSticker_06-uzgun"),
        SparkSticker(character: .lop, stickerID: "07-tamam", caption: "Tamamdır!", assetName: "LopSticker_07-tamam"),
        SparkSticker(character: .lop, stickerID: "08-uyku", caption: "Uykum geldi", assetName: "LopSticker_08-uyku"),
        SparkSticker(character: .lop, stickerID: "09-kutlama", caption: "Parti zamanı!", assetName: "LopSticker_09-kutlama"),
        SparkSticker(character: .lop, stickerID: "10-gag", caption: "Dilim düğümlendi!", assetName: "LopSticker_10-gag"),
    ]

    public static let minderAll: [SparkSticker] = [
        SparkSticker(character: .minder, stickerID: "01-selam", caption: "Selam!", assetName: "MinderSticker_01-selam"),
        SparkSticker(character: .minder, stickerID: "02-kahkaha", caption: "Hahaha!", assetName: "MinderSticker_02-kahkaha"),
        SparkSticker(character: .minder, stickerID: "03-ask", caption: "Öptüm seni", assetName: "MinderSticker_03-ask"),
        SparkSticker(character: .minder, stickerID: "04-sok", caption: "Ne?!", assetName: "MinderSticker_04-sok"),
        SparkSticker(character: .minder, stickerID: "05-kizgin", caption: "Grrr!", assetName: "MinderSticker_05-kizgin"),
        SparkSticker(character: .minder, stickerID: "06-uzgun", caption: "Çok üzüldüm", assetName: "MinderSticker_06-uzgun"),
        SparkSticker(character: .minder, stickerID: "07-tamam", caption: "Tamamdır!", assetName: "MinderSticker_07-tamam"),
        SparkSticker(character: .minder, stickerID: "08-uyku", caption: "Uykum geldi", assetName: "MinderSticker_08-uyku"),
        SparkSticker(character: .minder, stickerID: "09-kutlama", caption: "Oley!", assetName: "MinderSticker_09-kutlama"),
        SparkSticker(character: .minder, stickerID: "10-gag", caption: "Buradan dinle!", assetName: "MinderSticker_10-gag"),
    ]

    public static let sakalAll: [SparkSticker] = [
        SparkSticker(character: .sakal, stickerID: "01-selam", caption: "Selam!", assetName: "SakalSticker_01-selam"),
        SparkSticker(character: .sakal, stickerID: "02-kahkaha", caption: "Hahaha!", assetName: "SakalSticker_02-kahkaha"),
        SparkSticker(character: .sakal, stickerID: "03-ask", caption: "Çok tatlı!", assetName: "SakalSticker_03-ask"),
        SparkSticker(character: .sakal, stickerID: "04-sok", caption: "Yok artık!", assetName: "SakalSticker_04-sok"),
        SparkSticker(character: .sakal, stickerID: "05-kizgin", caption: "Hıh!", assetName: "SakalSticker_05-kizgin"),
        SparkSticker(character: .sakal, stickerID: "06-uzgun", caption: "Üzüldüm...", assetName: "SakalSticker_06-uzgun"),
        SparkSticker(character: .sakal, stickerID: "07-tamam", caption: "Keyfim yerinde", assetName: "SakalSticker_07-tamam"),
        SparkSticker(character: .sakal, stickerID: "08-uyku", caption: "Uykum geldi", assetName: "SakalSticker_08-uyku"),
        SparkSticker(character: .sakal, stickerID: "09-kutlama", caption: "Yaşasın!", assetName: "SakalSticker_09-kutlama"),
        SparkSticker(character: .sakal, stickerID: "10-gag", caption: "Bi' kahve?", assetName: "SakalSticker_10-gag"),
    ]

    /// Old Çorapzade and Löp sticker ids still resolve to a current drawing.
    public static func legacyStickerID(character: SparkCharacterID, id: String) -> String? {
        switch character {
        case .lop:
            switch id {
            case "selam": return "01-selam"
            case "kahkaha": return "02-kahkaha"
            case "ask": return "03-ask"
            case "sok": return "04-sok"
            case "kizgin": return "05-kizgin"
            case "agla": return "06-uzgun"
            case "tamam": return "07-tamam"
            case "uyku": return "08-uyku"
            case "dans": return "09-kutlama"
            case "dil": return "10-gag"
            default: return nil
            }
        case .minder:
            switch id {
            case "selam", "gozkirp", "keyif": return "01-selam"
            case "opucuk": return "03-ask"
            case "sok": return "04-sok"
            case "kus": return "05-kizgin"
            case "agla": return "06-uzgun"
            case "tamam": return "07-tamam"
            case "uyku": return "08-uyku"
            case "cay": return "10-gag"
            default: return nil
            }
        case .duman:
            switch id {
            case "selam": return "01-selam"
            case "kahkaha": return "02-kahkaha"
            case "ates", "havali": return "03-ask"
            case "duman", "eyvah": return "04-sok"
            case "kactim": return "05-kizgin"
            case "bekle": return "06-uzgun"
            case "keyif": return "07-tamam"
            case "efsane": return "09-kutlama"
            default: return nil
            }
        case .pera:
            switch id {
            case "selam": return "01-selam"
            case "sallan", "bayildim": return "02-kahkaha"
            case "tatli": return "03-ask"
            case "dortgoz", "saka": return "04-sok"
            case "hih": return "05-kizgin"
            case "dusun": return "06-uzgun"
            case "hazir": return "07-tamam"
            case "tersyuz": return "10-gag"
            default: return nil
            }
        case .sakal:
            switch id {
            case "selam": return "01-selam"
            case "kahkaha": return "02-kahkaha"
            case "super", "mandalina": return "03-ask"
            case "sok": return "04-sok"
            case "kizgin": return "05-kizgin"
            case "dusun": return "06-uzgun"
            case "kahve", "jonglor": return "07-tamam"
            case "uyku": return "08-uyku"
            default: return nil
            }
        case .mistik:
            switch id {
            case "selam", "naber": return "01-selam"
            case "hahaha": return "02-kahkaha"
            case "bayildim", "kahve": return "03-ask"
            case "yokartik": return "04-sok"
            case "geliyorum": return "05-kizgin"
            case "tamamdir", "hazir": return "07-tamam"
            case "oley": return "09-kutlama"
            default: return nil
            }
        default:
            return nil
        }
    }
}
