import Foundation
import CryptoKit
import KODECore

enum KodeDictionary {
    static func fromPairs<Key: Hashable, Value>(_ pairs: [(Key, Value)]) -> [Key: Value] {
        var out: [Key: Value] = [:]
        out.reserveCapacity(pairs.count)
        for (key, value) in pairs { out[key] = value }
        return out
    }
}

final class SecureVault {
    private let fileURL: URL
    private var key: SymmetricKey
    private let lock = NSLock()
    private(set) var storeUnreadable = false
    var storeFilePresent: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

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
        var pinnedMessageIDs: [String: String] = [:]
        var threadPolls: [String: KodePollState] = [:]
        var closeFriendIDs: [String] = []
        var feedItemKeys: [String: Data] = [:]
        var chatDrafts: [String: String] = [:]
        var alanKodiSaved: [String: [AlanKodiSavedItem]] = [:]
        var alanKodiLogs: [String: [AlanKodiLine]] = [:]
        var deletedMessageTombstones: [String: Double] = [:]
        var alanKodiSavedDeletedIDs: [String] = []
        var plaintextSecretsMigrated = false
        var chatDraftsStored = false
        var alanKodiSavedStored = false
        var alanKodiLogsStored = false
        var alanKodiSavedDeletedIDsStored = false

