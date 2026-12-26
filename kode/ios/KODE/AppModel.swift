import Foundation
import SwiftUI
import Combine
import LocalAuthentication
import UserNotifications
import UIKit
import CryptoKit
import KODECore

@MainActor
final class AppModel: ObservableObject, RelayClientDelegate {
    @Published var onboarded = false
    @Published var locked = false
    @Published var switcherShield = false
    @Published var profile = ProfileState()
    @Published var settings = KODESettings()
    @Published var contacts: [Contact] = []
    @Published var messages: [ChatMessage] = []
    @Published var calls: [CallRecord] = []
    @Published var selectedTab = 0
    @Published var activeChatID: String?
    @Published var invite: InviteTicket?
    @Published var relayConnected = false
    @Published var nudgeShake = false
    @Published var toast: String?
    @Published var activeCall: CallRecord?
    @Published var composerMode: ComposerMode = .keyboard
    @Published var pinEntry = ""
    @Published var lastNudgeAt: [String: Date] = [:]
    @Published var dissolving = false
    @Published var typingContactID: String?

    let identity = IdentityStore()
    let vault = SecureVault()
    let haptics = HapticsAudio()
    let relay = RelayClient()
    let callsBridge = CallKitBridge()

    private var sessions: [String: RatchetState] = [:]
    private var demoPeer: LocalIdentity?
    private var purgeTimer: Timer?
    private var coverTimer: Timer?
    private var screenshotObserver: NSObjectProtocol?
    private var backgroundedAt: Date?

    var palette: KODEPalette { KODEPalette.make(theme: settings.theme, accentHex: settings.accentHex) }
    var kodeID: String { identity.kodeID }
    var language: AppLanguage { AppLanguage(rawValue: settings.language) ?? .system }
    var layoutDirection: LayoutDirection { language.isRTL ? .rightToLeft : .leftToRight }

    func t(_ key: String) -> String {
        L10n.t(key, language: language)
    }

    func setProfilePhoto(_ data: Data) {
        var cleaned = MediaSanitizer.stripEXIF(from: data)
        if let old = profile.photoFile { vault.deleteBlob(old) }
        profile.photoFile = vault.writeBlob(cleaned, name: "avatar.sealed.jpg")
        MemoryZeroize.wipe(&cleaned)
        persist()
    }

    func removeProfilePhoto() {
        if let file = profile.photoFile { vault.deleteBlob(file) }
        profile.photoFile = nil
        persist()
    }

    func profileImage() -> UIImage? {
        guard let file = profile.photoFile, let data = vault.readBlob(file) else { return nil }
        return UIImage(data: data)
    }

    init() {
        Hardening.applyProcessWide()
        relay.delegate = self
        restore()
        composerMode = settings.defaultComposer
        if settings.pinLock || settings.biometricLock { locked = true }
        startPurgeLoop()
        observeLifecycle()
        if !settings.demoMode {
            relay.connect(urlString: settings.relayURL)
        }
        if settings.demoMode { ensureDemoPeer() }
        refreshCoverTraffic()
        applyIcon()
    }

    func restore() {
        guard let snap = vault.load() else { return }
        contacts = snap.contacts
        messages = snap.messages
        calls = snap.calls
        profile = snap.profile
        settings = snap.settings
        sessions = snap.sessions
        onboarded = snap.onboarded
    }

    func persist() {
        vault.save(
            .init(
                contacts: contacts,
                messages: messages,
                calls: calls,
                profile: profile,
                settings: settings,
                sessions: sessions,
                onboarded: onboarded
            )
        )
    }

    func completeOnboarding() {
        onboarded = true
        if settings.demoMode { ensureDemoPeer() }
        persist()
    }

    func ensureDemoPeer() {
        if contacts.contains(where: { $0.isDemo }) { return }
        let peer = LocalIdentity.generate()
        demoPeer = peer
        persistDemoPeer(peer)
        let contact = Contact(
            id: peer.kodeID,
            displayName: "Deneme Kişisi",
            statusText: "Tek cihaz döngüsü",
            agreementPub: peer.publicIdentity.agreement,
            signingPub: peer.publicIdentity.signing,
            verified: true,
            blockedUnknown: false,
            isDemo: true
        )
        contacts.append(contact)
        _ = session(for: contact, initiator: true)
        persist()
    }

    private func persistDemoPeer(_ peer: LocalIdentity) {
        KeychainStore.set(peer.agreementPrivate.rawRepresentation, account: "demo.agreement")
        KeychainStore.set(peer.signingPrivate.rawRepresentation, account: "demo.signing")
    }

