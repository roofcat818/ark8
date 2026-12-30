import Foundation

/// Profil balonunda öne çıkan yüz: avatar ya da profil fotoğrafı.
public enum ProfileFace: String, Codable, Sendable, CaseIterable {
    case avatar
    case photo

    public var other: ProfileFace { self == .avatar ? .photo : .avatar }

    /// classic_1 ve anonim değerleri seçilmiş bir avatar sayılmaz.
    public static func hasAvatar(preset: String) -> Bool {
        let value = preset.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return !(value.isEmpty || value == "classic_1" || value == "anonim")
    }

    /// Avatar yoksa her zaman fotoğraf; avatar varsa seçim (varsayılan avatar).
    public static func resolved(preset: String, choice: String?) -> ProfileFace {
        guard hasAvatar(preset: preset) else { return .photo }
        return choice.flatMap(ProfileFace.init(rawValue:)) ?? .avatar
    }

    /// İki yüz arasında geçiş yalnızca avatar seçilmişse mümkündür.
    public static func canFlip(preset: String) -> Bool {
        hasAvatar(preset: preset)
    }
}

/// Varsayılan profil fotoğrafının kullanıcı kimliğinden türetilen rengi.
public enum DefaultProfilePhoto {
    public static let palette: [String] = ["FF7A6B", "FFB36B", "56B8EE", "9B8CFF", "5FD3B3", "F27FB2"]

    public static func paletteIndex(for id: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in id.lowercased().utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return Int(hash % UInt32(palette.count))
    }

    public static func hex(for id: String) -> String {
        palette[paletteIndex(for: id)]
    }
}

/// Gönderim durumunun geriye düşmesini engeller.
public enum DeliveryStatusRules {
    public static func next(current: String, proposed: String) -> String {
        switch current {
        case "read":
            return "read"
        case "delivered":
            return proposed == "read" ? "read" : "delivered"
        case "sent":
            if proposed == "failed" || proposed == "sending" { return "sent" }
            return proposed
        default:
            return proposed
        }
    }
}

/// Hikâye görseline gömülü davet kartındaki Zıpla düğmesinin merkezi.
/// Konum hikâye kimliğinin sonuna yazılır; eski sürümler bunu fark etmez.
public struct StoryInviteHotspot: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = min(1, max(0, x))
        self.y = min(1, max(0, y))
    }

    private static let marker = "-z"

    public func tagged(_ id: String) -> String {
        id + Self.marker + Self.digits(x) + Self.digits(y)
    }

    private static func digits(_ value: Double) -> String {
        String(format: "%03d", Int((min(0.999, max(0, value)) * 1000).rounded(.down)))
    }

    public static func parse(storyID: String) -> StoryInviteHotspot? {
        guard let range = storyID.range(of: marker, options: .backwards) else { return nil }
        let tail = storyID[range.upperBound...]
        guard tail.count == 6, tail.allSatisfy(\.isNumber),
              let x = Int(tail.prefix(3)), let y = Int(tail.suffix(3)) else { return nil }
        return StoryInviteHotspot(x: Double(x) / 1000, y: Double(y) / 1000)
    }
}

public enum SparkPackSummary {
    public static func line(poses: Int, frames: Int, stickers: Int) -> String {
        var parts: [String] = []
        if poses > 0 { parts.append("\(poses)× poz") }
        if frames > 0 { parts.append("\(frames)× çerçeve") }
        if stickers > 0 { parts.append("\(stickers)× çıkartma") }
        parts.append("Lightning")
        return parts.joined(separator: " · ")
    }
}

/// Seviye ambleminin görsel kademesi.
public enum LevelBadgeTier: Int, CaseIterable, Sendable {
    case ember = 0, spark, bronze, silver, gold, legend

    public static func tier(for level: Int) -> LevelBadgeTier {
        switch level {
        case ...1: return .ember
        case 2...3: return .spark
        case 4...5: return .bronze
        case 6...8: return .silver
        case 9...12: return .gold
        default: return .legend
        }
    }
}
