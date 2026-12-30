import Foundation

/// A KLIPY reference carried inside an end-to-end encrypted message.
/// Only the slug and rendition travel; media URLs are fetched from KLIPY at display time.
public struct KlipyRef: Equatable, Hashable, Sendable {
    public static let defaultRendition = "md"
    public static let renditions: Set<String> = ["hd", "md", "sm", "xs"]

    public var slug: String
    public var rendition: String

    public init(slug: String, rendition: String = KlipyRef.defaultRendition) {
        self.slug = slug
        self.rendition = KlipyRef.renditions.contains(rendition) ? rendition : KlipyRef.defaultRendition
    }

    /// Message text: `https://klipy.com/gifs/<slug>#kode-rendition=<rendition>`.
    public var messageText: String {
        "https://klipy.com/gifs/\(slug)#kode-rendition=\(rendition)"
    }
}

/// A legacy GIPHY reference. New messages no longer create these.
public struct GiphyRef: Equatable, Hashable, Sendable {
    public static let defaultRendition = "fixed_height"
    public static let renditions: Set<String> = [
        "fixed_height", "fixed_width", "fixed_height_small", "fixed_width_small",
        "downsized", "downsized_medium", "downsized_large", "original",
    ]

    public var id: String
    public var rendition: String

    public init(id: String, rendition: String = GiphyRef.defaultRendition) {
        self.id = id
        self.rendition = GiphyRef.renditions.contains(rendition) ? rendition : GiphyRef.defaultRendition
    }

    public var messageText: String {
        "https://giphy.com/gifs/\(id)#kode-rendition=\(rendition)"
    }

    /// Best-effort public CDN URL so an old id-only message can still play without the GIPHY API.
    public var fallbackMediaURL: String {
        "https://media.giphy.com/media/\(id)/giphy.gif"
    }
}

public enum GIFProxy {
    public static let stablePrefix = "/v1/gif/giphy/"
    public static let stableRenditions: Set<String> = [
        "200.gif", "200.webp", "200.mp4", "200w.gif", "200w.webp", "100.gif", "100.webp",
    ]
    static let refMarker = "kode-rendition="

    public static func isWorkerProxy(_ raw: String) -> Bool {
        guard let url = URL(string: raw) else { return false }
        return url.path == "/v1/gif" || stableRoute(of: url) != nil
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

    public static func isKlipySlug(_ slug: String) -> Bool {
        let bytes = slug.utf8
        guard !bytes.isEmpty, bytes.count <= 180 else { return false }
        return bytes.allSatisfy { b in
            (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 45 || b == 95
        }
    }

    /// Canonical KLIPY reference that still needs a KLIPY lookup.
    public static func pendingRef(in raw: String) -> KlipyRef? {
        klipyRef(in: raw).flatMap { $0.messageText == raw.trimmingCharacters(in: .whitespacesAndNewlines) ? $0 : nil }
    }

    public static func klipyRef(in raw: String) -> KlipyRef? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(" "), let url = URL(string: trimmed) else { return nil }
        guard url.scheme?.lowercased() == "https", url.host?.lowercased() == "klipy.com",
              let fragment = url.fragment, fragment.hasPrefix(refMarker) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2, parts[0] == "gifs", isKlipySlug(parts[1]) else { return nil }
        return KlipyRef(slug: parts[1], rendition: String(fragment.dropFirst(refMarker.count)))
    }

    /// Maps a legacy GIPHY reference, stable route, signed proxy URL, or CDN URL.
    public static func ref(in raw: String) -> GiphyRef? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(" "), let url = URL(string: trimmed) else { return nil }
        if url.scheme?.lowercased() == "https", url.host?.lowercased() == "giphy.com",
           let fragment = url.fragment, fragment.hasPrefix(refMarker) {
            let parts = url.pathComponents.filter { $0 != "/" }
            guard parts.count == 2, parts[0] == "gifs", isGiphyID(parts[1]) else { return nil }
            return GiphyRef(id: parts[1], rendition: String(fragment.dropFirst(refMarker.count)))
        }
        if let route = stableRoute(of: url) {
            return GiphyRef(id: route.id, rendition: rendition(forFile: route.file))
        }
        if url.path == "/v1/gif" {
            guard let source = legacySource(of: url), let id = cdnID(of: source) else { return nil }
            return GiphyRef(id: id, rendition: rendition(forFile: source.lastPathComponent))
        }
        guard let id = cdnID(of: url) else { return nil }
        return GiphyRef(id: id, rendition: rendition(forFile: url.lastPathComponent))
    }

    public static func giphyID(in raw: String) -> String? { ref(in: raw)?.id }

