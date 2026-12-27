import Foundation

/// Own nickname never falls back to the product name.
public enum ProfileNickname {
    public static func needsFill(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.compare("KODE", options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    public static func shown(_ name: String, username: String) -> String {
        if !needsFill(name) { return name.trimmingCharacters(in: .whitespacesAndNewlines) }
        return generated(username: username, salt: 0)
    }

    /// Friendly nickname derived from the KODE ADI, e.g. core → Core / Coree / core_42.
    public static func generated(username: String, salt: Int) -> String {
        let base = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let stem = base.isEmpty ? "kullanici" : base
        let capped = stem.prefix(1).uppercased() + stem.dropFirst()
        switch abs(salt) % 3 {
        case 0:
            return String(capped)
        case 1:
            return String(capped) + String(stem.suffix(1))
        default:
            let number = 10 + (abs(stem.hashValue) + abs(salt)) % 90
            return "\(stem)_\(number)"
        }
    }
}

public enum ProfileNotes {
    public static let slogan = "Kayıt yok. Numara yok. İz yok."
    public static let legacyBio = "Güvenlik için KODE"
    public static let limit = 3
    public static let maxLength = 48

    public static func clamp(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
    }

    public static func sanitized(_ notes: [String], bio: String = "") -> [String] {
        var next = notes.map(clamp)
        while next.count < limit { next.append("") }
        if next.count > limit { next = Array(next.prefix(limit)) }
        if next.allSatisfy(\.isEmpty) {
            let fallback = bio == legacyBio || bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? slogan : clamp(bio)
            next[0] = fallback
        }
        return next
    }

    public static func shown(notes: [String], selected: Int, bio: String) -> String {
        let clean = sanitized(notes, bio: bio)
        let index = min(max(selected, 0), clean.count - 1)
        if !clean[index].isEmpty { return clean[index] }
        return clean.first(where: { !$0.isEmpty }) ?? slogan
    }
}
