import Foundation
import SwiftUI
import Combine
import LocalAuthentication
import UserNotifications
import UIKit
import AVFoundation
import ActivityKit
import CryptoKit
import KODECore
import WebRTC

extension AppModel {
    var backupRestoreCompleted: Bool {
        onboarded && !backupPendingRestore
    }
    func setBackupPendingRestore(_ pending: Bool) {
        backupPendingRestore = pending
        UserDefaults.standard.set(pending, forKey: "kode.backup.pendingRestore")
    }
    var backupRev: Int {
        get { UserDefaults.standard.integer(forKey: "kode.backup.rev") }
        set { UserDefaults.standard.set(newValue, forKey: "kode.backup.rev") }
    }
    var lastBackupDigest: String? {
        get { UserDefaults.standard.string(forKey: "kode.backup.lastDigest") }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: "kode.backup.lastDigest")
            } else {
                UserDefaults.standard.removeObject(forKey: "kode.backup.lastDigest")
            }
        }
    }

    // MARK: - Encrypted Cloud Vault Backup

    func currentBackupStateSummary() -> VaultBackupGuard.StateSummary {
        VaultBackupGuard.StateSummary(
            contacts: contacts.count,
            groups: groups.count,
            alanlar: alanlar.count,
            messages: messages.count,
            feedKeys: feedKeys.count,
            onboarded: onboarded,
            storeUnreadable: vault.storeUnreadable,
            restoreCompleted: backupRestoreCompleted
        )
    }

    private func resolveBackupKey(username: String) -> (mode: VaultBackupMode, key: Data)? {
        if let stored = KeychainStore.get("account.backup.key"), stored.count == 32 {
            return (.password, stored)
        }
        if let idKey = try? AccountCrypto.deriveIdentityBackupKey(
            agreementPrivate: identity.identity.agreementPrivate.rawRepresentation,
            signingPrivate: identity.identity.signingPrivate.rawRepresentation,
            username: username
        ) {
            return (.identity, idKey)
        }
        return nil
    }

    func buildCloudBackupPayload(username: String) -> SecureVault.CloudBackupPayload {
        SpotifyAuth.shared.bind(accountID: kodeID)
        loadAlanKodiSaved()
        let now = Date()
        let preservedMessages = messages.filter { msg in
            VaultBackupGuard.shouldPreserveMessage(
                isExpired: msg.isExpired(now: now),
                isKept: keptMessageIDs.contains(msg.id),
                kindRaw: msg.kind.rawValue,
                listened: msg.listened,
                playbackEnded: telsizPlaybackEndedAt[msg.id] != nil,
                viewOnceOpened: msg.viewOnceOpened,
                hasLocalAudioFile: msg.audioFile != nil
            )
        }
        let preservedIDs = Set(preservedMessages.map(\.id))
        let keptIDs = Array(keptMessageIDs.intersection(preservedIDs))
        let validFeed = feedItems.filter { !$0.isExpired }
        let validInvites = pendingInvites.filter { !$0.isExpired }
        let validCalls = settings.callLogRule == .twentyFourHours
            ? calls.filter { now < $0.expiresAt }
            : calls
        let activeMutes = KodeDictionary.fromPairs(mutedUntil.compactMap { id, until -> (String, Double)? in
            until > now ? (id, until.timeIntervalSince1970) : nil
        })
        let reads = KodeDictionary.fromPairs(chatLastRead.map { ($0.key, $0.value.timeIntervalSince1970) })

        var cleanProfile = profile
        var photoData: Data? = nil
        if let photoFile = profile.photoFile,
           let raw = vault.readBlob(photoFile) {
            if let fit = Self.compressProfilePhotoForBackup(raw, maxBytes: 240_000) {
                photoData = fit
            } else {
                cleanProfile.photoFile = nil
            }
        } else {
            cleanProfile.photoFile = nil
        }

        let ownFeed = KeychainStore.get("feed.key") ?? feedKeys[kodeID]
        var allFeedKeys = feedKeys
        if let ownFeed, ownFeed.count == 32 {
            allFeedKeys[kodeID] = ownFeed
        }

        return SecureVault.CloudBackupPayload(
            schemaVersion: 1,
            createdAt: now,
            username: username,
            contacts: contacts,
            messages: preservedMessages,
            calls: validCalls,
            profile: cleanProfile,
            profilePhotoData: photoData,
            settings: settings,
            sessions: sessions,
            groups: groups,
            alanlar: alanlar.map { alan in
                var copy = alan
                if copy.coverObjectID != nil { copy.coverJPEG = nil }
                return copy
            },
            feedItems: validFeed,
            feedKeys: allFeedKeys,
            ownFeedKey: ownFeed,
            pendingInvites: validInvites,
            feedActivity: feedActivity.filter { NotificationCopy.belongsInInbox(kind: $0.kind) },
            keptMessageIDs: keptIDs,
            seenStoryIDs: Array(seenStoryIDs.prefix(200)),
            pinnedChatIDs: pinnedChatIDs,
            nudgeMutedChatIDs: Array(nudgeMutedChatIDs),
            mutedChats: activeMutes,
            chatLastRead: reads,
            worldRulesAccepted: worldRulesAccepted,
            ownedSparkItems: Array(ownedSparkItems),
            pinnedMessageIDs: pinnedMessageIDs,
            threadPolls: threadPolls,
            closeFriendIDs: Array(closeFriendIDs),
            pinnedAlanIDs: pinnedAlanIDs,
            chatDrafts: chatDrafts,
            sparkWishlist: sparkWishlist,
            circleTombstones: Array(circleTombstones),
            spotifyAccountID: kodeID,
            spotifyRefresh: SpotifyAuth.shared.exportedRefresh(accountID: kodeID),
            spotifyAccess: SpotifyAuth.shared.exportedAccess(accountID: kodeID),
            spotifyExpiry: SpotifyAuth.shared.exportedExpiry(accountID: kodeID),
            spotifyUpdatedAt: SpotifyAuth.shared.exportedUpdatedAt(accountID: kodeID),
            spotifyDisconnected: SpotifyAuth.shared.exportedDisconnected(accountID: kodeID),
            alanKodiSaved: alanKodiSaved,
            alanKodiSavedDeletedIDs: alanKodiSavedDeletedIDs,
            deletedMessageTombstones: VaultBackupGuard.liveMessageTombstones(deletedMessageTombstones)
        )
    }

    static func compressProfilePhotoForBackup(_ raw: Data, maxBytes: Int = 240_000) -> Data? {
        if raw.count <= maxBytes { return raw }
        guard let image = UIImage(data: raw) else { return nil }
        let maxSides: [CGFloat] = [512, 384, 256, 192]
        let qualities: [CGFloat] = [0.80, 0.65, 0.50, 0.35]
        for maxSide in maxSides {
            let scale = min(1.0, maxSide / max(image.size.width, image.size.height, 1))
            let target = CGSize(
                width: max(1, (image.size.width * scale).rounded()),
                height: max(1, (image.size.height * scale).rounded())
            )
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: target))
            }
            for quality in qualities {
                if let jpeg = rendered.jpegData(compressionQuality: quality), jpeg.count <= maxBytes {
                    return jpeg
                }
            }
        }
        return nil
    }

    func sealBackupPayload(_ payload: SecureVault.CloudBackupPayload, username: String, mode: VaultBackupMode, rootKey: Data) throws -> Data {
        let plain = try JSONEncoder().encode(payload)
        return try VaultBackupCrypto.seal(
            plaintext: plain,
            mode: mode,
            rootKey: rootKey,
            username: username,
            identityHex: ownRelayIdentity
        )
    }

    private func openCloudBackupBlob(_ blob: Data, username: String) -> (payload: SecureVault.CloudBackupPayload, mode: VaultBackupMode)? {
        let passwordKey = KeychainStore.get("account.backup.key")
        let identityKey = try? AccountCrypto.deriveIdentityBackupKey(
            agreementPrivate: identity.identity.agreementPrivate.rawRepresentation,
            signingPrivate: identity.identity.signingPrivate.rawRepresentation,
            username: username
        )
        guard let decrypted = try? VaultBackupCrypto.openAuto(
            blob: blob,
            username: username,
            identityHex: ownRelayIdentity,
            passwordKey: passwordKey,
            identityKey: identityKey
        ),
              let payload = try? JSONDecoder().decode(SecureVault.CloudBackupPayload.self, from: decrypted.plaintext) else {
            return nil
        }
        return (payload, decrypted.mode)
    }

    @discardableResult
    func retryPendingBackupRestore(showToast: Bool = false) async -> Bool {
        guard onboarded, !vault.storeUnreadable, backupPendingRestore else { return !backupPendingRestore }
        guard let username = UserDefaults.standard.string(forKey: "kode.username"),
              let normalized = AccountUsername.normalize(username) else {
            return false
        }
        guard let fetched = await AccountClient.getBackup() else {
            if showToast {
                toast = "Yedek indirilemedi. Bağlantını kontrol edip tekrar dene."
            }
            return false
        }
        if !fetched.exists {
            backupRev = 0
            lastBackupDigest = nil
            setBackupPendingRestore(false)
            scheduleBackupSync(immediate: false)
            if showToast { toast = "Sunucuda eski yedek yok; mevcut verilerin yedeklenecek." }
            return true
        }
        guard let sealed = fetched.blob,
              let opened = openCloudBackupBlob(sealed, username: normalized) else {
            backupRev = max(backupRev, fetched.rev)
            setBackupPendingRestore(true)
            if showToast { toast = "Şifreli yedek açılamadı. Mevcut yedek korunuyor." }
            return false
        }

        let localPayload = buildCloudBackupPayload(username: normalized)
        let merged = SecureVault.CloudBackupPayload.merged(local: localPayload, server: opened.payload)
        applyCloudBackup(merged, serverRev: fetched.rev)
        setBackupPendingRestore(false)
        persist()
        watchSocialMailboxes()
        syncCirclesFromServer()

        let serverDigest = opened.payload.contentDigest()
        let mergedDigest = merged.contentDigest()
        if opened.mode == .identity || mergedDigest != serverDigest {
            lastBackupDigest = nil
            scheduleBackupSync(immediate: true)
        } else {
            lastBackupDigest = serverDigest
        }
        if showToast { toast = "Şifreli yedek geri yüklendi." }
        return true
    }

    func applyCloudBackup(_ payload: SecureVault.CloudBackupPayload, serverRev: Int) {
        let now = Date()
        circleTombstones.formUnion(payload.circleTombstones)
        UserDefaults.standard.set(Array(circleTombstones), forKey: "kode.circleTombstones")
        contacts = payload.contacts
        groups = payload.groups.filter { !circleTombstones.contains($0.id) }
        alanlar = payload.alanlar.filter { !circleTombstones.contains($0.id) }
        sessions = payload.sessions
        keptMessageIDs = Set(payload.keptMessageIDs)
        deletedMessageTombstones = VaultBackupGuard.mergeMessageTombstones(
            local: deletedMessageTombstones,
            server: payload.deletedMessageTombstones
        )
        messages = payload.messages.compactMap { message -> ChatMessage? in
            var copy = message
            copy.expiresAt = MessageExpiry.clamped(
                createdAt: message.createdAt,
                expiresAt: message.expiresAt,
                sharedThread: ConversationRetentionPolicy.isSharedThread(message.contactID)
            )
            guard VaultBackupGuard.shouldPreserveMessage(
                isExpired: copy.isExpired(now: now),
                isKept: keptMessageIDs.contains(copy.id),
                kindRaw: copy.kind.rawValue,
                listened: copy.listened,
                playbackEnded: false,
                viewOnceOpened: copy.viewOnceOpened,
                hasLocalAudioFile: copy.audioFile != nil
            ) else { return nil }
            guard deletedMessageTombstones[copy.id] == nil else { return nil }
            return hydrateMediaMessage(copy)
        }
        let validMsgIDs = Set(messages.map(\.id))
        keptMessageIDs = keptMessageIDs.intersection(validMsgIDs)

        let filteredCalls = payload.calls.filter { Self.shouldRecordInCallHistory(contactID: $0.contactID) }
        calls = payload.settings.callLogRule == .twentyFourHours
            ? filteredCalls.filter { now < $0.expiresAt }
            : filteredCalls
        feedItems = payload.feedItems.filter { !$0.isExpired }
        feedKeys = payload.feedKeys
        if let ownKey = payload.ownFeedKey ?? payload.feedKeys[kodeID], ownKey.count == 32 {
            KeychainStore.set(ownKey, account: "feed.key")
            feedKeys[kodeID] = ownKey
        } else {
            ensureFeedKey()
        }
        pendingInvites = payload.pendingInvites.filter { !$0.isExpired }
        _ = normalizeStoredAlanIcons()
        feedActivity = payload.feedActivity.filter { NotificationCopy.belongsInInbox(kind: $0.kind) }

        profile = payload.profile
        if let photoData = payload.profilePhotoData, !photoData.isEmpty {
            let name = profile.photoFile ?? "profile-avatar.jpg"
            profile.photoFile = vault.writeBlob(photoData, name: name)
        } else {
            profile.photoFile = nil
        }

        settings = payload.settings
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        migrateDiscordLikeDefaults()
        retireDecoyPIN()
        SpotifyAuth.shared.bind(accountID: kodeID)
        SpotifyAuth.shared.restoreBackup(
            accountID: payload.spotifyAccountID,
            refresh: payload.spotifyRefresh,
            access: payload.spotifyAccess,
            expiry: payload.spotifyExpiry,
            updatedAt: payload.spotifyUpdatedAt,
            disconnected: payload.spotifyDisconnected,
            expectedAccountID: kodeID
        )
        if settings.nowPlayingSource == "appleMusic" {
            nowPlayingManager.prepareAppleMusicAfterRestore()
        }
        if KeychainStore.get("pin.unlock.hash") == nil {
            settings.pinLock = false
        }
        KODEHaptics.enabled = settings.hapticPattern
        applyInterfaceStyle()

        seenStoryIDs = Set(payload.seenStoryIDs)
        pinnedChatIDs = payload.pinnedChatIDs
        nudgeMutedChatIDs = Set(payload.nudgeMutedChatIDs)
        mutedUntil = KodeDictionary.fromPairs(payload.mutedChats.compactMap { id, ts -> (String, Date)? in
            let date = Date(timeIntervalSince1970: ts)
            return date > now ? (id, date) : nil
        })
        chatLastRead = KodeDictionary.fromPairs(payload.chatLastRead.map { ($0.key, Date(timeIntervalSince1970: $0.value)) })
        worldRulesAccepted = payload.worldRulesAccepted
        ownedSparkItems = SparkStoreCatalog.sanitizedOwnedItems(payload.ownedSparkItems)
        pinnedMessageIDs = payload.pinnedMessageIDs
        threadPolls = payload.threadPolls
        closeFriendIDs = Set(payload.closeFriendIDs)
        pinnedAlanIDs = payload.pinnedAlanIDs
        chatDrafts = payload.chatDrafts
        persist()
        sparkWishlist = payload.sparkWishlist
        alanKodiSaved = payload.alanKodiSaved
        alanKodiSavedDeletedIDs = Array(Set(alanKodiSavedDeletedIDs).union(payload.alanKodiSavedDeletedIDs)).sorted()
        let deletedNotes = Set(alanKodiSavedDeletedIDs)
        for alanID in alanKodiSaved.keys {
            alanKodiSaved[alanID]?.removeAll { deletedNotes.contains($0.id) }
        }
        persistAlanKodiSaved()
        UserDefaults.standard.set(pinnedAlanIDs, forKey: "kode.pinnedAlanIDs")
        persist()
        UserDefaults.standard.set(sparkWishlist, forKey: "kode.sparkWishlist")

        UserDefaults.standard.set(Array(keptMessageIDs), forKey: "kode.keptMessages")
        UserDefaults.standard.set(Array(seenStoryIDs), forKey: "kode.seenStories")
        UserDefaults.standard.set(pinnedChatIDs, forKey: "kode.pins")
        UserDefaults.standard.set(Array(nudgeMutedChatIDs), forKey: "kode.nudgeMutes")
        UserDefaults.standard.set(payload.mutedChats, forKey: "kode.mutes")
        UserDefaults.standard.set(payload.chatLastRead, forKey: "kode.chatLastRead")
        UserDefaults.standard.set(worldRulesAccepted, forKey: "kode.worldRulesAccepted")
        UserDefaults.standard.set(Array(ownedSparkItems), forKey: "kode.ownedSparkItems")
        backupRev = serverRev
    }

    func scheduleBackupSync(immediate: Bool) {
        guard onboarded, !vault.storeUnreadable, backupRestoreCompleted else { return }
        if immediate {
            backupDebounceTask?.cancel()
            backupDebounceTask = nil
            backupRetryTask?.cancel()
            backupRetryTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let ok = await self.syncBackupToServer(isSignOut: false)
                if !ok { self.scheduleBackupRetry() }
            }
            return
        }
        // Do not restart the delay on every persist. Frequent saves used to starve the upload.
        guard backupDebounceTask == nil else { return }
        backupDebounceTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let sinceLast = Date().timeIntervalSince(self.lastBackupUploadAt)
            let delaySeconds = max(8.0, 16.0 - sinceLast)
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self.backupDebounceTask = nil
            let ok = await self.syncBackupToServer(isSignOut: false)
            if !ok { self.scheduleBackupRetry() }
        }
    }

    private func scheduleBackupRetry() {
        guard backupRetryTask == nil else { return }
        backupRetryTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for attempt in 1...4 {
                let delay = min(30.0, pow(2.0, Double(attempt)))
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard !Task.isCancelled else { return }
                if await self.syncBackupToServer(isSignOut: false) {
                    self.backupRetryTask = nil
                    return
                }
            }
            self.backupRetryTask = nil
        }
    }

    /// Adopts a newer Spotify refresh token from this account's encrypted backup.
    /// Used when the other device rotated the token and this device's copy was invalidated.
    /// `nil` means the backup could not be checked. `false` means it was checked and has no newer token.
    func recoverSpotifyLinkFromBackup() async -> Bool? {
        guard onboarded, !vault.storeUnreadable else { return nil }
        guard let username = UserDefaults.standard.string(forKey: "kode.username"),
              let normalized = AccountUsername.normalize(username) else { return nil }
        guard let fetched = await AccountClient.getBackup() else { return nil }
        guard fetched.exists, let sealed = fetched.blob,
              let opened = openCloudBackupBlob(sealed, username: normalized) else { return nil }
        let payload = opened.payload
        guard payload.spotifyAccountID.isEmpty || payload.spotifyAccountID == kodeID else { return false }
        guard !payload.spotifyDisconnected, !payload.spotifyRefresh.isEmpty else { return false }
        let local = SpotifyAuth.shared.exportedRefresh(accountID: kodeID)
        let localUpdated = SpotifyAuth.shared.exportedUpdatedAt(accountID: kodeID)
        guard payload.spotifyRefresh != local, payload.spotifyUpdatedAt >= localUpdated else { return false }
        SpotifyAuth.shared.bind(accountID: kodeID)
        SpotifyAuth.shared.restoreBackup(
            accountID: payload.spotifyAccountID,
            refresh: payload.spotifyRefresh,
            access: payload.spotifyAccess,
            expiry: payload.spotifyExpiry,
            updatedAt: payload.spotifyUpdatedAt,
            disconnected: false,
            expectedAccountID: kodeID
        )
        return SpotifyAuth.shared.isLinked
    }

    @discardableResult
    func pullNewerCloudBackup() async -> Bool {
        guard onboarded, !vault.storeUnreadable, backupRestoreCompleted else { return false }
        guard let username = UserDefaults.standard.string(forKey: "kode.username"),
              let normalized = AccountUsername.normalize(username) else { return false }
        guard let fetched = await AccountClient.getBackup(), fetched.exists, fetched.rev > backupRev,
              let sealed = fetched.blob,
              let opened = openCloudBackupBlob(sealed, username: normalized) else { return false }
        let localPayload = buildCloudBackupPayload(username: normalized)
        let merged = SecureVault.CloudBackupPayload.merged(local: localPayload, server: opened.payload)
        applyCloudBackup(merged, serverRev: fetched.rev)
        persist()
        watchSocialMailboxes()
        return true
    }

    func syncBackupInBackground() {
        guard onboarded, !vault.storeUnreadable, backupRestoreCompleted else { return }
        var bgID: UIBackgroundTaskIdentifier = .invalid
        bgID = UIApplication.shared.beginBackgroundTask(withName: "kode.vault.backup") {
            if bgID != .invalid {
                UIApplication.shared.endBackgroundTask(bgID)
                bgID = .invalid
            }
        }
        Task { @MainActor [weak self] in
            _ = await self?.syncBackupToServer(isSignOut: false)
            if bgID != .invalid {
                UIApplication.shared.endBackgroundTask(bgID)
                bgID = .invalid
            }
        }
    }

    func syncBackupToServer(isSignOut: Bool, forceReupload: Bool = false) async -> Bool {
        if isSignOut {
            backupDebounceTask?.cancel()
            backupDebounceTask = nil
        }
        if let running = activeBackupTask {
            if !isSignOut {
                backupSyncNeedsFollowUp = true
                return false
            }
            _ = await running.value
        }

        let task = Task<Bool, Never> { @MainActor [weak self] in
            guard let self else { return false }
            return await self.performBackupUpload(isSignOut: isSignOut, forceReupload: forceReupload)
        }
        activeBackupTask = task
        let outcome = await task.value
        if activeBackupTask == task {
            activeBackupTask = nil
        }
        if !isSignOut && backupSyncNeedsFollowUp {
            backupSyncNeedsFollowUp = false
            scheduleBackupSync(immediate: false)
        }
        return outcome
    }

    private func performBackupUpload(isSignOut: Bool, forceReupload: Bool) async -> Bool {
        guard let username = UserDefaults.standard.string(forKey: "kode.username"),
              let normalized = AccountUsername.normalize(username) else {
            return false
        }
        let summary = currentBackupStateSummary()
        guard VaultBackupGuard.canAutoUpload(summary: summary, knownServerRev: backupRev, isSignOut: isSignOut) else {
            return false
        }
        guard let resolved = resolveBackupKey(username: normalized) else { return false }

        let payload = buildCloudBackupPayload(username: normalized)
        let digest = payload.contentDigest()
        if VaultBackupGuard.shouldSkipUpload(
            currentDigest: digest,
            lastUploadedDigest: lastBackupDigest,
            knownServerRev: backupRev,
            forceReupload: forceReupload
        ) {
            return true
        }

        guard let sealed = try? sealBackupPayload(payload, username: normalized, mode: resolved.mode, rootKey: resolved.key) else {
            return false
        }

        let result = await AccountClient.putBackup(
            blob: sealed,
            expectedRev: backupRev,
            force: false,
            mode: resolved.mode
        )
        switch result {
        case .ok(let rev):
            backupRev = rev
            lastBackupDigest = digest
            lastBackupUploadAt = Date()
            return true
        case .conflict(let serverRev):
            // Never blindly overwrite a newer server revision: fetch, decrypt, merge, then upload merged state.
            guard let fetched = await AccountClient.getBackup(),
                  fetched.exists,
                  let serverBlob = fetched.blob,
                  let opened = openCloudBackupBlob(serverBlob, username: normalized) else {
                if serverRev > backupRev { backupRev = serverRev }
                return false
            }
            let merged = SecureVault.CloudBackupPayload.merged(local: payload, server: opened.payload)
            applyCloudBackup(merged, serverRev: fetched.rev)
            persist()

            let serverDigest = opened.payload.contentDigest()
            let mergedDigest = merged.contentDigest()
            if mergedDigest == serverDigest && opened.mode == resolved.mode {
                lastBackupDigest = mergedDigest
                return true
            }
            guard let mergedSealed = try? sealBackupPayload(merged, username: normalized, mode: resolved.mode, rootKey: resolved.key) else {
                return false
            }
            let retry = await AccountClient.putBackup(
                blob: mergedSealed,
                expectedRev: fetched.rev,
                force: false,
                mode: resolved.mode
            )
            if case .ok(let rev) = retry {
                backupRev = rev
                lastBackupDigest = mergedDigest
                lastBackupUploadAt = Date()
                return true
            }
            return false
        case .failed:
            return false
        }
    }
}
