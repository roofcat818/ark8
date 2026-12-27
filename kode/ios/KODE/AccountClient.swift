import Foundation
import KODECore

enum InstallBootstrap {
    static let marker = "kode.install.v3"

    static func run(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: marker) else { return }
        KeychainStore.wipeAll()
        let vault = Hardening.vaultDirectory().appendingPathComponent("store.sealed")
        try? FileManager.default.removeItem(at: vault)
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("kode.") {
            defaults.removeObject(forKey: key)
        }
        defaults.set(true, forKey: marker)
    }
}

enum AccountClient {
    static func register(username: String, authKey: Data, blob: Data, identity: String, agreementPub: Data, signingPub: Data, displayName: String, inbox: String) async -> Bool {
        let body: [String: Any] = [
            "username": username,
            "auth": authKey.base64EncodedString(),
            "blob": blob.base64EncodedString(),
            "identity": identity,
            "agreementPub": agreementPub.base64EncodedString(),
            "signingPub": signingPub.base64EncodedString(),
            "displayName": displayName,
            "inbox": inbox,
        ]
        guard let base = URL(string: RelayConfig.baseURL),
              let url = URL(string: "/v1/account/register", relativeTo: base)?.absoluteURL,
              let payload = try? JSONSerialization.data(withJSONObject: body) else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("3", forHTTPHeaderField: "X-KODE-Client")
        request.httpBody = payload
        guard let (data, response) = try? await KODEHTTP.session.data(for: request) else {
            lastError = "network"
            return false
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        lastError = json?["c"] as? String
        return (response as? HTTPURLResponse)?.statusCode == 200 && json?["ok"] as? Bool == true
    }

    static var lastError: String?

    static func available(username: String) async -> Bool? {
        await post("/v1/account/available", body: ["username": username], signed: false)?["available"] as? Bool
    }

    static func login(username: String, authKey: Data) async -> [String: Any]? {
        await post("/v1/account/login", body: [
            "username": username,
            "auth": authKey.base64EncodedString(),
        ], signed: false)
    }

    static func lookup(username: String) async -> [String: Any]? {
        await post("/v1/account/lookup", body: ["username": username], signed: true)
    }

    static func changePassword(authKey: Data, blob: Data) async -> Bool {
        await post("/v1/account/password", body: [
            "auth": authKey.base64EncodedString(),
            "blob": blob.base64EncodedString(),
        ], signed: true)?["ok"] as? Bool == true
    }

    static func setDiscoverable(_ discoverable: Bool) async -> Bool {
        await post("/v1/account/privacy", body: ["discoverable": discoverable], signed: true)?["ok"] as? Bool == true
    }

    static func deleteAccount(mailbox: String) async -> Bool {
        await post("/v1/account/delete", body: ["mailbox": mailbox], signed: true)?["ok"] as? Bool == true
    }

    private static func post(_ path: String, body: [String: Any], signed: Bool) async -> [String: Any]? {
        guard let base = URL(string: RelayConfig.baseURL),
              let url = URL(string: path, relativeTo: base)?.absoluteURL,
              let payload = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("3", forHTTPHeaderField: "X-KODE-Client")
        request.httpBody = payload
        request.timeoutInterval = 30
        if signed { RelayAuth.apply(to: &request, body: payload) }
        guard let (data, response) = try? await KODEHTTP.session.data(for: request) else {
            lastError = "network"
            return nil
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        lastError = json?["c"] as? String
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return json
    }
}
