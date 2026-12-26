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
    @Published var playingVoiceID: String?
    @Published var voicePlaybackProgress: Double = 0
    @Published var voicePlaybackPlaying = false
    @Published var voicePlaybackRate: Float = 1

    let identity = IdentityStore()
    let vault = SecureVault()
    let haptics = HapticsAudio()
    let relay = RelayClient()
    let callsBridge = CallKitBridge()
    let callEngine = VoiceCallEngine()
    @Published var incomingCall: CallRecord?
    @Published var callPhase: String = ""
    @Published var sessionInviteCode: String = ""
    @Published var identityRevealed = false
    var isAuthenticating = false
    var recentlyUnlockedUntil = Date.distantPast
    private var enteredBackground = false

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
        haptics.onPlaybackProgress = { [weak self] current, duration, playing in
            Task { @MainActor in
                guard let self else { return }
                self.voicePlaybackProgress = duration > 0 ? current / duration : 0
                self.voicePlaybackPlaying = playing
            }
        }
        haptics.onPlaybackFinished = { [weak self] in
            Task { @MainActor in
                self?.playingVoiceID = nil
                self?.voicePlaybackPlaying = false
                self?.voicePlaybackProgress = 0
            }
        }
        restore()
        inferMissingInitiatorRoles()
        composerMode = settings.defaultComposer
        if settings.pinLock || settings.biometricLock { locked = true }
        startPurgeLoop()
        observeLifecycle()
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        rotateSessionInvite()
        relay.connect(urlString: Self.liveRelayURL)
        subscribeAllReceiveMailboxes()
        refreshCoverTraffic()
        applyIcon()
        applyInterfaceStyle()
        if onboarded && !profile.setupComplete && !profile.displayName.isEmpty {
            profile.setupComplete = true
        }
    }

    static let liveRelayURL = "https://kode-relay.apps.grok.bot"

    func rotateSessionInvite() {
        sessionInviteCode = InviteCode.generate()
    }

    var sessionInvitePayload: String {
        "KODEI|\(sessionInviteCode)|\(kodeID)|\(Hex.encode(identity.publicIdentity.agreement))|\(Hex.encode(identity.publicIdentity.signing))"
    }

    var maskedKodeID: String {
        identityRevealed ? kodeID : "••••-••••"
    }

    func restore() {
        guard let snap = vault.load() else { return }
        contacts = snap.contacts
        messages = snap.messages
        calls = snap.calls
        profile = snap.profile
        settings = snap.settings
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        sessions = snap.sessions
        onboarded = snap.onboarded
        if onboarded && !profile.setupComplete && profile.displayName.isEmpty == false {
            profile.setupComplete = true
        }
    }

    private func inferMissingInitiatorRoles() {
        for idx in contacts.indices {
            guard let state = sessions[contacts[idx].id] else { continue }
            let secret = (try? PairwiseSession.sharedSecret(
                myAgreementPrivate: identity.identity.agreementPrivate,
                theirAgreementPublic: contacts[idx].agreementPub
            )) ?? Data()
            let initiatorRoot = PairwiseSession.rootKey(
                sharedSecret: secret,
                initiatorID: kodeID,
                responderID: contacts[idx].id
            ).withUnsafeBytes { Data($0) }
            let responderRoot = PairwiseSession.rootKey(
                sharedSecret: secret,
                initiatorID: contacts[idx].id,
                responderID: kodeID
            ).withUnsafeBytes { Data($0) }
            if state.rootKey == responderRoot {
                contacts[idx].isInitiator = false
            } else if state.rootKey == initiatorRoot {
                contacts[idx].isInitiator = true
            }
        }
    }

    func subscribeAllReceiveMailboxes() {
        var boxes = [BlindMailbox.introTokenHex(agreementPublic: identity.publicIdentity.agreement)]
        for contact in contacts where !contact.blocked && !contact.agreementPub.isEmpty {
            let secret = (try? PairwiseSession.sharedSecret(
                myAgreementPrivate: identity.identity.agreementPrivate,
                theirAgreementPublic: contact.agreementPub
            )) ?? Data()
            let dirs = BlindMailbox.directions(isInitiator: contact.isInitiator)
            let tokens = BlindMailbox.subscriptionTokens(
                sharedSecret: secret,
                sendDirection: dirs.send,
                receiveDirection: dirs.receive
            )
            boxes.append(contentsOf: tokens.receive)
        }
        relay.replaceSubscriptions(boxes)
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
        let name = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            toast = "Görünen ad gerekli"
            return
        }
        profile.displayName = name
        profile.statusText = profile.presence.turkishLabel
        profile.avatarSymbol = profile.avatarPreset.symbol
        profile.setupComplete = true
        onboarded = true
        persist()
        broadcastProfile()
    }

    func updateProfile(_ mutate: (inout ProfileState) -> Void) {
        mutate(&profile)
        profile.statusText = profile.presence.turkishLabel
        profile.avatarSymbol = profile.avatarPreset.symbol
        persist()
        broadcastProfile()
    }

    func broadcastProfile() {
        guard let data = try? JSONEncoder().encode(profile.card) else { return }
        for contact in contacts where !contact.blocked {
            transmit(kind: .profile, body: data, to: contact, replyTo: nil, messageID: nil)
        }
    }

    func displayName(for contact: Contact) -> String {
        contacts.first(where: { $0.id == contact.id })?.shownName ?? contact.shownName
    }

    func applyProfileCard(_ card: ProfileCard?, from contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        if let card {
            if contacts[idx].localNickname.isEmpty {
                contacts[idx].displayName = card.nickname
            } else {
                contacts[idx].displayName = card.nickname
            }
            contacts[idx].statusText = card.note.isEmpty ? card.presence.turkishLabel : card.note
            contacts[idx].avatarPreset = card.avatarPreset
        }
        persist()
    }

    func clearChat(_ contact: Contact) {
        for msg in messages where msg.contactID == contact.id {
            if let file = msg.audioFile { vault.deleteBlob(file) }
            if let file = msg.mediaFile { vault.deleteBlob(file) }
        }
        messages.removeAll { $0.contactID == contact.id }
        persist()
    }

    func deleteChat(_ contact: Contact) {
        clearChat(contact)
        contacts.removeAll { $0.id == contact.id }
        sessions[contact.id] = nil
        persist()
    }

    func setArchived(_ contact: Contact, _ archived: Bool) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].archived = archived
        persist()
    }

    func setNickname(_ contact: Contact, _ nickname: String) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].localNickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        persist()
    }

    func setBlocked(_ contact: Contact, _ blocked: Bool) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].blocked = blocked
        persist()
        subscribeAllReceiveMailboxes()
    }

    func setPresence(_ presence: PresenceStatus) {
        updateProfile { $0.presence = presence }
    }

    var activeContacts: [Contact] { contacts.filter { !$0.archived } }
    var archivedContacts: [Contact] { contacts.filter(\.archived) }
    var blockedContacts: [Contact] { contacts.filter(\.blocked) }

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
        let trimmed = MSNShortcuts.convert(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else { return }
        if contacts.first(where: { $0.id == contact.id })?.blocked == true {
            toast = "Bu kişi engelli"
            return
        }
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
        persist()
        transmit(kind: .text, body: Data(trimmed.utf8), to: contact, replyTo: replyTo, messageID: message.id)
        if contact.isDemo {
            typingContactID = contact.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self.typingContactID = nil
                self.receiveDemo(kind: .text, body: Data("Demo yankı: \(trimmed)".utf8), from: contact)
            }
        }
    }

    func sendVoice(_ data: Data, to contact: Contact, duration: TimeInterval = 0, waveform: [Float] = []) {
        destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
        let now = Date()
        let name = vault.writeBlob(data, name: "voice-\(UUID().uuidString).m4a")
        let resolvedDuration = duration > 0 ? duration : HapticsAudio.duration(of: data)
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
            status: .sending,
            replyTo: nil,
            reaction: nil,
            listened: false,
            collapsed: false,
            duration: resolvedDuration,
            waveform: waveform.isEmpty ? VoiceNoteFormat.fallbackBars(seed: name) : waveform
        )
        messages.append(message)
        persist()
        transmit(kind: .voice, body: data, to: contact, replyTo: nil, messageID: message.id)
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
        triggerNudge()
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
        transmit(kind: .nudge, body: Data("nudge".utf8), to: contact, replyTo: nil, messageID: nil)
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
        transmit(kind: .viewOnce, body: payload, to: contact, replyTo: nil, messageID: nil)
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
        messages[idx].waveform = []
        if playingVoiceID == messages[idx].id {
            haptics.stopPlayback()
            playingVoiceID = nil
            voicePlaybackPlaying = false
        }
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
        if playingVoiceID == message.id {
            if voicePlaybackPlaying {
                haptics.pausePlayback()
            } else {
                haptics.resumePlayback()
            }
            return
        }
        guard let file = message.audioFile, let data = vault.readBlob(file) else { return }
        haptics.stopPlayback()
        playingVoiceID = message.id
        voicePlaybackProgress = 0
        haptics.play(data: data, earpiece: settings.proximityEarpiece, rate: voicePlaybackRate)
        if let idx = messages.firstIndex(where: { $0.id == message.id }), messages[idx].duration <= 0 {
            messages[idx].duration = HapticsAudio.duration(of: data)
        }
        markVoiceListened(message)
        if !message.outgoing {
            transmit(kind: .voiceListened, body: Data(message.id.utf8), to: contacts.first(where: { $0.id == message.contactID }) ?? Contact(id: message.contactID, displayName: "", statusText: "", agreementPub: Data(), signingPub: Data(), verified: false, blockedUnknown: false, isDemo: false), replyTo: nil, messageID: nil)
        }
    }

    func cycleVoicePlaybackRate() {
        switch voicePlaybackRate {
        case 1: voicePlaybackRate = 1.5
        case 1.5: voicePlaybackRate = 2
        default: voicePlaybackRate = 1
        }
        haptics.setPlaybackRate(voicePlaybackRate)
    }

    func seekVoice(_ message: ChatMessage, progress: Double) {
        if playingVoiceID != message.id {
            playVoice(message)
        }
        haptics.seekPlayback(progress: progress)
        voicePlaybackProgress = min(1, max(0, progress))
    }

    func openViewOnce(_ message: ChatMessage) {
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].listened = true
        persist()
    }

    func consumeViewOnce(_ message: ChatMessage) {
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        if let file = messages[idx].mediaFile {
            vault.deleteBlob(file)
        }
        messages[idx].mediaFile = nil
        messages[idx].viewOnceOpened = true
        messages[idx].listened = true
        persist()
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
        // QR: KODE1|id|keys  or rotating KODEI|invite|id|keys
        let parts = payload.split(separator: "|").map(String.init)
        let legacy = parts.count == 4 && parts[0] == "KODE1"
        let rotating = parts.count == 5 && parts[0] == "KODEI"
        guard legacy || rotating,
              let agreement = Hex.decode(parts[legacy ? 2 : 3]),
              let signing = Hex.decode(parts[legacy ? 3 : 4]) else {
            toast = "QR okunamadı"
            return
        }
        let peerID = legacy ? parts[1] : parts[2]
        if settings.blockUnknownInvites {
            toast = "Bilinmeyen davetler engelli"
            return
        }
        let contact = Contact(
            id: peerID,
            displayName: peerID,
            statusText: "",
            agreementPub: agreement,
            signingPub: signing,
            verified: false,
            blockedUnknown: false,
            isDemo: false,
            isInitiator: true
        )
        if !contacts.contains(where: { $0.id == contact.id }) {
            contacts.append(contact)
            _ = session(for: contact, initiator: true)
            persist()
            subscribeAllReceiveMailboxes()
            sendIntro(to: contact)
            broadcastProfile()
        } else {
            subscribeAllReceiveMailboxes()
        }
    }

    private func sendIntro(to contact: Contact) {
        let payload = InnerPayload(
            kind: .intro,
            senderKodeID: kodeID,
            senderAgreementPub: identity.publicIdentity.agreement,
            senderSigningPub: identity.publicIdentity.signing,
            body: Data(kodeID.utf8)
        )
        guard let blob = try? IntroSeal.seal(payload: payload, recipientAgreementPub: contact.agreementPub) else { return }
        let mailbox = BlindMailbox.introTokenHex(agreementPublic: contact.agreementPub)
        let id = Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        relay.put(mailbox: mailbox, id: id, blob: blob)
    }

    var qrPayload: String {
        "KODE1|\(kodeID)|\(Hex.encode(identity.publicIdentity.agreement))|\(Hex.encode(identity.publicIdentity.signing))"
    }

    func startCall(with contact: Contact) {
        if !settings.demoMode && !relayConnected {
            toast = "Çevrimdışısınız. Arama başlatılamadı."
            return
        }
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
        callPhase = "ringing"
        sendCallSignal(type: "ring", callID: record.id, to: contact)
    }

    func answerIncomingCall() {
        guard var call = incomingCall, let contact = contacts.first(where: { $0.id == call.contactID }) else { return }
        incomingCall = nil
        call.missed = false
        activeCall = call
        callPhase = "active"
        sendCallSignal(type: "answer", callID: call.id, to: contact)
        startCallAudio(with: contact)
    }

    func declineIncomingCall() {
        guard let call = incomingCall, let contact = contacts.first(where: { $0.id == call.contactID }) else { return }
        sendCallSignal(type: "hangup", callID: call.id, to: contact)
        var missed = call
        missed.missed = true
        if settings.callLogRule == .twentyFourHours { calls.insert(missed, at: 0) }
        incomingCall = nil
        persist()
    }

    func endCall() {
        guard var record = activeCall else { return }
        if let contact = contacts.first(where: { $0.id == record.contactID }) {
            sendCallSignal(type: "hangup", callID: record.id, to: contact)
        }
        callEngine.stop()
        record.duration = Date().timeIntervalSince(record.startedAt)
        if settings.callLogRule == .twentyFourHours {
            calls.insert(record, at: 0)
        }
        activeCall = nil
        callPhase = ""
        persist()
    }

    private func sendCallSignal(type: String, callID: String, to contact: Contact, audio: Data? = nil) {
        var body: [String: String] = ["type": type, "callId": callID]
        if let audio { body["audio"] = audio.base64EncodedString() }
        let data = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        transmit(kind: .callSignal, body: data, to: contact, replyTo: nil, messageID: nil)
    }

    private func startCallAudio(with contact: Contact) {
        let secret = (try? PairwiseSession.sharedSecret(
            myAgreementPrivate: identity.identity.agreementPrivate,
            theirAgreementPublic: contact.agreementPub
        )) ?? Data()
        let key = SymmetricKey(data: SHA256.hash(data: secret + Data("kode-call-audio".utf8)))
        callEngine.onCaptured = { [weak self] pcm in
            guard let self, let sealed = VoiceCallEngine.seal(pcm, key: key) else { return }
            Task { @MainActor in
                self.sendCallSignal(type: "audio", callID: self.activeCall?.id ?? "", to: contact, audio: sealed)
            }
        }
        try? callEngine.start()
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
            recentlyUnlockedUntil = Date().addingTimeInterval(2)
        case .silentWipe:
            pinEntry = ""
            silentWipe(reinitialize: true)
        case .reject:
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

    func updateSettings(_ mutate: (inout KODESettings) -> Void) {
        mutate(&settings)
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        composerMode = settings.defaultComposer
        persist()
        refreshCoverTraffic()
        applyIcon()
        applyInterfaceStyle()
        if !relayConnected {
            relay.connect(urlString: Self.liveRelayURL)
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

    func applyInterfaceStyle() {
        let style: UIUserInterfaceStyle = settings.theme.isLight ? .light : .dark
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }

    func relayDidReceive(mailbox: String, id: String, blob: Data) {
        for contact in contacts where !contact.blocked {
            guard var state = sessions[contact.id] else { continue }
            if let payload = try? SealedSender.open(blob: blob, state: &state) {
                sessions[contact.id] = state
                ingest(payload, from: contact)
                persist()
                return
            }
        }
        if let payload = try? openIntro(blob: blob) {
            let contact = upsertContact(from: payload)
            ingest(payload, from: contact)
            persist()
        }
    }

    private func openIntro(blob: Data) throws -> InnerPayload? {
        try IntroSeal.open(blob: blob, recipientPrivate: identity.identity.agreementPrivate)
    }

    @discardableResult
    private func upsertContact(from payload: InnerPayload) -> Contact {
        if let existing = contacts.first(where: { $0.id == payload.senderKodeID }) {
            return existing
        }
        let contact = Contact(
            id: payload.senderKodeID,
            displayName: payload.senderKodeID,
            statusText: "",
            agreementPub: payload.senderAgreementPub,
            signingPub: payload.senderSigningPub,
            verified: false,
            blockedUnknown: false,
            isDemo: false,
            isInitiator: false
        )
        contacts.append(contact)
        _ = session(for: contact, initiator: false)
        subscribeAllReceiveMailboxes()
        return contact
    }

    func relayDidChange(connected: Bool) {
        relayConnected = connected
        if connected {
            subscribeAllReceiveMailboxes()
        }
    }

    private func transmit(
        kind: PayloadKind,
        body: Data,
        to contact: Contact,
        replyTo: String?,
        messageID: String?,
        mailboxOverride: String? = nil
    ) {
        guard var state = sessions[contact.id] ?? Optional(session(for: contact, initiator: contact.isInitiator)) else { return }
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
        let dirs = BlindMailbox.directions(isInitiator: contact.isInitiator)
        let tokens = BlindMailbox.subscriptionTokens(
            sharedSecret: secret,
            sendDirection: dirs.send,
            receiveDirection: dirs.receive
        )
        let mailbox = mailboxOverride ?? tokens.send
        if let packet = try? SealedSender.seal(payload: payload, state: &state, mailboxHex: mailbox) {
            sessions[contact.id] = state
            if settings.demoMode {
                markStatus(messageID, .sent)
            } else if !relayConnected {
                markStatus(messageID, .failed)
            } else {
                relay.put(mailbox: packet.mailboxHex, id: packet.envelopeID, blob: packet.blob) { [weak self] ok in
                    self?.markStatus(messageID, ok ? .sent : .failed)
                }
            }
        } else {
            markStatus(messageID, .failed)
        }
    }

    private func markStatus(_ messageID: String?, _ status: DeliveryStatus) {
        guard let messageID, let idx = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[idx].status = status
        persist()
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
        var duration: TimeInterval = 0
        var waveform: [Float] = []
        switch payload.kind {
        case .voice:
            kind = .voice
            text = "Sesli not"
            audio = vault.writeBlob(payload.body, name: "voice-\(UUID().uuidString).m4a")
            duration = HapticsAudio.duration(of: payload.body)
            waveform = VoiceNoteFormat.fallbackBars(seed: audio ?? payload.senderKodeID)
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
        case .receipt:
            if let id = String(data: payload.body, encoding: .utf8),
               let idx = messages.firstIndex(where: { $0.id == id && $0.outgoing }) {
                messages[idx].status = .delivered
            }
            return
        case .voiceListened:
            if let id = String(data: payload.body, encoding: .utf8),
               let idx = messages.firstIndex(where: { $0.contactID == contact.id && $0.outgoing && $0.kind == .voice && ($0.id == id || id == "voice") }) {
                collapseVoice(at: idx)
            }
            return
        case .callSignal:
            handleCallSignal(payload.body, from: contact)
            return
        case .intro:
            applyProfileCard(nil, from: contact)
            return
        case .profile:
            if let card = try? JSONDecoder().decode(ProfileCard.self, from: payload.body) {
                applyProfileCard(card, from: contact)
            }
            return
        default:
            break
        }
        transmit(kind: .receipt, body: Data((messages.last?.id ?? "").utf8), to: contact, replyTo: nil, messageID: nil)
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
                collapsed: false,
                duration: duration,
                waveform: waveform
            )
        )
        if settings.hideNotificationPreview {
            notify(body: "Yeni şifreli mesaj")
        }
    }

    private func handleCallSignal(_ body: Data, from contact: Contact) {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: String],
              let type = json["type"], let callID = json["callId"] else { return }
        switch type {
        case "ring":
            incomingCall = CallRecord(
                id: callID,
                contactID: contact.id,
                contactName: contact.displayName,
                outgoing: false,
                missed: true,
                startedAt: Date(),
                duration: 0,
                relayed: settings.forceTURN,
                expiresAt: AutoDestructEngine.expiry(createdAt: Date(), interval: .twentyFourHours)
            )
            callPhase = "incoming"
        case "answer":
            callPhase = "active"
            startCallAudio(with: contact)
        case "hangup":
            callEngine.stop()
            if incomingCall?.id == callID { incomingCall = nil }
            if activeCall?.id == callID { activeCall = nil }
            callPhase = ""
        case "audio":
            if let b64 = json["audio"], let sealed = Data(base64Encoded: b64) {
                let secret = (try? PairwiseSession.sharedSecret(
                    myAgreementPrivate: identity.identity.agreementPrivate,
                    theirAgreementPublic: contact.agreementPub
                )) ?? Data()
                let key = SymmetricKey(data: SHA256.hash(data: secret + Data("kode-call-audio".utf8)))
                if let pcm = VoiceCallEngine.open(sealed, key: key) {
                    callEngine.play(pcm)
                }
            }
        default:
            break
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
        transmit(kind: .screenshotAlert, body: Data("screenshot".utf8), to: contact, replyTo: nil, messageID: nil)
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
            direction: BlindMailbox.directions(isInitiator: contact.isInitiator).send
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
                // Face ID sheet makes the scene inactive. Do not lock here.
                if self.settings.hideAppSwitcher { self.switcherShield = true }
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.enteredBackground = true
                self.backgroundedAt = Date()
                if self.settings.hideAppSwitcher { self.switcherShield = true }
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.switcherShield = false
                self.purgeExpired()
                guard self.enteredBackground else { return }
                self.enteredBackground = false
                if self.isAuthenticating || Date() < self.recentlyUnlockedUntil { return }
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