        enum CodingKeys: String, CodingKey {
            case contacts, messages, calls, profile, settings, sessions, onboarded
            case groups, alanlar, feedItems, feedKeys, outbox, pendingInvites, feedActivity
            case pinnedMessageIDs, threadPolls, closeFriendIDs, feedItemKeys
            case chatDrafts, alanKodiSaved, alanKodiLogs, deletedMessageTombstones
            case alanKodiSavedDeletedIDs, plaintextSecretsMigrated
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
            feedActivity: [FeedActivityItem] = [],
            pinnedMessageIDs: [String: String] = [:],
            threadPolls: [String: KodePollState] = [:],
            closeFriendIDs: [String] = [],
            feedItemKeys: [String: Data] = [:],
            chatDrafts: [String: String] = [:],
            alanKodiSaved: [String: [AlanKodiSavedItem]] = [:],
            alanKodiLogs: [String: [AlanKodiLine]] = [:],
            deletedMessageTombstones: [String: Double] = [:],
            alanKodiSavedDeletedIDs: [String] = [],
            plaintextSecretsMigrated: Bool = false,
            chatDraftsStored: Bool = true,
            alanKodiSavedStored: Bool = true,
            alanKodiLogsStored: Bool = true,
            alanKodiSavedDeletedIDsStored: Bool = true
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
            self.pinnedMessageIDs = pinnedMessageIDs
            self.threadPolls = threadPolls
            self.closeFriendIDs = closeFriendIDs
            self.feedItemKeys = feedItemKeys
            self.chatDrafts = chatDrafts
            self.alanKodiSaved = alanKodiSaved
            self.alanKodiLogs = alanKodiLogs
            self.deletedMessageTombstones = deletedMessageTombstones
            self.alanKodiSavedDeletedIDs = alanKodiSavedDeletedIDs
            self.plaintextSecretsMigrated = plaintextSecretsMigrated
            self.chatDraftsStored = chatDraftsStored
            self.alanKodiSavedStored = alanKodiSavedStored
            self.alanKodiLogsStored = alanKodiLogsStored
            self.alanKodiSavedDeletedIDsStored = alanKodiSavedDeletedIDsStored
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
            pinnedMessageIDs = try c.decodeIfPresent([String: String].self, forKey: .pinnedMessageIDs) ?? [:]
            threadPolls = try c.decodeIfPresent([String: KodePollState].self, forKey: .threadPolls) ?? [:]
            closeFriendIDs = try c.decodeIfPresent([String].self, forKey: .closeFriendIDs) ?? []
            feedItemKeys = try c.decodeIfPresent([String: Data].self, forKey: .feedItemKeys) ?? [:]
            chatDraftsStored = c.contains(.chatDrafts)
            alanKodiSavedStored = c.contains(.alanKodiSaved)
            alanKodiLogsStored = c.contains(.alanKodiLogs)
            alanKodiSavedDeletedIDsStored = c.contains(.alanKodiSavedDeletedIDs)
            chatDrafts = try c.decodeIfPresent([String: String].self, forKey: .chatDrafts) ?? [:]
            alanKodiSaved = try c.decodeIfPresent([String: [AlanKodiSavedItem]].self, forKey: .alanKodiSaved) ?? [:]
            alanKodiLogs = try c.decodeIfPresent([String: [AlanKodiLine]].self, forKey: .alanKodiLogs) ?? [:]
            deletedMessageTombstones = try c.decodeIfPresent([String: Double].self, forKey: .deletedMessageTombstones) ?? [:]
            alanKodiSavedDeletedIDs = try c.decodeIfPresent([String].self, forKey: .alanKodiSavedDeletedIDs) ?? []
            plaintextSecretsMigrated = try c.decodeIfPresent(Bool.self, forKey: .plaintextSecretsMigrated) ?? false
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(contacts, forKey: .contacts)
            try c.encode(messages, forKey: .messages)
            try c.encode(calls, forKey: .calls)
            try c.encode(profile, forKey: .profile)
            try c.encode(settings, forKey: .settings)
            try c.encode(sessions, forKey: .sessions)
            try c.encode(onboarded, forKey: .onboarded)
            try c.encode(groups, forKey: .groups)
            try c.encode(alanlar, forKey: .alanlar)
            try c.encode(feedItems, forKey: .feedItems)
            try c.encode(feedKeys, forKey: .feedKeys)
            try c.encode(outbox, forKey: .outbox)
            try c.encode(pendingInvites, forKey: .pendingInvites)
            try c.encode(feedActivity, forKey: .feedActivity)
            try c.encode(pinnedMessageIDs, forKey: .pinnedMessageIDs)
            try c.encode(threadPolls, forKey: .threadPolls)
            try c.encode(closeFriendIDs, forKey: .closeFriendIDs)
            try c.encode(feedItemKeys, forKey: .feedItemKeys)
            try c.encode(chatDrafts, forKey: .chatDrafts)
            try c.encode(alanKodiSaved, forKey: .alanKodiSaved)
            try c.encode(alanKodiLogs, forKey: .alanKodiLogs)
            try c.encode(deletedMessageTombstones, forKey: .deletedMessageTombstones)
            try c.encode(alanKodiSavedDeletedIDs, forKey: .alanKodiSavedDeletedIDs)
            try c.encode(plaintextSecretsMigrated, forKey: .plaintextSecretsMigrated)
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
        var pinnedMessageIDs: [String: String] = [:]
        var threadPolls: [String: KodePollState] = [:]
        var closeFriendIDs: [String] = []
        var pinnedAlanIDs: [String] = []
        var chatDrafts: [String: String] = [:]
        var sparkWishlist: [String] = []
        var circleTombstones: [String] = []
        /// Spotify link for this account only. Sealed with the rest of the backup.
        var spotifyAccountID: String = ""
        var spotifyRefresh: String = ""
        var spotifyAccess: String = ""
        var spotifyExpiry: String = ""
        var spotifyUpdatedAt: Double = 0
        var spotifyDisconnected: Bool = false
        /// Private Alan Kodi /sakla items, keyed by Alan id.
        var alanKodiSaved: [String: [AlanKodiSavedItem]] = [:]
        /// Deleted saved-item ids. A deletion on one device removes the item everywhere.
        var alanKodiSavedDeletedIDs: [String] = []
        var deletedMessageTombstones: [String: Double] = [:]

