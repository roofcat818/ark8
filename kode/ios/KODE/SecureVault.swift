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

    struct CloudBackupPayload: Codable {
        var schemaVersion: Int = 1
        var createdAt: Date = Date()
        var username: String = ""
        var contacts: [Contact] = []
        var messages: [ChatMessage] = []
        var calls: [CallRecord] = []
        var profile: ProfileState = ProfileState()
        var profilePhotoData: Data? = nil
        var settings: KODESettings = KODESettings()
        var sessions: [String: RatchetState] = [:]
        var groups: [KodeGroup] = []
        var alanlar: [KodeAlan] = []
        var feedItems: [KodeFeedItem] = []
        var feedKeys: [String: Data] = [:]
        var ownFeedKey: Data? = nil
        var pendingInvites: [PendingInvite] = []
        var feedActivity: [FeedActivityItem] = []
        var keptMessageIDs: [String] = []
        var seenStoryIDs: [String] = []
        var pinnedChatIDs: [String] = []
        var nudgeMutedChatIDs: [String] = []
        var mutedChats: [String: Double] = [:]
        var chatLastRead: [String: Double] = [:]
        var worldRulesAccepted: Bool = false
        var ownedSparkItems: [String] = []

        enum CodingKeys: String, CodingKey {
            case schemaVersion, createdAt, username, contacts, messages, calls, profile, profilePhotoData
            case settings, sessions, groups, alanlar, feedItems, feedKeys, ownFeedKey
            case pendingInvites, feedActivity, keptMessageIDs, seenStoryIDs, pinnedChatIDs
            case nudgeMutedChatIDs, mutedChats, chatLastRead, worldRulesAccepted, ownedSparkItems
        }

        init(
            schemaVersion: Int = 1,
            createdAt: Date = Date(),
            username: String = "",
            contacts: [Contact] = [],
            messages: [ChatMessage] = [],
            calls: [CallRecord] = [],
            profile: ProfileState = ProfileState(),
            profilePhotoData: Data? = nil,
            settings: KODESettings = KODESettings(),
            sessions: [String: RatchetState] = [:],
            groups: [KodeGroup] = [],
            alanlar: [KodeAlan] = [],
            feedItems: [KodeFeedItem] = [],
            feedKeys: [String: Data] = [:],
            ownFeedKey: Data? = nil,
            pendingInvites: [PendingInvite] = [],
            feedActivity: [FeedActivityItem] = [],
            keptMessageIDs: [String] = [],
            seenStoryIDs: [String] = [],
            pinnedChatIDs: [String] = [],
            nudgeMutedChatIDs: [String] = [],
            mutedChats: [String: Double] = [:],
            chatLastRead: [String: Double] = [:],
            worldRulesAccepted: Bool = false,
            ownedSparkItems: [String] = []
        ) {
            self.schemaVersion = schemaVersion
            self.createdAt = createdAt
            self.username = username
            self.contacts = contacts
            self.messages = messages
            self.calls = calls
            self.profile = profile
            self.profilePhotoData = profilePhotoData
            self.settings = settings
            self.sessions = sessions
            self.groups = groups
            self.alanlar = alanlar
            self.feedItems = feedItems
            self.feedKeys = feedKeys
            self.ownFeedKey = ownFeedKey
            self.pendingInvites = pendingInvites
            self.feedActivity = feedActivity
            self.keptMessageIDs = keptMessageIDs
            self.seenStoryIDs = seenStoryIDs
            self.pinnedChatIDs = pinnedChatIDs
            self.nudgeMutedChatIDs = nudgeMutedChatIDs
            self.mutedChats = mutedChats
            self.chatLastRead = chatLastRead
            self.worldRulesAccepted = worldRulesAccepted
            self.ownedSparkItems = ownedSparkItems
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
            createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
            username = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
            contacts = try c.decodeIfPresent([Contact].self, forKey: .contacts) ?? []
            messages = try c.decodeIfPresent([ChatMessage].self, forKey: .messages) ?? []
            calls = try c.decodeIfPresent([CallRecord].self, forKey: .calls) ?? []
            profile = try c.decodeIfPresent(ProfileState.self, forKey: .profile) ?? ProfileState()
            profilePhotoData = try c.decodeIfPresent(Data.self, forKey: .profilePhotoData)
            settings = try c.decodeIfPresent(KODESettings.self, forKey: .settings) ?? KODESettings()
            sessions = try c.decodeIfPresent([String: RatchetState].self, forKey: .sessions) ?? [:]
            groups = try c.decodeIfPresent([KodeGroup].self, forKey: .groups) ?? []
            alanlar = try c.decodeIfPresent([KodeAlan].self, forKey: .alanlar) ?? []
            feedItems = try c.decodeIfPresent([KodeFeedItem].self, forKey: .feedItems) ?? []
            feedKeys = try c.decodeIfPresent([String: Data].self, forKey: .feedKeys) ?? [:]
            ownFeedKey = try c.decodeIfPresent(Data.self, forKey: .ownFeedKey)
            pendingInvites = try c.decodeIfPresent([PendingInvite].self, forKey: .pendingInvites) ?? []
            feedActivity = try c.decodeIfPresent([FeedActivityItem].self, forKey: .feedActivity) ?? []
            keptMessageIDs = try c.decodeIfPresent([String].self, forKey: .keptMessageIDs) ?? []
            seenStoryIDs = try c.decodeIfPresent([String].self, forKey: .seenStoryIDs) ?? []
            pinnedChatIDs = try c.decodeIfPresent([String].self, forKey: .pinnedChatIDs) ?? []
            nudgeMutedChatIDs = try c.decodeIfPresent([String].self, forKey: .nudgeMutedChatIDs) ?? []
            mutedChats = try c.decodeIfPresent([String: Double].self, forKey: .mutedChats) ?? [:]
            chatLastRead = try c.decodeIfPresent([String: Double].self, forKey: .chatLastRead) ?? [:]
            worldRulesAccepted = try c.decodeIfPresent(Bool.self, forKey: .worldRulesAccepted) ?? false
            ownedSparkItems = try c.decodeIfPresent([String].self, forKey: .ownedSparkItems) ?? []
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
