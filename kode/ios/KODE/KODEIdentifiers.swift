import Foundation

enum KODEIdentifiers {
    static var bundleID: String {
        Bundle.main.bundleIdentifier ?? info("KODEBundleIdentifier") ?? "app.kode.messenger.R2LHCCP78B"
    }

    static var appGroup: String {
        info("KODEAppGroup") ?? "group.app.kode.messenger.R2LHCCP78B"
    }

    static var broadcastBundleID: String {
        info("KODEBroadcastBundleID") ?? "\(bundleID).broadcast"
    }

    static var keychainAccessGroup: String? {
        let value = info("KODEKeychainAccessGroup") ?? ""
        if value.isEmpty || value.contains("$(") { return nil }
        return value
    }

    static var linkHost: String {
        info("KODELinkHost") ?? "kode-relay.kode-relay.workers.dev"
    }

    private static func info(_ key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }
}
