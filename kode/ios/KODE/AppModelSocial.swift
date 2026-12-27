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
            members: [GroupMember(id: kodeID, role: .admin, displayName: profile.displayName.isEmpty ? kodeID : profile.displayName)],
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
        groups[idx].members.append(GroupMember(id: contact.id, role: .member, displayName: contact.shownName))
        persist()
        if let data = try? JSONEncoder().encode(GroupInviteCard(group: groups[idx])) {
            transmit(kind: .group, body: data, to: contact, replyTo: nil, messageID: nil)
        }
        watchSocialMailboxes()
    }

    func sendGroupText(_ text: String, group: KodeGroup) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let now = Date()
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: "g:\(group.id)",
            kind: .text,
            text: trimmed,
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
        messages.append(message)
        persist()
        let wire = GroupWireMessage(groupID: group.id, messageID: message.id, text: trimmed, senderName: profile.displayName)
        guard let plain = try? JSONEncoder().encode(wire),
              let sealed = try? GroupCrypto.seal(plain, groupKey: group.key) else {
            markStatus(message.id, .failed)
            return
        }
        relay.put(mailbox: group.mailbox, id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed) { [weak self] ok in
            self?.markStatus(message.id, ok ? .sent : .failed)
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
            members: [GroupMember(id: kodeID, role: .admin, displayName: profile.displayName.isEmpty ? kodeID : profile.displayName)],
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

    func sendAlanRoomText(_ text: String, alan: KodeAlan, room: KodeAlanRoom) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let now = Date()
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: thread,
            kind: .text,
            text: trimmed,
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
        messages.append(message)
        persist()
        let wire = AlanRoomWireMessage(alanID: alan.id, roomID: room.id, messageID: message.id, text: trimmed, senderName: profile.displayName)
        let roomKey = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
        guard let plain = try? JSONEncoder().encode(wire),
              let sealed = try? GroupCrypto.seal(plain, groupKey: roomKey) else {
            markStatus(message.id, .failed)
            return
        }
        relay.put(mailbox: alanRoomMailbox(alan: alan, roomID: room.id), id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed) { [weak self] ok in
            self?.markStatus(message.id, ok ? .sent : .failed)
        }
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
        guard let plain = try? GroupCrypto.open(blob, groupKey: group.key),
              let wire = try? JSONDecoder().decode(GroupWireMessage.self, from: plain) else { return false }
        if messages.contains(where: { $0.id == wire.messageID }) { return true }
        let now = Date()
        messages.append(
            ChatMessage(
                id: wire.messageID,
                contactID: "g:\(group.id)",
                kind: .text,
                text: wire.text,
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
        persist()
        return true
    }

    func ingestAlanRoomBlob(mailbox: String, blob: Data) -> Bool {
        for alan in alanlar {
            for room in alan.rooms {
                let token = alanRoomMailbox(alan: alan, roomID: room.id)
                guard token == mailbox || token == mailbox.lowercased() else { continue }
                let roomKey = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                guard let plain = try? GroupCrypto.open(blob, groupKey: roomKey),
                      let wire = try? JSONDecoder().decode(AlanRoomWireMessage.self, from: plain) else { return false }
                if messages.contains(where: { $0.id == wire.messageID }) { return true }
                let now = Date()
                messages.append(
                    ChatMessage(
                        id: wire.messageID,
                        contactID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id),
                        kind: .text,
                        text: wire.text,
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
                persist()
                return true
            }
        }
        return false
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
