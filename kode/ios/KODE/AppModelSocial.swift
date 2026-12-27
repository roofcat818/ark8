import Foundation
import CryptoKit
import KODECore

extension AppModel {
    func handleOpenURL(_ url: URL) {
        if url.host == "spotify-callback" || url.absoluteString.contains("spotify-callback") { return }
        if let code = AlanInvite.code(from: url.absoluteString) {
            joinAlan(code: code)
        }
    }

    func relayRegionBlocked() {
        regionBlocked = true
        toast = "KODE şu an yalnızca Türkiye'de kullanılabilir."
    }

    func restoreSocial(_ snap: SecureVault.Snapshot) {
        groups = snap.groups
        alanlar = snap.alanlar
        feedItems = snap.feedItems.filter { !$0.isExpired }
        feedKeys = snap.feedKeys
        ensureFeedKey()
        watchOwnInbox()
    }

    func ensureFeedKey() {
        if KeychainStore.get("feed.key") == nil {
            KeychainStore.set(GroupCrypto.freshKey(), account: "feed.key")
        }
        if let key = KeychainStore.get("feed.key") {
            feedKeys[kodeID] = key
        }
    }

    func localFeedKey() -> Data {
        ensureFeedKey()
        return KeychainStore.get("feed.key") ?? GroupCrypto.freshKey()
    }

    func watchSocialMailboxes() {
        var boxes = groups.map(\.mailbox)
        for alan in alanlar {
            for room in alan.rooms {
                boxes.append(alanRoomMailbox(alan: alan, roomID: room.id))
            }
        }
        relay.watchMailboxes(boxes)
    }

