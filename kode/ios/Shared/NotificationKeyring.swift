import Foundation
import CryptoKit
import KODECore
import Security

/// Keys the notification extension needs while the app is closed.
/// The agreement key uses AfterFirstUnlock so a locked phone can still open a preview.
enum NotificationKeyring {
    static let appGroup = "group.app.kode.messenger.R2LHCCP78B"
    static let fileName = "notify-keyring.sealed"
    static let keyAccount = "notify.keyring.wrap"
    static let agreementAccount = "notify.agreement"
    static let accessGroupSuffix = "app.kode.messenger.R2LHCCP78B"

    struct ContactKey: Codable, Equatable {
        var contactID: String
        var relayIdentity: String
        var agreementPub: Data
        var displayName: String
    }

    struct SharedKey: Codable, Equatable {
        var conversation: String
        var key: Data
        var title: String
    }

    struct Snapshot: Codable, Equatable {
        var hidePreview: Bool
        var contacts: [ContactKey]
        var shared: [SharedKey]
    }

    static func publish(snapshot: Snapshot, agreementPrivate: Data) {
        writeAgreement(agreementPrivate)
        guard let wrap = wrapKey() else { return }
        guard let plain = try? JSONEncoder().encode(snapshot),
              let sealed = try? AES.GCM.seal(plain, using: SymmetricKey(data: wrap)).combined
        else { return }
        guard let url = fileURL() else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? sealed.write(to: url, options: .atomic)
    }

    static func load() -> (snapshot: Snapshot, agreementPrivate: Data)? {
        guard let agreement = readAgreement(),
              let wrap = readWrapKey(),
              let url = fileURL(),
              let sealed = try? Data(contentsOf: url),
              let box = try? AES.GCM.SealedBox(combined: sealed),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: wrap)),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: plain)
        else { return nil }
        return (snapshot, agreement)
    }

    static func openPreview(userInfo: [AnyHashable: Any]) -> PushPreviewPlain? {
        guard let cipherText = userInfo["kodeCipher"] as? String,
              let cipher = Data(base64Encoded: cipherText),
              let conversation = userInfo["kodeConversation"] as? String,
              let loaded = load()
        else { return nil }
        if let shared = loaded.snapshot.shared.first(where: { $0.conversation == conversation }) {
            let key = ChatHistoryCrypto.sharedKey(groupKey: shared.key, conversation: conversation)
            return try? PushPreviewSeal.open(cipher, key: key)
        }
        guard let peers = ChatHistoryID.directPeers(conversation) else { return nil }
        let peerIdentity = loaded.snapshot.contacts.first(where: { $0.relayIdentity == peers.0 || $0.relayIdentity == peers.1 })
        guard let contact = peerIdentity,
              let agreement = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: loaded.agreementPrivate),
              let key = try? ChatHistoryCrypto.directKey(
                myAgreementPrivate: agreement,
                theirAgreementPublic: contact.agreementPub,
                conversation: conversation
              )
        else { return nil }
        return try? PushPreviewSeal.open(cipher, key: key)
    }

    static func hidePreview() -> Bool {
        load()?.snapshot.hidePreview ?? false
    }

    private static func fileURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("KODENotify", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    private static func wrapKey() -> Data? {
        if let existing = readWrapKey() { return existing }
        var bytes = Data(count: 32)
        let status = bytes.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, 32, base)
        }
        guard status == errSecSuccess else { return nil }
        writeKeychain(bytes, account: keyAccount)
        return readWrapKey()
    }

    private static func readWrapKey() -> Data? {
        readKeychain(account: keyAccount)
    }

    private static func writeAgreement(_ data: Data) {
        writeKeychain(data, account: agreementAccount)
    }

    private static func readAgreement() -> Data? {
        readKeychain(account: agreementAccount)
    }

    private static func accessGroup() -> String? {
        let configured = Bundle.main.object(forInfoDictionaryKey: "KODEKeychainAccessGroup") as? String
        if let configured {
            let value = configured.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.count > 10, !value.contains("$(") { return value }
        }
        return nil
    }

    private static func writeKeychain(_ data: Data, account: String) {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.kode.notify",
            kSecAttrAccount as String: account,
        ]
        if let group = accessGroup() {
            query[kSecAttrAccessGroup as String] = group
        }
        SecItemDelete(query as CFDictionary)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    private static func readKeychain(account: String) -> Data? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.kode.notify",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        if let group = accessGroup() {
            query[kSecAttrAccessGroup as String] = group
        }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }
}