    /// Canonical display key. KLIPY stays an id-only reference. Legacy GIPHY becomes a direct media URL.
    public static func displayURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let klipy = klipyRef(in: trimmed) { return klipy.messageText }
        if let url = URL(string: trimmed), isDirectGiphyMedia(url) {
            return trimmed.replacingOccurrences(of: ".mp4", with: ".gif")
        }
        if let giphy = ref(in: trimmed) { return giphy.fallbackMediaURL }
        if let url = URL(string: trimmed), url.path == "/v1/gif", let source = legacySource(of: url),
           source.scheme?.lowercased() == "https", isDirectProviderURL(source.absoluteString) {
            return source.absoluteString
        }
        if isWorkerProxy(raw) { return raw }
        return raw.replacingOccurrences(of: ".mp4", with: ".gif")
    }

    static func rendition(forFile file: String) -> String {
        switch file.split(separator: ".").first.map(String.init) ?? "" {
        case "200w": return "fixed_width"
        case "100": return "fixed_height_small"
        case "100w": return "fixed_width_small"
        case "giphy-downsized": return "downsized"
        case "giphy-downsized-medium": return "downsized_medium"
        case "giphy-downsized-large": return "downsized_large"
        default: return GiphyRef.defaultRendition
        }
    }

    private static func isDirectGiphyMedia(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return host.hasSuffix(".giphy.com") && cdnID(of: url) != nil
    }

    private static func legacySource(of url: URL) -> URL? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let src = items.first(where: { $0.name == "src" })?.value else { return nil }
        return URL(string: src)
    }

    private static func stableRoute(of url: URL) -> (id: String, file: String)? {
        let path = url.path
        guard path.hasPrefix(stablePrefix) else { return nil }
        let parts = path.dropFirst(stablePrefix.count).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, isGiphyID(parts[0]), stableRenditions.contains(parts[1]) else { return nil }
        return (parts[0], parts[1])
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
        guard parts.first == "media", parts.count == 3 || parts.count == 4 else { return nil }
        let id = parts[parts.count - 2]
        return isGiphyID(id) ? id : nil
    }
}

/// One GIF from a KLIPY API response. Media URLs are kept exactly as KLIPY returned them.
public struct KlipyGIF: Equatable, Sendable {
    public var slug: String
    public var title: String
    public var files: [String: String]

    public func mediaURL(_ rendition: String) -> String? {
        files[rendition] ?? files[KlipyRef.defaultRendition] ?? files["sm"] ?? files["hd"] ?? files["xs"]
    }

    public var thumbURL: String? {
        files["sm-jpg"] ?? files["xs-jpg"] ?? mediaURL("sm")
    }
}

/// Client-side KLIPY API request building and response parsing.
public enum KlipyAPI {
    public static let base = "https://api.klipy.com/api/v1"
    /// Strictest KLIPY safety level.
    public static let contentFilter = "high"
    public static let formatFilter = "gif,jpg"

    public static func isUsableKey(_ key: String?) -> Bool {
        guard let key = key?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else { return false }
        return !key.hasPrefix("$(") && key != "YOUR_KLIPY_API_KEY"
    }

    public static func searchURL(apiKey: String, query: String, customerID: String? = nil, limit: Int = 24) -> URL? {
        let q = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
        var items = commonItems(customerID: customerID, limit: max(8, min(limit, 50)))
        if !q.isEmpty { items.append(URLQueryItem(name: "q", value: q)) }
        let path = q.isEmpty ? "gifs/trending" : "gifs/search"
        return build("\(base)/\(apiKey)/\(path)", items)
    }

    public static func itemsURL(apiKey: String, slugs: [String]) -> URL? {
        let valid = slugs.filter(GIFProxy.isKlipySlug).prefix(50)
        guard !valid.isEmpty else { return nil }
        return build("\(base)/\(apiKey)/gifs/items", [
            URLQueryItem(name: "slugs", value: valid.joined(separator: ",")),
            URLQueryItem(name: "format_filter", value: formatFilter),
        ])
    }

    public static func parse(_ data: Data) -> [KlipyGIF] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let rows: [[String: Any]]
        if let dataObj = root["data"] as? [String: Any], let list = dataObj["data"] as? [[String: Any]] {
            rows = list
        } else if let list = root["data"] as? [[String: Any]] {
            rows = list
        } else {
            return []
        }
        return rows.compactMap(parseItem)
    }

    private static func parseItem(_ row: [String: Any]) -> KlipyGIF? {
        let kind = (row["type"] as? String)?.lowercased() ?? "gif"
        guard kind == "gif" else { return nil }
        guard let slug = row["slug"] as? String, GIFProxy.isKlipySlug(slug) else { return nil }
        guard let file = row["file"] as? [String: Any] else { return nil }
        var files: [String: String] = [:]
        for size in KlipyRef.renditions {
            guard let slot = file[size] as? [String: Any] else { continue }
            if let gif = mediaURL(slot["gif"]) { files[size] = gif }
            if let jpg = mediaURL(slot["jpg"]) { files["\(size)-jpg"] = jpg }
        }
        guard files.keys.contains(where: { KlipyRef.renditions.contains($0) }) else { return nil }
        return KlipyGIF(slug: slug, title: row["title"] as? String ?? "", files: files)
    }

    private static func mediaURL(_ raw: Any?) -> String? {
        guard let slot = raw as? [String: Any], let url = slot["url"] as? String, isMediaURL(url) else { return nil }
        return url
    }

    static func isMediaURL(_ raw: String) -> Bool {
        guard let url = URL(string: raw), url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else { return false }
        return host == "klipy.com" || host.hasSuffix(".klipy.com")
    }

    private static func commonItems(customerID: String?, limit: Int) -> [URLQueryItem] {
        var items = [
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "per_page", value: String(limit)),
            URLQueryItem(name: "locale", value: "tr_TR"),
            URLQueryItem(name: "content_filter", value: contentFilter),
            URLQueryItem(name: "format_filter", value: formatFilter),
        ]
        if let customerID, !customerID.isEmpty {
            items.append(URLQueryItem(name: "customer_id", value: customerID))
        }
        return items
    }

    private static func build(_ root: String, _ items: [URLQueryItem]) -> URL? {
        var parts = URLComponents(string: root)
        parts?.queryItems = items
        if let encoded = parts?.percentEncodedQuery {
            parts?.percentEncodedQuery = encoded.replacingOccurrences(of: "+", with: "%2B")
        }
        return parts?.url
    }
}
