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
    var ownInbox: String {
        BlindMailbox.inboxTokenHex(agreementPublic: identity.publicIdentity.agreement)
    }

    var sessionInvitePayload: String {
        MeetCode.qrPayload(for: sessionInviteCode)
    }

    func watchOwnInbox() {
        relay.watchInbox(ownInbox)
        watchSocialMailboxes()
    }

    func handshakeCard() -> HandshakeCard {
        let shared = profile.sharedProfile(
            photoJPEG: profileThumbnail(),
            shareAvatar: settings.shareAvatar,
            shareAbout: settings.shareAbout,
            hideNowPlaying: settings.hideNowPlaying,
            hideLastSeen: settings.hideLastSeen,
            ownedSparkItems: ownedSparkItems
        )
        return HandshakeCard(
            kodeID: kodeID,
            displayName: ownNickname,
            avatarStyle: shared.avatarStyle ?? "anonim",
            agreementPub: identity.publicIdentity.agreement,
            signingPub: identity.publicIdentity.signing,
            inboxToken: ownInbox,
            bio: shared.bio,
            presence: shared.presence,
            photoJPEG: shared.photoJPEG,
            avatarHidden: shared.avatarHidden,
            aboutHidden: shared.aboutHidden
        )
    }

    func startMeetCode() {
        sessionInviteCode = MeetCode.generate()
        meetExpiresAt = Date().addingTimeInterval(MeetCode.ttl)
        guard let blob = try? handshakeCard().sealedBlob() else {
            toast = "Davet kartı hazırlanamadı"
            return
        }
        relay.createHandshake(slot: MeetCode.slotToken(for: sessionInviteCode), card: blob) { [weak self] ok in
            if ok {
                self?.pollMeetClaim()
            } else {
                self?.toast = "Buluşma kodu yayınlanamadı"
            }
        }
    }

    var profileShareLink: String {
        let user = UserDefaults.standard.string(forKey: "kode.username") ?? ""
        let base = KodeLinkConfig.KODE_LINK_BASE.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !user.isEmpty, !settings.hideUsername {
            return KodeLink.profileURL(username: user)
        }
        return base
    }

    var meetShareLink: String {
        profileShareLink
    }

    private func pollMeetClaim() {
        guard Date() < (meetExpiresAt ?? .distantPast), !sessionInviteCode.isEmpty else { return }
        let slot = MeetCode.slotToken(for: sessionInviteCode)
        relay.pollHandshake(slot: slot) { [weak self] blob in
            guard let self else { return }
            if let blob, let card = try? HandshakeCard.open(blob: blob) {
                self.saveHandshakeContact(card)
                self.sessionInviteCode = ""
                self.toast = "Kişi eklendi"
                return
            }
            guard !RelayRegionGate.blocked else { return }
            let delay = PollBackoff.failureDelay(attempt: 1, jitter: Double.random(in: 0...0.4))
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                self.pollMeetClaim()
            }
        }
    }

    var maskedKodeID: String {
        identityRevealed ? kodeID : "••••-••••"
    }

    enum FriendRequestOutcome: Equatable {
        case sent(String)
        case alreadyFriends(String)
        case alreadySent(String)
        case incoming(String)
        case notFound
        case invalid
        case ownUsername
        case failed
    }

    func addFriend(username: String) async {
        let outcome = await performFriendRequest(username: username, reportExisting: false)
        switch outcome {
        case .sent:
            toast = "Arkadaşlık isteği gönderildi"
        case .alreadyFriends:
            toast = "Sohbet yeniden açıldı"
        case .alreadySent:
            toast = "Arkadaşlık isteği zaten gönderildi"
        case .incoming:
            toast = "Bu kişi sana zaten istek göndermiş"
        case .notFound:
            toast = "KODE ADI bulunamadı"
        case .invalid:
            toast = "KODE ADI geçersiz"
        case .ownUsername:
            toast = "Bu sizin KODE ADI’nız"
        case .failed:
            toast = "Arkadaşlık isteği gönderilemedi"
        }
    }

    /// Same lookup and send path as `addFriend`, with explicit outcomes for Kodi.
    func performFriendRequest(username: String, reportExisting: Bool) async -> FriendRequestOutcome {
        guard let normalized = AccountUsername.normalize(username) else { return .invalid }
        if normalized == UserDefaults.standard.string(forKey: "kode.username") {
            return .ownUsername
        }
        guard let json = await AccountClient.lookup(username: normalized),
              let agreementB64 = json["agreementPub"] as? String,
              let signingB64 = json["signingPub"] as? String,
              let agreement = Data(base64Encoded: agreementB64),
              let signing = Data(base64Encoded: signingB64) else {
            return .notFound
        }
        let card = HandshakeCard(
            kodeID: IdentityCode.derive(from: IdentityPublic(agreement: agreement, signing: signing)),
            displayName: (json["displayName"] as? String) ?? normalized,
            avatarStyle: "anonim",
            agreementPub: agreement,
            signingPub: signing,
            inboxToken: (json["inbox"] as? String) ?? "",
            bio: nil,
            presence: nil,
            photoJPEG: nil,
            avatarHidden: false,
            aboutHidden: false
        )
        let existing = contacts.first(where: { $0.id == card.kodeID })
        let shown = existing?.shownName ?? ((json["displayName"] as? String) ?? normalized)
        if reportExisting, let existing {
            if existing.friendship == "friends" { return .alreadyFriends(shown) }
            if existing.friendship == "pendingOut" { return .alreadySent(shown) }
            if existing.friendship == "pendingIn" { return .incoming(shown) }
        }
        saveHandshakeContact(card)
        guard let idx = contacts.firstIndex(where: { $0.id == card.kodeID }) else { return .failed }
        contacts[idx].username = normalized
        if contacts[idx].friendship == "friends" {
            contacts[idx].chatHidden = false
            persist()
            return .alreadyFriends(contacts[idx].shownName)
        }
        contacts[idx].friendship = "pendingOut"
        contacts[idx].chatHidden = true
        sendFriendRequest(to: contacts[idx])
        persist()
        return .sent(contacts[idx].shownName)
    }

    func acceptFriend(_ contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].friendship = "friends"
        contacts[idx].chatHidden = false
        persist()
        guard FriendshipRepair.canShowAccepted(persistedFriendship: contacts[idx].friendship) else { return }
        sendFriendIntro(to: contacts[idx])
        transmit(kind: .friendAccept, body: Data("ok".utf8), to: contacts[idx], replyTo: nil, messageID: nil)
        feedActivity.removeAll { $0.kind == "friend" && $0.actorID == contact.id }
        persist()
        toast = "Arkadaş oldunuz"
    }

    func resendFriendRequest(_ contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        friendRepairIDs.remove(contact.id)
        Task { @MainActor in
            if !contacts[idx].username.isEmpty {
                await refreshFriendKeys(username: contacts[idx].username, contactID: contact.id)
            }
            guard let live = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
            sendFriendRequest(to: contacts[live])
            persist()
            toast = "Arkadaşlık isteği yeniden gönderildi"
        }
    }

    var shouldShowDecryptNotice: Bool {
        guard decryptNotice == FailedEnvelope.notice else { return decryptNotice != nil }
        return friendRepairVisibleIDs.contains { friendshipNeedsRepair($0) }
    }

    func friendshipNeedsRepair(_ contactID: String) -> Bool {
        guard friendRepairVisibleIDs.contains(contactID) else { return false }
        return FriendshipRepair.shouldSurfaceRepair(
            decryptStillFailing: friendRepairIDs.contains(contactID),
            messagingWorks: messagingWorks(with: contactID)
        )
    }

    func messagingWorks(with contactID: String) -> Bool {
        if let seen = lastPeerTrafficAt[contactID], Date().timeIntervalSince(seen) < 6 * 60 * 60 {
            return true
        }
        let cutoff = Date().addingTimeInterval(-6 * 60 * 60)
        if messages.contains(where: {
            $0.contactID == contactID && $0.createdAt >= cutoff && (!$0.outgoing || $0.status == .delivered || $0.status == .read)
        }) {
            return true
        }
        if calls.contains(where: { $0.contactID == contactID && !$0.missed && $0.startedAt >= cutoff }) { return true }
        return activeCall?.contactID == contactID || incomingCall?.contactID == contactID
    }

    /// A decrypted envelope means the contact is reachable now, even if their last presence card is stale.
    func notePeerReachable(_ contactID: String) {
        guard let idx = contacts.firstIndex(where: { $0.id == contactID }) else { return }
        contacts[idx].lastSeenAt = Date()
        if contacts[idx].presence == .offline {
            contacts[idx].presence = .online
            contacts[idx].statusText = contacts[idx].presenceLine
        }
    }

    func notePeerTraffic(_ contactID: String) {
        lastPeerTrafficAt[contactID] = Date()
        if messagingWorks(with: contactID) {
            friendRepairIDs.remove(contactID)
            friendRepairVisibleIDs.remove(contactID)
            if decryptNotice == FailedEnvelope.notice { decryptNotice = nil }
        }
    }

    func declineFriend(_ contact: Contact) {
        contacts.removeAll { $0.id == contact.id }
        sessions[contact.id] = nil
        feedActivity.removeAll { $0.kind == "friend" && $0.actorID == contact.id }
        persist()
    }

    func addContactFromInvite(_ raw: String) {
        claimMeetCode(raw)
    }

    func addContactFromQR(_ payload: String) {
        claimMeetCode(payload)
    }

    func claimMeetCode(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.uppercased().hasPrefix("KODE1|") {
            addContactFromIdentityQR(trimmed)
            return
        }
        if let user = Self.username(fromShare: trimmed) {
            Task { await addFriend(username: user) }
            return
        }
        if let user = AccountUsername.normalize(trimmed) {
            Task { await addFriend(username: user) }
            return
        }
        let code = MeetCode.normalize(trimmed)
        guard MeetCode.isWellFormed(code) else {
            toast = "Bağlantı veya KODE ADI geçersiz"
            return
        }
        guard let blob = try? handshakeCard().sealedBlob() else {
            toast = "Davet kartı hazırlanamadı"
            return
        }
        relay.claimHandshake(slot: MeetCode.slotToken(for: code), card: blob) { [weak self] hostBlob in
            guard let self else { return }
            guard let hostBlob, let card = try? HandshakeCard.open(blob: hostBlob) else {
                self.toast = "Buluşma kodu bulunamadı veya süresi doldu"
                return
            }
            self.saveHandshakeContact(card)
            if let contact = self.contacts.first(where: { $0.id == card.kodeID }), contact.friendship != "friends" {
                self.sendFriendRequest(to: contact)
                self.toast = "Arkadaşlık isteği gönderildi"
            } else {
                self.toast = "Kişi eklendi"
            }
        }
    }

    private func addContactFromIdentityQR(_ raw: String) {
        let parts = raw.split(separator: "|").map(String.init)
        guard parts.count >= 4,
              let agreement = Hex.decode(parts[2]),
              let signing = Hex.decode(parts[3]),
              agreement.count == 32,
              signing.count == 32 else {
            toast = "QR kod geçersiz"
            return
        }
        let card = HandshakeCard(
            kodeID: parts[1],
            displayName: parts[1],
            avatarStyle: "anonim",
            agreementPub: agreement,
            signingPub: signing,
            inboxToken: BlindMailbox.inboxTokenHex(agreementPublic: agreement),
            bio: nil,
            presence: nil,
            photoJPEG: nil,
            avatarHidden: false,
            aboutHidden: false
        )
        if card.kodeID == kodeID {
            toast = "Bu sizin kodunuz"
            return
        }
        saveHandshakeContact(card)
        if let contact = contacts.first(where: { $0.id == card.kodeID }), contact.friendship != "friends" {
            sendFriendRequest(to: contact)
            toast = "Arkadaşlık isteği gönderildi"
        } else {
            toast = "Kişi eklendi"
        }
    }

    static func username(fromShare raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if trimmed.contains("://") || trimmed.contains("/"), case .profile(let name) = KodeLink.parse(trimmed) {
            return name
        }
        let prefixes = ["kode://u/", "/l/u/"]
        for prefix in prefixes {
            if let range = lower.range(of: prefix) {
                let name = String(lower[range.upperBound...]).split(separator: "/").first.map(String.init) ?? ""
                return AccountUsername.normalize(name)
            }
        }
        if lower.hasPrefix("@") { return AccountUsername.normalize(String(lower.dropFirst())) }
        return AccountUsername.normalize(trimmed)
    }

    var qrPayload: String {
        "KODE1|\(kodeID)|\(Hex.encode(identity.publicIdentity.agreement))|\(Hex.encode(identity.publicIdentity.signing))"
    }

    func sendFriendIntro(to contact: Contact) {
        var card = handshakeCard()
        card.photoJPEG = profileThumbnail()
        let username = UserDefaults.standard.string(forKey: "kode.username") ?? ""
        guard let blob = try? IntroEnvelope.seal(FriendIntro(card: card, username: username), recipientAgreementPub: contact.agreementPub) else { return }
        let envelopeID = Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        relay.put(mailbox: contact.resolvedInbox, id: envelopeID, blob: blob)
    }

    private func refreshFriendKeys(username: String, contactID: String) async {
        guard let json = await AccountClient.lookup(username: username),
              let agreementB64 = json["agreementPub"] as? String,
              let signingB64 = json["signingPub"] as? String,
              let agreement = Data(base64Encoded: agreementB64),
              let signing = Data(base64Encoded: signingB64),
              let idx = contacts.firstIndex(where: { $0.id == contactID }) else { return }
        contacts[idx].agreementPub = agreement
        contacts[idx].signingPub = signing
        if let inbox = json["inbox"] as? String, !inbox.isEmpty {
            contacts[idx].inboxToken = inbox
        }
        sessions[contactID] = nil
    }

    private func sendFriendRequest(to contact: Contact) {
        sessions[contact.id] = nil
        _ = session(for: contact, initiator: PairwiseRole.isInitiator(localID: kodeID, remoteID: contact.id))
        sendFriendIntro(to: contact)
        let username = UserDefaults.standard.string(forKey: "kode.username") ?? ""
        transmit(kind: .friendRequest, body: Data(username.utf8), to: contact, replyTo: nil, messageID: nil)
    }

    @discardableResult
    func receiveFriendIntro(_ blob: Data) -> Bool {
        guard let intro = try? IntroEnvelope.open(
            blob,
            recipientAgreementPrivate: identity.identity.agreementPrivate.rawRepresentation
        ) else { return false }
        let card = intro.card
        guard card.kodeID != kodeID, card.agreementPub.count == 32, card.signingPub.count == 32 else { return false }
        if contacts.first(where: { $0.id == card.kodeID })?.blocked == true { return true }
        let priorFriendship = contacts.first(where: { $0.id == card.kodeID })?.friendship
        saveHandshakeContact(card)
        guard let idx = contacts.firstIndex(where: { $0.id == card.kodeID }) else { return false }
        if !intro.username.isEmpty {
            contacts[idx].username = intro.username
        }
        if priorFriendship == "pendingOut" {
            contacts[idx].friendship = "friends"
            contacts[idx].chatHidden = false
            toast = "Arkadaş oldunuz"
        } else if priorFriendship != "friends" {
            contacts[idx].friendship = "pendingIn"
            contacts[idx].chatHidden = true
            feedActivity.removeAll { $0.kind == "friend" && $0.actorID == card.kodeID }
            feedActivity.insert(
                FeedActivityItem(
                    id: "friend-\(card.kodeID)",
                    postID: card.kodeID,
                    kind: "friend",
                    actorID: card.kodeID,
                    actorName: contacts[idx].shownName,
                    text: "Arkadaşlık isteği",
                    createdAt: Date(),
                    read: false
                ),
                at: 0
            )
        }
        sessions[card.kodeID] = nil
        _ = session(for: contacts[idx], initiator: contacts[idx].isInitiator)
        friendshipKeysUpdatedIDs.insert(card.kodeID)
        noteFriendshipHealed(card.kodeID, decrypted: false)
        if priorFriendship == "friends" || priorFriendship == "pendingOut" {
            sendFriendIntroIfNeeded(to: contacts[idx])
        }
        persist()
        return true
    }

    func beginSilentFriendshipHeal(contactID: String?, mailbox: String) {
        let resolved = contactID ?? peerID(forMailbox: mailbox)
        let sender = FailedEnvelope.senderKey(contactID: resolved, mailbox: mailbox)
        let targets: [Contact]
        if let resolved, let contact = contacts.first(where: { $0.id == resolved }) {
            targets = [contact]
        } else {
            targets = []
        }
        let pending = targets.filter { !friendshipKeysUpdatedIDs.contains($0.id) }
        for contact in pending {
            friendRepairIDs.insert(contact.id)
            sendFriendIntroIfNeeded(to: contact)
        }
        guard !pending.isEmpty else { return }
        scheduleHealBanner(senderKey: sender, contactIDs: pending.map(\.id))
    }

    func sendFriendIntroIfNeeded(to contact: Contact) {
        guard FriendshipRepair.shouldSendIntro(lastSent: lastFriendIntroAt[contact.id]) else { return }
        lastFriendIntroAt[contact.id] = Date()
        sendFriendIntro(to: contact)
    }

    func scheduleHealBanner(senderKey: String, contactIDs: [String]) {
        guard pendingHealBannerSenders.insert(senderKey).inserted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + FriendshipRepair.healBannerDelay) { [weak self] in
            guard let self else { return }
            self.pendingHealBannerSenders.remove(senderKey)
            let keysUpdated = contactIDs.contains { self.friendshipKeysUpdatedIDs.contains($0) }
            let stillFailing = contactIDs.contains { self.friendRepairIDs.contains($0) }
            let working = contactIDs.contains { self.messagingWorks(with: $0) }
            guard FriendshipRepair.shouldShowRepairBanner(
                introSent: true,
                keysUpdated: keysUpdated,
                decryptStillFailing: stillFailing,
                messagingWorks: working
            ) else { return }
            if FailedEnvelope.shouldShowBanner(senderKey: senderKey, shownThisSession: self.decryptBannerSenders, alreadyFailed: false) {
                self.decryptBannerSenders.insert(senderKey)
                self.decryptNotice = FailedEnvelope.notice
            }
            for id in contactIDs where self.friendRepairIDs.contains(id) {
                self.friendRepairVisibleIDs.insert(id)
            }
        }
    }

    func noteFriendshipHealed(_ contactID: String, decrypted: Bool) {
        let keysUpdated = friendshipKeysUpdatedIDs.contains(contactID)
        guard FriendshipRepair.shouldClearRepair(keysUpdated: keysUpdated, decrypted: decrypted) else { return }
        friendRepairIDs.remove(contactID)
        friendRepairVisibleIDs.remove(contactID)
        decryptNotice = nil
    }

    func removeDestroyedContact(_ contact: Contact) {
        messages.removeAll { $0.contactID == contact.id }
        calls.removeAll { $0.contactID == contact.id }
        contacts.removeAll { $0.id == contact.id }
        sessions[contact.id] = nil
        pendingInvites.removeAll { $0.peerID == contact.id }
        feedActivity.removeAll { $0.actorID == contact.id }
        let ownedGroups = groups.filter { $0.role(of: contact.id) == .admin }.map(\.id)
        let ownedAlans = alanlar.filter { $0.members.first(where: { $0.id == contact.id })?.role == .admin }.map(\.id)
        for id in ownedGroups {
            if let group = groups.first(where: { $0.id == id }) { leaveGroup(group, force: true) }
            toast = "Bu grup silindi"
        }
        for id in ownedAlans {
            if let alan = alanlar.first(where: { $0.id == id }) { leaveAlan(alan, force: true) }
            toast = "Bu Alan silindi"
        }
        for idx in groups.indices {
            groups[idx].members.removeAll { $0.id == contact.id }
        }
        for idx in alanlar.indices {
            alanlar[idx].members.removeAll { $0.id == contact.id }
        }
        if activeChatID == contact.id {
            activeChatID = nil
            toast = "Karşı taraf hesabını imha etti"
        }
        persist()
        watchSocialMailboxes()
    }

    @discardableResult
    private func upsertContact(from payload: InnerPayload) -> Contact {
        if let existing = contacts.first(where: { $0.id == payload.senderKodeID }) {
            return existing
        }
        var contact = Contact(
            id: payload.senderKodeID,
            displayName: "",
            statusText: "",
            agreementPub: payload.senderAgreementPub,
            signingPub: payload.senderSigningPub,
            verified: false,
            blockedUnknown: false,
            isDemo: false,
            isInitiator: false
        )
        contact.friendship = "pendingIn"
        contact.chatHidden = true
        contacts.append(contact)
        _ = session(for: contact, initiator: false)
        return contact
    }
}
