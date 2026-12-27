import Foundation

/// Shared KODE endpoints. API host and public link host are independent.
public enum KodeRelayConfig {
    public static let workerName = "kode-relay"
    public static let workersDevSubdomain = "kode-relay"
    /// Relay API origin. Change this when the workers.dev subdomain or relay host changes.
    public static let KODE_API_BASE = "https://kode-relay.kode-relay.workers.dev"
    /// Public share-link origin. At release this becomes the short `k` worker host.
    public static let KODE_LINK_BASE = "https://k.kode-relay.workers.dev"
    /// Hosts that already appeared in shared links and must keep parsing.
    public static let KODE_LEGACY_LINK_HOSTS = [
        "kode-relay.kode-relay.workers.dev",
        "k.kode-relay.workers.dev",
    ]

    public static var baseURL: String {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-KODERelayURL"), args.indices.contains(idx + 1), !args[idx + 1].isEmpty {
            return args[idx + 1]
        }
        return KODE_API_BASE
    }

    public static var linkBase: String {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-KODELinkBase"), args.indices.contains(idx + 1), !args[idx + 1].isEmpty {
            return args[idx + 1].trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        return KODE_LINK_BASE.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    public static var acceptedLinkHosts: Set<String> {
        var hosts = Set(KODE_LEGACY_LINK_HOSTS.map { $0.lowercased() })
        if let host = URL(string: KODE_API_BASE)?.host?.lowercased() { hosts.insert(host) }
        if let host = URL(string: KODE_LINK_BASE)?.host?.lowercased() { hosts.insert(host) }
        if let host = URL(string: linkBase)?.host?.lowercased() { hosts.insert(host) }
        if let host = URL(string: baseURL)?.host?.lowercased() { hosts.insert(host) }
        return hosts
    }

    public static func isAcceptedLinkHost(_ host: String?) -> Bool {
        guard let host, !host.isEmpty else { return false }
        return acceptedLinkHosts.contains(host.lowercased())
    }

    public static let websocketPath = "/v1/ws"
    public static let turnCredentialsPath = "/v1/turn-credentials"
    public static let cloudflareStun = "stun:stun.cloudflare.com:3478"
}

public struct IceServerConfig: Equatable, Sendable {
    public var urls: [String]
    public var username: String?
    public var credential: String?

    public init(urls: [String], username: String? = nil, credential: String? = nil) {
        self.urls = urls
        self.username = username
        self.credential = credential
    }
}

public enum IceServers {
    public static let stunOnly = [
        IceServerConfig(urls: [KodeRelayConfig.cloudflareStun]),
    ]

    public static func parse(_ json: [String: Any]) -> [IceServerConfig] {
        guard let raw = json["iceServers"] as? [[String: Any]] else { return stunOnly }
        let parsed: [IceServerConfig] = raw.compactMap { item in
            let urls: [String]
            if let list = item["urls"] as? [String] {
                urls = list
            } else if let one = item["urls"] as? String {
                urls = [one]
            } else {
                return nil
            }
            guard !urls.isEmpty else { return nil }
            return IceServerConfig(
                urls: urls,
                username: item["username"] as? String,
                credential: item["credential"] as? String
            )
        }
        return parsed.isEmpty ? stunOnly : parsed
    }
}
