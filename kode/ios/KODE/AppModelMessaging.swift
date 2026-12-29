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
    func sendFeedVideo(_ card: FeedVideoCard, to contact: Contact) {
        guard let data = try? JSONEncoder().encode(card), let json = String(data: data, encoding: .utf8) else { return }
        let now = Date()
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: .feedVideo,
            text: card.title,
            audioFile: nil,
            mediaFile: nil,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: nil,
            reaction: nil,
            listened: true,
            collapsed: false,
            payloadJSON: json
        )
        messages.append(message)
        persist()
        transmit(kind: .feedVideo, body: data, to: contact, replyTo: nil, messageID: message.id)
    }

    func togglePinnedThreadMessage(_ messageID: String, threadID: String) {
        var pins = pinnedThreadMessages[threadID] ?? []
        if let idx = pins.firstIndex(of: messageID) {
            pins.remove(at: idx)
        } else {
            pins.insert(messageID, at: 0)
        }
        pinnedThreadMessages[threadID] = pins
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
        messages.filter { $0.contactID == contactID && keepsMessage($0) }.sorted { $0.createdAt < $1.createdAt }
    }

    func keepsMessage(_ message: ChatMessage, now: Date = Date()) -> Bool {
        keptMessageIDs.contains(message.id) || !message.isExpired(now: now)
    }

    func keepMessage(_ message: ChatMessage) {
        keptMessageIDs.insert(message.id)
        UserDefaults.standard.set(Array(keptMessageIDs), forKey: "kode.keptMessages")
        toast = "Silinmeyecek"
    }

    func markStorySeen(_ id: String) {
        seenStoryIDs.insert(id)
        UserDefaults.standard.set(Array(seenStoryIDs), forKey: "kode.seenStories")
    }

    func sendGIF(_ gif: GIFItem, to contact: Contact) {
        let url = gif.sendURL
        guard !url.isEmpty else { return }
        sendText(url, to: contact, replyTo: nil)
    }

    func fetchGIFs(query: String) async -> [GIFItem] {
        let path = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "/v1/gifs" : "/v1/gifs"
        let queryItems = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [:] : ["q": query]
        guard let json = await relayGet(path: path, query: queryItems),
              let raw = json["items"],
              let data = try? JSONSerialization.data(withJSONObject: raw) else { return [] }
        return (try? JSONDecoder().decode([GIFItem].self, from: data)) ?? []
    }

    func attachLinkPreview(url: String, text: String, contact: Contact, replyTo: String?) async {
        let card = await LinkPreviewFetcher.fetch(urlString: url) ?? LinkPreviewWire.Card(url: url, title: url)
        let payload = LinkPreviewWire.pack(text: text, preview: card)
        await MainActor.run {
            guard let payloadJSON = payload.flatMap({ String(data: $0, encoding: .utf8) }) else { return }
            if let idx = self.messages.lastIndex(where: { $0.contactID == contact.id && $0.outgoing && $0.text == text.trimmingCharacters(in: .whitespacesAndNewlines) }) {
                self.messages[idx].payloadJSON = payloadJSON
                self.persist()
            }
        }
    }

    func saveDraft(_ text: String, threadID: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            chatDrafts.removeValue(forKey: threadID)
        } else {
            chatDrafts[threadID] = text
        }
        UserDefaults.standard.set(chatDrafts, forKey: "kode.drafts")
    }

    func forward(_ message: ChatMessage, to contact: Contact) {
        let text = message.kind == .text ? message.text : message.text
        sendText(text, to: contact, replyTo: nil)
        haptics.softTick()
    }

    func markVerified(_ contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].verified = true
        contacts[idx].keyChanged = false
        persist()
    }

    static func turkishPossessive(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = trimmed.lowercased().last else { return "Kişinin" }
        let vowels = Array("aeıioöuü")
        let suffix: String
        switch last {
        case "a", "ı": suffix = "nın"
        case "e", "i": suffix = "nin"
        case "o", "u": suffix = "nun"
        case "ö", "ü": suffix = "nün"
        default:
            let lastVowel = trimmed.lowercased().reversed().first(where: { vowels.contains($0) }) ?? "a"
            switch lastVowel {
            case "a", "ı": suffix = "ın"
            case "e", "i": suffix = "in"
            case "o", "u": suffix = "un"
            default: suffix = "ün"
            }
        }
        return "\(trimmed)'\(suffix)"
    }

    func noteIdentityKeyChange(_ contact: Contact) {
        let now = Date()
        let name = contact.shownName
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: .system,
                text: "\(Self.turkishPossessive(name)) güvenlik anahtarı değişti",
                audioFile: nil,
                mediaFile: nil,
                outgoing: false,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            )
        )
    }

    func loadMedia(_ card: (id: String, key: Data, name: String)) async -> Data? {
        guard let sealed = await relay.getFeed(id: card.id) else { return nil }
        return try? GroupCrypto.open(sealed, groupKey: card.key)
    }

    func sendSparkSticker(_ sticker: SparkSticker, to contact: Contact, replyTo: String? = nil) {
        guard KODEStickerWire.canSend(pack: sticker.packID, ownedItems: ownedSparkItems) else {
            toast = "Bu çıkartmalar \(sticker.character.displayName) paketiyle açılır"
            showSpark = true
            return
        }
        if !isChatMuted(contact.id) {
            haptics.playSparkCharacterEffectSound(sticker.character)
        }
        sendTextPlain(KODEStickerWire.encode(sticker), to: contact, replyTo: replyTo)
    }

    func sendMistikSticker(_ sticker: MistikSticker, to contact: Contact, replyTo: String? = nil) {
        guard KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: ownedSparkItems) else {
            toast = "Bu çıkartmalar Sparkle Mıstık paketiyle açılır"
            showSpark = true
            return
        }
        if !isChatMuted(contact.id) {
            haptics.playMistikEffectSound()
        }
        sendTextPlain(KODEStickerWire.encode(sticker), to: contact, replyTo: replyTo)
    }

    func sendText(_ text: String, to contact: Contact, replyTo: String?) {
        destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
        if let quote = pendingFeedQuote, pendingOpenChatID == contact.id || activeChatID == contact.id {
            sendFeedQuote(text, quote: quote, to: contact)
            pendingFeedQuote = nil
            return
        }
        sendTextPlain(text, to: contact, replyTo: replyTo)
        if settings.linkPreviews, let url = LinkPreviewDraft.firstURL(in: text), !text.contains("\n\n") {
            Task { await self.attachLinkPreview(url: url, text: text, contact: contact, replyTo: replyTo) }
        }
    }

    func sendTextPlain(_ text: String, to contact: Contact, replyTo: String?, payloadJSON: String? = nil, suppressPush: Bool = false) {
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
            collapsed: false,
            payloadJSON: payloadJSON
        )
        messages.append(message)
        persist()
        noteUserActivity()
        haptics.softTick()
        let sendStarted = Date()
        let body = payloadJSON.flatMap { Data($0.utf8) } ?? Data(trimmed.utf8)
        transmit(kind: .text, body: body, to: contact, replyTo: replyTo, messageID: message.id, suppressPush: suppressPush)
        DeliveryMetrics.mark("ui-send-text", startedAt: sendStarted, detail: relay.transportName)
        sendActivity(.idle, to: contact)
        if contact.isDemo {
            typingContactID = contact.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self.typingContactID = nil
                self.receiveDemo(kind: .text, body: Data("Demo yankı: \(trimmed)".utf8), from: contact)
            }
        }
    }

    func sendVoice(_ data: Data, to contact: Contact, duration: TimeInterval = 0, waveform: [Float] = [], replyTo: String? = nil) {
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
            replyTo: replyTo,
            reaction: nil,
            listened: false,
            collapsed: false,
            duration: resolvedDuration,
            waveform: waveform.isEmpty ? VoiceNoteFormat.fallbackBars(seed: name) : waveform
        )
        messages.append(message)
        persist()
        transmit(kind: .voice, body: data, to: contact, replyTo: replyTo, messageID: message.id)
        sendActivity(.idle, to: contact)
        if contact.isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.receiveDemo(kind: .voice, body: data, from: contact)
            }
        }
    }

    func nudgeDecision(for chatID: String, now: Date = Date()) -> NudgePolicy.Decision {
        NudgePolicy.evaluate(sentAt: nudgeSentAt[chatID] ?? [], now: now)
    }

    func isNudgeMuted(_ chatID: String) -> Bool {
        nudgeMutedChatIDs.contains(chatID)
    }

    func setNudgeMuted(_ chatID: String, muted: Bool) {
        if muted {
            nudgeMutedChatIDs.insert(chatID)
        } else {
            nudgeMutedChatIDs.remove(chatID)
        }
        UserDefaults.standard.set(Array(nudgeMutedChatIDs), forKey: "kode.nudgeMutes")
        syncPushPreferencesIfNeeded()
    }

    func sendNudge(to contact: Contact) {
        guard settings.nudgeEnabled else { return }
        let decision = nudgeDecision(for: contact.id)
        guard decision.allowed else {
            toast = "Lightning \(NudgePolicy.countdownLabel(decision.retryAfter)) sn sonra"
            return
        }
        let now = Date()
        nudgeSentAt[contact.id, default: []].append(now)
        lastNudgeAt[contact.id] = now
        noteUserActivity()
        nudgeBurst = nil
        emojiFX = nil
        if let senderChar = activeSparkCharacter {
            playClassicNudge(spark: true, mistik: senderChar == .mistik, character: senderChar, from: contact)
        } else {
            playClassicNudge(spark: false, mistik: false)
        }
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: .nudge,
                text: "Lightning gönderdin",
                audioFile: nil,
                mediaFile: nil,
                outgoing: true,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .sending,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            )
        )
        if let id = messages.last?.id {
            transmit(kind: .nudge, body: Data("nudge".utf8), to: contact, replyTo: nil, messageID: id)
        }
        persist()
        if contact.isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self.receiveDemo(kind: .nudge, body: Data("nudge".utf8), from: contact)
            }
        }
    }

    func sendVideoNote(_ mp4: Data, duration: TimeInterval, viewOnce: Bool, to contact: Contact, replyTo: String? = nil) {
        guard mp4.count <= 900_000 else {
            toast = "Video not çok büyük"
            return
        }
        let wire = VideoNoteWire(viewOnce: viewOnce, duration: min(10, duration), mp4: mp4)
        let body = wire.encode()
        let now = Date()
        let name = vault.writeBlob(mp4, name: "video-\(UUID().uuidString).mp4")
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: viewOnce ? .viewOnceVideo : .videoNote,
            text: viewOnce ? "Tek izlenmelik video" : "Video not",
            audioFile: nil,
            mediaFile: name,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: replyTo,
            reaction: nil,
            listened: false,
            collapsed: false,
            duration: wire.duration
        )
        messages.append(message)
        persist()
        transmit(kind: .videoNote, body: body, to: contact, replyTo: replyTo, messageID: message.id)
        sendActivity(.idle, to: contact)
        if contact.isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.receiveDemo(kind: .videoNote, body: body, from: contact)
            }
        }
    }

    func sendActivity(_ state: TypingState, to contact: Contact) {
        guard settings.typingIndicator else { return }
        guard ActivitySignal.shouldEmit(presence: profile.presence.rawValue, invisible: profile.presence == .invisible) else { return }
        if state != .idle, !ActivitySignal.shouldSend(lastSent: lastActivitySent[contact.id]) { return }
        lastActivitySent[contact.id] = state == .idle ? nil : Date()
        transmit(kind: .typing, body: Data(state.rawValue.utf8), to: contact, replyTo: nil, messageID: nil, ephemeral: true)
    }

    func sendThreadActivity(_ state: TypingState, threadID: String, mailbox: String, key: Data) {
        guard settings.typingIndicator else { return }
        guard ActivitySignal.shouldEmit(presence: profile.presence.rawValue, invisible: profile.presence == .invisible) else { return }
        if state != .idle, !ActivitySignal.shouldSend(lastSent: lastActivitySent[threadID]) { return }
        lastActivitySent[threadID] = state == .idle ? nil : Date()
        let wire = ThreadTypingWire(threadID: threadID, senderID: kodeID, senderName: profile.displayName.isEmpty ? kodeID : profile.displayName, state: state.rawValue)
        guard let plain = try? JSONEncoder().encode(wire),
              let sealed = try? GroupCrypto.seal(plain, groupKey: key) else { return }
        relay.put(
            mailbox: mailbox,
            id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })),
            blob: sealed,
            ephemeral: true
        )
    }

    func typingPreview(for threadID: String) -> String? {
        let names = threadTyping[threadID]?.map(\.name) ?? []
        if threadID.hasPrefix("g:") || threadID.hasPrefix("a:") {
            return ActivitySignal.line(names: names)
        }
        return names.isEmpty ? nil : "yazıyor…"
    }

    func sendViewOnce(imageData: Data, caption: String = "", to contact: Contact) async -> Bool {
        guard let jpeg = MediaSanitizer.feedJPEG(
            from: imageData,
            maxSide: CGFloat(ViewOncePhoto.maxSide),
            maxBytes: 900_000
        ) else {
            toast = "Fotoğraf hazırlanamadı"
            return false
        }
        let mediaKey = GroupCrypto.freshKey()
        guard let sealed = try? GroupCrypto.seal(jpeg, groupKey: mediaKey) else {
            toast = "Fotoğraf şifrelenemedi"
            return false
        }
        let mediaID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let uploaded = await relay.putFeed(id: mediaID, kind: "media", blob: sealed)
        guard uploaded else {
            toast = "Fotoğraf yüklenemedi"
            return false
        }
        let wire = ViewOncePhotoWire(mediaID: mediaID, key: mediaKey, caption: caption.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let body = try? JSONEncoder().encode(wire), ViewOncePhoto.pointerFitsEnvelope(body.count) else {
            toast = "Fotoğraf gönderilemedi"
            return false
        }
        let now = Date()
        let name = vault.writeBlob(jpeg, name: "once-\(UUID().uuidString).jpg")
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: .viewOncePhoto,
            text: ViewOncePhoto.bubbleLabel,
            audioFile: nil,
            mediaFile: name,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: nil,
            reaction: nil,
            listened: false,
            collapsed: false,
            payloadJSON: wire.caption.isEmpty ? nil : wire.caption
        )
        messages.append(message)
        persist()
        transmit(kind: .viewOnce, body: body, to: contact, replyTo: nil, messageID: message.id)
        if contact.isDemo {
            receiveDemo(kind: .viewOnce, body: jpeg, from: contact)
        }
        return true
    }

    func sendThreadViewOnce(imageData: Data, threadID: String) async {
        guard let jpeg = MediaSanitizer.feedJPEG(
            from: imageData,
            maxSide: CGFloat(ViewOncePhoto.maxSide),
            maxBytes: 900_000
        ) else {
            toast = "Fotoğraf hazırlanamadı"
            return
        }
        let mediaKey = GroupCrypto.freshKey()
        guard let sealed = try? GroupCrypto.seal(jpeg, groupKey: mediaKey) else {
            toast = "Fotoğraf şifrelenemedi"
            return
        }
        let mediaID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        guard await relay.putFeed(id: mediaID, kind: "media", blob: sealed) else {
            toast = "Fotoğraf yüklenemedi"
            return
        }
        let wire = ViewOncePhotoWire(mediaID: mediaID, key: mediaKey, caption: "")
        guard let body = try? JSONEncoder().encode(wire),
              let text = String(data: body, encoding: .utf8) else {
            toast = "Fotoğraf gönderilemedi"
            return
        }
        if threadID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == threadID }) {
            sendThreadPayload(threadID: threadID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: text, replyTo: nil, kind: "viewOnce", groupID: group.id)
        } else if let ids = CallChrome.alanRoomIDs(from: threadID), let alan = alanlar.first(where: { $0.id == ids.alanID }) {
            let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
            let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
            sendThreadPayload(threadID: threadID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: text, replyTo: nil, kind: "viewOnce", alanID: alan.id, roomID: ids.roomID)
        } else {
            return
        }
        if let idx = messages.lastIndex(where: { $0.contactID == threadID && $0.outgoing && $0.text == text }) {
            messages[idx].kind = .viewOncePhoto
            messages[idx].text = ViewOncePhoto.bubbleLabel
            messages[idx].mediaFile = vault.writeBlob(jpeg, name: "once-\(UUID().uuidString).jpg")
            persist()
        }
    }

    func markVoiceListened(_ message: ChatMessage) {
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].listened = true
        persist()
    }

    func destructListenedVoiceIfNeeded(contactID: String, replyStarted: Bool) {
        _ = contactID
        _ = replyStarted
    }

    func noteTelsizPlaybackEnded(_ messageID: String) {
        guard let message = messages.first(where: { $0.id == messageID }) else { return }
        guard message.kind == .voice || ChatRenderRules.isVoiceMedia(message.text) else { return }
        telsizPlaybackEndedAt[messageID] = Date()
        telsizReplayAt[messageID] = nil
        if !message.outgoing {
            notifyTelsizListened(message)
            scheduleTelsizDestruct(messageID)
        }
    }

    func cancelTelsizDestruct(_ messageID: String) {
        telsizDestructTasks[messageID]?.cancel()
        telsizDestructTasks[messageID] = nil
        telsizReplayAt[messageID] = Date()
    }

    private func scheduleTelsizDestruct(_ messageID: String) {
        telsizDestructTasks[messageID]?.cancel()
        telsizDestructTasks[messageID] = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(TelsizLifecycle.replayWindow * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard let ended = self.telsizPlaybackEndedAt[messageID] else { return }
            guard TelsizLifecycle.shouldDestructAfterPlayback(
                playbackEndedAt: ended,
                lastReplayAt: self.telsizReplayAt[messageID],
                now: Date()
            ) else { return }
            self.destructTelsiz(messageID)
        }
    }

    private func notifyTelsizListened(_ message: ChatMessage) {
        if message.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == message.contactID }) {
            sendThreadPayload(threadID: message.contactID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: message.id, replyTo: nil, kind: "voiceListened", groupID: group.id, targetID: message.id, storeLocal: false)
        } else if let ids = CallChrome.alanRoomIDs(from: message.contactID), let alan = alanlar.first(where: { $0.id == ids.alanID }) {
            let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
            let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
            sendThreadPayload(threadID: message.contactID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: message.id, replyTo: nil, kind: "voiceListened", alanID: alan.id, roomID: ids.roomID, targetID: message.id, storeLocal: false)
        } else if let contact = contacts.first(where: { $0.id == message.contactID }) {
            transmit(kind: .voiceListened, body: Data(message.id.utf8), to: contact, replyTo: nil, messageID: nil)
        }
    }

    func markSenderTelsizListened(_ messageID: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageID && $0.outgoing }) else { return }
        messages[idx].listened = true
        messages[idx].text = TelsizLifecycle.listenedCopy
        persist()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(TelsizLifecycle.replayWindow * 1_000_000_000))
            self.removeTelsizCopy(messageID)
        }
    }

    private func destructTelsiz(_ messageID: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageID }) else { return }
        collapseVoice(at: idx)
        persist()
    }

    private func removeTelsizCopy(_ messageID: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageID && $0.outgoing }) else { return }
        if let file = messages[idx].audioFile { vault.deleteBlob(file) }
        messages.remove(at: idx)
        persist()
    }

    private func collapseVoice(at idx: Int) {
        if let file = messages[idx].audioFile {
            vault.deleteBlob(file)
        }
        messages[idx].kind = .destructedVoice
        messages[idx].text = TelsizLifecycle.destroyedCopy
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
        guard EmojiSearch.isReaction(emoji) else { return }
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].reaction = emoji
        persist()
        guard let contact = contacts.first(where: { $0.id == message.contactID }) else { return }
        haptics.softTick()
        let signal = ReactionSignal(messageID: message.id, emoji: emoji)
        if let data = try? JSONEncoder().encode(signal) {
            transmit(kind: .reaction, body: data, to: contact, replyTo: nil, messageID: nil)
        }
    }

    func quotedPreview(for message: ChatMessage) -> String? {
        guard let replyTo = message.replyTo,
              let original = messages.first(where: { $0.id == replyTo }) else { return nil }
        return ChatPreview.label(for: original)
    }

    func hydrateMediaMessage(_ message: ChatMessage) -> ChatMessage {
        var copy = message
        guard ChatRenderRules.isVoiceMedia(copy.text) else { return copy }
        if copy.kind == .text || copy.kind == .voice {
            copy.kind = .voice
            if !copy.outgoing, copy.audioFile == nil, copy.text.hasPrefix("kode-media:") {
                copy.listened = false
            }
        }
        return copy
    }

    func hydrateStoredMediaMessages() {
        messages = messages.map(hydrateMediaMessage)
    }

    func reactOrEditThread(_ message: ChatMessage, text: String, kind: String) {
        if message.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == message.contactID }) {
            sendThreadPayload(threadID: message.contactID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: text, replyTo: nil, kind: kind, groupID: group.id, targetID: message.id, storeLocal: false)
        } else if let ids = CallChrome.alanRoomIDs(from: message.contactID), let alan = alanlar.first(where: { $0.id == ids.alanID }) {
            let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
            let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
            sendThreadPayload(threadID: message.contactID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: text, replyTo: nil, kind: kind, alanID: alan.id, roomID: ids.roomID, targetID: message.id, storeLocal: false)
        }
    }

    func sendEncryptedMedia(data: Data, name: String, video: Bool, contact: Contact?, threadID: String?) async {
        guard MediaSendLimits.allows(bytes: data.count, video: video) else {
            toast = video ? "Video en fazla 100 MB olabilir" : "Dosya en fazla 50 MB olabilir"
            return
        }
        let mediaKey = GroupCrypto.freshKey()
        guard let sealed = try? GroupCrypto.seal(data, groupKey: mediaKey) else { return }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let ok = await relay.putFeed(id: id, kind: "media", blob: sealed)
        guard ok else {
            toast = "Medya yüklenemedi"
            return
        }
        let card = "kode-media:\(id):\(mediaKey.base64EncodedString()):\(name)"
        if let contact {
            sendText(card, to: contact, replyTo: nil)
        } else if let threadID, threadID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == threadID }) {
            sendGroupText(card, group: group)
        } else if let threadID, let ids = CallChrome.alanRoomIDs(from: threadID), let alan = alanlar.first(where: { $0.id == ids.alanID }), let room = alan.rooms.first(where: { $0.id == ids.roomID }) {
            sendAlanRoomText(card, alan: alan, room: room)
        }
        if ChatRenderRules.isVoiceMedia(card), let threadID = threadID ?? contact?.id,
           let idx = messages.lastIndex(where: { $0.contactID == threadID && $0.outgoing && $0.text == card }) {
            messages[idx].kind = .voice
            messages[idx].audioFile = vault.writeBlob(data, name: "voice-\(messages[idx].id).m4a")
            messages[idx].duration = HapticsAudio.duration(of: data)
            messages[idx].listened = true
            persist()
        } else if ChatRenderRules.isVoiceMedia(card), let threadID = threadID ?? contact?.id,
                  let idx = messages.lastIndex(where: { $0.contactID == threadID && $0.text == card }) {
            messages[idx].kind = .voice
            if messages[idx].audioFile == nil {
                messages[idx].audioFile = vault.writeBlob(data, name: "voice-\(messages[idx].id).m4a")
            }
            if messages[idx].duration <= 0 {
                messages[idx].duration = HapticsAudio.duration(of: data)
            }
            persist()
        }
    }

    func resolveVoiceDuration(_ message: ChatMessage) {
        guard message.duration <= 0 else { return }
        if let file = message.audioFile, let data = vault.readBlob(file) {
            applyVoiceDuration(message.id, data: data)
            return
        }
        guard let card = MediaCard.parse(message.text), ChatRenderRules.isVoiceMedia(message.text) else { return }
        Task {
            guard let data = await loadMedia(card) else { return }
            applyVoiceDuration(message.id, data: data)
        }
    }

    private func applyVoiceDuration(_ id: String, data: Data) {
        guard let idx = messages.firstIndex(where: { $0.id == id }), messages[idx].duration <= 0 else { return }
        let duration = HapticsAudio.duration(of: data)
        guard duration > 0 else { return }
        if messages[idx].audioFile == nil {
            messages[idx].audioFile = vault.writeBlob(data, name: "voice-\(id).m4a")
        }
        messages[idx].kind = .voice
        messages[idx].duration = duration
        persist()
    }

    func editMessage(_ message: ChatMessage, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        guard MessageEditAuth.canEdit(outgoing: message.outgoing, senderID: kodeID, localID: kodeID) || message.outgoing else { return }
        messages[idx].text = trimmed
        messages[idx].payloadJSON = "{\"edited\":true}"
        persist()
        if let contact = contacts.first(where: { $0.id == message.contactID }) {
            if let body = MessageControl.encode(.init(op: "edit", id: message.id, text: trimmed)) {
                transmit(kind: .text, body: body, to: contact, replyTo: nil, messageID: nil)
            }
        } else if message.contactID.hasPrefix("g:") || message.contactID.hasPrefix("a:") {
            reactOrEditThread(message, text: trimmed, kind: "edit")
        }
    }

    func deleteMessageLocal(_ message: ChatMessage) {
        deleteMessage(message)
    }

    func deleteMessageForEveryone(_ message: ChatMessage) {
        guard message.outgoing else { return }
        if let contact = contacts.first(where: { $0.id == message.contactID }) {
            if let body = MessageControl.encode(.init(op: "delete", id: message.id)) {
                transmit(kind: .text, body: body, to: contact, replyTo: nil, messageID: nil)
            }
        } else {
            reactOrEditThread(message, text: message.id, kind: "delete")
        }
        tombstone(message.id, contactID: message.contactID)
    }

    func applyControl(_ control: MessageControl.Body, contactID: String) {
        switch control.op {
        case "edit":
            guard let text = control.text,
                  let idx = messages.firstIndex(where: { $0.id == control.id && $0.contactID == contactID }) else { return }
            messages[idx].text = text
            messages[idx].payloadJSON = "{\"edited\":true}"
            persist()
        case "delete":
            tombstone(control.id, contactID: contactID)
        default:
            break
        }
    }

    func tombstone(_ id: String, contactID: String) {
        if pinnedMessageIDs[contactID] == id { pinnedMessageIDs.removeValue(forKey: contactID) }
        threadPolls.removeValue(forKey: id)
        guard let idx = messages.firstIndex(where: { $0.id == id && $0.contactID == contactID }) else { return }
        if let file = messages[idx].audioFile { vault.deleteBlob(file) }
        if let file = messages[idx].mediaFile { vault.deleteBlob(file) }
        messages[idx].kind = .text
        messages[idx].text = "Bu mesaj silindi"
        messages[idx].audioFile = nil
        messages[idx].mediaFile = nil
        messages[idx].payloadJSON = "{\"deleted\":true}"
        persist()
    }

    func deleteMessage(_ message: ChatMessage) {
        if let file = message.audioFile { vault.deleteBlob(file) }
        if let file = message.mediaFile { vault.deleteBlob(file) }
        messages.removeAll { $0.id == message.id }
        persist()
    }

    func playRoomVoice(_ message: ChatMessage) {
        if let file = message.audioFile, vault.readBlob(file) != nil {
            playVoice(message)
            return
        }
        guard let card = MediaCard.parse(message.text) else { return }
        Task {
            guard let data = await loadMedia(card), let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
            messages[idx].audioFile = vault.writeBlob(data, name: "voice-\(message.id).m4a")
            messages[idx].kind = .voice
            messages[idx].duration = HapticsAudio.duration(of: data)
            persist()
            playVoice(messages[idx])
        }
    }

    func playVoice(_ message: ChatMessage) {
        cancelTelsizDestruct(message.id)
        if message.audioFile == nil, ChatRenderRules.isVoiceMedia(message.text) || MediaCard.parse(message.text) != nil {
            playRoomVoice(message)
            return
        }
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

    func ingestViewOncePhoto(_ wire: ViewOncePhotoWire, from contact: Contact, messageID: String?) async {
        guard let sealed = await relay.getFeed(id: wire.mediaID),
              let jpeg = try? GroupCrypto.open(sealed, groupKey: wire.key) else {
            toast = "Fotoğraf alınamadı"
            return
        }
        let now = Date()
        let name = vault.writeBlob(jpeg, name: "once-\(UUID().uuidString).jpg")
        let id = messageID ?? UUID().uuidString
        guard !messages.contains(where: { $0.id == id }) else { return }
        messages.append(
            ChatMessage(
                id: id,
                contactID: contact.id,
                kind: .viewOncePhoto,
                text: ViewOncePhoto.bubbleLabel,
                audioFile: nil,
                mediaFile: name,
                outgoing: false,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: false,
                collapsed: false,
                payloadJSON: wire.caption.isEmpty ? nil : wire.caption
            )
        )
        persist()
        presentIncoming(from: contact, preview: ViewOncePhoto.bubbleLabel)
    }

    func openViewOnce(_ message: ChatMessage) {
        guard ViewOncePhoto.canOpen(outgoing: message.outgoing, opened: message.viewOnceOpened, hasMedia: message.mediaFile != nil) else { return }
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].listened = true
        viewingViewOnceID = message.id
        persist()
        if let contact = contacts.first(where: { $0.id == message.contactID }) {
            transmit(kind: .viewOnceOpened, body: Data(message.id.utf8), to: contact, replyTo: nil, messageID: message.id)
        }
    }

    func consumeViewOnce(_ message: ChatMessage) {
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        markViewOnceDestroyed(at: idx)
        if viewingViewOnceID == message.id { viewingViewOnceID = nil }
    }

    func markViewOnceDestroyed(at idx: Int) {
        if let file = messages[idx].mediaFile {
            vault.deleteBlob(file)
        }
        messages[idx].mediaFile = nil
        messages[idx].viewOnceOpened = true
        messages[idx].listened = true
        messages[idx].text = ViewOncePhoto.openedLabel
        persist()
    }

    func takeEmojiEffect(for message: ChatMessage) -> EmojiEffect? {
        if ChatRenderRules.isLegacyNudge(kind: message.kind.rawValue, text: message.text) { return nil }
        if let effect = messageEmojiEffect(message), markEmojiFXPlayed(message.id) {
            haptics.playEffectSound(effect.soundName)
            return effect
        }
        if let reaction = message.reaction, let effect = EmojiEffect.detect(in: reaction), markEmojiFXPlayed("\(message.id):reaction") {
            haptics.playEffectSound(effect.soundName)
            return effect
        }
        return nil
    }

    private func messageEmojiEffect(_ message: ChatMessage) -> EmojiEffect? {
        if let quote = message.payloadJSON.flatMap({ FeedQuoteWire.unpack(Data($0.utf8)) }),
           let effect = EmojiEffect.detect(in: quote.body) {
            return effect
        }
        return EmojiEffect.detect(in: message.text)
    }

    @discardableResult
    private func markEmojiFXPlayed(_ key: String) -> Bool {
        guard !playedEmojiFXIDs.contains(key) else { return false }
        playedEmojiFXIDs.insert(key)
        UserDefaults.standard.set(Array(playedEmojiFXIDs.suffix(400)), forKey: "kode.playedEmojiFX")
        return true
    }

    func consumePendingNudge(for chatID: String) {
        guard pendingNudgeChatIDs.contains(chatID) else { return }
        pendingNudgeChatIDs.remove(chatID)
        guard let contact = contacts.first(where: { $0.id == chatID }) else { return }
        playNudgeBurst(from: contact)
    }

    func handleIncomingNudge(from contact: Contact) {
        if isNudgeMuted(contact.id) { return }
        if activeChatID == contact.id {
            playNudgeBurst(from: contact)
        } else {
            pendingNudgeChatIDs.insert(contact.id)
            incomingBanner = IncomingBanner(
                contactID: contact.id,
                name: contact.shownName,
                preview: "Lightning",
                isNudge: true
            )
            if usesSparkAvatar(contact: contact) {
                playNudgeBurst(from: contact)
            } else {
                playClassicNudge(spark: false)
            }
            let shown = contact.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
                guard let self, self.incomingBanner?.contactID == shown else { return }
                self.incomingBanner = nil
            }
        }
    }

    private func playClassicNudge(spark: Bool, mistik: Bool = false, character: SparkCharacterID? = nil, from contact: Contact? = nil) {
        let effectiveChar = character ?? (mistik ? .mistik : nil)
        let chatMuted = contact.map { isChatMuted($0.id) || isNudgeMuted($0.id) } ?? false
        if let ch = effectiveChar {
            let allowSound = !chatMuted && !CallAudioController.sessionHeld
            if ch == .mistik {
                if settings.hapticPattern || settings.nudgeEnabled {
                    haptics.playMistikNudgeBurst(playSound: allowSound)
                } else if allowSound {
                    haptics.playEffectSound("fx-mistik-nudge")
                }
            } else {
                if settings.hapticPattern || settings.nudgeEnabled {
                    haptics.sparkCharacterNudgeBurst(ch)
                }
                if allowSound {
                    haptics.playSparkCharacterNudgeSound(ch)
                }
            }
        } else {
            if settings.hapticPattern || settings.nudgeEnabled { haptics.nudgeBurst() }
            haptics.playNudgeSound()
        }
        if settings.shakeAnimation, !settings.reduceMotion {
            nudgeShake = true
            nudgeShakeTrigger += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.nudgeShake = false
            }
        }
        guard (spark || effectiveChar != nil), let contact else {
            nudgeBurst = nil
            return
        }
        let duration: TimeInterval = effectiveChar != nil ? 2.25 : 1.7
        let shownSender: String
        if let ch = effectiveChar {
            shownSender = contact.id != kodeID ? contact.shownName : (profile.displayName.isEmpty ? ch.displayName : profile.displayName)
        } else {
            shownSender = contact.shownName
        }
        nudgeBurst = NudgeBurstState(
            contactID: contact.id,
            name: shownSender,
            trigger: (nudgeBurst?.trigger ?? 0) + 1,
            spark: true,
            mistik: effectiveChar == .mistik,
            sparkCharacter: effectiveChar
        )
        let currentTrigger = nudgeBurst?.trigger
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            if self?.nudgeBurst?.trigger == currentTrigger {
                self?.nudgeBurst = nil
            }
        }
    }

    private func playNudgeBurst(from contact: Contact) {
        let ch = sparkCharacterAvatar(contact: contact)
        playClassicNudge(spark: usesSparkAvatar(contact: contact), mistik: ch == .mistik, character: ch, from: contact)
    }

    func triggerNudge() {
        guard let chatID = activeChatID, let contact = contacts.first(where: { $0.id == chatID }) else { return }
        playNudgeBurst(from: contact)
    }

    func screenshotTaken() {
        let viewing = viewingViewOnceID != nil
        guard (settings.screenshotAlerts || viewing), let chat = activeChatID, let contact = contacts.first(where: { $0.id == chat }) else { return }
        transmit(kind: .screenshotAlert, body: Data("screenshot".utf8), to: contact, replyTo: nil, messageID: nil)
        let now = Date()
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: .system,
                text: "Ekran görüntüsü alındı",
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
        persist()
        toast = "Ekran görüntüsü uyarısı gönderildi"
    }

    func applyTyping(_ body: Data, from contact: Contact) {
        let raw = String(data: body, encoding: .utf8) ?? ""
        let state = TypingState(rawValue: raw) ?? .idle
        if state == .idle {
            if typingContactID == contact.id {
                typingContactID = nil
                typingState = .idle
            }
            typingExpiry[contact.id] = nil
            return
        }
        typingContactID = contact.id
        typingState = state
        noteThreadTyping(threadID: contact.id, senderID: contact.id, name: contact.shownName, state: state)
    }

    func noteThreadTyping(threadID: String, senderID: String, name: String, state: TypingState) {
        var current = threadTyping[threadID] ?? []
        current.removeAll { $0.id == senderID }
        if state != .idle {
            current.append((senderID, name))
        }
        threadTyping[threadID] = current
        if threadID == typingContactID || !(threadID.hasPrefix("g:") || threadID.hasPrefix("a:")) {
            typingContactID = current.isEmpty ? nil : threadID
            typingState = current.isEmpty ? .idle : state
        }
        let until = Date().addingTimeInterval(ActivitySignal.expire)
        typingExpiry[threadID + senderID] = until
        DispatchQueue.main.asyncAfter(deadline: .now() + ActivitySignal.expire) { [weak self] in
            guard let self else { return }
            if self.typingExpiry[threadID + senderID] == until {
                self.noteThreadTyping(threadID: threadID, senderID: senderID, name: name, state: .idle)
            }
        }
    }

    func startPurgeLoop() {
        purgeTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.purgeExpired() }
        }
        purgeExpired()
    }

    func purgeExpired() {
        let now = Date()
        let expiredMessages = messages.filter { !keepsMessage($0, now: now) }
        for msg in expiredMessages {
            if let file = msg.audioFile { vault.deleteBlob(file) }
            if let file = msg.mediaFile { vault.deleteBlob(file) }
        }
        messages.removeAll { !keepsMessage($0, now: now) }
        pruneStalePinsAndPolls()
        calls.removeAll { !Self.shouldRecordInCallHistory(contactID: $0.contactID) }
        if settings.callLogRule == .twentyFourHours {
            calls.removeAll { now >= $0.expiresAt }
        }
        persist()
    }

    func refreshCoverTraffic() {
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
        let mailbox = contact.resolvedInbox
        let id = Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        relay.put(mailbox: mailbox, id: id, blob: blob)
    }
}