    private func loadDemoPeer() -> LocalIdentity? {
        guard
            let a = KeychainStore.get("demo.agreement"),
            let s = KeychainStore.get("demo.signing"),
            let agreement = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: a),
            let signing = try? Curve25519.Signing.PrivateKey(rawRepresentation: s)
        else { return nil }
        return LocalIdentity(agreementPrivate: agreement, signingPrivate: signing)
    }

    func session(for contact: Contact, initiator: Bool) -> RatchetState {
        if let existing = sessions[contact.id] { return existing }
        let secret = (try? PairwiseSession.sharedSecret(
            myAgreementPrivate: identity.identity.agreementPrivate,
            theirAgreementPublic: contact.agreementPub
        )) ?? Data(repeating: 0, count: 32)
        let root = PairwiseSession.rootKey(
            sharedSecret: secret,
            initiatorID: initiator ? kodeID : contact.id,
            responderID: initiator ? contact.id : kodeID
        )
        let state = SymmetricRatchet.initialize(root: root, initiator: initiator)
        sessions[contact.id] = state
        return state
    }

    func safetyNumber(for contact: Contact) -> String {
        SafetyNumber.hex(local: identity.publicIdentity, remote: contact.publicIdentity)
    }

    func messages(for contactID: String) -> [ChatMessage] {
        messages.filter { $0.contactID == contactID }.sorted { $0.createdAt < $1.createdAt }
    }

    func sendText(_ text: String, to contact: Contact, replyTo: String?) {
        destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let now = Date()
        var message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: .text,
            text: trimmed,
            audioFile: nil,
            mediaFile: nil,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: replyTo,
            reaction: nil,
            listened: true,
            collapsed: false
        )
        messages.append(message)
        transmit(kind: .text, body: Data(trimmed.utf8), to: contact, replyTo: replyTo)
        message.status = .delivered
        if let idx = messages.firstIndex(where: { $0.id == message.id }) {
            messages[idx].status = .delivered
        }
        persist()
        if contact.isDemo {
            typingContactID = contact.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self.typingContactID = nil
                self.receiveDemo(kind: .text, body: Data("Demo yankı: \(trimmed)".utf8), from: contact)
            }
        }
    }

    func sendVoice(_ data: Data, to contact: Contact) {
        destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
        let now = Date()
        let name = vault.writeBlob(data, name: "voice-\(UUID().uuidString).m4a")
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: .voice,
            text: "Sesli not",
            audioFile: name,
            mediaFile: nil,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .delivered,
            replyTo: nil,
            reaction: nil,
            listened: true,
            collapsed: false
        )
        messages.append(message)
        transmit(kind: .voice, body: data, to: contact, replyTo: nil)
        persist()
        if contact.isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.receiveDemo(kind: .voice, body: data, from: contact)
            }
        }
    }

    func sendNudge(to contact: Contact) {
        guard settings.nudgeEnabled else { return }
        if settings.nudgeSpamGuard, let last = lastNudgeAt[contact.id], Date().timeIntervalSince(last) < 60 {
            toast = "Titreşim için 1 dakika bekleyin"
            return
        }
        lastNudgeAt[contact.id] = Date()
        let now = Date()
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: .nudge,
                text: "Titreşim",
                audioFile: nil,
                mediaFile: nil,
                outgoing: true,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            )
        )
        transmit(kind: .nudge, body: Data("nudge".utf8), to: contact, replyTo: nil)
        persist()
        if contact.isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self.receiveDemo(kind: .nudge, body: Data("nudge".utf8), from: contact)
            }
        }
    }

    func sendViewOnce(imageData: Data, to contact: Contact) {
        var payload = settings.stripEXIF ? MediaSanitizer.stripEXIF(from: imageData) : imageData
        let now = Date()
        let name = vault.writeBlob(payload, name: "once-\(UUID().uuidString).jpg")
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: .viewOncePhoto,
                text: "Tek kullanımlık fotoğraf",
                audioFile: nil,
                mediaFile: name,
                outgoing: true,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: false,
                collapsed: false
            )
        )
        transmit(kind: .viewOnce, body: payload, to: contact, replyTo: nil)
        MemoryZeroize.wipe(&payload)
        persist()
        if contact.isDemo {
            receiveDemo(kind: .viewOnce, body: imageData, from: contact)
        }
    }

    func markVoiceListened(_ message: ChatMessage) {
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].listened = true
        if VoiceNoteLifecycle.shouldDestruct(
            rule: settings.voiceRule,
            isInbound: !messages[idx].outgoing,
            listened: true,
            userStartedReply: false
        ) {
            collapseVoice(at: idx)
        }
        persist()
    }

    func destructListenedVoiceIfNeeded(contactID: String, replyStarted: Bool) {
        for idx in messages.indices {
            let msg = messages[idx]
            guard msg.contactID == contactID, msg.kind == .voice else { continue }
            if VoiceNoteLifecycle.shouldDestruct(
                rule: settings.voiceRule,
                isInbound: !msg.outgoing,
                listened: msg.listened,
                userStartedReply: replyStarted
            ) {
                collapseVoice(at: idx)
            }
        }
    }

    private func collapseVoice(at idx: Int) {
        if let file = messages[idx].audioFile {
            vault.deleteBlob(file)
        }
        messages[idx].kind = .destructedVoice
        messages[idx].text = "Dinlendi ve silindi"
        messages[idx].audioFile = nil
        messages[idx].collapsed = true
        haptics.softTick()
    }

    func react(_ message: ChatMessage, emoji: String) {
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].reaction = emoji
        persist()
    }

    func deleteMessage(_ message: ChatMessage) {
        if let file = message.audioFile { vault.deleteBlob(file) }
        if let file = message.mediaFile { vault.deleteBlob(file) }
        messages.removeAll { $0.id == message.id }
        persist()
    }

    func playVoice(_ message: ChatMessage) {
        guard let file = message.audioFile, let data = vault.readBlob(file) else { return }
        haptics.play(data: data, earpiece: settings.proximityEarpiece)
        markVoiceListened(message)
    }

    func createInvite() {
        let code = InviteCode.generate()
        invite = InviteTicket(code: code, createdAt: Date(), expiresAt: Date().addingTimeInterval(600))
        if !settings.demoMode {
            let slot = Hex.encode(InviteCode.slotToken(for: code))
            let handshake = identity.publicIdentity
            if let blob = try? PacketPadding.pad((try? JSONEncoder().encode(handshake)) ?? Data()) {
                relay.putInvite(slot: slot, blob: blob)
            }
        }
    }

    func addContactFromInvite(_ raw: String) {
        if settings.demoMode {
            ensureDemoPeer()
            toast = "Demo kişisi hazır"
            return
        }
        let normalized = InviteCode.normalize(raw)
        guard normalized.count >= 8 else {
            toast = "Davet kodu geçersiz"
            return
        }
        toast = "Davet alındı. Karşı tarafın anahtarı çözülünce kişi eklenir."
    }

    func addContactFromQR(_ payload: String) {
        // QR: KODE1|<kodeID>|<agreementHex>|<signingHex>
        let parts = payload.split(separator: "|").map(String.init)
        guard parts.count == 4, parts[0] == "KODE1",
              let agreement = Hex.decode(parts[2]),
              let signing = Hex.decode(parts[3]) else {
            toast = "QR okunamadı"
            return
        }
        if settings.blockUnknownInvites {
            toast = "Bilinmeyen davetler engelli"
            return
        }
        let contact = Contact(
            id: parts[1],
            displayName: parts[1],
            statusText: "",
            agreementPub: agreement,
            signingPub: signing,
            verified: false,
            blockedUnknown: false,
            isDemo: false
        )
        if !contacts.contains(where: { $0.id == contact.id }) {
            contacts.append(contact)
            persist()
        }
    }

    var qrPayload: String {
        "KODE1|\(kodeID)|\(Hex.encode(identity.publicIdentity.agreement))|\(Hex.encode(identity.publicIdentity.signing))"
    }

    func startCall(with contact: Contact) {
        let now = Date()
        let record = CallRecord(
            id: UUID().uuidString,
            contactID: contact.id,
            contactName: contact.displayName,
            outgoing: true,
            missed: false,
            startedAt: now,
            duration: 0,
            relayed: settings.forceTURN,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: .twentyFourHours)
        )
        activeCall = record
        callsBridge.startOutgoing(uuid: UUID(), handle: contact.displayName)
    }

    func endCall() {
        guard var record = activeCall else { return }
        record.duration = Date().timeIntervalSince(record.startedAt)
        if settings.callLogRule == .twentyFourHours {
            calls.insert(record, at: 0)
        }
        activeCall = nil
        persist()
    }

    func deleteCall(_ record: CallRecord) {
        calls.removeAll { $0.id == record.id }
        persist()
    }

    func clearCalls() {
        calls.removeAll()
        persist()
    }

    func panicWipe() {
        destroyAccount()
    }

    func destroyAccount() {
        haptics.softTick()
        withAnimation(KODEMotion.dissolve) { dissolving = true }
        relay.disconnect()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            self.silentWipe(reinitialize: true)
            withAnimation(KODEMotion.snap) { self.dissolving = false }
        }
    }

    func silentWipe(reinitialize: Bool) {
        relay.disconnect()
        if let photo = profile.photoFile { vault.deleteBlob(photo) }
        vault.wipeFiles()
        KeychainStore.wipeAll()
        contacts = []
        messages = []
        calls = []
        sessions = [:]
        profile = ProfileState()
        settings = KODESettings()
        invite = nil
        typingContactID = nil
        onboarded = reinitialize ? false : true
        identity.regenerateAfterWipe()
        vault.rotateKeyAfterWipe()
        persist()
        locked = false
    }

    func setPIN(_ pin: String, duress: Bool) {
        let salt = PINHasher.randomSalt()
        let hash = PINHasher.hash(pin: pin, salt: salt)
        KeychainStore.set(salt, account: duress ? "pin.duress.salt" : "pin.unlock.salt")
        KeychainStore.set(hash, account: duress ? "pin.duress.hash" : "pin.unlock.hash")
        if !duress { settings.pinLock = true }
        persist()
    }

    func evaluatePIN(_ pin: String) {
        let decision = DuressPIN.evaluate(
            entered: pin,
            unlockHash: KeychainStore.get("pin.unlock.hash"),
            unlockSalt: KeychainStore.get("pin.unlock.salt"),
            duressHash: KeychainStore.get("pin.duress.hash"),
            duressSalt: KeychainStore.get("pin.duress.salt")
        )
        switch decision {
        case .unlock:
            locked = false
            pinEntry = ""
        case .silentWipe:
            pinEntry = ""
            silentWipe(reinitialize: true)
        case .reject:
            pinEntry = ""
            toast = "PIN hatalı"
        }
    }

    func unlockBiometric() {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { return }
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "KODE kilidini aç") { ok, _ in
            Task { @MainActor in
                if ok { self.locked = false }
            }
        }
    }

    func updateSettings(_ mutate: (inout KODESettings) -> Void) {
        mutate(&settings)
        composerMode = settings.defaultComposer
        persist()
        refreshCoverTraffic()
        applyIcon()
        if settings.demoMode {
            relay.disconnect()
            ensureDemoPeer()
        } else {
            relay.connect(urlString: settings.relayURL)
        }
    }

    func clearCache() {
        vault.wipeFiles()
        persist()
        toast = "Önbellek temizlendi"
    }

    func applyIcon() {
        let name = settings.alternateIcon == "AppIcon" ? nil : settings.alternateIcon
        guard UIApplication.shared.supportsAlternateIcons else { return }
        UIApplication.shared.setAlternateIconName(name, completionHandler: nil)
    }

    func relayDidReceive(mailbox: String, id: String, blob: Data) {
        for contact in contacts {
            guard var state = sessions[contact.id] else { continue }
            if let payload = try? SealedSender.open(blob: blob, state: &state) {
                sessions[contact.id] = state
                ingest(payload, from: contact)
                persist()
                return
            }
        }
    }

    func relayDidChange(connected: Bool) {
        relayConnected = connected
    }

    private func transmit(kind: PayloadKind, body: Data, to contact: Contact, replyTo: String?) {
        guard var state = sessions[contact.id] ?? Optional(session(for: contact, initiator: true)) else { return }
        let payload = InnerPayload(
            kind: kind,
            senderKodeID: kodeID,
            senderAgreementPub: identity.publicIdentity.agreement,
            senderSigningPub: identity.publicIdentity.signing,
            body: body,
            replyTo: replyTo
        )
        let secret = (try? PairwiseSession.sharedSecret(
            myAgreementPrivate: identity.identity.agreementPrivate,
            theirAgreementPublic: contact.agreementPub
        )) ?? Data()
        let tokens = BlindMailbox.subscriptionTokens(
            sharedSecret: secret,
            sendDirection: .initiatorToResponder,
            receiveDirection: .responderToInitiator
        )
        if let packet = try? SealedSender.seal(payload: payload, state: &state, mailboxHex: tokens.send) {
            sessions[contact.id] = state
            if !settings.demoMode {
                relay.subscribe([tokens.send] + tokens.receive)
                relay.put(mailbox: packet.mailboxHex, id: packet.envelopeID, blob: packet.blob)
            }
        }
    }

    private func receiveDemo(kind: PayloadKind, body: Data, from contact: Contact) {
        let payload = InnerPayload(
            kind: kind,
            senderKodeID: contact.id,
            senderAgreementPub: contact.agreementPub,
            senderSigningPub: contact.signingPub,
            body: body
        )
        ingest(payload, from: contact)
        persist()
    }

    private func ingest(_ payload: InnerPayload, from contact: Contact) {
        if payload.kind == .dummy { return }
        let now = Date()
        var kind: MessageKind = .text
        var text = String(data: payload.body, encoding: .utf8) ?? ""
        var audio: String?
        var media: String?
        switch payload.kind {
        case .voice:
            kind = .voice
            text = "Sesli not"
            audio = vault.writeBlob(payload.body, name: "voice-\(UUID().uuidString).m4a")
        case .nudge:
            kind = .nudge
            text = "Titreşim"
            triggerNudge()
        case .viewOnce:
            kind = .viewOncePhoto
            text = "Tek kullanımlık fotoğraf"
            media = vault.writeBlob(payload.body, name: "once-\(UUID().uuidString).jpg")
        case .screenshotAlert:
            kind = .system
            text = "Karşı taraf ekran görüntüsü aldı"
        default:
            break
        }
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: kind,
                text: text,
                audioFile: audio,
                mediaFile: media,
                outgoing: false,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: payload.replyTo,
                reaction: payload.reaction,
                listened: false,
                collapsed: false
            )
        )
        if settings.hideNotificationPreview {
            notify(body: "Yeni şifreli mesaj")
        }
    }

    func triggerNudge() {
        if settings.hapticPattern { haptics.nudgeBurst() }
        if settings.shakeAnimation {
            withAnimation(KODEMotion.crisp) { nudgeShake = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                withAnimation(KODEMotion.crisp) { self.nudgeShake = false }
            }
        }
    }

    func screenshotTaken() {
        guard settings.screenshotAlerts, let chat = activeChatID, let contact = contacts.first(where: { $0.id == chat }) else { return }
        transmit(kind: .screenshotAlert, body: Data("screenshot".utf8), to: contact, replyTo: nil)
        toast = "Ekran görüntüsü uyarısı gönderildi"
    }

    private func startPurgeLoop() {
        purgeTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.purgeExpired() }
        }
        purgeExpired()
    }

    func purgeExpired() {
        let now = Date()
        let expiredMessages = messages.filter { now >= $0.expiresAt }
        for msg in expiredMessages {
            if let file = msg.audioFile { vault.deleteBlob(file) }
            if let file = msg.mediaFile { vault.deleteBlob(file) }
        }
        messages.removeAll { now >= $0.expiresAt }
        if settings.callLogRule == .twentyFourHours {
            calls.removeAll { now >= $0.expiresAt }
        }
        persist()
    }

    private func refreshCoverTraffic() {
        coverTimer?.invalidate()
        guard settings.coverTraffic else { return }
        scheduleCover()
    }

    private func scheduleCover() {
        let delay = CoverTraffic.nextDelay()
        coverTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.emitCover()
                self?.scheduleCover()
            }
        }
    }

    private func emitCover() {
        guard settings.coverTraffic, !settings.demoMode, let contact = contacts.first else { return }
        guard let blob = try? SealedSender.dummyBlob() else { return }
        let secret = (try? PairwiseSession.sharedSecret(
            myAgreementPrivate: identity.identity.agreementPrivate,
            theirAgreementPublic: contact.agreementPub
        )) ?? Data()
        let mailbox = BlindMailbox.tokenHex(
            sharedSecret: secret,
            epoch: BlindMailbox.epoch(),
            direction: .initiatorToResponder
        )
        let id = Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        relay.put(mailbox: mailbox, id: id, blob: blob)
    }

    private func observeLifecycle() {
        screenshotObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.userDidTakeScreenshotNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.screenshotTaken() }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.backgroundedAt = Date()
                if self.settings.hideAppSwitcher { self.switcherShield = true }
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.switcherShield = false
                self.purgeExpired()
                if self.settings.pinLock || self.settings.biometricLock {
                    let elapsed = Date().timeIntervalSince(self.backgroundedAt ?? Date())
                    if elapsed >= self.settings.lockTimeout.seconds {
                        self.locked = true
                    }
                }
            }
        }
    }

    private func notify(body: String) {
        let content = UNMutableNotificationContent()
        content.title = "KODE"
        content.body = body
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
