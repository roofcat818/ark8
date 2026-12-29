import Foundation

public enum QuestKind: String, Codable, Equatable, Sendable {
    case starter
    case recurring
}

public enum QuestUnit: String, Codable, Equatable, Sendable {
    case count
    case minutes
}

public struct QuestItem: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let kind: QuestKind
    public let title: String
    public let subtitle: String
    public let unit: QuestUnit
    public let tier: Int
    public let progress: Int
    public let target: Int
    public let claimable: Bool
    public let claimed: Bool
    public let rewardXP: Int
    public let rewardSparks: Int
    public let rewardItemID: String?

    public init(
        id: String,
        kind: QuestKind,
        title: String,
        subtitle: String,
        unit: QuestUnit,
        tier: Int,
        progress: Int,
        target: Int,
        claimable: Bool,
        claimed: Bool,
        rewardXP: Int,
        rewardSparks: Int,
        rewardItemID: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.unit = unit
        self.tier = tier
        self.progress = progress
        self.target = target
        self.claimable = claimable
        self.claimed = claimed
        self.rewardXP = rewardXP
        self.rewardSparks = rewardSparks
        self.rewardItemID = rewardItemID
    }

    public var clampedProgressFraction: Double {
        guard target > 0 else { return 0 }
        return min(1.0, max(0.0, Double(progress) / Double(target)))
    }

    public var progressLabel: String {
        switch unit {
        case .count:
            return "\(min(progress, target)) / \(target)"
        case .minutes:
            return "\(min(progress, target)) / \(target) dk"
        }
    }
}

public struct QuestStateSnapshot: Codable, Equatable, Sendable {
    public let level: Int
    public let xp: Int
    public let currentLevelXP: Int
    public let nextLevelXP: Int
    public let progress: Double
    public let referralCount: Int
    public let alanLiveSeconds: Int
    public let voiceCallSeconds: Int
    public let claimableCount: Int
    public let quests: [QuestItem]

    public init(
        level: Int,
        xp: Int,
        currentLevelXP: Int,
        nextLevelXP: Int,
        progress: Double,
        referralCount: Int,
        alanLiveSeconds: Int,
        voiceCallSeconds: Int,
        claimableCount: Int,
        quests: [QuestItem]
    ) {
        self.level = level
        self.xp = xp
        self.currentLevelXP = currentLevelXP
        self.nextLevelXP = nextLevelXP
        self.progress = progress
        self.referralCount = referralCount
        self.alanLiveSeconds = alanLiveSeconds
        self.voiceCallSeconds = voiceCallSeconds
        self.claimableCount = claimableCount
        self.quests = quests
    }

    public static let empty = QuestStateSnapshot(
        level: 1,
        xp: 0,
        currentLevelXP: 0,
        nextLevelXP: ProfileLevelCalculator.xpForLevelStep(1),
        progress: 0,
        referralCount: 0,
        alanLiveSeconds: 0,
        voiceCallSeconds: 0,
        claimableCount: 0,
        quests: []
    )
}

public struct ProfileLevelProgress: Equatable, Sendable {
    public let level: Int
    public let xp: Int
    public let currentLevelXP: Int
    public let nextLevelXP: Int
    public let progress: Double
}

public enum ProfileLevelCalculator {
    public static func xpForLevelStep(_ level: Int) -> Int {
        let safe = max(1, level)
        return 150 + (safe - 1) * 100
    }

    public static func computeLevel(totalXP: Int) -> ProfileLevelProgress {
        let xp = max(0, totalXP)
        var level = 1
        var remaining = xp
        while remaining >= xpForLevelStep(level) {
            remaining -= xpForLevelStep(level)
            level += 1
        }
        let next = xpForLevelStep(level)
        let progress = next > 0 ? min(1.0, Double(remaining) / Double(next)) : 0
        return ProfileLevelProgress(
            level: level,
            xp: xp,
            currentLevelXP: remaining,
            nextLevelXP: next,
            progress: progress
        )
    }

    public static func title(for level: Int) -> String {
        switch level {
        case ...1: return "Yeni Kaşif"
        case 2...3: return "Kıvılcım"
        case 4...5: return "Alan Kurucusu"
        case 6...8: return "Gece Yıldızı"
        case 9...12: return "Spark Ustası"
        default: return "KODE Efsanesi"
        }
    }
}

