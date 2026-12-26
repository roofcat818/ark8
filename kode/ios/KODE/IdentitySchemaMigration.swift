import Foundation
import CryptoKit
import KODECore

enum IdentitySchemaMigration {
    static let preservedThemeKey = "kode.migrated.theme"
    static let preservedLanguageKey = "kode.migrated.language"
    static let preservedAccentKey = "kode.migrated.accent"

    static func run(defaults: UserDefaults = .standard) {
        let stored = defaults.object(forKey: IdentitySchema.versionKey) as? Int
        let vaultURL = Hardening.vaultDirectory().appendingPathComponent("store.sealed")
        let legacy = FileManager.default.fileExists(atPath: vaultURL.path)
            || KeychainStore.get("id.agreement") != nil
            || KeychainStore.get("id.signing") != nil
            || KeychainStore.get("vault.symmetric") != nil
        if IdentitySchema.shouldReset(storedVersion: stored, legacyDataPresent: legacy) {
            preserveAppearance(vaultURL: vaultURL, defaults: defaults)
            wipeLegacy()
        }
        defaults.set(IdentitySchema.current, forKey: IdentitySchema.versionKey)
    }

    static func applyPreservedAppearance(to settings: inout KODESettings, defaults: UserDefaults = .standard) {
        if let theme = defaults.string(forKey: preservedThemeKey), let kind = AppThemeKind(rawValue: theme) {
            settings.theme = kind
        }
        if let language = defaults.string(forKey: preservedLanguageKey), !language.isEmpty {
            settings.language = language
        }
        if let accent = defaults.string(forKey: preservedAccentKey), !accent.isEmpty {
            settings.accentHex = accent
        }
        defaults.removeObject(forKey: preservedThemeKey)
        defaults.removeObject(forKey: preservedLanguageKey)
        defaults.removeObject(forKey: preservedAccentKey)
    }

    private static func preserveAppearance(vaultURL: URL, defaults: UserDefaults) {
        guard
            let keyData = KeychainStore.get("vault.symmetric"),
            let sealed = try? Data(contentsOf: vaultURL),
            let box = try? AES.GCM.SealedBox(combined: sealed),
            let plain = try? AES.GCM.open(box, using: SymmetricKey(data: keyData)),
            let snap = try? JSONDecoder().decode(SecureVault.Snapshot.self, from: plain)
        else { return }
        defaults.set(snap.settings.theme.rawValue, forKey: preservedThemeKey)
        defaults.set(snap.settings.language, forKey: preservedLanguageKey)
        defaults.set(snap.settings.accentHex, forKey: preservedAccentKey)
    }

    private static func wipeLegacy() {
        let dir = Hardening.vaultDirectory()
        if let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for item in items {
                if var data = try? Data(contentsOf: item) {
                    MemoryZeroize.wipe(&data)
                }
                try? FileManager.default.removeItem(at: item)
            }
        }
        KeychainStore.wipeAll()
    }
}
