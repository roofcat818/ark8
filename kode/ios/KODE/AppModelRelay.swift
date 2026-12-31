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
    @discardableResult
    func relayDidReceive(mailbox: String, id: String, blob: Data) -> Bool {
        if FailedEnvelope.shouldSkip(id: id, failedIDs: failedEnvelopeIDs) {
            relay.rememberFailed(id)
            return true
        }
        if isKnownSocialMailbox(mailbox) {
            if ingestGroupBlob(mailbox: mailbox, blob: blob) || ingestAlanRoomBlob(mailbox: mailbox, blob: blob) || ingestAlanMembership(mailbox: mailbox, blob: blob) {
                flushPersist()
                return true
            }
            return noteDecryptFailure(id, mailbox: mailbox)
        }
        if ingestGroupBlob(mailbox: mailbox, blob: blob) {
            flushPersist()
            return true
        }
        if ingestAlanRoomBlob(mailbox: mailbox, blob: blob) {
            flushPersist()
            return true
        }
        var sawContact = false
        for contact in contacts where !contact.blocked {
            sawContact = true
            var state = sessions[contact.id] ?? session(for: contact, initiator: contact.isInitiator)
            if let payload = try? SealedSender.open(blob: blob, state: &state) {
                sessions[contact.id] = state
                if let mid = payload.messageID, messages.contains(where: { $0.id == mid }) {
                    notePeerTraffic(contact.id)
                    noteFriendshipHealed(contact.id, decrypted: true)
                    flushPersist()
                    return true
                }
                ingest(payload, from: contact, envelopeID: id)
                notePeerTraffic(contact.id)
                noteFriendshipHealed(contact.id, decrypted: true)
                if !Self.isEphemeral(payload) {
                    flushPersist()
                }
                return true
            }
        }
        if receiveFriendIntro(blob) {
            flushPersist()
            retryUnknownInbound()
            return true
        }
        switch FriendshipRepair.incoming(decrypted: false, knownContact: sawContact, openedIntro: false) {
        case .retryAfterIntro:
            stashUnknownInbound(mailbox: mailbox, id: id, blob: blob)
            noteRepairNeeded(mailbox: mailbox)
            return true
        case .deliver, .pendingRequest, .drop:
            break
        }
        return noteDecryptFailure(id, mailbox: mailbox)
    }

    private func stashUnknownInbound(mailbox: String, id: String, blob: Data) {
        guard !unknownInbound.contains(where: { $0.id == id }) else { return }
        unknownInbound.append((mailbox, id, blob))
        if unknownInbound.count > 24 {
            unknownInbound.removeFirst(unknownInbound.count - 24)
        }
    }

    private func retryUnknownInbound() {
        let pending = unknownInbound
        unknownInbound.removeAll()
        for item in pending {
            if FailedEnvelope.shouldSkip(id: item.id, failedIDs: failedEnvelopeIDs) { continue }
            let opened = retryStashed(item)
            if !opened {
                _ = noteDecryptFailure(item.id, mailbox: item.mailbox)
            }
        }
    }

    private func retryStashed(_ item: (mailbox: String, id: String, blob: Data)) -> Bool {
        for contact in contacts where !contact.blocked {
            var state = sessions[contact.id] ?? session(for: contact, initiator: contact.isInitiator)
            if let payload = try? SealedSender.open(blob: item.blob, state: &state) {
                sessions[contact.id] = state
                ingest(payload, from: contact)
                notePeerTraffic(contact.id)
                noteFriendshipHealed(contact.id, decrypted: true)
                flushPersist()
                return true
            }
        }
        return receiveFriendIntro(item.blob)
    }

    private func noteRepairNeeded(mailbox: String) {
        beginSilentFriendshipHeal(contactID: nil, mailbox: mailbox)
    }

    private func isKnownSocialMailbox(_ mailbox: String) -> Bool {
        let key = mailbox.lowercased()
        if groups.contains(where: { $0.mailbox.lowercased() == key }) { return true }
        for alan in alanlar {
            if alanMembershipMailbox(alan).lowercased() == key { return true }
            for room in alan.rooms where alanRoomMailbox(alan: alan, roomID: room.id).lowercased() == key {
                return true
            }
        }
        return false
    }

    private func noteDecryptFailure(_ id: String, mailbox: String, contactID: String? = nil) -> Bool {
        FailedEnvelope.remember(id, in: &failedEnvelopeIDs, order: &failedEnvelopeOrder)
        persistFailedEnvelopeIDs()
        relay.rememberFailed(id)
        let resolved = contactID ?? peerID(forMailbox: mailbox)
        beginSilentFriendshipHeal(contactID: resolved, mailbox: mailbox)
        return FailedEnvelope.shouldAcknowledge(decryptFailed: true)
    }

    func peerID(forMailbox mailbox: String) -> String? {
        let key = mailbox.lowercased()
        return contacts.first(where: { $0.resolvedInbox.lowercased() == key })?.id
    }

    func loadFailedEnvelopeIDs() {
        let stored = UserDefaults.standard.stringArray(forKey: FailedEnvelope.storageKey) ?? []
        failedEnvelopeOrder = stored.map(FailedEnvelope.normalized).filter { !$0.isEmpty }
        failedEnvelopeIDs = Set(failedEnvelopeOrder)
        for id in failedEnvelopeOrder { relay.rememberFailed(id) }
    }

    private func persistFailedEnvelopeIDs() {
        UserDefaults.standard.set(failedEnvelopeOrder, forKey: FailedEnvelope.storageKey)
    }

    func dismissDecryptNotice() {
        decryptNotice = nil
    }

    func relayDidChange(connected: Bool) {
        let was = relayConnected
        relayConnected = connected
        if connected {
            relayGaveUp = false
            relayBannerTask?.cancel()
            relayBannerTask = nil
            showsRelayBanner = false
        } else {
            relayBannerTask?.cancel()
            relayBannerTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                guard let self, !Task.isCancelled, !self.relayConnected else { return }
                self.relayGaveUp = true
                self.showsRelayBanner = true
            }
        }
        if connected && !was {
            watchOwnInbox()
            flushOutbox()
            retryFailedSends()
            retryPendingInvites()
            syncCirclesFromServer()
            registerVoIPTokenIfNeeded()
            registerAPNsTokenIfNeeded()
        }
    }

    func relayDidCircle(event: String, id: String, kind: String, member: String?) {
        if event == "group_deleted" || (event == "alan_deleted" && kind == "alan") || event == "alan_deleted" {
            if kind == "group", let group = groups.first(where: { $0.id == id }) {
                leaveGroup(group, force: true)
                toast = "Bu grup silindi"
            }
            if kind == "alan", let alan = alanlar.first(where: { $0.id == id }) {
                leaveAlan(alan, force: true)
                toast = "Bu Alan silindi"
            }
            return
        }
        if event == "member_removed", let member {
            dropCircleMember(kind: kind, id: id, identity: member)
        }
        if kind == "alan" { syncAlanKodi() }
    }

    func transmit(
        kind: PayloadKind,
        body: Data,
        to contact: Contact,
        replyTo: String?,
        messageID: String?,
        mailboxOverride: String? = nil,
        ephemeral: Bool = false,
        pushKindOverride: PushNotificationKind? = nil,
        suppressPush: Bool = false,
        pushEventIDOverride: String? = nil
    ) {
        let payload = InnerPayload(
            kind: kind,
            senderKodeID: kodeID,
            senderAgreementPub: identity.publicIdentity.agreement,
            senderSigningPub: identity.publicIdentity.signing,
            body: body,
            replyTo: replyTo,
            messageID: messageID
        )
        if friendRepairIDs.contains(contact.id) {
            sendFriendIntroIfNeeded(to: contact)
        }
        let mailbox = (mailboxOverride ?? contact.resolvedInbox).lowercased()
        let contactID = contact.id
        let demo = settings.demoMode
        let started = Date()
        let previous = cryptoTail
        cryptoTail = Task { @MainActor in
            await previous?.value
            let initiator = PairwiseRole.isInitiator(localID: self.kodeID, remoteID: contact.id)
            guard var working = self.sessions[contactID] ?? Optional(self.session(for: contact, initiator: initiator)) else { return }
            let packet: SealedPacket? = await withCheckedContinuation { continuation in
                self.cryptoQueue.async {
                    let sealed = try? SealedSender.seal(payload: payload, state: &working, mailboxHex: mailbox)
                    continuation.resume(returning: sealed)
                }
            }
            self.sessions[contactID] = working
            if let packet {
                if demo {
                    self.markStatus(messageID, .sent)
                } else {
                    if ephemeral {
                        self.relay.put(mailbox: packet.mailboxHex, id: packet.envelopeID, blob: packet.blob, ephemeral: true)
                    } else {
                        self.enqueueOutbox(messageID: messageID, mailbox: packet.mailboxHex, envelopeID: packet.envelopeID, blob: packet.blob, soft: Self.isSoftPayload(kind))
                        self.flushPersist()
                        let resolvedPushKind = pushKindOverride ?? PushNotificationRules.kind(for: kind, suppress: suppressPush)
                        if !suppressPush, let resolvedPushKind, let toIdentity = self.relayIdentity(for: contact.signingPub) {
                            let eventId = pushEventIDOverride ?? messageID ?? packet.envelopeID
                            let preview = self.sealedPushPreview(
                                threadID: contactID,
                                senderName: self.profile.displayName.isEmpty ? self.kodeID : self.profile.displayName,
                                text: String(data: payload.body, encoding: .utf8) ?? "Yeni mesaj",
                                target: "dm"
                            )
                            let conversation = self.conversationID(for: contactID)
                            Task {
                                await self.relay.sendPushNotify(
                                    to: [toIdentity],
                                    kind: resolvedPushKind.rawValue,
                                    eventId: eventId,
                                    threadId: contactID,
                                    previewCipher: preview,
                                    conversation: conversation,
                                    targetType: "dm",
                                    contactID: contactID
                                )
                            }
                        }
                    }
                }
            } else {
                self.markStatus(messageID, .failed)
            }
            DeliveryMetrics.mark("crypto-seal", startedAt: started, detail: kind.rawValue)
        }
    }

    private static func isSoftPayload(_ kind: PayloadKind) -> Bool {
        switch kind {
        case .receipt, .profile, .voiceListened, .dummy, .screenshotAlert, .intro:
            return true
        default:
            return false
        }
    }

    private func enqueueOutbox(messageID: String?, mailbox: String, envelopeID: String, blob: Data, soft: Bool = false) {
        outbox.append(OutboxItem(messageID: messageID, mailbox: mailbox, envelopeID: envelopeID, blob: blob, attempts: 0, soft: soft))
        markStatus(messageID, .sending)
        flushOutbox()
    }

    func flushOutbox() {
        guard !outbox.isEmpty else { return }
        let now = Date()
        let pending = outbox.filter { (outboxRetryAfter[$0.envelopeID] ?? .distantPast) <= now }
        guard !pending.isEmpty else { return }
        let due = Set(pending.map(\.envelopeID))
        outbox.removeAll { due.contains($0.envelopeID) }
        for var item in pending {
            outboxRetryAfter.removeValue(forKey: item.envelopeID)
            if let id = item.messageID, let message = messages.first(where: { $0.id == id }),
               message.status == .delivered || message.status == .read {
                continue
            }
            item.attempts += 1
            let attempt = item.attempts
            relay.put(mailbox: item.mailbox, id: item.envelopeID, blob: item.blob, soft: item.soft) { [weak self] ok in
                guard let self else { return }
                if ok {
                    self.markStatus(item.messageID, .sent)
                    self.scheduleRepairCheck(messageID: item.messageID)
                } else if OutboxRetry.shouldRetry(attempt: attempt) || (item.messageID != nil && attempt < 12) {
                    self.outbox.append(item)
                    let delay = attempt < OutboxRetry.maxAttempts
                        ? OutboxRetry.delaySeconds(afterAttempt: attempt) * 2
                        : min(30, Double(attempt) * 2.5)
                    self.outboxRetryAfter[item.envelopeID] = Date().addingTimeInterval(delay)
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.05) {
                        self.flushOutbox()
                    }
                } else {
                    if let id = item.messageID { self.failedOutbox[id] = item }
                    self.markStatus(item.messageID, .failed)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                        self?.retryFailedSends()
                    }
                }
            }
        }
    }

    func retryFailedSends() {
        let failed = messages.filter { $0.outgoing && $0.status == .failed }
        for message in failed {
            retryFailed(message)
        }
    }

    func retryFailed(_ message: ChatMessage) {
        if message.status == .failed, message.contactID.hasPrefix("g:") || message.contactID.hasPrefix("a:") {
            markStatus(message.id, .sending)
            if var item = failedOutbox.removeValue(forKey: message.id) {
                item.attempts = 0
                outbox.append(item)
                flushOutbox()
                return
            }
            if message.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == message.contactID }) {
                sendThreadPayload(threadID: message.contactID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: message.text, replyTo: message.replyTo, kind: "text", groupID: group.id, storeLocal: false)
            } else if let ids = CallChrome.alanRoomIDs(from: message.contactID),
                      let alan = alanlar.first(where: { $0.id == ids.alanID }) {
                let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
                let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
                sendThreadPayload(threadID: message.contactID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: message.text, replyTo: message.replyTo, kind: "text", alanID: alan.id, roomID: ids.roomID, storeLocal: false)
            }
            markStatus(message.id, .sent)
            return
        }
        guard message.status == .failed, let contact = contacts.first(where: { $0.id == message.contactID }) else { return }
        if message.kind != .invite, var item = failedOutbox.removeValue(forKey: message.id) {
            // Aynı zarfı yeniden yolla; karşı taraf çift mesaj almaz.
            item.attempts = 0
            outbox.append(item)
            markStatus(message.id, .sending)
            flushOutbox()
            return
        }
        if message.kind == .invite {
            retryInviteMessage(message, to: contact)
            return
        }
        markStatus(message.id, .sending)
        let kind: PayloadKind
        let body: Data
        switch message.kind {
        case .voice:
            kind = .voice
            body = message.audioFile.flatMap { vault.readBlob($0) } ?? Data()
        case .nudge:
            kind = .nudge
            body = Data("nudge".utf8)
        case .viewOncePhoto, .viewOnceVideo:
            kind = .viewOnce
            body = message.mediaFile.flatMap { vault.readBlob($0) } ?? Data()
        case .feedVideo:
            kind = .feedVideo
            body = Data((message.payloadJSON ?? "").utf8)
        default:
            kind = .text
            if let json = message.payloadJSON, FeedQuoteWire.unpack(Data(json.utf8)) != nil {
                body = Data(json.utf8)
            } else {
                body = Data(message.text.utf8)
            }
        }
        transmit(kind: kind, body: body, to: contact, replyTo: message.replyTo, messageID: message.id)
    }

    private func scheduleRepairCheck(messageID: String?) {
        guard let messageID else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + FriendshipRepair.ackTimeout) { [weak self] in
            guard let self else { return }
            guard let message = self.messages.first(where: { $0.id == messageID && $0.outgoing }) else { return }
            guard message.status == .sent || message.status == .sending else { return }
            guard let contact = self.contacts.first(where: { $0.id == message.contactID }) else { return }
            guard FriendshipRepair.senderNeedsRepair(friendship: contact.friendship, oldestUnackedSend: message.createdAt) else { return }
            guard !self.messagingWorks(with: contact.id) else { return }
            self.friendRepairIDs.insert(contact.id)
            self.sendFriendIntroIfNeeded(to: contact)
            self.scheduleHealBanner(
                senderKey: FailedEnvelope.senderKey(contactID: contact.id, mailbox: contact.resolvedInbox),
                contactIDs: [contact.id]
            )
        }
    }

    func markStatus(_ messageID: String?, _ status: DeliveryStatus) {
        guard let messageID, let idx = messages.firstIndex(where: { $0.id == messageID }) else { return }
        let current = messages[idx].status
        let next = DeliveryStatus(rawValue: DeliveryStatusRules.next(current: current.rawValue, proposed: status.rawValue)) ?? status
        guard next != current else { return }
        messages[idx].status = next
        persist()
    }

    func receiveDemo(kind: PayloadKind, body: Data, from contact: Contact) {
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

    private static func deterministicIncomingID(contactID: String, kind: PayloadKind, body: Data) -> String {
        var hasher = SHA256()
        hasher.update(data: Data(contactID.utf8))
        hasher.update(data: Data(kind.rawValue.utf8))
        hasher.update(data: body)
        return "det-" + hasher.finalize().prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    func ingest(_ payload: InnerPayload, from contact: Contact, envelopeID: String? = nil) {
        if payload.kind == .dummy { return }
        if contacts.first(where: { $0.id == contact.id })?.blocked == true { return }
        notePeerReachable(contact.id)
        let now = Date()
        var kind: MessageKind = .text
        var text = String(data: payload.body, encoding: .utf8) ?? ""
        if payload.kind == .text, let control = MessageControl.decode(payload.body) {
            applyControl(control, contactID: contact.id)
            return
        }
        if payload.kind == .text, text.hasPrefix("kode-delete:") {
            let id = String(text.dropFirst("kode-delete:".count))
            tombstone(id, contactID: contact.id)
            return
        }
        if payload.kind == .text,
           let json = try? JSONSerialization.jsonObject(with: payload.body) as? [String: String],
           let id = json["id"], let edited = json["text"],
           let idx = messages.firstIndex(where: { $0.id == id && $0.contactID == contact.id }) {
            messages[idx].text = edited
            messages[idx].payloadJSON = "{\"edited\":true}"
            persist()
            return
        }
        if payload.kind == .text, let envelope = LinkPreviewWire.unpack(payload.body) {
            text = envelope.text
        }
        if payload.kind == .text, let quote = FeedQuoteWire.unpack(payload.body) {
            text = quote.body
            if quote.spark {
                playSparkCollect(messageID: payload.messageID ?? quote.postID, credit: true)
            }
        }
        var audio: String?
        var media: String?
        var duration: TimeInterval = 0
        var waveform: [Float] = []
        if handleSocialPayload(payload, from: contact) { return }
        switch payload.kind {
        case .voice:
            kind = .voice
            text = "Sesli not"
            audio = vault.writeBlob(payload.body, name: "voice-\(UUID().uuidString).m4a")
            duration = HapticsAudio.duration(of: payload.body)
            waveform = VoiceNoteFormat.fallbackBars(seed: audio ?? payload.senderKodeID)
        case .nudge:
            kind = .nudge
            text = "Lightning gönderdi"
        case .viewOnce:
            if let wire = try? JSONDecoder().decode(ViewOncePhotoWire.self, from: payload.body) {
                Task { await self.ingestViewOncePhoto(wire, from: contact, messageID: payload.messageID) }
                return
            }
            kind = .viewOncePhoto
            text = ViewOncePhoto.bubbleLabel
            media = vault.writeBlob(payload.body, name: "once-\(UUID().uuidString).jpg")
        case .screenshotAlert:
            kind = .system
            text = "Ekran görüntüsü alındı"
        case .typing:
            applyTyping(payload.body, from: contact)
            return
        case .reaction:
            if let signal = try? JSONDecoder().decode(ReactionSignal.self, from: payload.body) {
                let idx = messages.firstIndex(where: { $0.id == signal.messageID && $0.contactID == contact.id })
                    ?? messages.firstIndex(where: { $0.id == signal.messageID })
                if let idx {
                    messages[idx].reaction = signal.emoji
                    persist()
                }
            }
            return
        case .viewOnceOpened:
            let id = String(data: payload.body, encoding: .utf8) ?? payload.messageID ?? ""
            if let idx = messages.firstIndex(where: { $0.id == id && $0.contactID == contact.id && $0.outgoing }) {
                markViewOnceDestroyed(at: idx)
            }
            return
        case .videoNote:
            guard let wire = VideoNoteWire.decode(payload.body) else { return }
            kind = wire.viewOnce ? .viewOnceVideo : .videoNote
            text = wire.viewOnce ? "Tek izlenmelik video" : "Video not"
            media = vault.writeBlob(wire.mp4, name: "video-\(UUID().uuidString).mp4")
            duration = wire.duration
        case .feedVideo:
            guard let card = try? JSONDecoder().decode(FeedVideoCard.self, from: payload.body) else { return }
            kind = .feedVideo
            text = card.title
            let incomingFeedID = payload.messageID ?? envelopeID ?? Self.deterministicIncomingID(contactID: contact.id, kind: payload.kind, body: payload.body)
            if messages.contains(where: { $0.id == incomingFeedID }) { return }
            transmit(kind: .receipt, body: Data(incomingFeedID.utf8), to: contact, replyTo: nil, messageID: nil)
            messages.append(
                ChatMessage(
                    id: incomingFeedID,
                    contactID: contact.id,
                    kind: .feedVideo,
                    text: card.title,
                    audioFile: nil,
                    mediaFile: nil,
                    outgoing: false,
                    createdAt: now,
                    expiresAt: ConversationRetentionPolicy.persistentChatExpiry(),
                    status: .delivered,
                    replyTo: payload.replyTo,
                    reaction: payload.reaction,
                    listened: true,
                    collapsed: false,
                    payloadJSON: String(data: payload.body, encoding: .utf8)
                )
            )
            presentIncoming(from: contact, preview: card.title)
            postDecryptedDMNotification(from: contact, messageID: incomingFeedID, preview: card.title, isMention: false)
            return
        case .receipt:
            if let control = MessageControl.decode(payload.body), (control.op == "pin" || control.op == "unpin") {
                applyIncomingPin(conversationID: contact.id, messageID: control.id, pinned: control.op == "pin")
                return
            }
            if let control = MessageControl.decode(payload.body), control.op == "read" {
                if PrivacyShare.canSeePeer(localEnabled: settings.readReceipts),
                   let idx = messages.firstIndex(where: { $0.id == control.id && $0.outgoing }) {
                    messages[idx].status = .read
                    failedOutbox.removeValue(forKey: control.id)
                    persist()
                }
                return
            }
            if let id = String(data: payload.body, encoding: .utf8),
               let idx = messages.firstIndex(where: { $0.id == id && $0.outgoing }) {
                if messages[idx].status != .read { messages[idx].status = .delivered }
                failedOutbox.removeValue(forKey: id)
                persist()
                notePeerTraffic(contact.id)
                noteFriendshipHealed(contact.id, decrypted: true)
            }
            return
        case .voiceListened:
            if let id = String(data: payload.body, encoding: .utf8) {
                markSenderTelsizListened(id == "voice" ? (messages.last(where: { $0.contactID == contact.id && $0.outgoing && $0.kind == .voice })?.id ?? id) : id)
            }
            return
        case .callSignal:
            handleCallSignal(payload.body, from: contact)
            return
        case .friendRequest:
            if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                if let username = String(data: payload.body, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !username.isEmpty {
                    contacts[idx].username = username
                }
                if contacts[idx].friendship != "friends" {
                    contacts[idx].friendship = "pendingIn"
                    contacts[idx].chatHidden = true
                } else {
                    contacts[idx].chatHidden = false
                }
            }
            feedActivity.insert(FeedActivityItem(
                id: "friend-\(contact.id)",
                postID: contact.id,
                kind: "friend",
                actorID: contact.id,
                actorName: contact.shownName,
                text: "Arkadaşlık isteği",
                createdAt: Date(),
                read: false
            ), at: 0)
            persist()
            return
        case .friendAccept:
            if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                contacts[idx].friendship = "friends"
                contacts[idx].chatHidden = false
                noteFriendshipHealed(contact.id, decrypted: true)
                persist()
            }
            if FriendshipRepair.canShowAccepted(persistedFriendship: contacts.first(where: { $0.id == contact.id })?.friendship) {
                toast = "\(contact.shownName) isteği kabul etti"
            }
            broadcastProfile()
            return
        case .intro:
            applyProfileCard(nil, from: contact)
            return
        case .profile:
            if let shared = try? JSONDecoder().decode(SharedProfile.self, from: payload.body) {
                applySharedProfile(shared, from: contact)
            } else if let card = try? JSONDecoder().decode(ProfileCard.self, from: payload.body) {
                applyProfileCard(card, from: contact)
            }
            return
        case .accountDestroyed:
            removeDestroyedContact(contact)
            return
        default:
            break
        }
        if let live = contacts.first(where: { $0.id == contact.id }), !live.blocked, live.friendship == "friends" || live.friendship.isEmpty {
            unhideChat(for: contact.id)
        }
        let incomingID = payload.messageID ?? envelopeID ?? Self.deterministicIncomingID(contactID: contact.id, kind: payload.kind, body: payload.body)
        if messages.contains(where: { $0.id == incomingID }) {
            if payload.messageID != nil {
                transmit(kind: .receipt, body: Data(incomingID.utf8), to: contact, replyTo: nil, messageID: nil)
            }
            return
        }
        transmit(kind: .receipt, body: Data(incomingID.utf8), to: contact, replyTo: nil, messageID: nil)
        messages.append(hydrateMediaMessage(
            ChatMessage(
                id: incomingID,
                contactID: contact.id,
                kind: kind,
                text: text,
                audioFile: audio,
                mediaFile: media,
                outgoing: false,
                createdAt: now,
                expiresAt: ConversationRetentionPolicy.persistentChatExpiry(),
                status: .delivered,
                replyTo: payload.replyTo,
                reaction: payload.reaction,
                listened: false,
                collapsed: false,
                duration: duration,
                waveform: waveform,
                payloadJSON: payload.kind == .text ? String(data: payload.body, encoding: .utf8) : nil
            )
        ))
        if kind == .nudge {
            handleIncomingNudge(from: contact)
        } else {
            if kind == .voice, activeChatID == contact.id, let incoming = messages.last, incoming.kind == .voice {
                playVoice(incoming)
            }
            let stickerPreview = KODEStickerWire.previewText(for: text)
            if stickerPreview != nil, !isChatMuted(contact.id) {
                haptics.playMistikEffectSound()
            }
            let mentioned = MentionParse.mentioned(text: text, myName: profile.displayName)
            let isStorySpark = payload.kind == .text && FeedQuoteWire.unpack(payload.body)?.spark == true
            let shownText = isStorySpark ? "Spark gönderdi ✨" : (kind == .nudge ? "Lightning gönderdi ⚡" : (stickerPreview ?? text))
            let notifPreview = kind == .voice ? "🎤 Ses İzi mesajı" : shownText
            if mentioned || !isChatMuted(contact.id) {
                presentIncoming(from: contact, preview: shownText)
            }
            if !isStorySpark {
                postDecryptedDMNotification(from: contact, messageID: incomingID, preview: notifPreview, isMention: mentioned)
            }
        }
    }

    func presentIncoming(from contact: Contact, preview: String) {
        guard activeChatID != contact.id else { return }
        if let active = activeChatID, active.hasPrefix("g:") || active.hasPrefix("a:") {
            let inGroup = groups.contains { "g:\($0.id)" == active && $0.members.contains(where: { $0.id == contact.id }) }
            let inAlan = alanlar.contains { alan in
                active.hasPrefix("a:\(alan.id):") && alan.members.contains(where: { $0.id == contact.id })
            }
            if inGroup || inAlan { return }
        }
        incomingBanner = IncomingBanner(
            contactID: contact.id,
            name: contact.shownName,
            preview: settings.hideNotificationPreview ? "Yeni mesaj" : preview
        )
        haptics.softTick()
        haptics.playEffectSound("fx-notify")
        let shown = contact.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.incomingBanner?.contactID == shown else { return }
            self.incomingBanner = nil
        }
    }

    private static func isEphemeral(_ payload: InnerPayload) -> Bool {
        if payload.kind == .typing || payload.kind == .dummy { return true }
        guard payload.kind == .callSignal,
              let json = try? JSONSerialization.jsonObject(with: payload.body) as? [String: String],
              let type = json["type"] else { return payload.kind == .callSignal }
        return type == "audio" || type == "ring" || type == "answer"
    }

    func openIncomingBanner() {
        guard let banner = incomingBanner else { return }
        incomingBanner = nil
        showFeedActivity = false
        if let groupID = CallChrome.groupID(from: banner.contactID) {
            selectedTab = 0
            pendingOpenChatID = nil
            pendingOpenGroupID = groupID
        } else if let room = CallChrome.alanRoomIDs(from: banner.contactID) {
            selectedTab = 3
            pendingOpenAlanID = room.alanID
            pendingOpenRoomID = room.roomID
        } else if banner.contactID.hasPrefix("a:") {
            selectedTab = 3
            pendingOpenAlanID = String(banner.contactID.dropFirst(2))
        } else {
            selectedTab = 0
            pendingOpenGroupID = nil
            if contacts.contains(where: { $0.id == banner.contactID }) {
                activeChatID = banner.contactID
                pendingOpenChatID = banner.contactID
            } else {
                pendingOpenChatID = nil
            }
        }
    }
}