        enum CodingKeys: String, CodingKey {
            case schemaVersion, createdAt, username, contacts, messages, calls, profile, profilePhotoData
            case settings, sessions, groups, alanlar, feedItems, feedKeys, ownFeedKey
            case pendingInvites, feedActivity, keptMessageIDs, seenStoryIDs, pinnedChatIDs
            case nudgeMutedChatIDs, mutedChats, chatLastRead, worldRulesAccepted, ownedSparkItems
            case pinnedMessageIDs, threadPolls, closeFriendIDs, pinnedAlanIDs, chatDrafts, sparkWishlist, circleTombstones
            case spotifyAccountID, spotifyRefresh, spotifyAccess, spotifyExpiry, spotifyUpdatedAt, spotifyDisconnected
            case alanKodiSaved, alanKodiSavedDeletedIDs, deletedMessageTombstones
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
            ownedSparkItems: [String] = [],
            pinnedMessageIDs: [String: String] = [:],
            threadPolls: [String: KodePollState] = [:],
            closeFriendIDs: [String] = [],
            pinnedAlanIDs: [String] = [],
            chatDrafts: [String: String] = [:],
            sparkWishlist: [String] = [],
            circleTombstones: [String] = [],
            spotifyAccountID: String = "",
            spotifyRefresh: String = "",
            spotifyAccess: String = "",
            spotifyExpiry: String = "",
            spotifyUpdatedAt: Double = 0,
            spotifyDisconnected: Bool = false,
            alanKodiSaved: [String: [AlanKodiSavedItem]] = [:],
            alanKodiSavedDeletedIDs: [String] = [],
            deletedMessageTombstones: [String: Double] = [:]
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
            self.pinnedMessageIDs = pinnedMessageIDs
            self.threadPolls = threadPolls
            self.closeFriendIDs = closeFriendIDs
            self.pinnedAlanIDs = pinnedAlanIDs
            self.chatDrafts = chatDrafts
            self.sparkWishlist = sparkWishlist
            self.circleTombstones = circleTombstones
            self.spotifyAccountID = spotifyAccountID
            self.spotifyRefresh = spotifyRefresh
            self.spotifyAccess = spotifyAccess
            self.spotifyExpiry = spotifyExpiry
            self.spotifyUpdatedAt = spotifyUpdatedAt
            self.spotifyDisconnected = spotifyDisconnected
            self.alanKodiSaved = alanKodiSaved
            self.alanKodiSavedDeletedIDs = alanKodiSavedDeletedIDs
            self.deletedMessageTombstones = deletedMessageTombstones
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
            pinnedMessageIDs = try c.decodeIfPresent([String: String].self, forKey: .pinnedMessageIDs) ?? [:]
            threadPolls = try c.decodeIfPresent([String: KodePollState].self, forKey: .threadPolls) ?? [:]
            closeFriendIDs = try c.decodeIfPresent([String].self, forKey: .closeFriendIDs) ?? []
            pinnedAlanIDs = try c.decodeIfPresent([String].self, forKey: .pinnedAlanIDs) ?? []
            chatDrafts = try c.decodeIfPresent([String: String].self, forKey: .chatDrafts) ?? [:]
            sparkWishlist = try c.decodeIfPresent([String].self, forKey: .sparkWishlist) ?? []
            circleTombstones = try c.decodeIfPresent([String].self, forKey: .circleTombstones) ?? []
            spotifyAccountID = try c.decodeIfPresent(String.self, forKey: .spotifyAccountID) ?? ""
            spotifyRefresh = try c.decodeIfPresent(String.self, forKey: .spotifyRefresh) ?? ""
            spotifyAccess = try c.decodeIfPresent(String.self, forKey: .spotifyAccess) ?? ""
            spotifyExpiry = try c.decodeIfPresent(String.self, forKey: .spotifyExpiry) ?? ""
            spotifyUpdatedAt = try c.decodeIfPresent(Double.self, forKey: .spotifyUpdatedAt) ?? 0
            spotifyDisconnected = try c.decodeIfPresent(Bool.self, forKey: .spotifyDisconnected) ?? false
            alanKodiSaved = try c.decodeIfPresent([String: [AlanKodiSavedItem]].self, forKey: .alanKodiSaved) ?? [:]
            alanKodiSavedDeletedIDs = try c.decodeIfPresent([String].self, forKey: .alanKodiSavedDeletedIDs) ?? []
            deletedMessageTombstones = try c.decodeIfPresent([String: Double].self, forKey: .deletedMessageTombstones) ?? [:]
        }

        func contentDigest() -> String {
            var normalized = self
            normalized.createdAt = Date(timeIntervalSince1970: 0)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            guard let data = try? encoder.encode(normalized) else { return "" }
            return VaultBackupGuard.contentDigest(canonicalJSON: data)
        }

