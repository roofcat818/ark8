import Foundation

public enum SparkStoreCatalog {
    public static let sparkAvatarItemID = "spark_avatar"
    public static let mistikAvatarItemID = "spark_avatar_mistik"
    public static let mistikCharacterName = "Sparkle Mıstık"

    public static let sparkAvatarFinalPrice = 50
    public static let sparkAvatarTestPrice = 1
    /// Active price. Test builds spend 1 Spark; the shipping price is 50.
    public static let sparkAvatarPrice = sparkAvatarTestPrice

    public static let mistikAvatarFinalPrice = 50
    public static let mistikAvatarTestPrice = 1
    /// Active price for Mıstık bundle. Test builds spend 1 Spark; shipping price is 50.
    public static let mistikAvatarPrice = mistikAvatarTestPrice

    public static func requiredItemID(forAvatarPreset raw: String) -> String? {
        switch raw {
        case "spark": return sparkAvatarItemID
        case "mistik": return mistikAvatarItemID
        default: return nil
        }
    }

    public static func isSparkPremiumPreset(_ raw: String) -> Bool {
        raw == "spark" || raw == "mistik"
    }

    public static func isMistikPreset(_ raw: String) -> Bool {
        raw == "mistik"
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

public enum KODEStickerWire {
    private static let prefix = "[[kode:sticker:"
    private static let suffix = "]]"

    public static func encode(_ sticker: MistikSticker) -> String {
        encode(pack: MistikSticker.packID, id: sticker.id)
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

    public static func previewText(for text: String) -> String? {
        guard let sticker = parse(text) else { return nil }
        return "\(SparkStoreCatalog.mistikCharacterName) · \(sticker.caption)"
    }

    public static func canSend(pack: String, ownedItems: Set<String>) -> Bool {
        if pack == MistikSticker.packID {
            return ownedItems.contains(SparkStoreCatalog.mistikAvatarItemID)
        }
        return false
    }
}