    func alanRoomMailbox(alan: KodeAlan, roomID: String) -> String {
        GroupCrypto.mailboxToken(groupKey: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: roomID))
    }

    func createGroup(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let group = KodeGroup(
            id: UUID().uuidString,
            name: trimmed,
            key: GroupCrypto.freshKey(),
            members: [GroupMember(id: kodeID, role: .admin, displayName: profile.displayName.isEmpty ? kodeID : profile.displayName, signingPub: identity.publicIdentity.signing)],
            createdAt: Date()
        )
        groups.insert(group, at: 0)
        persist()
        watchSocialMailboxes()
    }

    func addMember(_ contact: Contact, to group: KodeGroup) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        guard groups[idx].role(of: kodeID) == .admin else {
            toast = "Yalnızca yönetici üye ekleyebilir"
            return
        }
        guard GroupCrypto.canAddMember(currentCount: groups[idx].members.count) else {
            toast = "Grup en fazla 8 kişi olabilir"
            return
        }
        groups[idx].members.append(GroupMember(id: contact.id, role: .member, displayName: contact.shownName, signingPub: contact.signingPub))
        persist()
        if let data = try? JSONEncoder().encode(GroupInviteCard(group: groups[idx])) {
            transmit(kind: .group, body: data, to: contact, replyTo: nil, messageID: nil)
        }
        watchSocialMailboxes()
    }

    func sendGroupText(_ text: String, group: KodeGroup, replyTo: String? = nil, gif: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        sendThreadPayload(
            threadID: "g:\(group.id)",
            mailbox: group.mailbox,
            key: group.key,
            retention: group.retention,
            text: trimmed,
            replyTo: replyTo,
            kind: gif ? "gif" : "text",
            groupID: group.id
        )
        sendThreadActivity(.idle, threadID: "g:\(group.id)", mailbox: group.mailbox, key: group.key)
    }

    func reactThread(_ message: ChatMessage, emoji: String) {
        guard EmojiSearch.isReaction(emoji) else { return }
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].reaction = emoji
        persist()
        if message.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == message.contactID }) {
            sendThreadPayload(threadID: message.contactID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: emoji, replyTo: nil, kind: "reaction", groupID: group.id, targetID: message.id, storeLocal: false)
        } else if let ids = CallChrome.alanRoomIDs(from: message.contactID),
                  let alan = alanlar.first(where: { $0.id == ids.alanID }) {
            let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
            let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
            sendThreadPayload(threadID: message.contactID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: emoji, replyTo: nil, kind: "reaction", alanID: alan.id, roomID: ids.roomID, targetID: message.id, storeLocal: false)
        }
    }

    func sendThreadPayload(
        threadID: String,
        mailbox: String,
        key: Data,
        retention: ConversationRetention,
        text: String,
        replyTo: String?,
        kind: String,
        groupID: String? = nil,
        alanID: String? = nil,
        roomID: String? = nil,
        targetID: String? = nil,
        storeLocal: Bool = true
    ) {
        let now = Date()
        let messageID = UUID().uuidString
        let senderName = profile.displayName.isEmpty ? kodeID : profile.displayName
        let item = SignedHistoryItem(
            messageID: messageID,
            senderID: kodeID,
            senderName: senderName,
            text: text,
            createdAt: now.timeIntervalSince1970,
            replyTo: replyTo,
            kind: kind,
            signature: Data()
        )
        let signature = (try? RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item), privateKey: identity.identity.signingPrivate)) ?? Data()
        if storeLocal {
            let meta = GroupSenderMeta(senderID: kodeID, senderName: senderName)
            messages.append(ChatMessage(
                id: messageID,
                contactID: threadID,
                kind: .text,
                text: text,
                audioFile: nil,
                mediaFile: nil,
                outgoing: true,
                createdAt: now,
                expiresAt: ConversationRetentionPolicy.expiry(createdAt: now, retention: retention, sharedThread: true),
                status: .sending,
                replyTo: replyTo,
                reaction: nil,
                listened: true,
                collapsed: false,
                payloadJSON: (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
            ))
            persist()
        }
        let blobPlain: Data?
        if let groupID {
            let wire = GroupWireMessage(groupID: groupID, messageID: messageID, text: text, senderName: senderName, senderID: kodeID, kind: kind, replyTo: replyTo, targetID: targetID, createdAt: now.timeIntervalSince1970, signature: signature)
            blobPlain = try? JSONEncoder().encode(wire)
        } else {
            let wire = AlanRoomWireMessage(alanID: alanID ?? "", roomID: roomID ?? "", messageID: messageID, text: text, senderName: senderName, senderID: kodeID, kind: kind, replyTo: replyTo, targetID: targetID, createdAt: now.timeIntervalSince1970, signature: signature)
            blobPlain = try? JSONEncoder().encode(wire)
        }
        guard let blobPlain, let sealed = try? GroupCrypto.seal(blobPlain, groupKey: key) else {
            if storeLocal { markStatus(messageID, .failed) }
            return
        }
        relay.put(mailbox: mailbox, id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed) { [weak self] ok in
            if storeLocal { self?.markStatus(messageID, ok ? .sent : .failed) }
        }
    }

    func startGroupCall(_ group: KodeGroup) {
        startSharedSFUCall(title: group.name, roomSeed: "group-\(group.id)", contactID: "g:\(group.id)")
    }

    func createAlan(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let code = String((0..<8).map { _ in "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".randomElement()! })
        let alan = KodeAlan(
            id: UUID().uuidString,
            name: trimmed,
            key: GroupCrypto.freshKey(),
            inviteCode: code,
            members: [GroupMember(id: kodeID, role: .admin, displayName: profile.displayName.isEmpty ? kodeID : profile.displayName, signingPub: identity.publicIdentity.signing)],
            rooms: [KodeAlanRoom(id: UUID().uuidString, name: "Genel")],
            createdAt: Date()
        )
        alanlar.insert(alan, at: 0)
        persist()
        publishAlanInvite(alan)
        watchSocialMailboxes()
    }

    func addAlanRoom(alanID: String, name: String) {
        guard let idx = alanlar.firstIndex(where: { $0.id == alanID }) else { return }
        guard alanlar[idx].members.first(where: { $0.id == kodeID })?.role == .admin else { return }
        guard alanlar[idx].rooms.count < KodeLimits.roomsPerAlanMax else {
            toast = "Bir alanda en fazla 8 oda olabilir"
            return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        alanlar[idx].rooms.append(KodeAlanRoom(id: UUID().uuidString, name: trimmed))
        persist()
        publishAlanInvite(alanlar[idx])
        watchSocialMailboxes()
    }

    func joinAlan(code: String) {
        guard let normalized = AlanInvite.code(from: code) else {
            toast = "Davet kodu geçersiz"
            return
        }
        let slot = alanSlot(normalized)
        relay.takeAlanInvite(slot: slot) { [weak self] blob in
            guard let self else { return }
            guard let blob, let card = try? JSONDecoder().decode(AlanInviteCard.self, from: blob) else {
                self.toast = "Alan daveti bulunamadı"
                return
            }
            var alan = card.alan
            if alan.members.count >= KodeLimits.alanMembersMax {
                self.toast = "Alan dolu"
                return
            }
            if !alan.members.contains(where: { $0.id == self.kodeID }) {
                alan.members.append(GroupMember(id: self.kodeID, role: .member, displayName: self.profile.displayName))
            }
            if let idx = self.alanlar.firstIndex(where: { $0.id == alan.id }) {
                self.alanlar[idx] = alan
            } else {
                self.alanlar.insert(alan, at: 0)
            }
            self.persist()
            self.watchSocialMailboxes()
            self.toast = "Alana katıldınız"
        }
    }

    func startAlanRoomCall(alan: KodeAlan, room: KodeAlanRoom) {
        startSharedSFUCall(
            title: "\(alan.name) · \(room.name)",
            roomSeed: "alan-\(alan.id)-\(room.id)",
            contactID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        )
    }

    func sendAlanRoomText(_ text: String, alan: KodeAlan, room: KodeAlanRoom, replyTo: String? = nil, gif: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
        sendThreadPayload(
            threadID: thread,
            mailbox: alanRoomMailbox(alan: alan, roomID: room.id),
            key: key,
            retention: room.retention,
            text: trimmed,
            replyTo: replyTo,
            kind: gif ? "gif" : "text",
            alanID: alan.id,
            roomID: room.id
        )
        sendThreadActivity(.idle, threadID: thread, mailbox: alanRoomMailbox(alan: alan, roomID: room.id), key: key)
    }

    func alanRoomKey(alanID: String, roomID: String) -> String {
        String(SHA256.hash(data: Data("alan-\(alanID)-\(roomID)".utf8)).map { String(format: "%02x", $0) }.joined().prefix(32))
    }

    var localCallIdentity: String {
        SHA256.hash(data: identity.publicIdentity.signing).map { String(format: "%02x", $0) }.joined()
    }

    func refreshRoomSummary(alanID: String, roomID: String) async -> RosterSummary? {
        let room = alanRoomKey(alanID: alanID, roomID: roomID)
        if let cached = rosterSummaries[room], Date().timeIntervalSince(cached.1) < 4 {
            return cached.0
        }
        guard let summary = await SFUClient.summary(room: room) else { return rosterSummaries[room]?.0 }
        rosterSummaries[room] = (summary, Date())
        return summary
    }

    @discardableResult
    func publishFeed(caption: String, imageJPEG: Data?, story: Bool) async -> Bool {
        let kind = story ? "story" : "post"
        let item = KodeFeedItem(
            id: UUID().uuidString.replacingOccurrences(of: "-", with: ""),
            authorID: kodeID,
            authorName: profile.displayName.isEmpty ? kodeID : profile.displayName,
            kind: kind,
            caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
            imageJPEG: imageJPEG,
            createdAt: Date(),
            expiresAt: FeedTTL.expiry(kind: kind),
            liked: false,
            comments: [],
            viewCount: 0
        )
        guard let plain = try? JSONEncoder().encode(item),
              let sealed = try? FeedCrypto.seal(plain, feedKey: localFeedKey()) else { return false }
        let ok = await relay.putFeed(id: item.id, kind: kind, blob: sealed)
        if !ok {
            toast = "Gönderi yüklenemedi"
            return false
        }
        feedItems.insert(item, at: 0)
        persist()
        shareFeedKeyAndNotice(item)
        return true
    }

    func refreshFeed() async {
        feedItems.removeAll { $0.isExpired }
        for notice in pendingFeedNotices {
            await fetchFeedItem(notice)
        }
        persist()
    }

    func likeFeed(_ item: KodeFeedItem) {
        guard let idx = feedItems.firstIndex(where: { $0.id == item.id }) else { return }
        feedItems[idx].liked.toggle()
        persist()
        Task { await putFeedReact(parent: item.id, text: feedItems[idx].liked ? "like" : "unlike") }
    }

    func commentFeed(_ item: KodeFeedItem, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = feedItems.firstIndex(where: { $0.id == item.id }) else { return }
        let row = KodeFeedComment(id: UUID().uuidString, authorID: kodeID, authorName: profile.displayName, text: trimmed, createdAt: Date())
        feedItems[idx].comments.append(row)
        persist()
        Task { await putFeedReact(parent: item.id, text: trimmed) }
    }

    func markFeedViewed(_ item: KodeFeedItem) {
        guard let idx = feedItems.firstIndex(where: { $0.id == item.id }) else { return }
        feedItems[idx].viewCount += 1
    }

    func handleSocialPayload(_ payload: InnerPayload, from contact: Contact) -> Bool {
        switch payload.kind {
        case .group:
            if let card = try? JSONDecoder().decode(GroupInviteCard.self, from: payload.body) {
                if let idx = groups.firstIndex(where: { $0.id == card.group.id }) {
                    groups[idx] = card.group
                } else {
                    groups.insert(card.group, at: 0)
                }
                persist()
                watchSocialMailboxes()
                toast = "\(card.group.name) grubuna eklendiniz"
                return true
            }
            return true
        case .feed:
            if let card = try? JSONDecoder().decode(FeedKeyCard.self, from: payload.body) {
                feedKeys[card.authorID] = card.feedKey
                persist()
                return true
            }
            if let notice = try? JSONDecoder().decode(FeedNotice.self, from: payload.body) {
                pendingFeedNotices.append(notice)
                Task { await fetchFeedItem(notice) }
                return true
            }
            return true
        case .alan:
            if let card = try? JSONDecoder().decode(AlanInviteCard.self, from: payload.body) {
                if let idx = alanlar.firstIndex(where: { $0.id == card.alan.id }) {
                    alanlar[idx] = card.alan
                } else {
                    alanlar.insert(card.alan, at: 0)
                }
                persist()
                return true
            }
            return true
        default:
            return false
        }
    }

    func ingestGroupBlob(mailbox: String, blob: Data) -> Bool {
        guard let group = groups.first(where: { $0.mailbox == mailbox.lowercased() || $0.mailbox == mailbox }) else { return false }
        guard let plain = try? GroupCrypto.open(blob, groupKey: group.key) else { return false }
        if let typing = try? JSONDecoder().decode(ThreadTypingWire.self, from: plain) {
            noteThreadTyping(threadID: typing.threadID, senderID: typing.senderID, name: typing.senderName, state: TypingState(rawValue: typing.state) ?? .idle)
            return true
        }
        if let config = try? JSONDecoder().decode(SignedRoomConfig.self, from: plain) {
            applyRoomConfig(config, members: group.members, threadID: "g:\(group.id)")
            return true
        }
        if let chunk = try? JSONDecoder().decode(HistoryChunkWire.self, from: plain) {
            ingestHistoryChunk(chunk, threadID: "g:\(group.id)", retention: group.retention, members: group.members)
            return true
        }
        if let request = try? JSONDecoder().decode(HistoryRequestWire.self, from: plain) {
            answerHistoryRequest(request, threadID: "g:\(group.id)", mailbox: group.mailbox, key: group.key, retention: group.retention, shareHistory: group.shareHistory)
            return true
        }
        guard let wire = try? JSONDecoder().decode(GroupWireMessage.self, from: plain) else { return false }
        ingestSharedWire(
            threadID: "g:\(group.id)",
            retention: group.retention,
            members: group.members,
            messageID: wire.messageID,
            text: wire.text,
            senderName: wire.senderName,
            senderID: wire.senderID,
            kind: wire.kind,
            replyTo: wire.replyTo,
            targetID: wire.targetID,
            createdAt: wire.createdAt,
            signature: wire.signature
        )
        return true
    }

    func ingestAlanRoomBlob(mailbox: String, blob: Data) -> Bool {
        for alan in alanlar {
            for room in alan.rooms {
                let token = alanRoomMailbox(alan: alan, roomID: room.id)
                guard token == mailbox || token == mailbox.lowercased() else { continue }
                let roomKey = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                guard let plain = try? GroupCrypto.open(blob, groupKey: roomKey) else { return false }
                let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
                if let typing = try? JSONDecoder().decode(ThreadTypingWire.self, from: plain) {
                    noteThreadTyping(threadID: typing.threadID, senderID: typing.senderID, name: typing.senderName, state: TypingState(rawValue: typing.state) ?? .idle)
                    return true
                }
                if let config = try? JSONDecoder().decode(SignedRoomConfig.self, from: plain) {
                    applyRoomConfig(config, members: alan.members, threadID: thread)
                    return true
                }
                if let chunk = try? JSONDecoder().decode(HistoryChunkWire.self, from: plain) {
                    ingestHistoryChunk(chunk, threadID: thread, retention: room.retention, members: alan.members)
                    return true
                }
                if let request = try? JSONDecoder().decode(HistoryRequestWire.self, from: plain) {
                    answerHistoryRequest(request, threadID: thread, mailbox: token, key: roomKey, retention: room.retention, shareHistory: room.shareHistory)
                    return true
                }
                guard let wire = try? JSONDecoder().decode(AlanRoomWireMessage.self, from: plain) else { return false }
                ingestSharedWire(
                    threadID: thread,
                    retention: room.retention,
                    members: alan.members,
                    messageID: wire.messageID,
                    text: wire.text,
                    senderName: wire.senderName,
                    senderID: wire.senderID,
                    kind: wire.kind,
                    replyTo: wire.replyTo,
                    targetID: wire.targetID,
                    createdAt: wire.createdAt,
                    signature: wire.signature
                )
                return true
            }
        }
        return false
    }

    private func ingestSharedWire(
        threadID: String,
        retention: ConversationRetention,
        members: [GroupMember],
        messageID: String,
        text: String,
        senderName: String,
        senderID: String?,
        kind: String?,
        replyTo: String?,
        targetID: String?,
        createdAt: Double?,
        signature: Data?
    ) {
        if kind == "edit", let targetID = targetID ?? Optional(messageID) {
            if let idx = messages.firstIndex(where: { $0.id == (targetID) }) {
                messages[idx].text = text
                messages[idx].payloadJSON = "{\"edited\":true}"
                persist()
            }
            return
        }
        if kind == "delete" {
            messages.removeAll { $0.id == text || $0.id == messageID }
            persist()
            return
        }
        if kind == "reaction", let targetID {
            if let idx = messages.firstIndex(where: { $0.id == targetID }) {
                messages[idx].reaction = text
                persist()
            }
            return
        }
        if messages.contains(where: { $0.id == messageID }) { return }
        let created = createdAt.map { Date(timeIntervalSince1970: $0) } ?? Date()
        if let senderID, let signature, let pub = members.first(where: { $0.id == senderID })?.signingPub {
            let item = SignedHistoryItem(messageID: messageID, senderID: senderID, senderName: senderName, text: text, createdAt: created.timeIntervalSince1970, replyTo: replyTo, kind: kind ?? "text", signature: signature)
            guard RoomHistoryAuth.verifyMessage(item, senderPublicKey: pub) else { return }
        }
        let meta = GroupSenderMeta(senderID: senderID ?? "", senderName: senderName)
        messages.append(ChatMessage(
            id: messageID,
            contactID: threadID,
            kind: .text,
            text: text,
            audioFile: nil,
            mediaFile: nil,
            outgoing: senderID == kodeID,
            createdAt: created,
            expiresAt: ConversationRetentionPolicy.expiry(createdAt: created, retention: retention, sharedThread: true),
            status: .delivered,
            replyTo: replyTo,
            reaction: nil,
            listened: true,
            collapsed: false,
            payloadJSON: (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
        ))
        persist()
    }

    func applyRoomConfig(_ config: SignedRoomConfig, members: [GroupMember], threadID: String) {
        guard let admin = members.first(where: { $0.id == config.adminID && $0.role == .admin }),
              let pub = admin.signingPub,
              RoomHistoryAuth.verifyConfig(config, adminPublicKey: pub, adminID: admin.id) else { return }
        if threadID.hasPrefix("g:"), let idx = groups.firstIndex(where: { "g:\($0.id)" == threadID }) {
            guard config.epoch >= groups[idx].configEpoch else { return }
            groups[idx].retention = config.retention
            groups[idx].shareHistory = config.shareHistory
            groups[idx].configEpoch = config.epoch
        } else if let ids = CallChrome.alanRoomIDs(from: threadID),
                  let a = alanlar.firstIndex(where: { $0.id == ids.alanID }),
                  let r = alanlar[a].rooms.firstIndex(where: { $0.id == ids.roomID }) {
            guard config.epoch >= alanlar[a].rooms[r].configEpoch else { return }
            alanlar[a].rooms[r].retention = config.retention
            alanlar[a].rooms[r].shareHistory = config.shareHistory
            alanlar[a].rooms[r].configEpoch = config.epoch
        }
        retimeThread(threadID, retention: config.retention)
        persist()
    }

    func updateThreadRetention(threadID: String, retention: ConversationRetention, shareHistory: Bool) {
        let epoch: UInt64
        let mailbox: String
        let key: Data
        if threadID.hasPrefix("g:"), let idx = groups.firstIndex(where: { "g:\($0.id)" == threadID }) {
            guard groups[idx].role(of: kodeID) == .admin else { return }
            groups[idx].configEpoch += 1
            groups[idx].retention = retention
            groups[idx].shareHistory = shareHistory
            epoch = groups[idx].configEpoch
            mailbox = groups[idx].mailbox
            key = groups[idx].key
            ensureAdminSigningKey(groupIndex: idx)
        } else if let ids = CallChrome.alanRoomIDs(from: threadID),
                  let a = alanlar.firstIndex(where: { $0.id == ids.alanID }),
                  let r = alanlar[a].rooms.firstIndex(where: { $0.id == ids.roomID }) {
            guard alanlar[a].members.first(where: { $0.id == kodeID })?.role == .admin else { return }
            alanlar[a].rooms[r].configEpoch += 1
            alanlar[a].rooms[r].retention = retention
            alanlar[a].rooms[r].shareHistory = shareHistory
            epoch = alanlar[a].rooms[r].configEpoch
            mailbox = alanRoomMailbox(alan: alanlar[a], roomID: ids.roomID)
            key = GroupCrypto.alanRoomKey(alanKey: alanlar[a].key, roomID: ids.roomID)
            if let m = alanlar[a].members.firstIndex(where: { $0.id == kodeID }) {
                alanlar[a].members[m].signingPub = identity.publicIdentity.signing
            }
        } else {
            return
        }
        var config = SignedRoomConfig(threadID: threadID, retention: retention, shareHistory: shareHistory, epoch: epoch, adminID: kodeID, signature: Data())
        config.signature = (try? RoomHistoryAuth.sign(RoomHistoryAuth.configCanonical(config), privateKey: identity.identity.signingPrivate)) ?? Data()
        if let plain = try? JSONEncoder().encode(config), let sealed = try? GroupCrypto.seal(plain, groupKey: key) {
            relay.put(mailbox: mailbox, id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed)
        }
        retimeThread(threadID, retention: retention)
        persist()
    }

    private func ensureAdminSigningKey(groupIndex: Int) {
        if let m = groups[groupIndex].members.firstIndex(where: { $0.id == kodeID }) {
            groups[groupIndex].members[m].signingPub = identity.publicIdentity.signing
        }
    }

    private func retimeThread(_ threadID: String, retention: ConversationRetention) {
        for idx in messages.indices where messages[idx].contactID == threadID {
            messages[idx].expiresAt = ConversationRetentionPolicy.expiry(createdAt: messages[idx].createdAt, retention: retention, sharedThread: true)
        }
    }

    func requestHistoryIfNeeded(threadID: String, mailbox: String, key: Data) {
        let last = messages(for: threadID).last?.createdAt
        guard ConversationRetentionPolicy.needsHistorySync(lastLocalMessageAt: last) else { return }
        guard HistorySync.shouldRequest(lastRequestAt: historyRequestedAt[threadID]) else { return }
        historyRequestedAt[threadID] = Date()
        let request = HistoryRequestWire(threadID: threadID, requesterID: kodeID, since: last?.timeIntervalSince1970 ?? 0)
        guard let plain = try? JSONEncoder().encode(request), let sealed = try? GroupCrypto.seal(plain, groupKey: key) else { return }
        relay.put(mailbox: mailbox, id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed)
    }

    private func answerHistoryRequest(_ request: HistoryRequestWire, threadID: String, mailbox: String, key: Data, retention: ConversationRetention, shareHistory: Bool) {
        guard request.threadID == threadID, request.requesterID != kodeID else { return }
        let items = messages(for: threadID).compactMap { message -> SignedHistoryItem? in
            let created = message.createdAt.timeIntervalSince1970
            guard created > request.since else { return nil }
            guard ConversationRetentionPolicy.visibleToNewMember(messageAt: message.createdAt, joinedAt: Date(timeIntervalSince1970: request.since), shareHistory: shareHistory) || shareHistory else { return nil }
            let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
            var item = SignedHistoryItem(
                messageID: message.id,
                senderID: meta?.senderID.isEmpty == false ? meta!.senderID : (message.outgoing ? kodeID : ""),
                senderName: meta?.senderName ?? "",
                text: message.text,
                createdAt: created,
                replyTo: message.replyTo,
                kind: "text",
                signature: Data()
            )
            guard item.senderID == kodeID else { return nil }
            item.signature = (try? RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item), privateKey: identity.identity.signingPrivate)) ?? Data()
            return item
        }
        for chunk in HistorySync.chunks(items) {
            let wire = HistoryChunkWire(threadID: threadID, items: chunk)
            guard let plain = try? JSONEncoder().encode(wire), let sealed = try? GroupCrypto.seal(plain, groupKey: key) else { continue }
            relay.put(mailbox: mailbox, id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed)
        }
        _ = retention
    }

    private func ingestHistoryChunk(_ chunk: HistoryChunkWire, threadID: String, retention: ConversationRetention, members: [GroupMember]) {
        guard chunk.threadID == threadID else { return }
        var existing = Set(messages.map(\.id))
        for item in chunk.items {
            let pub = members.first(where: { $0.id == item.senderID })?.signingPub
            guard HistorySync.accept(existingIDs: existing, item: item, senderPublicKey: pub) else { continue }
            existing.insert(item.messageID)
            ingestSharedWire(
                threadID: threadID,
                retention: retention,
                members: members,
                messageID: item.messageID,
                text: item.text,
                senderName: item.senderName,
                senderID: item.senderID,
                kind: item.kind,
                replyTo: item.replyTo,
                targetID: nil,
                createdAt: item.createdAt,
                signature: item.signature
            )
        }
    }

    private func publishAlanInvite(_ alan: KodeAlan) {
        guard let blob = try? JSONEncoder().encode(AlanInviteCard(alan: alan)) else { return }
        relay.putAlanInvite(slot: alanSlot(alan.inviteCode), blob: blob)
    }

    private func alanSlot(_ code: String) -> String {
        SHA256.hash(data: Data(AlanInvite.normalize(code).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func shareFeedKeyAndNotice(_ item: KodeFeedItem) {
        let keyCard = FeedKeyCard(authorID: kodeID, feedKey: localFeedKey())
        let notice = FeedNotice(postID: item.id, authorID: kodeID, kind: item.kind)
        for contact in contacts where !contact.blocked {
            if let data = try? JSONEncoder().encode(keyCard) {
                transmit(kind: .feed, body: data, to: contact, replyTo: nil, messageID: nil)
            }
            if let data = try? JSONEncoder().encode(notice) {
                transmit(kind: .feed, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
    }

    private func fetchFeedItem(_ notice: FeedNotice) async {
        guard let key = feedKeys[notice.authorID] ?? (notice.authorID == kodeID ? localFeedKey() : nil) else { return }
        guard let blob = await relay.getFeed(id: notice.postID),
              let plain = try? FeedCrypto.open(blob, feedKey: key),
              let item = try? JSONDecoder().decode(KodeFeedItem.self, from: plain),
              !item.isExpired else { return }
        if let idx = feedItems.firstIndex(where: { $0.id == item.id }) {
            feedItems[idx] = item
        } else {
            feedItems.insert(item, at: 0)
        }
        persist()
    }

    private func putFeedReact(parent: String, text: String) async {
        guard let item = feedItems.first(where: { $0.id == parent }),
              let key = feedKeys[item.authorID] ?? (item.authorID == kodeID ? localFeedKey() : nil),
              let sealed = try? FeedCrypto.seal(Data(text.utf8), feedKey: key) else { return }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        _ = await relay.putFeed(id: id, kind: "react", blob: sealed, parent: parent)
    }

    private func startSharedSFUCall(title: String, roomSeed: String, contactID: String) {
        let room = String(SHA256.hash(data: Data(roomSeed.utf8)).map { String(format: "%02x", $0) }.joined().prefix(32))
        callRoom = room
        callKey = CallFrame.freshCallKey()
        let record = CallRecord(
            id: UUID().uuidString,
            contactID: contactID,
            contactName: title,
            outgoing: true,
            missed: false,
            startedAt: Date(),
            duration: 0,
            relayed: false,
            expiresAt: AutoDestructEngine.expiry(createdAt: Date(), interval: .twentyFourHours)
        )
        activeCall = record
        callMinimized = false
        markChatRead(record.contactID)
        callPhase = "connecting"
        beginCallAudio(callID: record.id, handle: title, outgoing: true)
        Task { @MainActor in
            let status = await SFUClient.status()
            let mediaKey = CallMediaKey.derive(callKey: self.callKey, room: self.callRoom, epoch: 1)
            guard CallTransportPolicy.choose(sfuAvailable: status.available, frameE2EEReady: mediaKey.count == 32) == .sfu else {
                self.toast = "Grup araması için SFU gerekli"
                self.endCall()
                return
            }
            await self.startSFU(mediaKey: mediaKey)
        }
    }
}