        static func merged(local: CloudBackupPayload, server: CloudBackupPayload) -> CloudBackupPayload {
            var mergedContactsByID: [String: Contact] = KodeDictionary.fromPairs(server.contacts.map { ($0.id, $0) })
            for contact in local.contacts {
                if var existing = mergedContactsByID[contact.id] {
                    var combined = contact
                    if combined.displayName.isEmpty { combined.displayName = existing.displayName }
                    if combined.localNickname.isEmpty { combined.localNickname = existing.localNickname }
                    if combined.photoFile == nil { combined.photoFile = existing.photoFile }
                    if combined.inboxToken.isEmpty { combined.inboxToken = existing.inboxToken }
                    existing = combined
                    mergedContactsByID[contact.id] = existing
                } else {
                    mergedContactsByID[contact.id] = contact
                }
            }
            let contactOrder = VaultBackupGuard.mergeOrderedIDs(
                local: local.contacts.map(\.id),
                server: server.contacts.map(\.id)
            )
            let mergedContacts = contactOrder.compactMap { mergedContactsByID[$0] }

            var mergedGroupsByID: [String: KodeGroup] = KodeDictionary.fromPairs(server.groups.map { ($0.id, $0) })
            for group in local.groups {
                if let existing = mergedGroupsByID[group.id] {
                    var combined = group.configEpoch >= existing.configEpoch ? group : existing
                    var memberByID = KodeDictionary.fromPairs(existing.members.map { ($0.id, $0) })
                    for member in group.members { memberByID[member.id] = member }
                    let memberOrder = VaultBackupGuard.mergeOrderedIDs(
                        local: group.members.map(\.id),
                        server: existing.members.map(\.id)
                    )
                    combined.members = memberOrder.compactMap { memberByID[$0] }
                    mergedGroupsByID[group.id] = combined
                } else {
                    mergedGroupsByID[group.id] = group
                }
            }
            let groupOrder = VaultBackupGuard.mergeOrderedIDs(
                local: local.groups.map(\.id),
                server: server.groups.map(\.id)
            )
            let tombstones = Set(local.circleTombstones).union(server.circleTombstones)
            let mergedGroups = groupOrder.compactMap { mergedGroupsByID[$0] }.filter { !tombstones.contains($0.id) }

            var mergedAlanByID: [String: KodeAlan] = KodeDictionary.fromPairs(server.alanlar.map { ($0.id, $0) })
            for alan in local.alanlar {
                if let existing = mergedAlanByID[alan.id] {
                    var combined = alan
                    var memberByID = KodeDictionary.fromPairs(existing.members.map { ($0.id, $0) })
                    for member in alan.members { memberByID[member.id] = member }
                    let memberOrder = VaultBackupGuard.mergeOrderedIDs(
                        local: alan.members.map(\.id),
                        server: existing.members.map(\.id)
                    )
                    combined.members = memberOrder.compactMap { memberByID[$0] }
                    var roomByID = KodeDictionary.fromPairs(existing.rooms.map { ($0.id, $0) })
                    for room in alan.rooms { roomByID[room.id] = room }
                    let roomOrder = VaultBackupGuard.mergeOrderedIDs(
                        local: alan.rooms.map(\.id),
                        server: existing.rooms.map(\.id)
                    )
                    combined.rooms = roomOrder.compactMap { roomByID[$0] }
                    combined.deletedRoomIDs = AlanRoomRules.mergeTombstones(existing.deletedRoomIDs, alan.deletedRoomIDs)
                    combined.dropDeletedRooms()
                    if combined.sparkAvatarCharacter != nil {
                        combined.iconJPEG = nil
                    } else if combined.iconJPEG != nil {
                        combined.iconStyle = nil
                    } else {
                        if combined.iconJPEG == nil { combined.iconJPEG = existing.iconJPEG }
                        if combined.iconStyle == nil { combined.iconStyle = existing.iconStyle }
                    }
                    mergedAlanByID[alan.id] = combined
                } else {
                    mergedAlanByID[alan.id] = alan
                }
            }
            let alanOrder = VaultBackupGuard.mergeOrderedIDs(
                local: local.alanlar.map(\.id),
                server: server.alanlar.map(\.id)
            )
            let mergedAlanlar = alanOrder.compactMap { mergedAlanByID[$0] }.filter { !tombstones.contains($0.id) }

            let mergedTombstones = VaultBackupGuard.mergeMessageTombstones(
                local: local.deletedMessageTombstones,
                server: server.deletedMessageTombstones
            )
            var msgByID: [String: ChatMessage] = KodeDictionary.fromPairs(server.messages.map { ($0.id, $0) })
            for msg in local.messages {
                msgByID[msg.id] = msg
            }
            let mergedMessages = VaultBackupGuard.messagesSurvivingTombstones(
                Array(msgByID.values),
                id: { $0.id },
                tombstones: mergedTombstones
            ).sorted { $0.createdAt < $1.createdAt }
            let validMsgIDs = Set(mergedMessages.map(\.id))
            let mergedKept = Array(Set(local.keptMessageIDs).union(server.keptMessageIDs).intersection(validMsgIDs)).sorted()

            var callByID: [String: CallRecord] = KodeDictionary.fromPairs(server.calls.map { ($0.id, $0) })
            for call in local.calls { callByID[call.id] = call }
            let mergedCalls = callByID.values.sorted { $0.startedAt > $1.startedAt }

            var feedByID: [String: KodeFeedItem] = KodeDictionary.fromPairs(server.feedItems.map { ($0.id, $0) })
            for item in local.feedItems {
                if let existing = feedByID[item.id] {
                    var combined = item
                    combined.liked = item.liked || existing.liked
                    combined.viewCount = max(item.viewCount, existing.viewCount)
                    if let lc = item.likeCount, let ec = existing.likeCount {
                        combined.likeCount = max(lc, ec)
                    } else {
                        combined.likeCount = item.likeCount ?? existing.likeCount
                    }
                    var commentByID = KodeDictionary.fromPairs(existing.comments.map { ($0.id, $0) })
                    for c in item.comments { commentByID[c.id] = c }
                    combined.comments = commentByID.values.sorted { $0.createdAt < $1.createdAt }
                    feedByID[item.id] = combined
                } else {
                    feedByID[item.id] = item
                }
            }
            let mergedFeed = feedByID.values.sorted { $0.createdAt > $1.createdAt }

            var mergedFeedKeys = server.feedKeys
            for (k, v) in local.feedKeys where v.count == 32 {
                mergedFeedKeys[k] = v
            }
            let mergedOwnFeedKey = (local.ownFeedKey?.count == 32 ? local.ownFeedKey : nil)
                ?? (server.ownFeedKey?.count == 32 ? server.ownFeedKey : nil)

            var inviteByID: [String: PendingInvite] = KodeDictionary.fromPairs(server.pendingInvites.map { ($0.id, $0) })
            for inv in local.pendingInvites { inviteByID[inv.id] = inv }
            let mergedInvites = inviteByID.values.sorted { $0.createdAt > $1.createdAt }

            var activityByID: [String: FeedActivityItem] = KodeDictionary.fromPairs(server.feedActivity.map { ($0.id, $0) })
            for act in local.feedActivity {
                if let existing = activityByID[act.id] {
                    var combined = act
                    combined.read = act.read || existing.read
                    activityByID[act.id] = combined
                } else {
                    activityByID[act.id] = act
                }
            }
            let mergedActivity = activityByID.values.sorted { $0.createdAt > $1.createdAt }

            var mergedSessions = server.sessions
            for (peer, state) in local.sessions {
                if let existing = mergedSessions[peer] {
                    let localScore = state.sendCount &+ state.recvCount
                    let serverScore = existing.sendCount &+ existing.recvCount
                    mergedSessions[peer] = localScore >= serverScore ? state : existing
                } else {
                    mergedSessions[peer] = state
                }
            }

            let spotifyWinner = local.spotifyUpdatedAt >= server.spotifyUpdatedAt ? local : server
            let savedDeleted = Array(Set(local.alanKodiSavedDeletedIDs).union(server.alanKodiSavedDeletedIDs)).sorted()
            let deletedSaved = Set(savedDeleted)
            var mergedSaved: [String: [AlanKodiSavedItem]] = [:]
            for alanID in Set(local.alanKodiSaved.keys).union(server.alanKodiSaved.keys) {
                var byID: [String: AlanKodiSavedItem] = [:]
                for item in (server.alanKodiSaved[alanID] ?? []) + (local.alanKodiSaved[alanID] ?? []) where !deletedSaved.contains(item.id) {
                    byID[item.id] = item
                }
                let items = byID.values.sorted { $0.savedAt < $1.savedAt }
                if !items.isEmpty { mergedSaved[alanID] = items }
            }

            var mergedProfile = local.profile
            if mergedProfile.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                mergedProfile.displayName = server.profile.displayName
            }
            let mergedPhotoData: Data?
            if let localPhoto = local.profilePhotoData, !localPhoto.isEmpty {
                mergedPhotoData = localPhoto
            } else if local.contacts.isEmpty && local.messages.isEmpty && mergedProfile.photoFile == nil, let serverPhoto = server.profilePhotoData, !serverPhoto.isEmpty {
                mergedPhotoData = serverPhoto
                mergedProfile.photoFile = server.profile.photoFile
            } else {
                mergedPhotoData = local.profilePhotoData
            }

