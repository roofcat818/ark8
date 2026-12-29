import Foundation

public enum GIFProxy {
    public static let stablePrefix = "/v1/gif/giphy/"
    public static let stableRenditions: Set<String> = [
        "200.gif", "200.webp", "200.mp4", "200w.gif", "200w.webp", "100.gif", "100.webp",
    ]

    public static func isWorkerProxy(_ raw: String) -> Bool {
        guard let url = URL(string: raw) else { return false }
        return url.path == "/v1/gif" || stableID(of: url) != nil
    }

    public static func isDirectProviderURL(_ raw: String) -> Bool {
        guard let host = URL(string: raw)?.host?.lowercased() else { return false }
        if host == "giphy.com" || host.hasSuffix(".giphy.com") { return true }
        if host == "klipy.com" || host.hasSuffix(".klipy.com") { return true }
        return false
    }

    public static func isGiphyID(_ id: String) -> Bool {
        let bytes = id.utf8
        guard !bytes.isEmpty, bytes.count <= 64 else { return false }
        return bytes.allSatisfy { b in
            (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122)
        }
    }

    /// Non-expiring relay URL for a GIPHY animation.
    public static func stableURL(id: String, rendition: String = "200.gif") -> String {
        var base = KodeRelayConfig.baseURL
        while base.hasSuffix("/") { base.removeLast() }
        let safe = stableRenditions.contains(rendition) ? rendition : "200.gif"
        return "\(base)\(stablePrefix)\(id)/\(safe)"
    }

    /// Finds the GIPHY id inside a stable route, a legacy signed proxy URL, or a direct GIPHY CDN URL.
    public static func giphyID(in raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else { return nil }
        if let id = stableID(of: url) { return id }
        if url.path == "/v1/gif" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard let src = items.first(where: { $0.name == "src" })?.value,
                  let source = URL(string: src) else { return nil }
            return cdnID(of: source)
        }
        return cdnID(of: url)
    }

    public static func displayURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = giphyID(in: trimmed) { return stableURL(id: id) }
        if isWorkerProxy(raw) { return raw }
        return raw.replacingOccurrences(of: ".mp4", with: ".gif")
    }

    private static func stableID(of url: URL) -> String? {
        let path = url.path
        guard path.hasPrefix(stablePrefix) else { return nil }
        let parts = path.dropFirst(stablePrefix.count).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, isGiphyID(parts[0]), stableRenditions.contains(parts[1]) else { return nil }
        return parts[0]
    }

    private static func cdnID(of url: URL) -> String? {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased(),
              host.hasSuffix(".giphy.com") else { return nil }
        let sub = String(host.dropLast(".giphy.com".count))
        let parts = url.pathComponents.filter { $0 != "/" }
        if sub == "i" {
            if parts.first == "media", parts.count >= 3 {
                let id = parts[parts.count - 2]
                return isGiphyID(id) ? id : nil
            }
            guard parts.count == 1, let file = parts.first, file.contains(".") else { return nil }
            let id = String(file.split(separator: ".").first ?? "")
            return isGiphyID(id) ? id : nil
        }
        guard sub.hasPrefix("media"), sub.dropFirst(5).allSatisfy({ $0.isNumber }) else { return nil }
        // /media/<id>/200.gif or /media/v1.<token>/<id>/200.gif
        guard parts.first == "media", parts.count == 3 || parts.count == 4 else { return nil }
        let id = parts[parts.count - 2]
        return isGiphyID(id) ? id : nil
    }
}
