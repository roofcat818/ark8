import Foundation

/// A GIPHY reference carried inside an end-to-end encrypted message.
/// Only the GIF id and the rendition name travel; media URLs are fetched from GIPHY at display time.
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

    /// Message text: `https://giphy.com/gifs/<id>#kode-rendition=<rendition>`.
    public var messageText: String {
        "https://giphy.com/gifs/\(id)#kode-rendition=\(rendition)"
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

    /// Maps a KODE GIPHY reference, a legacy stable route, a legacy signed proxy URL,
    /// or a direct GIPHY CDN URL to a GIPHY id and rendition.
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

    /// True only for the canonical id-only reference that still needs a GIPHY lookup.
    public static func pendingRef(in raw: String) -> GiphyRef? {
        guard let ref = ref(in: raw), ref.messageText == raw else { return nil }
        return ref
    }

    /// Canonical display key. GIPHY content becomes an id-only reference that the loader resolves.
    public static func displayURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let ref = ref(in: trimmed) { return ref.messageText }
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
        // /media/<id>/200.gif or /media/v1.<token>/<id>/200.gif
        guard parts.first == "media", parts.count == 3 || parts.count == 4 else { return nil }
        let id = parts[parts.count - 2]
        return isGiphyID(id) ? id : nil
    }
}

/// One GIF from a GIPHY API response. Media URLs are kept exactly as GIPHY returned them.
public struct GiphyGIF: Equatable, Sendable {
    public var id: String
    public var title: String
    public var creator: String
    public var images: [String: String]

    public func mediaURL(_ rendition: String) -> String? {
        images[rendition] ?? images[GiphyRef.defaultRendition] ?? images["fixed_width"] ?? images["original"]
    }
}

/// Client-side GIPHY API request building and response parsing.
public enum GiphyAPI {
    public static let base = "https://api.giphy.com/v1/gifs"
    public static let rating = "pg"

    public static func isUsableKey(_ key: String?) -> Bool {
        guard let key = key?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else { return false }
        return !key.hasPrefix("$(") && key != "YOUR_GIPHY_API_KEY"
    }

    public static func searchURL(apiKey: String, query: String, limit: Int = 24) -> URL? {
        let q = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
        var items = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "rating", value: rating),
        ]
        if !q.isEmpty { items.append(URLQueryItem(name: "q", value: q)) }
        return build(q.isEmpty ? "\(base)/trending" : "\(base)/search", items)
    }

    public static func byIDsURL(apiKey: String, ids: [String]) -> URL? {
        let valid = ids.filter(GIFProxy.isGiphyID).prefix(100)
        guard !valid.isEmpty else { return nil }
        return build(base, [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "ids", value: valid.joined(separator: ",")),
            URLQueryItem(name: "rating", value: rating),
        ])
    }

    private static func build(_ root: String, _ items: [URLQueryItem]) -> URL? {
        var parts = URLComponents(string: root)
        parts?.queryItems = items
        if let encoded = parts?.percentEncodedQuery {
            parts?.percentEncodedQuery = encoded.replacingOccurrences(of: "+", with: "%2B")
        }
        return parts?.url
    }

    static func isMediaURL(_ raw: String) -> Bool {
        guard let url = URL(string: raw), url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(), host.hasSuffix(".giphy.com") else { return false }
        let sub = host.dropLast(".giphy.com".count)
        return sub == "i" || (sub.hasPrefix("media") && sub.dropFirst(5).allSatisfy(\.isNumber))
    }

    public static func parse(_ data: Data) -> [GiphyGIF] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let rows: [[String: Any]]
        if let list = root["data"] as? [[String: Any]] { rows = list }
        else if let one = root["data"] as? [String: Any] { rows = [one] }
        else { return [] }
        return rows.compactMap { row in
            guard let id = row["id"] as? String, GIFProxy.isGiphyID(id) else { return nil }
            var images: [String: String] = [:]
            for (name, value) in (row["images"] as? [String: Any]) ?? [:] {
                guard let slot = value as? [String: Any], let url = slot["url"] as? String,
                      isMediaURL(url) else { continue }
                images[name] = url
            }
            guard !images.isEmpty else { return nil }
            let user = row["user"] as? [String: Any]
            let creator = [user?["display_name"] as? String, row["username"] as? String, row["source_tld"] as? String]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? ""
            return GiphyGIF(id: id, title: row["title"] as? String ?? "", creator: creator, images: images)
        }
    }
}