            return CloudBackupPayload(
                schemaVersion: max(local.schemaVersion, server.schemaVersion),
                createdAt: Date(),
                username: local.username.isEmpty ? server.username : local.username,
                contacts: mergedContacts,
                messages: mergedMessages,
                calls: mergedCalls,
                profile: mergedProfile,
                profilePhotoData: mergedPhotoData,
                settings: local.settings,
                sessions: mergedSessions,
                groups: mergedGroups,
                alanlar: mergedAlanlar,
                feedItems: mergedFeed,
                feedKeys: mergedFeedKeys,
                ownFeedKey: mergedOwnFeedKey,
                pendingInvites: mergedInvites,
                feedActivity: mergedActivity,
                keptMessageIDs: mergedKept,
                seenStoryIDs: Array(Set(local.seenStoryIDs).union(server.seenStoryIDs).prefix(200)).sorted(),
                pinnedChatIDs: VaultBackupGuard.mergeOrderedIDs(local: local.pinnedChatIDs, server: server.pinnedChatIDs),
                nudgeMutedChatIDs: Array(Set(local.nudgeMutedChatIDs).union(server.nudgeMutedChatIDs)).sorted(),
                mutedChats: VaultBackupGuard.mergeTimestamps(local: local.mutedChats, server: server.mutedChats),
                chatLastRead: VaultBackupGuard.mergeTimestamps(local: local.chatLastRead, server: server.chatLastRead),
                worldRulesAccepted: local.worldRulesAccepted || server.worldRulesAccepted,
                ownedSparkItems: Array(Set(local.ownedSparkItems).union(server.ownedSparkItems)).sorted(),
                pinnedMessageIDs: local.pinnedMessageIDs.merging(server.pinnedMessageIDs) { localValue, _ in localValue },
                threadPolls: server.threadPolls.merging(local.threadPolls) { _, localValue in localValue },
                closeFriendIDs: Array(Set(local.closeFriendIDs).union(server.closeFriendIDs)).sorted(),
                pinnedAlanIDs: VaultBackupGuard.mergeOrderedIDs(local: local.pinnedAlanIDs, server: server.pinnedAlanIDs),
                chatDrafts: server.chatDrafts.merging(local.chatDrafts) { _, localValue in localValue },
                sparkWishlist: VaultBackupGuard.mergeOrderedIDs(local: local.sparkWishlist, server: server.sparkWishlist),
                circleTombstones: Array(tombstones).sorted(),
                spotifyAccountID: spotifyWinner.spotifyAccountID,
                spotifyRefresh: spotifyWinner.spotifyRefresh,
                spotifyAccess: spotifyWinner.spotifyAccess,
                spotifyExpiry: spotifyWinner.spotifyExpiry,
                spotifyUpdatedAt: spotifyWinner.spotifyUpdatedAt,
                spotifyDisconnected: spotifyWinner.spotifyDisconnected,
                alanKodiSaved: mergedSaved,
                alanKodiSavedDeletedIDs: Array(savedDeleted.suffix(400)),
                deletedMessageTombstones: mergedTombstones
            )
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
