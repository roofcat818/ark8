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

public enum GIFProxy {
    static let refMarker = "kode-rendition="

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

    /// Old provider GIF links are no longer played. Recognition must not throw.
    public static func isUnavailableLegacyGIF(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" "), let url = URL(string: trimmed) else { return false }
        if let host = url.host?.lowercased(), host == "giphy.com" || host.hasSuffix(".giphy.com") {
            return true
        }
        let path = url.path.lowercased()
        if path == "/v1/gif" || path.hasPrefix("/v1/gif/") { return true }
        return false
    }

    /// Canonical display key. KLIPY stays an id-only reference. Older GIF links stay as stored text.
    public static func displayURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let klipy = klipyRef(in: trimmed) { return klipy.messageText }
        return trimmed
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
