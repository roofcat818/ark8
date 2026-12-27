import Foundation

/// Shared KODE relay endpoints. Change `baseURL` after the Worker is deployed.
public enum KodeRelayConfig {
    public static let workerName = "kode-relay"
    public static let workersDevSubdomain = "kode-relay"
    public static var baseURL: String {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-KODERelayURL"), args.indices.contains(idx + 1), !args[idx + 1].isEmpty {
            return args[idx + 1]
        }
        return "https://kode-relay.kode-relay.workers.dev"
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