public enum QuestIdentifiers {
    public static let starterInviteRegister = "starter_invite_register"
    public static let starterCreateAlan = "starter_create_alan"
    public static let starterFirstInvite = "starter_first_invite"
    public static let starterWorldStory = "starter_world_story"
    public static let recurringInvites = "recurring_invites"
    public static let recurringAlanLive = "recurring_alan_live"
    public static let recurringVoiceCall = "recurring_voice_call"

    private static let inviteTargets = [1, 3, 5, 10, 15, 25, 40, 60, 100]
    private static let alanMinuteTargets = [15, 45, 120, 240, 480, 900, 1500, 2400]
    private static let voiceMinuteTargets = [10, 30, 90, 180, 360, 720, 1200, 2000]

    public static func recurringTarget(questID: String, tier: Int) -> Int {
        let safeTier = max(1, tier)
        switch questID {
        case recurringInvites:
            if safeTier <= inviteTargets.count { return inviteTargets[safeTier - 1] }
            return inviteTargets.last! + (safeTier - inviteTargets.count) * 50
        case recurringAlanLive:
            if safeTier <= alanMinuteTargets.count { return alanMinuteTargets[safeTier - 1] }
            return alanMinuteTargets.last! + (safeTier - alanMinuteTargets.count) * 900
        case recurringVoiceCall:
            if safeTier <= voiceMinuteTargets.count { return voiceMinuteTargets[safeTier - 1] }
            return voiceMinuteTargets.last! + (safeTier - voiceMinuteTargets.count) * 800
        default:
            return 1
        }
    }
}

public struct SparkHistoryEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let kind: String
    public let direction: String
    public let amount: Int
    public let amountFifths: Int
    public let label: String
    public let detail: String
    public let itemID: String?
    public let questID: String?
    public let at: TimeInterval

    public init(
        id: String,
        kind: String,
        direction: String,
        amount: Int,
        amountFifths: Int,
        label: String,
        detail: String,
        itemID: String? = nil,
        questID: String? = nil,
        at: TimeInterval
    ) {
        self.id = id
        self.kind = kind
        self.direction = direction
        self.amount = amount
        self.amountFifths = amountFifths
        self.label = label
        self.detail = detail
        self.itemID = itemID
        self.questID = questID
        self.at = at
    }

    public var isEarned: Bool { direction == "earned" }

    public var formattedDelta: String {
        if kind == "quest_unlock" {
            return "Açıldı"
        }
        if kind == "world_spark" {
            return "+0,2"
        }
        let sign = isEarned ? "+" : "-"
        return "\(sign)\(amount)"
    }
}

public enum SparkCharacterUpgradeKind: String, Codable, Equatable, Sendable {
    case accessory
    case movement

    public var turkishLabel: String {
        switch self {
        case .accessory: return "Aksesuar"
        case .movement: return "Hareket"
        }
    }
}

