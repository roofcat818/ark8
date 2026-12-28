import Foundation

public enum CommunityCardKind: String, Codable, Sendable, Equatable {
    case masaJump = "masa-zipla"
    case alanInvite = "alan-daveti"
    case preFind = "pre-bul"

    public var badge: String {
        switch self {
        case .masaJump: return "AÇIK MASA"
        case .alanInvite: return "ALAN DAVETİ"
        case .preFind: return "PRE / OYUN"
        }
    }

    public var defaultCTA: String {
        switch self {
        case .masaJump: return "Masaya Zıpla"
        case .alanInvite: return "Alana Katıl"
        case .preFind: return "Pre Ol"
        }
    }
}

public struct CommunityCardPayload: Codable, Equatable, Sendable {
    public var v: Int
    public var kind: CommunityCardKind
    public var title: String
    public var meta: String
    public var cta: String
    public var alanID: String?
    public var alanName: String?
    public var inviteCode: String?
    public var seatCount: Int?
    public var seatMax: Int?
    public var game: String?
    public var role: String?
    public var rank: String?
    public var slots: Int?
    public var note: String?
    public var authorID: String?

    public init(
        v: Int = 1,
        kind: CommunityCardKind,
        title: String,
        meta: String,
        cta: String? = nil,
        alanID: String? = nil,
        alanName: String? = nil,
        inviteCode: String? = nil,
        seatCount: Int? = nil,
        seatMax: Int? = nil,
        game: String? = nil,
        role: String? = nil,
        rank: String? = nil,
        slots: Int? = nil,
        note: String? = nil,
        authorID: String? = nil
    ) {
        self.v = v
        self.kind = kind
        self.title = title
        self.meta = meta
        self.cta = cta ?? kind.defaultCTA
        self.alanID = alanID
        self.alanName = alanName
        self.inviteCode = inviteCode
        self.seatCount = seatCount
        self.seatMax = seatMax
        self.game = game
        self.role = role
        self.rank = rank
        self.slots = slots
        self.note = note
        self.authorID = authorID
    }
}

/// Caption wire for community cards. Old Build 20 captions have no marker and decode as plain text.
public enum CommunityCardWire {
    public static let marker = "⟦kode-card:v1:"
    public static let markerEnd = "⟧"

    public static func encode(caption: String, card: CommunityCardPayload) -> String {
        let visible = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = try? JSONEncoder().encode(card) else { return visible }
        let token = marker + data.base64EncodedString() + markerEnd
        if visible.isEmpty { return token }
        return visible + "\n" + token
    }

    public static func decode(_ raw: String) -> (caption: String, card: CommunityCardPayload?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = trimmed.range(of: marker),
              let end = trimmed.range(of: markerEnd, range: start.upperBound..<trimmed.endIndex) else {
            return (trimmed, nil)
        }
        let encoded = String(trimmed[start.upperBound..<end.lowerBound])
        let before = String(trimmed[..<start.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        let after = String(trimmed[end.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = [before, after].filter { !$0.isEmpty }.joined(separator: "\n")
        guard let data = Data(base64Encoded: encoded),
              let card = try? JSONDecoder().decode(CommunityCardPayload.self, from: data),
              card.v == 1 else {
            return (visible.isEmpty ? trimmed : visible, nil)
        }
        return (visible, card)
    }

    public static func visibleCaption(_ raw: String) -> String {
        decode(raw).caption
    }

    public static func card(from raw: String) -> CommunityCardPayload? {
        decode(raw).card
    }
}
