import Foundation

public enum CommunityCardKind: String, Codable, Sendable, Equatable {
    case masaJump = "masa-zipla"
    case alanInvite = "alan-daveti"
    case preFind = "pre-bul"

    public var badge: String {
        switch self {
        case .masaJump: return "AÇIK MASA"
        case .alanInvite: return "ALAN DAVETİ"
        case .preFind: return "OYUN ARKADAŞI"
        }
    }

    public var defaultCTA: String {
        switch self {
        case .masaJump: return "Masaya Zıpla"
        case .alanInvite: return "Alana Katıl"
        case .preFind: return "Oyun Arkadaşı Bul"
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
        let visible = stripTokens(raw)
        guard let start = raw.range(of: marker),
              let end = raw.range(of: markerEnd, range: start.upperBound..<raw.endIndex) else {
            return (visible, nil)
        }
        let encoded = String(raw[start.upperBound..<end.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: encoded, options: [.ignoreUnknownCharacters]),
              let card = try? JSONDecoder().decode(CommunityCardPayload.self, from: data),
              card.v == 1 else {
            return (visible, nil)
        }
        return (visible, card)
    }

    /// Removes every `⟦kode-card:v1:…⟧` payload. Display text must never include the raw token.
    public static func stripTokens(_ raw: String) -> String {
        var text = raw
        while let start = text.range(of: marker) {
            let search = start.upperBound..<text.endIndex
            let end = text.range(of: markerEnd, range: search)?.upperBound ?? text.endIndex
            text.removeSubrange(start.lowerBound..<end)
        }
        if let loose = text.range(of: "kode-card:v1:") {
            let lineStart = text[..<loose.lowerBound].lastIndex(of: "\n").map { text.index(after: $0) } ?? text.startIndex
            text.removeSubrange(lineStart..<text.endIndex)
        }
        return text
            .replacingOccurrences(of: "\n\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func visibleCaption(_ raw: String) -> String {
        stripTokens(raw)
    }

    public static func card(from raw: String) -> CommunityCardPayload? {
        decode(raw).card
    }
}