/// Bespoke progression unlocks per Spark character.
/// Every character receives 3 equivalent tiers (Level 2 Accessory, Level 4 Movement, Level 6 Accessory)
/// with completely distinct titles, visuals, and animations across all 5 characters.
public struct SparkCharacterUpgrade: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let character: SparkCharacterID
    public let requiredLevel: Int
    public let kind: SparkCharacterUpgradeKind
    public let title: String
    public let detail: String
    public let symbolName: String

    public init(
        id: String,
        character: SparkCharacterID,
        requiredLevel: Int,
        kind: SparkCharacterUpgradeKind,
        title: String,
        detail: String,
        symbolName: String
    ) {
        self.id = id
        self.character = character
        self.requiredLevel = requiredLevel
        self.kind = kind
        self.title = title
        self.detail = detail
        self.symbolName = symbolName
    }

    public func isUnlocked(atLevel level: Int) -> Bool {
        level >= requiredLevel
    }

    public static let all: [SparkCharacterUpgrade] = [
        // Sparkle Mıstık
        SparkCharacterUpgrade(
            id: "mistik_prism_crown",
            character: .mistik,
            requiredLevel: 2,
            kind: .accessory,
            title: "Prizma Taç",
            detail: "Sparkle Mıstık'ın üzerinde parıldayan geometrik prizma tacı.",
            symbolName: "crown.fill"
        ),
        SparkCharacterUpgrade(
            id: "mistik_star_hop",
            character: .mistik,
            requiredLevel: 4,
            kind: .movement,
            title: "Yıldız Sıçraması",
            detail: "Ritmik yıldız sıçraması ve turkuaz kıvılcım izi hareketi.",
            symbolName: "sparkles"
        ),
        SparkCharacterUpgrade(
            id: "mistik_comet_orbit",
            character: .mistik,
            requiredLevel: 6,
            kind: .accessory,
            title: "Kuyruklu Yıldız Halkası",
            detail: "Çift yörüngede dönen ışıltılı kuyruklu yıldız aksesuarı.",
            symbolName: "hurricane"
        ),

        // Kibritçi Duman
        SparkCharacterUpgrade(
            id: "duman_ember_monocle",
            character: .duman,
            requiredLevel: 2,
            kind: .accessory,
            title: "Kor Monokl",
            detail: "Amber parıltılı gece kabaresi monoklü ve ince altın zincir.",
            symbolName: "eyeglasses"
        ),
        SparkCharacterUpgrade(
            id: "duman_flame_sway",
            character: .duman,
            requiredLevel: 4,
            kind: .movement,
            title: "Alev Salınımı",
            detail: "Sıcak alev salınımı ve yükselen mor duman sarmalı hareketi.",
            symbolName: "flame.fill"
        ),
        SparkCharacterUpgrade(
            id: "duman_match_badge",
            character: .duman,
            requiredLevel: 6,
            kind: .accessory,
            title: "Kibrit Şapka Rozeti",
            detail: "Alevlenen altın kibrit rozeti ve uçuşan kor kıvılcımları.",
            symbolName: "bolt.circle.fill"
        ),

        // Tersyüz Pera
        SparkCharacterUpgrade(
            id: "pera_silk_bow",
            character: .pera,
            requiredLevel: 2,
            kind: .accessory,
            title: "İpek Fiyonk",
            detail: "Çift katlı saten kurdele fiyonk ve porselen parıltısı.",
            symbolName: "gift.fill"
        ),
        SparkCharacterUpgrade(
            id: "pera_mirror_turn",
            character: .pera,
            requiredLevel: 4,
            kind: .movement,
            title: "Ayna Dönüşü",
            detail: "Zarif tersyüz salınım ve porselen ayna yansıması hareketi.",
            symbolName: "arrow.triangle.2.circlepath"
        ),
        SparkCharacterUpgrade(
            id: "pera_mirror_circlet",
            character: .pera,
            requiredLevel: 6,
            kind: .accessory,
            title: "Kristal Ayna Çelenk",
            detail: "Kırık ayna kristallerinden oluşan yüzen porselen çelenk.",
            symbolName: "diamond.fill"
        ),

        // Kaptan Tuş
        SparkCharacterUpgrade(
            id: "kaptan_origami_cap",
            character: .kaptan,
            requiredLevel: 2,
            kind: .accessory,
            title: "Kâğıt Kaptan Şapkası",
            detail: "Altın şeritli origami kaptan şapkası aksesuarı.",
            symbolName: "paperplane.fill"
        ),
        SparkCharacterUpgrade(
            id: "kaptan_piano_wave",
            character: .kaptan,
            requiredLevel: 4,
            kind: .movement,
            title: "Piyano Dalgası",
            detail: "Ritmik dalga süzülüşü ve havada uçuşan nota parıltıları.",
            symbolName: "music.note"
        ),
        SparkCharacterUpgrade(
            id: "kaptan_compass_helm",
            character: .kaptan,
            requiredLevel: 6,
            kind: .accessory,
            title: "Pusula Dümeni",
            detail: "Dönen altın denizci pusulası ve kâğıt rüzgâr halkası.",
            symbolName: "safari.fill"
        ),

        // Mavi Yankı
        SparkCharacterUpgrade(
            id: "yanki_crimson_pin",
            character: .yanki,
            requiredLevel: 2,
            kind: .accessory,
            title: "Kızıl Yaprak Tokası",
            detail: "Su damlası parıltılı kızıl yaprak saç tokası aksesuarı.",
            symbolName: "leaf.fill"
        ),
        SparkCharacterUpgrade(
            id: "yanki_water_glide",
            character: .yanki,
            requiredLevel: 4,
            kind: .movement,
            title: "Su Aynası Süzülüşü",
            detail: "Yumuşak su dalgası süzülüşü ve kobalt fırça izi hareketi.",
            symbolName: "drop.fill"
        ),
        SparkCharacterUpgrade(
            id: "yanki_night_cat",
            character: .yanki,
            requiredLevel: 6,
            kind: .accessory,
            title: "Gece Kedisi Silüeti",
            detail: "Parıltılı siyah kedi yoldaşı silüeti ve ay ışığı halesi.",
            symbolName: "moon.stars.fill"
        ),

        // Dilbaz Löp
        SparkCharacterUpgrade(
            id: "lop_coral_crown",
            character: .lop,
            requiredLevel: 2,
            kind: .accessory,
            title: "Mercan Tacı",
            detail: "Başının üstünde parlayan minik mercan tacı aksesuarı.",
            symbolName: "crown.fill"
        ),
        SparkCharacterUpgrade(
            id: "lop_bubble_trail",
            character: .lop,
            requiredLevel: 4,
            kind: .movement,
            title: "Kabarcık İzi",
            detail: "Etrafında yükselen turkuaz kabarcıklar hareketi.",
            symbolName: "bubbles.and.sparkles"
        ),
        SparkCharacterUpgrade(
            id: "lop_pearl_orb",
            character: .lop,
            requiredLevel: 6,
            kind: .accessory,
            title: "İnci Küresi",
            detail: "Yanında süzülen parlak lagün incisi aksesuarı.",
            symbolName: "circle.circle.fill"
        ),

        // Minder Bey
        SparkCharacterUpgrade(
            id: "minder_bowtie",
            character: .minder,
            requiredLevel: 2,
            kind: .accessory,
            title: "Kırmızı Papyon",
            detail: "Ördek dudakların altında şık kırmızı papyon aksesuarı.",
            symbolName: "suit.diamond.fill"
        ),
        SparkCharacterUpgrade(
            id: "minder_heart_hop",
            character: .minder,
            requiredLevel: 4,
            kind: .movement,
            title: "Kalpli Zıplayış",
            detail: "İki yanında zıplayan küçük kalpler hareketi.",
            symbolName: "heart.fill"
        ),
        SparkCharacterUpgrade(
            id: "minder_lamp_glow",
            character: .minder,
            requiredLevel: 6,
            kind: .accessory,
            title: "Lamba Işığı",
            detail: "Akşam odasından sıcak lamba halesi aksesuarı.",
            symbolName: "lamp.desk.fill"
        ),

        // Keyifçi Sakal
        SparkCharacterUpgrade(
            id: "sakal_leaf_hat",
            character: .sakal,
            requiredLevel: 2,
            kind: .accessory,
            title: "Yaprak Şapkası",
            detail: "Turuncu perçemlerin arasında yeşil yaprak aksesuarı.",
            symbolName: "leaf.circle.fill"
        ),
        SparkCharacterUpgrade(
            id: "sakal_steam_swirl",
            character: .sakal,
            requiredLevel: 4,
            kind: .movement,
            title: "Buhar Kıvrımı",
            detail: "İki yandan yükselen kahve buharı hareketi.",
            symbolName: "wind"
        ),
        SparkCharacterUpgrade(
            id: "sakal_golden_mandarin",
            character: .sakal,
            requiredLevel: 6,
            kind: .accessory,
            title: "Altın Mandalina",
            detail: "Yanında dönen parlak mandalina aksesuarı.",
            symbolName: "sun.max.fill"
        ),
    ]

    public static func upgrades(for character: SparkCharacterID) -> [SparkCharacterUpgrade] {
        all.filter { $0.character == character }.sorted { $0.requiredLevel < $1.requiredLevel }
    }

    public static func unlockedUpgrades(for character: SparkCharacterID, level: Int) -> [SparkCharacterUpgrade] {
        upgrades(for: character).filter { $0.isUnlocked(atLevel: level) }
    }
}
