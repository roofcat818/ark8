import Foundation
import KODECore
import Security

enum KeychainStore {
    static var service: String { KODEIdentifiers.bundleID }

    static func set(_ data: Data, account: String) {
        for group in PersistenceFallback.accessGroupsToTry(configured: KODEIdentifiers.keychainAccessGroup) {
            delete(account, group: group)
            var query = baseQuery(account: account, group: group)
            query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            query[kSecValueData as String] = data
            let status = SecItemAdd(query as CFDictionary, nil)
            if status == errSecSuccess { return }
            NSLog("KODE keychain write failed status=%d group=%@", status, group ?? "default")
        }
    }

    static func get(_ account: String) -> Data? {
        for group in PersistenceFallback.accessGroupsToTry(configured: KODEIdentifiers.keychainAccessGroup) {
            var query = baseQuery(account: account, group: group)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var item: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &item)
            if status == errSecSuccess { return item as? Data }
            if status != errSecItemNotFound {
                NSLog("KODE keychain read failed status=%d group=%@", status, group ?? "default")
            }
        }
        return nil
    }

    static func delete(_ account: String) {
        for group in PersistenceFallback.accessGroupsToTry(configured: KODEIdentifiers.keychainAccessGroup) {
            delete(account, group: group)
        }
    }

    static func wipeAll() {
        for group in PersistenceFallback.accessGroupsToTry(configured: KODEIdentifiers.keychainAccessGroup) {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
            ]
            if let group {
                query[kSecAttrAccessGroup as String] = group
            }
            let status = SecItemDelete(query as CFDictionary)
            if status != errSecSuccess && status != errSecItemNotFound {
                NSLog("KODE keychain wipe failed status=%d group=%@", status, group ?? "default")
            }
        }
    }

    private static func delete(_ account: String, group: String?) {
        SecItemDelete(baseQuery(account: account, group: group) as CFDictionary)
    }

    private static func baseQuery(account: String, group: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let group {
            query[kSecAttrAccessGroup as String] = group
        }
        return query
    }
}
