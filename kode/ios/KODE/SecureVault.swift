import Foundation
import CryptoKit
import KODECore

final class SecureVault {
    private let fileURL: URL
    private var key: SymmetricKey
    private let lock = NSLock()
    private(set) var storeUnreadable = false

    init() {
        Hardening.applyProcessWide()
        fileURL = Hardening.vaultDirectory().appendingPathComponent("store.sealed")
        Hardening.excludeFromBackup(fileURL)
        if let existing = KeychainStore.get("vault.symmetric") {
            key = SymmetricKey(data: existing)
        } else if FileManager.default.fileExists(atPath: fileURL.path) {
            // A missing key must not mint a replacement and then overwrite the sealed store.
            key = SymmetricKey(size: .bits256)
            storeUnreadable = true
        } else {
            let fresh = SymmetricKey(size: .bits256)
            fresh.withUnsafeBytes { KeychainStore.set(Data($0), account: "vault.symmetric") }
            key = fresh
            if KeychainStore.get("vault.symmetric") == nil {
                storeUnreadable = true
            }
        }
    }

    struct Snapshot: Codable {
        var contacts: [Contact]
        var messages: [ChatMessage]
        var calls: [CallRecord]
        var profile: ProfileState
        var settings: KODESettings
        var sessions: [String: RatchetState]
        var onboarded: Bool
        var groups: [KodeGroup] = []
        var alanlar: [KodeAlan] = []
        var feedItems: [KodeFeedItem] = []
        var feedKeys: [String: Data] = [:]
        var outbox: [OutboxItem] = []
        var pendingInvites: [PendingInvite] = []
        var feedActivity: [FeedActivityItem] = []

        enum CodingKeys: String, CodingKey {
            case contacts, messages, calls, profile, settings, sessions, onboarded
            case groups, alanlar, feedItems, feedKeys, outbox, pendingInvites, feedActivity
        }

        init(
            contacts: [Contact],
            messages: [ChatMessage],
            calls: [CallRecord],
            profile: ProfileState,
            settings: KODESettings,
            sessions: [String: RatchetState],
            onboarded: Bool,
            groups: [KodeGroup] = [],
            alanlar: [KodeAlan] = [],
            feedItems: [KodeFeedItem] = [],
            feedKeys: [String: Data] = [:],
            outbox: [OutboxItem] = [],
            pendingInvites: [PendingInvite] = [],
            feedActivity: [FeedActivityItem] = []
        ) {
            self.contacts = contacts
            self.messages = messages
            self.calls = calls
            self.profile = profile
            self.settings = settings
            self.sessions = sessions
            self.onboarded = onboarded
            self.groups = groups
            self.alanlar = alanlar
            self.feedItems = feedItems
            self.feedKeys = feedKeys
            self.outbox = outbox
            self.pendingInvites = pendingInvites
            self.feedActivity = feedActivity
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            contacts = try c.decode([Contact].self, forKey: .contacts)
            messages = try c.decode([ChatMessage].self, forKey: .messages)
            calls = try c.decode([CallRecord].self, forKey: .calls)
            profile = try c.decode(ProfileState.self, forKey: .profile)
            settings = try c.decode(KODESettings.self, forKey: .settings)
            sessions = try c.decode([String: RatchetState].self, forKey: .sessions)
            onboarded = try c.decode(Bool.self, forKey: .onboarded)
            groups = try c.decodeIfPresent([KodeGroup].self, forKey: .groups) ?? []
            alanlar = try c.decodeIfPresent([KodeAlan].self, forKey: .alanlar) ?? []
            feedItems = try c.decodeIfPresent([KodeFeedItem].self, forKey: .feedItems) ?? []
            feedKeys = try c.decodeIfPresent([String: Data].self, forKey: .feedKeys) ?? [:]
            outbox = try c.decodeIfPresent([OutboxItem].self, forKey: .outbox) ?? []
            pendingInvites = try c.decodeIfPresent([PendingInvite].self, forKey: .pendingInvites) ?? []
            feedActivity = try c.decodeIfPresent([FeedActivityItem].self, forKey: .feedActivity) ?? []
        }
    }

    func load() -> Snapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard let sealed = try? Data(contentsOf: fileURL) else { return nil }
        do {
            let box = try AES.GCM.SealedBox(combined: sealed)
            let plain = try AES.GCM.open(box, using: key)
            return try JSONDecoder().decode(Snapshot.self, from: plain)
        } catch {
            return nil
        }
    }

    func save(_ snapshot: Snapshot) {
        lock.lock()
        defer { lock.unlock() }
        guard !storeUnreadable else { return }
        do {
            let plain = try JSONEncoder().encode(snapshot)
            let sealed = try AES.GCM.seal(plain, using: key)
            guard var combined = sealed.combined else { return }
            try combined.write(to: fileURL, options: .atomic)
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: fileURL.path)
            Hardening.excludeFromBackup(fileURL)
            MemoryZeroize.wipe(&combined)
        } catch {
            return
        }
    }

    func wipeFiles() {
        lock.lock()
        defer { lock.unlock() }
        let dir = Hardening.vaultDirectory()
        if let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for item in items {
                if var data = try? Data(contentsOf: item) {
                    MemoryZeroize.wipe(&data)
                }
                try? FileManager.default.removeItem(at: item)
            }
        }
        try? FileManager.default.removeItem(at: fileURL)
    }

    func rotateKeyAfterWipe() {
        lock.lock()
        defer { lock.unlock() }
        let fresh = SymmetricKey(size: .bits256)
        fresh.withUnsafeBytes { KeychainStore.set(Data($0), account: "vault.symmetric") }
        key = fresh
    }

    func writeBlob(_ data: Data, name: String) -> String {
        var url = Hardening.vaultDirectory().appendingPathComponent(name)
        try? data.write(to: url, options: .atomic)
        Hardening.excludeFromBackup(url)
        return name
    }

    func readBlob(_ name: String) -> Data? {
        let url = Hardening.vaultDirectory().appendingPathComponent(name)
        return try? Data(contentsOf: url)
    }

    func deleteBlob(_ name: String) {
        let url = Hardening.vaultDirectory().appendingPathComponent(name)
        if var data = try? Data(contentsOf: url) {
            MemoryZeroize.wipe(&data)
        }
        try? FileManager.default.removeItem(at: url)
    }

    func cacheBytes() -> Int64 {
        let dir = Hardening.vaultDirectory()
        guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        return items.reduce(0) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + Int64(size)
        }
    }
}
