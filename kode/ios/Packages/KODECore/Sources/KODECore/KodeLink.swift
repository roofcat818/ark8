import Foundation

/// Public short-link origin. Profile: `<base>/<kodeadi>`. Alan invite: `<base>/a/<slug>`.
public enum KodeLinkConfig {
    public static let KODE_LINK_BASE = "https://k.kode-relay.workers.dev"
}

public enum KodeLink: Equatable, Sendable {
    case profile(String)
    case alan(String)

    public static func profileURL(username: String, base: String = KodeLinkConfig.KODE_LINK_BASE) -> String {
        let root = base.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(root)/\(username)"
    }

    public static func alanURL(slug: String, base: String = KodeLinkConfig.KODE_LINK_BASE) -> String {
        let root = base.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(root)/a/\(AlanInvite.normalize(slug))"
    }

    public static func parse(_ raw: String) -> KodeLink? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed), let parsed = parse(url: url) {
            return parsed
        }
        return parse(path: trimmed, host: nil, scheme: nil)
    }

    public static func parse(url: URL) -> KodeLink? {
        parse(path: url.path, host: url.host, scheme: url.scheme, absolute: url.absoluteString)
    }

    private static let reservedRoots: Set<String> = [
        "a", "l", "v1", "health", "invite", "meet", "group", "u", "alan",
        ".well-known", "apple-app-site-association",
        "gizlilik", "kvkk", "kosullar",
    ]

    private static func parse(path: String, host: String?, scheme: String?, absolute: String = "") -> KodeLink? {
        let lowerAbs = absolute.lowercased()
        if lowerAbs.hasPrefix("kode://u/") {
            let name = String(absolute.dropFirst("kode://u/".count)).split(separator: "/").first.map(String.init) ?? ""
            return AccountUsername.normalize(name).map(KodeLink.profile)
        }
        if lowerAbs.hasPrefix("kode://alan/") || lowerAbs.contains("/l/alan/") {
            return AlanInvite.code(from: absolute).map(KodeLink.alan)
        }
        if let marker = lowerAbs.range(of: "/l/u/") {
            let name = String(absolute[marker.upperBound...]).split(separator: "/").first.map(String.init) ?? ""
            return AccountUsername.normalize(name).map(KodeLink.profile)
        }

        let parts = path.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        if scheme?.lowercased() == "kode" {
            if host?.lowercased() == "u", let name = parts.first {
                return AccountUsername.normalize(name).map(KodeLink.profile)
            }
            if host?.lowercased() == "alan", let code = parts.first, AlanInvite.isWellFormed(code) {
                return .alan(AlanInvite.normalize(code))
            }
            if host?.lowercased() == "a", let code = parts.first, AlanInvite.isWellFormed(code) {
                return .alan(AlanInvite.normalize(code))
            }
        }

        if parts.count >= 2, parts[0].lowercased() == "a" {
            let slug = AlanInvite.normalize(parts[1])
            return AlanInvite.isWellFormed(slug) ? .alan(slug) : nil
        }
        if parts.count == 1 {
            let root = parts[0].lowercased()
            if reservedRoots.contains(root) { return nil }
            return AccountUsername.normalize(root).map(KodeLink.profile)
        }
        return nil
    }
}
