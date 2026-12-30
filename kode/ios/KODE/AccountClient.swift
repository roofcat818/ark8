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
    struct BackupFetchResult {
        let exists: Bool
        let blob: Data?
        let rev: Int
        let mode: String
    }

    enum BackupPutResult {
        case ok(rev: Int)
        case conflict(rev: Int)
        case failed(code: String?)
    }

    static func register(username: String, authKey: Data, blob: Data, identity: String, agreementPub: Data, signingPub: Data, displayName: String, inbox: String, invitedBy: String? = nil) async -> Bool {
        var body: [String: Any] = [
            "username": username,
            "auth": authKey.base64EncodedString(),
            "blob": blob.base64EncodedString(),
            "identity": identity,
            "agreementPub": agreementPub.base64EncodedString(),
            "signingPub": signingPub.base64EncodedString(),
            "displayName": displayName,
            "inbox": inbox,
        ]
        if let inv = invitedBy?.trimmingCharacters(in: .whitespacesAndNewlines), !inv.isEmpty {
            body["invitedBy"] = inv
        }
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

    static func changePassword(
        authKey: Data,
        blob: Data,
        backupBlob: Data? = nil,
        backupMode: VaultBackupMode? = nil
    ) async -> (ok: Bool, backupRev: Int?) {
        var body: [String: Any] = [
            "auth": authKey.base64EncodedString(),
            "blob": blob.base64EncodedString(),
        ]
        if let backupBlob {
            body["backupBlob"] = backupBlob.base64EncodedString()
            body["backupMode"] = (backupMode ?? .password).wireName
        }
        guard let json = await post("/v1/account/password", body: body, signed: true),
              json["ok"] as? Bool == true else {
            return (false, nil)
        }
        return (true, json["rev"] as? Int)
    }

    static func putBackup(
        blob: Data,
        expectedRev: Int?,
        force: Bool = false,
        mode: VaultBackupMode
    ) async -> BackupPutResult {
        var body: [String: Any] = [
            "blob": blob.base64EncodedString(),
            "mode": mode.wireName,
        ]
        if let expectedRev { body["expectedRev"] = expectedRev }
        if force { body["force"] = true }
        let res = await postWithStatus("/v1/account/backup/put", body: body, signed: true)
        if res.status == 200, let json = res.json, json["ok"] as? Bool == true {
            return .ok(rev: json["rev"] as? Int ?? ((expectedRev ?? 0) + 1))
        }
        if res.status == 409, let json = res.json, json["c"] as? String == "backup_conflict" {
            return .conflict(rev: json["rev"] as? Int ?? 0)
        }
        return .failed(code: res.json?["c"] as? String ?? lastError)
    }

    static func getBackup() async -> BackupFetchResult? {
        guard let json = await post("/v1/account/backup/get", body: [:], signed: true),
              json["ok"] as? Bool == true else {
            return nil
        }
        let exists = json["exists"] as? Bool ?? false
        let rev = json["rev"] as? Int ?? 0
        let mode = json["mode"] as? String ?? "pw"
        let blob = (json["blob"] as? String).flatMap { Data(base64Encoded: $0) }
        return BackupFetchResult(exists: exists, blob: blob, rev: rev, mode: mode)
    }

    static func deleteBackup() async -> Bool {
        await post("/v1/account/backup/delete", body: [:], signed: true)?["ok"] as? Bool == true
    }

    static func setDiscoverable(_ discoverable: Bool) async -> Bool {
        await post("/v1/account/privacy", body: ["discoverable": discoverable], signed: true)?["ok"] as? Bool == true
    }

    static func deleteAccount(mailbox: String) async -> Bool {
        await post("/v1/account/delete", body: ["mailbox": mailbox], signed: true)?["ok"] as? Bool == true
    }

    private static func post(_ path: String, body: [String: Any], signed: Bool) async -> [String: Any]? {
        let res = await postWithStatus(path, body: body, signed: signed)
        guard res.status == 200 else { return nil }
        return res.json
    }

    private static func postWithStatus(_ path: String, body: [String: Any], signed: Bool) async -> (status: Int, json: [String: Any]?) {
        guard let base = URL(string: RelayConfig.baseURL),
              let url = URL(string: path, relativeTo: base)?.absoluteURL,
              let payload = try? JSONSerialization.data(withJSONObject: body) else { return (0, nil) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("3", forHTTPHeaderField: "X-KODE-Client")
        request.httpBody = payload
        request.timeoutInterval = 30
        if signed { RelayAuth.apply(to: &request, body: payload) }
        guard let (data, response) = try? await KODEHTTP.session.data(for: request) else {
            lastError = "network"
            return (0, nil)
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        lastError = json?["c"] as? String
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401, lastError == "account_gone" {
            NotificationCenter.default.post(name: Notification.Name("kode.accountGone"), object: nil)
        }
        return (status, json)
    }
}
