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
    func registerAccount(username: String, password: String, displayName: String, invitedBy: String? = nil) async -> Bool {
        guard let normalized = AccountUsername.normalize(username) else {
            toast = "KODE ADI 3–20 karakter olmalı; yalnızca a–z, 0–9, _ ve ."
            return false
        }
        guard password.count >= 8, password.contains(where: \.isLetter), password.contains(where: \.isNumber) else {
            toast = "Parola en az 8 karakter, bir harf ve bir rakam içermeli"
            return false
        }
        do {
            let keys = try AccountCrypto.derive(password: password, username: normalized)
            let backupKey = try AccountCrypto.deriveBackupKey(password: password, username: normalized)
            let blob = try AccountCrypto.sealIdentity(
                agreementPrivate: identity.identity.agreementPrivate.rawRepresentation,
                signingPrivate: identity.identity.signingPrivate.rawRepresentation,
                wrapKey: keys.wrapKey
            )
            let identityHex = SHA256.hash(data: identity.publicIdentity.signing).map { String(format: "%02x", $0) }.joined()
            let ok = await AccountClient.register(
                username: normalized,
                authKey: keys.authKey,
                blob: blob,
                identity: identityHex,
                agreementPub: identity.publicIdentity.agreement,
                signingPub: identity.publicIdentity.signing,
                displayName: displayName,
                inbox: ownInbox,
                invitedBy: invitedBy
            )
            guard ok else {
                toast = Self.accountError(AccountClient.lastError, fallback: "Hesap oluşturulamadı. Bağlantıyı kontrol edin.")
                return false
            }
            KeychainStore.set(backupKey, account: "account.backup.key")
            UserDefaults.standard.set(normalized, forKey: "kode.username")
            backupRev = 0
            lastBackupDigest = nil
            setBackupPendingRestore(false)
            profile.displayName = ProfileNickname.needsFill(displayName)
                ? ProfileNickname.generated(username: normalized, salt: Int.random(in: 0...2))
                : displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            completeOnboarding()
            scheduleBackupSync(immediate: true)
            return true
        } catch {
            toast = "Hesap oluşturulamadı"
            return false
        }
    }

    static func accountError(_ code: String?, fallback: String) -> String {
        switch code {
        case "username_taken": return "Bu KODE ADI alınmış"
        case "bad_account", "bad_username": return "KODE ADI geçersiz"
        case "unauthorized", "bad_auth", "not_found": return "KODE ADI veya parola hatalı"
        case "network": return "Bağlantı kurulamadı. Ağı kontrol edin."
        case "rate_limited", "locked": return "Çok fazla deneme. Biraz bekleyin."
        case "region_not_allowed": return "KODE bu bölgede kullanılamıyor."
        case "account_unavailable": return "Bu hesap kullanılamıyor"
        default: return fallback
        }
    }

    func loginAccount(username: String, password: String) async -> Bool {
        guard let normalized = AccountUsername.normalize(username) else {
            toast = "KODE ADI 3–20 karakter olmalı; yalnızca a–z, 0–9, _ ve ."
            return false
        }
        do {
            let keys = try AccountCrypto.derive(password: password, username: normalized)
            let backupPasswordKey = try AccountCrypto.deriveBackupKey(password: password, username: normalized)
            guard let json = await AccountClient.login(username: normalized, authKey: keys.authKey),
                  let blobB64 = json["blob"] as? String,
                  let blob = Data(base64Encoded: blobB64) else {
                toast = Self.accountError(AccountClient.lastError, fallback: "KODE ADI veya parola hatalı")
                return false
            }
            let opened = try AccountCrypto.openIdentity(blob: blob, wrapKey: keys.wrapKey)
            guard let agreement = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: opened.agreement),
                  let signing = try? Curve25519.Signing.PrivateKey(rawRepresentation: opened.signing) else {
                toast = "Giriş yapılamadı"
                return false
            }
            setBackupPendingRestore(true)
            lastBackupDigest = nil
            circleRecoveryNotified = false
            identity.replace(LocalIdentity(agreementPrivate: agreement, signingPrivate: signing))
            RelayAuth.configure(privateKey: signing)
            KeychainStore.set(backupPasswordKey, account: "account.backup.key")
            UserDefaults.standard.set(normalized, forKey: "kode.username")
            if let name = json["displayName"] as? String, !name.isEmpty {
                profile.displayName = name
            }

            var upgradeToPasswordMode = false
            if let fetched = await AccountClient.getBackup() {
                if fetched.exists, let sealed = fetched.blob {
                    let identityBackupKey = try? AccountCrypto.deriveIdentityBackupKey(
                        agreementPrivate: opened.agreement,
                        signingPrivate: opened.signing,
                        username: normalized
                    )
                    if let decrypted = try? VaultBackupCrypto.openAuto(
                        blob: sealed,
                        username: normalized,
                        identityHex: ownRelayIdentity,
                        passwordKey: backupPasswordKey,
                        identityKey: identityBackupKey
                    ),
                       let payload = try? JSONDecoder().decode(SecureVault.CloudBackupPayload.self, from: decrypted.plaintext) {
                        applyCloudBackup(payload, serverRev: fetched.rev)
                        setBackupPendingRestore(false)
                        upgradeToPasswordMode = (decrypted.mode == .identity)
                        lastBackupDigest = upgradeToPasswordMode ? nil : payload.contentDigest()
                    } else {
                        restore()
                        backupRev = fetched.rev
                        setBackupPendingRestore(true)
                        toast = "Şifreli yedek açılamadı. Mevcut yedek korunuyor."
                    }
                } else {
                    restore()
                    backupRev = 0
                    lastBackupDigest = nil
                    setBackupPendingRestore(false)
                }
            } else {
                restore()
                setBackupPendingRestore(true)
                toast = "Yedek indirilemedi. Bağlantı düzelince otomatik denenecek veya Ayarlar'dan tekrar deneyebilirsin."
            }

            onboarded = true
            profile.setupComplete = true
            ensureProfileIdentity()
            watchOwnInbox()
            watchSocialMailboxes()
            persist()
            syncCirclesFromServer()
            syncChatHistoryFromServer()
            Task { await self.nowPlayingManager.refresh() }
            Task { await self.refreshSparkStore() }
            if upgradeToPasswordMode {
                scheduleBackupSync(immediate: true)
            }
            return true
        } catch {
            toast = "Giriş yapılamadı"
            return false
        }
    }

    func changeAccountPassword(current: String, next: String) async -> Bool {
        guard let username = UserDefaults.standard.string(forKey: "kode.username") else {
            toast = "KODE ADI bulunamadı"
            return false
        }
        guard next.count >= 8, next.contains(where: \.isLetter), next.contains(where: \.isNumber) else {
            toast = "Parola en az 8 karakter, bir harf ve bir rakam içermeli"
            return false
        }
        do {
            let oldKeys = try AccountCrypto.derive(password: current, username: username)
            guard await AccountClient.login(username: username, authKey: oldKeys.authKey) != nil else {
                toast = "Mevcut parola hatalı"
                return false
            }
            if backupPendingRestore {
                _ = await retryPendingBackupRestore()
            }
            guard VaultBackupGuard.canChangePassword(summary: currentBackupStateSummary()) else {
                toast = "Parola değiştirilmeden önce şifreli yedeğin indirilmesi gerekiyor. Bağlantını kontrol edip tekrar dene."
                return false
            }
            let keys = try AccountCrypto.derive(password: next, username: username)
            let newBackupKey = try AccountCrypto.deriveBackupKey(password: next, username: username)
            let blob = try AccountCrypto.sealIdentity(
                agreementPrivate: identity.identity.agreementPrivate.rawRepresentation,
                signingPrivate: identity.identity.signingPrivate.rawRepresentation,
                wrapKey: keys.wrapKey
            )
            let payload = buildCloudBackupPayload(username: username)
            let payloadDigest = payload.contentDigest()
            let sealedBackup = try? sealBackupPayload(payload, username: username, mode: .password, rootKey: newBackupKey)
            let result = await AccountClient.changePassword(
                authKey: keys.authKey,
                blob: blob,
                backupBlob: sealedBackup,
                backupMode: .password
            )
            if result.ok {
                KeychainStore.set(newBackupKey, account: "account.backup.key")
                if let rev = result.backupRev {
                    backupRev = rev
                    lastBackupDigest = payloadDigest
                    lastBackupUploadAt = Date()
                } else {
                    lastBackupDigest = nil
                    scheduleBackupSync(immediate: true)
                }
            }
            toast = result.ok ? "Parola güncellendi" : Self.accountError(AccountClient.lastError, fallback: "Parola değiştirilemedi")
            return result.ok
        } catch {
            toast = "Parola değiştirilemedi"
            return false
        }
    }

    func completeOnboarding() {
        if ProfileNickname.needsFill(profile.displayName) {
            profile.displayName = ProfileNickname.generated(username: ownUsername, salt: Int.random(in: 0...2))
        }
        profile.notes = ProfileNotes.sanitized(profile.notes, bio: profile.bio)
        profile.bio = ProfileNotes.shown(notes: profile.notes, selected: profile.selectedNoteIndex, bio: profile.bio)
        profile.presence = .online
        profile.statusText = profile.presence.turkishLabel
        profile.avatarPreset = .classicOne
        profile.frontFace = ProfileFace.photo.rawValue
        profile.avatarSymbol = profile.avatarPreset.symbol
        profile.setupComplete = true
        onboarded = true
        persist()
        broadcastProfile()
    }

    func authenticateForDestroy() async -> Bool {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return false
        }
        return await withCheckedContinuation { continuation in
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Hesabı silmek için doğrulayın") { ok, _ in
                continuation.resume(returning: ok)
            }
        }
    }

    /// Clears the local session only when the server says this account is gone.
    /// A network failure leaves the session in place.
    func confirmAccountStillExists() async {
        guard onboarded else { return }
        _ = await AccountClient.getBackup()
        if AccountClient.lastError == "account_gone" { signOutIfAccountGone() }
    }

    func signOutIfAccountGone() {
        guard onboarded, !signingOut else { return }
        silentWipe(reinitialize: true)
    }

    func signOut(allowSkipWhenRestorePending: Bool = false) async -> Bool {
        guard !signingOut else { return false }
        signingOut = true
        defer { signingOut = false }
        backupDebounceTask?.cancel()
        backupDebounceTask = nil
        flushPersist()
        if !apnsToken.isEmpty {
            await relay.registerPushToken("")
        }

        if backupPendingRestore {
            let restored = await retryPendingBackupRestore()
            if !restored {
                if allowSkipWhenRestorePending && VaultBackupGuard.shouldAllowSafeSignOutWithoutUpload(summary: currentBackupStateSummary()) {
                    showSettings = false
                    showIdentity = false
                    selectedTab = 0
                    conversationChromeIDs = []
                    activeChatID = nil
                    silentWipe(reinitialize: true)
                    return true
                }
                toast = "Şifreli yedek henüz indirilemedi. Mevcut yedeğini korumak için tekrar dene veya yedeği koruyarak çıkış yap."
                return false
            }
        }

        let backedUp = await syncBackupToServer(isSignOut: true)
        guard backedUp else {
            toast = "Yedekleme tamamlanamadı. Veri kaybını önlemek için oturum kapatılmadı. Bağlantını kontrol edip tekrar dene."
            return false
        }
        showSettings = false
        showIdentity = false
        selectedTab = 0
        conversationChromeIDs = []
        activeChatID = nil
        silentWipe(reinitialize: true)
        return true
    }

    func destroyAccount() {
        haptics.softTick()
        withAnimation(KODEMotion.dissolve) { dissolving = true }
        let peers = contacts.filter { !$0.blocked }
        let inbox = ownInbox
        Task { @MainActor in
            defer { withAnimation(KODEMotion.snap) { self.dissolving = false } }
            let notifyUntil = Date().addingTimeInterval(8)
            for contact in peers {
                if Date() > notifyUntil { break }
                await self.transmitAndWait(kind: .accountDestroyed, body: Data("destroyed".utf8), to: contact)
            }
            let deleted = await AccountClient.deleteAccount(mailbox: inbox)
            guard deleted else {
                self.toast = "Hesap sunucudan silinemedi. Bağlantını kontrol edip tekrar dene."
                return
            }
            await self.relay.purgeAndWait(inbox)
            self.relay.disconnect()
            self.silentWipe(reinitialize: true)
            self.flushPersist()
        }
    }

    private func transmitAndWait(kind: PayloadKind, body: Data, to contact: Contact) async {
        let initiator = PairwiseRole.isInitiator(localID: kodeID, remoteID: contact.id)
        guard var state = sessions[contact.id] ?? Optional(session(for: contact, initiator: initiator)) else { return }
        let payload = InnerPayload(
            kind: kind,
            senderKodeID: kodeID,
            senderAgreementPub: identity.publicIdentity.agreement,
            senderSigningPub: identity.publicIdentity.signing,
            body: body
        )
        guard let packet = try? SealedSender.seal(payload: payload, state: &state, mailboxHex: contact.resolvedInbox) else { return }
        sessions[contact.id] = state
        _ = await relay.putAndWait(mailbox: packet.mailboxHex, id: packet.envelopeID, blob: packet.blob)
    }

    func silentWipe(reinitialize: Bool) {
        backupDebounceTask?.cancel()
        backupDebounceTask = nil
        activeBackupTask?.cancel()
        activeBackupTask = nil
        backupSyncNeedsFollowUp = false
        setBackupPendingRestore(false)
        lastBackupDigest = nil
        backupRev = 0
        circleRecoveryNotified = false
        relay.disconnect()
        if let photo = profile.photoFile { vault.deleteBlob(photo) }
        vault.wipeFiles()
        KeychainStore.wipeAll()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        UNUserNotificationCenter.current().setBadgeCount(0)
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("kode.") && key != InstallBootstrap.marker {
            UserDefaults.standard.removeObject(forKey: key)
        }
        contacts = []
        pendingInvites = []
        feedActivity = []
        incomingBanner = nil
        messages = []
        calls = []
        groups = []
        alanlar = []
        feedItems = []
        feedKeys = [:]
        sessions = [:]
        keptMessageIDs = []
        seenStoryIDs = []
        nudgeMutedChatIDs = []
        pinnedChatIDs = []
        mutedUntil = [:]
        chatLastRead = [:]
        chatDrafts = [:]
        ownedSparkItems = []
        worldRulesAccepted = false
        memberAvatarFiles = [:]
        memberAvatarPreset = [:]
        memberAvatarFrame = [:]
        memberAvatarPose = [:]
        memberAvatarFace = [:]
        lastMemberAvatarSignature = nil
        profile = ProfileState()
        settings = KODESettings()
        invite = nil
        typingContactID = nil
        onboarded = reinitialize ? false : true
        identity.regenerateAfterWipe()
        RelayAuth.configure(privateKey: identity.identity.signingPrivate)
        vault.rotateKeyAfterWipe()
        persist()
        locked = false
        watchOwnInbox()
    }

    func setPIN(_ pin: String, duress: Bool = false) {
        _ = duress
        let salt = PINHasher.randomSalt()
        let hash = PINHasher.hash(pin: pin, salt: salt)
        KeychainStore.set(salt, account: "pin.unlock.salt")
        KeychainStore.set(hash, account: "pin.unlock.hash")
        settings.pinLock = true
        persist()
    }

    func evaluatePIN(_ pin: String) {
        retireDecoyPIN()
        guard let unlockHash = KeychainStore.get("pin.unlock.hash"),
              let unlockSalt = KeychainStore.get("pin.unlock.salt") else {
            pinEntry = ""
            toast = "PIN hatalı"
            return
        }
        let candidate = PINHasher.hash(pin: pin, salt: unlockSalt)
        if ConstantTime.equal(candidate, unlockHash) {
            locked = false
            pinEntry = ""
            recentlyUnlockedUntil = Date().addingTimeInterval(2)
        } else {
            pinEntry = ""
            toast = "PIN hatalı"
        }
    }

    func unlockBiometric() {
        guard !isAuthenticating else { return }
        if Date() < recentlyUnlockedUntil { return }
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { return }
        isAuthenticating = true
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "KODE kilidini aç") { ok, _ in
            Task { @MainActor in
                self.isAuthenticating = false
                if ok {
                    self.locked = false
                    self.recentlyUnlockedUntil = Date().addingTimeInterval(2.5)
                }
            }
        }
    }

    func setBiometricLock(_ enabled: Bool) {
        if !enabled {
            settings.biometricLock = false
            persist()
            return
        }
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            settings.biometricLock = false
            toast = "Face ID / Touch ID kullanılamıyor"
            persist()
            return
        }
        isAuthenticating = true
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Face ID kilidini açmak için doğrulayın") { ok, _ in
            Task { @MainActor in
                self.isAuthenticating = false
                if ok {
                    self.settings.biometricLock = true
                    self.recentlyUnlockedUntil = Date().addingTimeInterval(2.5)
                    self.persist()
                } else {
                    self.settings.biometricLock = false
                    self.toast = "Face ID izni verilmedi"
                    self.persist()
                }
            }
        }
    }

    func setPowerSaving(_ enabled: Bool) {
        if lowPowerModeEnabled && !enabled {
            toast = "Düşük Güç Modu açıkken Güç tasarrufu kapanmaz"
            objectWillChange.send()
            return
        }
        updateSettings {
            $0.powerSaving = enabled
            $0.reduceMotion = enabled
        }
        toast = enabled ? "Güç tasarrufu açık" : "Güç tasarrufu kapalı"
    }

    func togglePowerSaving() {
        setPowerSaving(!powerSavingToggleOn)
    }

    /// One-time move of testers onto the Discord-like defaults. Later choices stay.
    func migrateDiscordLikeDefaults() {
        let key = "kode.settings.discordDefaults.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        settings.hideAppSwitcher = false
        settings.screenshotAlerts = false
        settings.hideNotificationPreview = false
        settings.viewOnceDefault = false
        settings.voiceRule = .standardTTL
        UserDefaults.standard.set(true, forKey: key)
        if onboarded { persist() }
    }

    /// Old decoy PIN material must never wipe or lock the account after this update.
    func retireDecoyPIN() {
        KeychainStore.delete("pin.duress.salt")
        KeychainStore.delete("pin.duress.hash")
    }

    func migratePowerSavingPreference() {
        var changed = false
        if settings.reduceMotion && !settings.powerSaving {
            settings.powerSaving = true
            changed = true
        }
        if !profile.avatarAnimated {
            settings.powerSaving = true
            profile.avatarAnimated = true
            changed = true
        }
        if settings.reduceMotion != settings.powerSaving {
            settings.reduceMotion = settings.powerSaving
            changed = true
        }
        if changed { persist() }
    }

    func refreshLowPowerMode() {
        let next = ProcessInfo.processInfo.isLowPowerModeEnabled
        if lowPowerModeEnabled != next { lowPowerModeEnabled = next }
    }

    func updateSettings(_ mutate: (inout KODESettings) -> Void) {
        mutate(&settings)
        KODETheme.shared.apply(settings.theme)
        settings.reduceMotion = settings.powerSaving
        KODEHaptics.enabled = settings.hapticPattern
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        composerMode = settings.defaultComposer
        persist()
        applyInterfaceStyle()
        syncPushPreferencesIfNeeded()
        if !relayConnected {
            relay.connect(urlString: Self.liveRelayURL)
        }
        broadcastProfile()
    }

    func clearCache() {
        vault.wipeFiles()
        persist()
        toast = "Önbellek temizlendi"
    }

    /// Older builds could leave an alternate home-screen icon. Reset once to the single primary icon.
    func resetLegacyAlternateIconIfNeeded() {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        guard UIApplication.shared.alternateIconName != nil else { return }
        UIApplication.shared.setAlternateIconName(nil, completionHandler: nil)
    }

    func applyInterfaceStyle() {
        let style: UIUserInterfaceStyle = settings.theme.isLight ? .light : .dark
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
                window.backgroundColor = UIColor(Koz.ink)
            }
        }
    }
}
