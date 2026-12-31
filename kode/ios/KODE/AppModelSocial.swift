import Foundation
import AVFoundation
import CryptoKit
import Security
import UIKit
import KODECore

enum AlanCoverEdit: Equatable {
    case unchanged
    case replace(Data)
    case remove

    func previewData(pending: Data?, storedHQ: Data?, storedPreview: Data?) -> Data? {
        switch self {
        case .unchanged:
            return storedHQ ?? storedPreview
        case .replace:
            return pending
        case .remove:
            return nil
        }
    }
}

protocol AlanCoverTransport: AnyObject {
    func putAlanCover(id: String, blob: Data) async -> Bool
    func dropAlanCover(id: String) async
    func getAlanCover(id: String) async -> Data?
}

final class RelayAlanCoverTransport: AlanCoverTransport {
    let relay: RelayClient
    init(relay: RelayClient) { self.relay = relay }
    func putAlanCover(id: String, blob: Data) async -> Bool { await relay.putAlanCover(id: id, blob: blob) }
    func dropAlanCover(id: String) async { await relay.dropAlanCover(id: id) }
    func getAlanCover(id: String) async -> Data? { await relay.getAlanCover(id: id) }
}

extension AppModel {
    func openChatLink(_ url: URL) {
        if let parsed = KodeLink.parse(url: url) {
            switch parsed {
            case .alan(let code):
                joinAlan(code: code)
            case .profile(let name):
                if let contact = contacts.first(where: { $0.username.caseInsensitiveCompare(name) == .orderedSame && $0.friendship == "friends" }) {
                    pendingOpenChatID = contact.id
                    selectedTab = 0
                } else {
                    Task { await addFriend(username: name) }
                }
            }
            return
        }
        UIApplication.shared.open(url)
    }

    func handleOpenURL(_ url: URL) {
        let raw = url.absoluteString
        if url.host == "spotify-callback" || raw.contains("spotify-callback") { return }
        if KodeLegalPage.isLegalURL(url) { return }
        if let parsed = KodeLink.parse(url: url) {
            switch parsed {
            case .profile(let user):
                Task { await addFriend(username: user) }
            case .alan(let code):
                joinAlan(code: code)
            }
            return
        }
        if let user = AppModel.username(fromShare: raw) {
            Task { await addFriend(username: user) }
            return
        }
        if raw.lowercased().contains("/a/") || raw.lowercased().contains("group/") || raw.lowercased().hasPrefix("kode://a/") || raw.lowercased().hasPrefix("kode://group/") {
            joinInviteSlug(raw)
            return
        }
        if let code = AlanInvite.code(from: raw) {
            joinInviteSlug(code)
        }
    }

    func relayRegionBlocked() {
        regionBlocked = true
    }

    func restoreSocial(_ snap: SecureVault.Snapshot) {
        groups = snap.groups
        alanlar = snap.alanlar
        feedItems = snap.feedItems.filter { !$0.isExpired }
        feedKeys = snap.feedKeys
        pinnedMessageIDs = snap.pinnedMessageIDs
        threadPolls = snap.threadPolls
        closeFriendIDs = Set(snap.closeFriendIDs)
        feedItemKeys = snap.feedItemKeys
        pendingInvites = snap.pendingInvites.filter { !$0.isExpired }
        pruneStalePinsAndPolls()
        let shrunkAlanIcons = normalizeStoredAlanIcons()
        feedActivity = snap.feedActivity.filter { NotificationCopy.belongsInInbox(kind: $0.kind) }
        if shrunkAlanIcons || feedActivity.count != snap.feedActivity.count {
            persist()
        }
        messages.removeAll { $0.kind == .notice && $0.text.contains("beğendi") }
        ensureFeedKey()
        watchOwnInbox()
        reconcileSocialState()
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
        if let existing = KeychainStore.get("feed.key"), existing.count == 32 {
            feedKeys[kodeID] = existing
            return existing
        }
        let fresh = GroupCrypto.freshKey()
        KeychainStore.set(fresh, account: "feed.key")
        let stored = KeychainStore.get("feed.key") ?? fresh
        feedKeys[kodeID] = stored
        return stored
    }

    func watchSocialMailboxes() {
        var boxes = groups.map(\.mailbox)
        for alan in alanlar {
            boxes.append(alanMembershipMailbox(alan))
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
        if let existing = groups.first(where: {
            $0.name == trimmed && $0.members.count == 1 && $0.members.first?.id == kodeID && Date().timeIntervalSince($0.createdAt) < 30
        }) {
            toast = "\(existing.name) zaten hazır"
            return
        }
        let group = KodeGroup(
            id: UUID().uuidString,
            name: trimmed,
            key: GroupCrypto.freshKey(),
            members: [GroupMember(id: kodeID, role: .admin, displayName: profile.displayName.isEmpty ? kodeID : profile.displayName, signingPub: identity.publicIdentity.signing)],
            createdAt: Date()
        )
        var created = group
        created.inviteCode = Self.freshInviteCode()
        created.inviteExpiresAt = Date().addingTimeInterval(7 * 24 * 3600)
        groups.insert(created, at: 0)
        persist()
        publishGroupInvite(created)
        publishCircle(created)
        watchSocialMailboxes()
        pendingOpenGroupID = created.id
        scheduleBackupSync(immediate: true)
    }

    static func freshInviteCode() -> String {
        String((0..<6).map { _ in "abcdefghjkmnpqrstuvwxyz23456789".randomElement()! })
    }

    func groupShareLink(_ group: KodeGroup) -> String {
        KodeLink.alanURL(slug: group.inviteCode)
    }

    func alanShareLink(_ alan: KodeAlan) -> String {
        KodeLink.alanURL(slug: alan.inviteCode)
    }

    func joinInviteSlug(_ raw: String) {
        guard let code = AlanInvite.code(from: raw) else {
            toast = "Davet bağlantısı geçersiz"
            return
        }
        relay.takeAlanInvite(slot: alanSlot("group-\(code)")) { [weak self] blob in
            guard let self else { return }
            if blob != nil {
                self.joinGroup(link: code)
            } else {
                self.joinAlan(code: code)
            }
        }
    }

    func publishGroupInvite(_ group: KodeGroup) {
        guard !group.inviteCode.isEmpty,
              let plain = try? JSONEncoder().encode(GroupInviteCard(group: group, inviteID: nil, expiresAt: group.inviteExpiresAt)),
              let blob = try? PacketPadding.pad(plain) else { return }
        relay.putAlanInvite(slot: alanSlot("group-\(group.inviteCode)"), blob: blob)
    }

    func rotateGroupInvite(_ group: KodeGroup) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }), groups[idx].role(of: kodeID) == .admin else { return }
        if !groups[idx].inviteCode.isEmpty {
            relay.dropAlanInvite(slot: alanSlot("group-\(groups[idx].inviteCode)"))
        }
        groups[idx].inviteCode = Self.freshInviteCode()
        groups[idx].inviteExpiresAt = Date().addingTimeInterval(7 * 24 * 3600)
        publishGroupInvite(groups[idx])
        persist()
        toast = "Grup davet bağlantısı yenilendi"
    }

    func rotateAlanInvite(_ alan: KodeAlan) {
        guard let idx = alanlar.firstIndex(where: { $0.id == alan.id }),
              alanlar[idx].members.first(where: { $0.id == kodeID })?.role == .admin else { return }
        relay.dropAlanInvite(slot: alanSlot(alanlar[idx].inviteCode))
        alanlar[idx].inviteCode = Self.freshInviteCode()
        publishAlanInvite(alanlar[idx])
        persist()
        toast = "Alan davet bağlantısı yenilendi"
    }

    func joinGroup(link: String) {
        let code = link.uppercased().split(separator: "/").last.map(String.init)?.filter { $0.isLetter || $0.isNumber } ?? ""
        guard AlanInvite.isWellFormed(code) else {
            return
        }
        relay.takeAlanInvite(slot: alanSlot("group-\(code)")) { [weak self] blob in
            guard let self else { return }
            guard let blob,
                  let plain = try? PacketPadding.unpad(blob),
                  let card = try? JSONDecoder().decode(GroupInviteCard.self, from: plain) else {
                self.toast = "Grup daveti bulunamadı veya iptal edildi"
                return
            }
            if let expires = card.expiresAt, expires < Date() {
                self.toast = "Davetin süresi dolmuş"
                return
            }
            var group = card.group
            guard GroupCrypto.canAddMember(currentCount: group.members.count) || group.members.contains(where: { $0.id == self.kodeID }) else {
                self.toast = "Grup en fazla 8 kişi olabilir"
                return
            }
            if !group.members.contains(where: { $0.id == self.kodeID }) {
                group.members.append(GroupMember(id: self.kodeID, role: .member, displayName: self.profile.displayName.isEmpty ? self.kodeID : self.profile.displayName, signingPub: self.identity.publicIdentity.signing))
            }
            if let idx = self.groups.firstIndex(where: { $0.id == group.id }) {
                self.groups[idx] = group
            } else {
                self.groups.insert(group, at: 0)
            }
            self.watchSocialMailboxes()
            self.broadcastGroupMembership(group)
            self.persist()
            self.toast = "\(group.name) grubuna katıldınız"
        }
    }

    func addMember(_ contact: Contact, to group: KodeGroup) {
        inviteToGroup(contact, group: group)
    }

    func inviteToGroup(_ contact: Contact, group: KodeGroup) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        guard groups[idx].role(of: kodeID) == .admin else {
            toast = "Yalnızca yönetici üye ekleyebilir"
            return
        }
        guard GroupCrypto.canAddMember(currentCount: groups[idx].members.count) else {
            toast = "Grup en fazla 8 kişi olabilir"
            return
        }
        if groups[idx].members.contains(where: { $0.id == contact.id }) {
            toast = "Bu kişi zaten grupta"
            return
        }
        let invite = PendingInvite(
            id: UUID().uuidString,
            kind: "group",
            title: groups[idx].name,
            peerID: contact.id,
            peerName: contact.shownName,
            outgoing: true,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(7 * 24 * 3600),
            group: groups[idx],
            alan: nil,
            status: "pending"
        )
        for old in pendingInvites where old.kind == "group" && old.peerID == contact.id && old.group?.id == group.id && old.status == "pending" {
            updateInvite(old.id, status: "superseded")
        }
        pendingInvites.insert(invite, at: 0)
        appendInviteMessage(invite, contactID: contact.id, outgoing: true)
        sendInviteCard(invite, to: contact)
        persist()
        toast = "Davet gönderildi"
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
        publishChatHistory(
            threadID: message.contactID,
            messageID: "\(message.id):react:\(kodeID)",
            kind: ChatHistoryRecordKind.reaction,
            text: emoji,
            senderName: profile.displayName.isEmpty ? kodeID : profile.displayName,
            targetID: message.id,
            reaction: emoji
        )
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
        storeLocal: Bool = true,
        customMessageID: String? = nil,
        poll: KodePollWire? = nil,
        pollVote: KodePollVoteWire? = nil,
        notify: Bool = true,
        alanKodi: Bool = false,
        lightningTo: [String]? = nil,
        lightningSig: Data? = nil
    ) {
        if let alanID, alanSendBlocked(alanID) { return }
        if let alanID, alanOutgoingBlocked(alanID, text: text, kind: kind) { return }
        let now = Date()
        let messageID = customMessageID ?? UUID().uuidString
        let senderName = alanKodi ? AlanKodi.botName : (profile.displayName.isEmpty ? kodeID : profile.displayName)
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
        let signedTarget = RoomHistoryAuth.bindsTarget(kind) ? targetID : nil
        let signature = (try? RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item, targetID: signedTarget), privateKey: identity.identity.signingPrivate)) ?? Data()
        if storeLocal {
            let meta = GroupSenderMeta(senderID: kodeID, senderName: senderName, alanKodi: alanKodi ? true : nil, alanLightning: kind == "alanLightning" ? true : nil)
            messages.append(hydrateMediaMessage(ChatMessage(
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
            )))
            persist()
        }
        let blobPlain: Data?
        if let groupID {
            let wire = GroupWireMessage(groupID: groupID, messageID: messageID, text: text, senderName: senderName, senderID: kodeID, kind: kind, replyTo: replyTo, targetID: targetID, createdAt: now.timeIntervalSince1970, signature: signature, poll: poll, pollVote: pollVote)
            blobPlain = try? JSONEncoder().encode(wire)
        } else {
            let wire = AlanRoomWireMessage(alanID: alanID ?? "", roomID: roomID ?? "", messageID: messageID, text: text, senderName: senderName, senderID: kodeID, kind: kind, replyTo: replyTo, targetID: targetID, createdAt: now.timeIntervalSince1970, signature: signature, poll: poll, pollVote: pollVote, alanKodi: alanKodi ? true : nil, lightningTo: lightningTo, lightningSig: lightningSig)
            blobPlain = try? JSONEncoder().encode(wire)
        }
        guard let blobPlain, let sealed = try? GroupCrypto.seal(blobPlain, groupKey: key) else {
            if storeLocal { markStatus(messageID, .failed) }
            return
        }
        let envelopeID = Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        if storeLocal && !settings.demoMode {
            outbox.append(OutboxItem(messageID: messageID, mailbox: mailbox, envelopeID: envelopeID, blob: sealed, attempts: 0))
            flushOutbox()
        } else {
            relay.put(mailbox: mailbox, id: envelopeID, blob: sealed) { [weak self] ok in
                if storeLocal { self?.markStatus(messageID, ok ? .sent : .failed) }
            }
        }
        if storeLocal, kind == "text" || kind == "gif" || kind == "voice" {
            publishChatHistory(
                threadID: threadID,
                messageID: messageID,
                kind: ChatHistoryRecordKind.message,
                text: text,
                senderName: senderName,
                replyTo: replyTo
            )
        }
        if kind == "edit" {
            publishChatHistoryEdit(threadID: threadID, messageID: targetID ?? messageID, text: text)
        }
        if kind == "delete" {
            publishChatHistoryDelete(threadID: threadID, messageID: targetID ?? text)
        }
        if kind != "pin" && kind != "unpin" && kind != "pollVote" && kind != "reaction" && kind != "edit" && kind != "delete" && kind != "voiceListened" && kind != "avatar" {
            notifyThreadPush(
                threadID: threadID,
                messageID: messageID,
                messageKind: kind,
                text: text,
                groupID: groupID,
                alanID: alanID
            )
        }
    }

    private func notifyThreadPush(
        threadID: String,
        messageID: String,
        messageKind: String,
        text: String,
        groupID: String?,
        alanID: String?
    ) {
        let members: [GroupMember]
        if let groupID, let group = groups.first(where: { $0.id == groupID }) {
            members = group.members
        } else if let alanID, let alan = alanlar.first(where: { $0.id == alanID }) {
            members = alan.members
        } else {
            return
        }
        let split = PushNotificationRules.partitionThreadRecipients(
            members: members,
            selfID: kodeID,
            text: text
        ) { member in
            self.relayIdentity(for: member.signingPub)
                ?? self.contacts.first(where: { $0.id == member.id }).flatMap { self.relayIdentity(for: $0.signingPub) }
        }
        let baseKind = PushNotificationRules.threadKind(isGroup: groupID != nil, messageKind: messageKind, text: text)
        let senderName = profile.displayName.isEmpty ? kodeID : profile.displayName
        let threadTitle: String = {
            if let groupID, let group = groups.first(where: { $0.id == groupID }) { return group.name }
            if let alanID, let alan = alanlar.first(where: { $0.id == alanID }) { return alan.name }
            return ""
        }()
        let target = groupID != nil ? "group" : "alan"
        let preview = sealedPushPreview(
            threadID: threadID,
            senderName: senderName,
            text: text,
            target: target,
            threadTitle: threadTitle
        )
        let conversation = conversationID(for: threadID)
        let roomID = threadID.hasPrefix("a:") ? threadID.split(separator: ":").map(String.init).last : nil
        if !split.mentioned.isEmpty {
            Task {
                await self.relay.sendPushNotify(
                    to: split.mentioned,
                    kind: PushNotificationKind.mention.rawValue,
                    eventId: "\(messageID):m",
                    threadId: threadID,
                    previewCipher: preview,
                    conversation: conversation,
                    targetType: target,
                    groupID: groupID,
                    alanID: alanID,
                    roomID: roomID
                )
            }
        }
        if !split.regular.isEmpty {
            Task {
                await self.relay.sendPushNotify(
                    to: split.regular,
                    kind: baseKind.rawValue,
                    eventId: messageID,
                    threadId: threadID,
                    previewCipher: preview,
                    conversation: conversation,
                    targetType: target,
                    groupID: groupID,
                    alanID: alanID,
                    roomID: roomID
                )
            }
        }
    }

    func startGroupCall(_ group: KodeGroup, announce: Bool = true, callID: String? = nil) {
        startSharedSFUCall(title: group.name, roomSeed: "group-\(group.id)", contactID: "g:\(group.id)", announce: announce, callID: callID)
    }

    func createAlan(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let alan = KodeAlan(
            id: UUID().uuidString,
            name: trimmed,
            detail: AlanDefaults.welcomeDescription,
            key: GroupCrypto.freshKey(),
            inviteCode: Self.freshInviteCode(),
            members: [GroupMember(id: kodeID, role: .admin, displayName: profile.displayName.isEmpty ? kodeID : profile.displayName, signingPub: identity.publicIdentity.signing)],
            rooms: [
                KodeAlanRoom(id: UUID().uuidString, name: "genel", kind: "text"),
                KodeAlanRoom(id: UUID().uuidString, name: "Ses", kind: "voice"),
            ],
            createdAt: Date()
        )
        if let existing = alanlar.first(where: { $0.name == trimmed && $0.members.contains(where: { $0.id == kodeID && $0.role == .admin }) }) {
            pendingOpenAlanID = existing.id
            publishAlanInvite(existing)
            return
        }
        alanlar.insert(alan, at: 0)
        noteLatestAlan(alan.id)
        persist()
        reportQuestEvent("alan_created")
        publishAlanInvite(alan)
        publishCircle(alan)
        watchSocialMailboxes()
        scheduleBackupSync(immediate: true)
    }

    func sparkHelperContext() -> SparkHelperContext {
        let remaining = questState.quests.filter { !$0.claimed }.map(\.title)
        let snapshots = alanlar.map { alan in
            SparkHelperAlanSnapshot(
                name: alan.name,
                memberCount: alan.members.count,
                roomCount: alan.rooms.count,
                seatedCount: masaPreviewIdentities(for: alan).count,
                seatMax: 8
            )
        }
        return SparkHelperContext(
            remainingQuestTitles: remaining,
            claimableQuestCount: questState.claimableCount,
            sparkBalanceText: SparkPoints.displayText(fifths: sparkBalanceFifths),
            alanlar: snapshots,
            ownedAlanCount: alanlar.count
        )
    }

    func addAlanRoom(alanID: String, name: String, kind: String = "text") {
        guard let idx = alanlar.firstIndex(where: { $0.id == alanID }) else { return }
        guard alanlar[idx].canModerate(kodeID) else { return }
        guard alanlar[idx].rooms.count < KodeLimits.roomsPerAlanMax else {
            toast = "Bir alanda en fazla 8 oda olabilir"
            return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        alanlar[idx].rooms.append(KodeAlanRoom(id: UUID().uuidString, name: trimmed, kind: kind == "voice" ? "voice" : "text"))
        alanlar[idx].profileUpdatedAt = Date()
        persist()
        publishAlanInvite(alanlar[idx])
        syncAlanCard(alanlar[idx])
        watchSocialMailboxes()
    }

    func updateAlanProfile(alanID: String, name: String, detail: String, iconJPEG: Data?, iconStyle: String? = nil, coverJPEG: Data? = nil, iconFrameStyle: String? = nil, inviteCardStyle: String? = nil, coverEdit: AlanCoverEdit = .unchanged) {
        guard let idx = alanlar.firstIndex(where: { $0.id == alanID }) else { return }
        guard alanlar[idx].members.first(where: { $0.id == kodeID })?.role == .admin else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            toast = "Alan adı gerekli"
            return
        }
        alanlar[idx].name = trimmed
        alanlar[idx].detail = String(detail.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140))
        alanlar[idx].iconStyle = nil
        alanlar[idx].iconJPEG = normalizedAlanIcon(iconJPEG)
        _ = iconStyle
        let previousCoverID = alanlar[idx].coverObjectID
        let previousPreview = alanlar[idx].coverJPEG
        if case .remove = coverEdit {
            alanlar[idx].coverJPEG = nil
            alanlar[idx].coverObjectID = nil
        }
        if case .replace(let source) = coverEdit {
            alanlar[idx].coverJPEG = MediaSanitizer.alanCoverPreviewJPEG(from: source) ?? previousPreview
            if let previousCoverID {
                alanCoverHQ.removeValue(forKey: previousCoverID)
                alanCoverImages.removeValue(forKey: previousCoverID)
            }
        }
        alanlar[idx].iconFrameStyle = nil
        _ = iconFrameStyle
        let previousCard = alanlar[idx].inviteCardStyle
        alanlar[idx].inviteCardStyle = SparkInviteCardStyle.classic.rawValue
        if inviteCardStyle == nil, previousCard == nil {
            alanlar[idx].inviteCardStyle = nil
        }
        alanlar[idx].profileUpdatedAt = Date()
        alanlar[idx] = styledAlanForOutgoing(alanlar[idx])
        persist()
        publishAlanInvite(alanlar[idx])
        syncAlanCard(alanlar[idx])
        let saved = alanlar[idx]
        if coverEdit != .unchanged {
            alanCoverSaveGeneration[alanID, default: 0] += 1
        }
        let generation = alanCoverSaveGeneration[alanID] ?? 0
        Task { await self.syncAlanCoverObject(saved, previousID: previousCoverID, previousPreview: previousPreview, edit: coverEdit, generation: generation) }
    }

    func syncAlanCoverObject(_ alan: KodeAlan, previousID: String?, previousPreview: Data?, edit: AlanCoverEdit, generation: Int) async {
        switch edit {
        case .unchanged:
            return
        case .remove:
            if let previousID {
                await coverCalls.dropAlanCover(id: previousID)
                alanCoverHQ.removeValue(forKey: previousID)
            }
            guard alanCoverSaveGeneration[alan.id] == generation,
                  let live = alanlar.firstIndex(where: { $0.id == alan.id }) else { return }
            alanlar[live].coverJPEG = nil
            alanlar[live].coverObjectID = nil
            persist()
            publishAlanInvite(alanlar[live])
            syncAlanCard(alanlar[live])
        case .replace(let source):
            guard let hq = MediaSanitizer.alanCoverHQJPEG(from: source),
                  let sealed = try? GroupCrypto.sealRaw(hq, groupKey: alan.key) else {
                if alanCoverSaveGeneration[alan.id] == generation {
                    if let live = alanlar.firstIndex(where: { $0.id == alan.id }) {
                        alanlar[live].coverJPEG = previousPreview
                        alanlar[live].coverObjectID = previousID
                        persist()
                    }
                    toast = "Kapak yüklenemedi. Eski kapak duruyor, yeniden deneyin."
                }
                return
            }
            let objectID = Self.freshAlanCoverObjectID()
            let uploaded = await coverCalls.putAlanCover(id: objectID, blob: sealed)
            guard alanCoverSaveGeneration[alan.id] == generation else {
                if uploaded { await coverCalls.dropAlanCover(id: objectID) }
                return
            }
            guard uploaded, let live = alanlar.firstIndex(where: { $0.id == alan.id }) else {
                if alanCoverSaveGeneration[alan.id] == generation,
                   let live = alanlar.firstIndex(where: { $0.id == alan.id }) {
                    alanlar[live].coverJPEG = previousPreview
                    alanlar[live].coverObjectID = previousID
                    persist()
                }
                toast = "Kapak yüklenemedi. Eski kapak duruyor, yeniden deneyin."
                return
            }
            alanlar[live].coverJPEG = MediaSanitizer.alanCoverPreviewJPEG(from: source) ?? previousPreview
            alanlar[live].coverObjectID = objectID
            rememberAlanCover(objectID, data: hq)
            persist()
            publishAlanInvite(alanlar[live])
            syncAlanCard(alanlar[live])
            if let previousID, previousID != objectID {
                await coverCalls.dropAlanCover(id: previousID)
                alanCoverHQ.removeValue(forKey: previousID)
            }
        }
    }

    private var coverCalls: AlanCoverTransport {
        coverTransport ?? RelayAlanCoverTransport(relay: relay)
    }

    func refreshAlanCover(_ alan: KodeAlan) async {
        guard let objectID = alan.coverObjectID, alanCoverHQ[objectID] == nil else { return }
        guard let sealed = await coverCalls.getAlanCover(id: objectID),
              let plain = try? GroupCrypto.open(sealed, groupKey: alan.key) else { return }
        rememberAlanCover(objectID, data: plain)
    }

    func displayedAlanCover(_ alan: KodeAlan) -> Data? {
        if let objectID = alan.coverObjectID, let hq = alanCoverHQ[objectID] { return hq }
        if alan.coverObjectID != nil {
            Task { await refreshAlanCover(alan) }
        }
        return alan.coverJPEG
    }

    func displayedAlanCoverImage(_ alan: KodeAlan) -> UIImage? {
        let key = alan.coverObjectID ?? "preview:\(alan.id)"
        if let image = alanCoverImages[key] { return image }
        guard let data = displayedAlanCover(alan) else { return nil }
        decodeAlanCover(key: key, data: data)
        return alanCoverImages[key]
    }

    private func decodeAlanCover(key: String, data: Data) {
        Task.detached(priority: .userInitiated) {
            let image = UIImage(data: data)
            await MainActor.run {
                guard let image else { return }
                self.alanCoverImages[key] = image
                if self.alanCoverImages.count > 8, let oldest = self.alanCoverImages.keys.first(where: { $0 != key }) {
                    self.alanCoverImages.removeValue(forKey: oldest)
                }
            }
        }
    }

    private func rememberAlanCover(_ objectID: String, data: Data) {
        alanCoverHQ[objectID] = data
        if alanCoverHQ.count > 8, let oldest = alanCoverHQ.keys.first(where: { $0 != objectID }) {
            alanCoverHQ.removeValue(forKey: oldest)
            alanCoverImages.removeValue(forKey: oldest)
        }
        decodeAlanCover(key: objectID, data: data)
    }

    static func freshAlanCoverObjectID() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    func renameAlanRoom(alanID: String, roomID: String, name: String) {
        guard let idx = alanlar.firstIndex(where: { $0.id == alanID }),
              alanlar[idx].canAdminister(kodeID),
              let room = alanlar[idx].rooms.firstIndex(where: { $0.id == roomID }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        alanlar[idx].rooms[room].name = trimmed
        persist()
        publishAlanInvite(alanlar[idx])
        syncAlanCard(alanlar[idx])
    }

    func canDeleteAlanRoom(alan: KodeAlan, roomID: String) -> Bool {
        AlanRoomRules.canDelete(
            roomID: roomID,
            chatRoomIDs: alan.chatRooms.map(\.id),
            allRoomIDs: alan.rooms.map(\.id),
            isAdmin: alan.members.first(where: { $0.id == kodeID })?.role == .admin
        )
    }

    func deleteAlanRoom(alanID: String, roomID: String) {
        guard let idx = alanlar.firstIndex(where: { $0.id == alanID }),
              alanlar[idx].members.first(where: { $0.id == kodeID })?.role == .admin else { return }
        guard canDeleteAlanRoom(alan: alanlar[idx], roomID: roomID) else {
            toast = "Genel oda silinemez"
            return
        }
        if hangoutAlanID == alanID, hangoutRoomID == roomID { endCall(localOnly: false, missed: false, reason: "alan-room-deleted", path: "deleteAlanRoom") }
        alanlar[idx].rooms.removeAll { $0.id == roomID }
        alanlar[idx].deletedRoomIDs = AlanRoomRules.mergeTombstones(alanlar[idx].deletedRoomIDs, [roomID])
        alanlar[idx].profileUpdatedAt = Date()
        clearThread(CallChrome.alanRoomContactID(alanID: alanID, roomID: roomID))
        toast = "Oda silindi"
        persist()
        publishAlanInvite(alanlar[idx])
        syncAlanCard(alanlar[idx])
        watchSocialMailboxes()
    }

    func moveAlanRooms(alanID: String, from: IndexSet, to: Int) {
        guard let idx = alanlar.firstIndex(where: { $0.id == alanID }),
              alanlar[idx].canModerate(kodeID) else { return }
        alanlar[idx].rooms.move(fromOffsets: from, toOffset: to)
        persist()
        publishAlanInvite(alanlar[idx])
        syncAlanCard(alanlar[idx])
    }

    func shiftAlanRoom(alanID: String, roomID: String, delta: Int) {
        guard let idx = alanlar.firstIndex(where: { $0.id == alanID }),
              alanlar[idx].canModerate(kodeID),
              let room = alanlar[idx].rooms.firstIndex(where: { $0.id == roomID }) else { return }
        let next = room + delta
        guard alanlar[idx].rooms.indices.contains(next) else { return }
        alanlar[idx].rooms.swapAt(room, next)
        persist()
        publishAlanInvite(alanlar[idx])
        syncAlanCard(alanlar[idx])
    }

    func setAlanMemberRole(_ memberID: String, alanID: String, role: GroupRole) {
        guard let idx = alanlar.firstIndex(where: { $0.id == alanID }),
              alanlar[idx].canAdminister(kodeID),
              memberID != kodeID,
              let member = alanlar[idx].members.firstIndex(where: { $0.id == memberID }) else { return }
        guard role == .admin || role == .moderator || role == .member else { return }
        alanlar[idx].members[member].role = role
        persist()
        publishAlanInvite(alanlar[idx])
        syncAlanCard(alanlar[idx])
        relay.moderateCircle(id: alanID, action: "role", target: relayIdentity(for: alanlar[idx].members[member].signingPub) ?? "", role: role.rawValue)
    }

    func muteAlan(_ alan: KodeAlan, muted: Bool) {
        for room in alan.rooms {
            muteChat(CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id), option: muted ? "forever" : "off")
        }
    }

    func isAlanMuted(_ alan: KodeAlan) -> Bool {
        alan.rooms.contains { isChatMuted(CallChrome.alanRoomContactID(alanID: alan.id, roomID: $0.id)) }
    }

    func normalizedAlanIcon(_ data: Data?) -> Data? {
        guard let data, !data.isEmpty else { return nil }
        if data.count <= InviteCardDisplay.maxAlanIconBytes { return data }
        return MediaSanitizer.alanIconJPEG(from: data)
    }

    func normalizedAlanCover(_ data: Data?) -> Data? {
        guard let data, !data.isEmpty else { return nil }
        if data.count <= InviteCardDisplay.maxAlanCoverBytes { return data }
        return MediaSanitizer.alanCoverJPEG(from: data)
    }

    func normalizedAlan(_ alan: KodeAlan) -> KodeAlan {
        var copy = alan
        copy.dropDeletedRooms()
        copy.iconJPEG = normalizedAlanIcon(alan.iconJPEG)
        copy.iconStyle = nil
        copy.iconFrameStyle = nil
        copy.inviteCardStyle = nil
        copy.coverJPEG = normalizedAlanCover(alan.coverJPEG)
        return copy
    }

    func styledAlanForOutgoing(_ alan: KodeAlan) -> KodeAlan {
        normalizedAlan(alan)
    }

    func refreshAdminAlanMistikStyles() {
        var updated: [KodeAlan] = []
        for idx in alanlar.indices {
            guard alanlar[idx].members.contains(where: { $0.id == kodeID && $0.role == .admin }) else { continue }
            let styled = styledAlanForOutgoing(alanlar[idx])
            if styled != alanlar[idx] {
                alanlar[idx] = styled
                updated.append(styled)
            }
        }
        guard !updated.isEmpty else { return }
        persist()
        for alan in updated {
            publishAlanInvite(alan)
            syncAlanCard(alan)
        }
    }

    @discardableResult
    func normalizeStoredAlanIcons() -> Bool {
        var changed = false
        for idx in alanlar.indices {
            if alanlar[idx].iconStyle != nil || alanlar[idx].iconFrameStyle != nil || alanlar[idx].inviteCardStyle != nil {
                alanlar[idx].iconStyle = nil
                alanlar[idx].iconFrameStyle = nil
                alanlar[idx].inviteCardStyle = nil
                changed = true
            }
            if let data = alanlar[idx].iconJPEG, data.count > InviteCardDisplay.maxAlanIconBytes {
                alanlar[idx].iconJPEG = MediaSanitizer.alanIconJPEG(from: data)
                changed = true
            }
            if let data = alanlar[idx].coverJPEG, data.count > InviteCardDisplay.maxAlanCoverBytes {
                alanlar[idx].coverJPEG = MediaSanitizer.alanCoverJPEG(from: data)
                changed = true
            }
        }
        for idx in pendingInvites.indices {
            if let data = pendingInvites[idx].alan?.iconJPEG, data.count > InviteCardDisplay.maxAlanIconBytes {
                pendingInvites[idx].alan?.iconJPEG = MediaSanitizer.alanIconJPEG(from: data)
                changed = true
            }
        }
        return changed
    }

    private func syncAlanCard(_ alan: KodeAlan) {
        let safeAlan = styledAlanForOutgoing(alan)
        if let blob = try? JSONEncoder().encode(AlanInviteCard(alan: safeAlan, inviteID: nil, expiresAt: Date().addingTimeInterval(7 * 24 * 3600))),
           let sealed = try? GroupCrypto.seal(blob, groupKey: safeAlan.key) {
            relay.put(mailbox: alanMembershipMailbox(safeAlan), id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed)
        }
        for member in safeAlan.members where member.id != kodeID {
            if let contact = contacts.first(where: { $0.id == member.id }),
               let data = try? JSONEncoder().encode(AlanInviteCard(alan: safeAlan)) {
                transmit(kind: .alan, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
    }

    private func mergeIncomingAlan(_ incoming: KodeAlan, into existing: KodeAlan) -> KodeAlan {
        let incomingSafe = normalizedAlan(incoming)
        let existingSafe = normalizedAlan(existing)
        let incomingTime = incomingSafe.profileUpdatedAt ?? .distantPast
        let existingTime = existingSafe.profileUpdatedAt ?? .distantPast
        var merged: KodeAlan
        if existingTime > incomingTime {
            merged = existingSafe
            for room in incomingSafe.rooms where !merged.rooms.contains(where: { $0.id == room.id }) {
                merged.rooms.append(room)
            }
            for member in incomingSafe.members where !merged.members.contains(where: { $0.id == member.id }) {
                merged.members.append(member)
            }
        } else {
            merged = incomingSafe
            for member in existingSafe.members where !merged.members.contains(where: { $0.id == member.id }) {
                merged.members.append(member)
            }
        }
        merged.deletedRoomIDs = AlanRoomRules.mergeTombstones(existingSafe.deletedRoomIDs, incomingSafe.deletedRoomIDs)
        merged = normalizedAlan(merged)
        let kept = Set(merged.rooms.map(\.id))
        for room in existingSafe.rooms where !kept.contains(room.id) && merged.deletedRoomIDs.contains(room.id) {
            if hangoutAlanID == merged.id, hangoutRoomID == room.id { endCall(localOnly: false, missed: false, reason: "alan-room-removed", path: "mergeAlan") }
            clearThread(CallChrome.alanRoomContactID(alanID: merged.id, roomID: room.id))
        }
        return merged
    }

    func previewAlanInvite(code: String) async -> AlanInviteCard? {
        let normalized = AlanInvite.normalize(code)
        let exists = await withCheckedContinuation { continuation in
            relay.peekAlanInvite(code: normalized) { continuation.resume(returning: $0) }
        }
        guard exists else { return nil }
        let blob: Data? = await withCheckedContinuation { continuation in
            relay.takeAlanInvite(slot: alanSlot(normalized)) { continuation.resume(returning: $0) }
        }
        guard let blob,
              let plain = try? PacketPadding.unpad(blob),
              let card = try? JSONDecoder().decode(AlanInviteCard.self, from: plain) else { return nil }
        return card
    }

    func markLinkCard(_ messageID: String, status: String) {
        if let idx = messages.firstIndex(where: { $0.id == messageID }) {
            messages[idx].payloadJSON = status
            persist()
        }
    }

    func joinAlan(code: String) {
        guard let normalized = AlanInvite.code(from: code) else {
            toast = "Davet bağlantısı geçersiz"
            return
        }
        let slot = alanSlot(normalized)
        relay.takeAlanInvite(slot: slot) { [weak self] blob in
            guard let self else { return }
            guard let blob,
                  let plain = try? PacketPadding.unpad(blob),
                  let card = try? JSONDecoder().decode(AlanInviteCard.self, from: plain) else {
                self.toast = "Alan daveti bulunamadı. Kodu kontrol edip yeniden deneyin."
                return
            }
            if let expires = card.expiresAt, expires < Date() {
                self.toast = "Davetin süresi dolmuş"
                return
            }
            self.acceptAlan(card.alan, announce: true)
        }
    }

    func inviteToAlan(_ contact: Contact, alan: KodeAlan) {
        guard alan.members.first(where: { $0.id == kodeID })?.role == .admin else {
            toast = "Yalnızca yönetici davet edebilir"
            return
        }
        guard alan.members.count < KodeLimits.alanMembersMax else {
            toast = "Alan dolu"
            return
        }
        let safeAlan = styledAlanForOutgoing(alan)
        if let idx = alanlar.firstIndex(where: { $0.id == safeAlan.id }) {
            alanlar[idx].iconJPEG = safeAlan.iconJPEG
            alanlar[idx].coverJPEG = safeAlan.coverJPEG
            alanlar[idx].iconFrameStyle = safeAlan.iconFrameStyle
            alanlar[idx].inviteCardStyle = safeAlan.inviteCardStyle
        }
        let invite = PendingInvite(
            id: UUID().uuidString,
            kind: "alan",
            title: safeAlan.name,
            peerID: contact.id,
            peerName: contact.shownName,
            outgoing: true,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(7 * 24 * 3600),
            group: nil,
            alan: safeAlan,
            status: "pending"
        )
        for old in pendingInvites where old.kind == "alan" && old.peerID == contact.id && old.alan?.id == safeAlan.id && old.status == "pending" {
            updateInvite(old.id, status: "superseded")
        }
        pendingInvites.insert(invite, at: 0)
        appendInviteMessage(invite, contactID: contact.id, outgoing: true)
        sendInviteCard(invite, to: contact)
        publishAlanInvite(safeAlan)
        persist()
        toast = "Davet gönderildi"
    }

    func inviteFriendsToAlan(_ contacts: [Contact], alan: KodeAlan) {
        let members = Set(alan.members.map(\.id))
        let room = max(0, KodeLimits.alanMembersMax - alan.members.count)
        let chosen = contacts.filter { !members.contains($0.id) && $0.friendship == "friends" && !$0.blocked }
        guard !chosen.isEmpty else { return }
        guard chosen.count <= room else {
            toast = "Alan dolu"
            return
        }
        for contact in chosen.prefix(room) {
            inviteToAlan(contact, alan: alan)
        }
        toast = chosen.count == 1 ? "Davet gönderildi" : "\(chosen.count) davet gönderildi"
    }

    func acceptInvite(_ invite: PendingInvite) {
        guard !invite.isExpired else {
            toast = "Davetin süresi dolmuş"
            updateInvite(invite.id, status: "expired")
            return
        }
        if invite.kind == "group", var group = invite.group {
            if !group.members.contains(where: { $0.id == kodeID }) {
                guard GroupCrypto.canAddMember(currentCount: group.members.count) else {
                    toast = "Grup en fazla 8 kişi olabilir"
                    return
                }
                group.members.append(GroupMember(id: kodeID, role: .member, displayName: profile.displayName.isEmpty ? kodeID : profile.displayName, signingPub: identity.publicIdentity.signing))
            }
            if let idx = groups.firstIndex(where: { $0.id == group.id }) {
                groups[idx] = group
            } else {
                groups.insert(group, at: 0)
            }
            if let peer = contacts.first(where: { $0.id == invite.peerID }),
               let data = try? JSONEncoder().encode(GroupInviteCard(group: group, inviteID: invite.id, expiresAt: invite.expiresAt)) {
                transmit(kind: .group, body: data, to: peer, replyTo: nil, messageID: invite.id)
            }
            watchSocialMailboxes()
            broadcastGroupMembership(group)
            publishCircle(group)
            toast = "\(group.name) grubuna katıldınız"
        } else if invite.kind == "alan", let alan = invite.alan {
            acceptAlan(alan, announce: true)
            if let peer = contacts.first(where: { $0.id == invite.peerID }),
               let latest = alanlar.first(where: { $0.id == alan.id }),
               let data = try? JSONEncoder().encode(AlanInviteCard(alan: normalizedAlan(latest), inviteID: invite.id, expiresAt: invite.expiresAt)) {
                transmit(kind: .alan, body: data, to: peer, replyTo: nil, messageID: invite.id)
            }
            if let latest = alanlar.first(where: { $0.id == alan.id }) {
                broadcastAlanMembership(latest)
            }
        }
        updateInvite(invite.id, status: "accepted")
        reportQuestEvent("social_invite_completed")
        persist()
    }

    func declineInvite(_ invite: PendingInvite) {
        updateInvite(invite.id, status: "declined")
        persist()
        if let contact = contacts.first(where: { $0.id == invite.peerID }),
           let data = try? JSONEncoder().encode(["decline": invite.id, "kind": invite.kind]) {
            transmit(kind: invite.kind == "alan" ? .alan : .group, body: data, to: contact, replyTo: nil, messageID: invite.id)
        }
    }

    private func acceptAlan(_ incoming: KodeAlan, announce: Bool) {
        var alan = normalizedAlan(incoming)
        if alan.members.count >= KodeLimits.alanMembersMax, !alan.members.contains(where: { $0.id == kodeID }) {
            toast = "Alan dolu"
            return
        }
        if !alan.members.contains(where: { $0.id == kodeID }) {
            alan.members.append(GroupMember(id: kodeID, role: .member, displayName: profile.displayName.isEmpty ? kodeID : profile.displayName, signingPub: identity.publicIdentity.signing))
        }
        if let idx = alanlar.firstIndex(where: { $0.id == alan.id }) {
            alanlar[idx] = alan
        } else {
            alanlar.insert(alan, at: 0)
            noteLatestAlan(alan.id)
        }
        persist()
        watchSocialMailboxes()
        publishAlanInvite(alan)
        publishCircle(alan)
        broadcastAlanMembership(alan)
        pendingOpenAlanID = alan.id
        scheduleBackupSync(immediate: true)
        if announce { toast = "Alana katıldınız" }
        retryPendingAlanKodiWelcomes()
    }

    func alanMembershipMailbox(_ alan: KodeAlan) -> String {
        GroupCrypto.mailboxToken(groupKey: alan.key)
    }

    func broadcastAlanMembership(_ alan: KodeAlan) {
        let safeAlan = normalizedAlan(alan)
        guard let blob = try? JSONEncoder().encode(AlanInviteCard(alan: safeAlan, inviteID: nil, expiresAt: Date().addingTimeInterval(7 * 24 * 3600))),
              let sealed = try? GroupCrypto.seal(blob, groupKey: safeAlan.key) else { return }
        relay.put(mailbox: alanMembershipMailbox(safeAlan), id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed)
        for member in safeAlan.members where member.id != kodeID {
            if let contact = contacts.first(where: { $0.id == member.id }),
               let data = try? JSONEncoder().encode(AlanInviteCard(alan: safeAlan, inviteID: nil, expiresAt: nil)) {
                transmit(kind: .alan, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
    }

    func broadcastGroupMembership(_ group: KodeGroup) {
        guard let blob = try? JSONEncoder().encode(GroupInviteCard(group: group, inviteID: nil, expiresAt: Date().addingTimeInterval(7 * 24 * 3600))),
              let sealed = try? GroupCrypto.seal(blob, groupKey: group.key) else { return }
        relay.put(mailbox: group.mailbox, id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed)
        for member in group.members where member.id != kodeID {
            if let contact = contacts.first(where: { $0.id == member.id }),
               let data = try? JSONEncoder().encode(GroupInviteCard(group: group, inviteID: nil, expiresAt: nil)) {
                transmit(kind: .group, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
    }

    func startAlanRoomCall(alan: KodeAlan, room: KodeAlanRoom, announce: Bool = false, callID: String? = nil) {
        startSharedSFUCall(
            title: "\(alan.name) · \(room.name)",
            roomSeed: "alan-\(alan.id)-\(room.id)",
            contactID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id),
            announce: announce,
            callID: callID
        )
        restoreVisibleChrome()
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

    func callDisplayName(for identity: String) -> String {
        if identity == localCallIdentity { return "Sen" }
        for group in groups {
            if let member = group.members.first(where: { member in
                guard let pub = member.signingPub else { return false }
                return SHA256.hash(data: pub).map { String(format: "%02x", $0) }.joined() == identity
            }) {
                return member.displayName
            }
        }
        for alan in alanlar {
            if let member = alan.members.first(where: { member in
                guard let pub = member.signingPub else { return false }
                return SHA256.hash(data: pub).map { String(format: "%02x", $0) }.joined() == identity
            }) {
                return member.displayName
            }
        }
        if let contact = contacts.first(where: { SHA256.hash(data: $0.signingPub).map { String(format: "%02x", $0) }.joined() == identity }) {
            return contact.shownName
        }
        return "Katılımcı"
    }

    var localCallIdentity: String {
        SHA256.hash(data: identity.publicIdentity.signing).map { String(format: "%02x", $0) }.joined()
    }

    var showsVoiceDebug: Bool {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    var voiceDebugLine: String {
        let session = sfu.sessionReady ? "SFU ok" : "SFU yok"
        let route = CallAudioController.shared.output.rawValue
        return "\(session) · yayın \(sfu.pushedTrackCount) · çekilen \(sfu.pulledTrackCount) · \(route)"
    }

    func refreshRoomSummary(alanID: String, roomID: String) async -> RosterSummary? {
        let room = alanRoomKey(alanID: alanID, roomID: roomID)
        if let demo = demoRoomOccupancy[room] { return demo }
        if let cached = rosterSummaries[room], Date().timeIntervalSince(cached.1) < 1.5 {
            return cached.0
        }
        guard let summary = await SFUClient.summary(room: room) else { return rosterSummaries[room]?.0 }
        rosterSummaries[room] = (summary, Date())
        return summary
    }

    @discardableResult
    func adminAlanlar() -> [KodeAlan] {
        alanlar.filter { $0.members.contains(where: { $0.id == kodeID && $0.role == .admin }) }
    }

    func storyInviteCode(in caption: String) -> String? {
        let lower = caption.lowercased()
        guard lower.contains("kode://a/") || lower.contains("/a/") else { return nil }
        let line = caption.split(separator: "\n").first { $0.lowercased().contains("/a/") }.map(String.init) ?? caption
        return AlanInvite.code(from: line)
    }

    func visibleStoryCaption(_ caption: String) -> String {
        caption
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { line in
                let text = String(line)
                let lower = text.lowercased()
                return !(lower.contains("kode://a/") || lower.contains("/a/"))
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func sparkAdminCommandReply(_ raw: String, alanID: String? = nil) -> (reply: String, pickAlan: Bool, confirmMemberID: String?, confirmAlanID: String?)? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        let admins = adminAlanlar()
        if lower.hasPrefix("yeni oda aç") || lower.hasPrefix("yeni oda ac") {
            guard !admins.isEmpty else { return ("Oda açmak için bir Alan yöneticisi olmalısın.", false, nil, nil) }
            let prefixCount = lower.hasPrefix("yeni oda aç") ? "yeni oda aç".count : "yeni oda ac".count
            let roomName = String(text.dropFirst(prefixCount)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !roomName.isEmpty else { return ("Oda adı yaz: yeni oda aç <ad>", false, nil, nil) }
            if alanID == nil && admins.count > 1 { return ("Hangi Alan için oda açayım?", true, nil, nil) }
            guard let alan = admins.first(where: { $0.id == (alanID ?? admins[0].id) }) else {
                return ("Bu Alan için yetkin yok.", false, nil, nil)
            }
            let before = alan.rooms.count
            addAlanRoom(alanID: alan.id, name: roomName)
            let after = alanlar.first(where: { $0.id == alan.id })?.rooms.count ?? before
            if after > before {
                return ("\(alan.name) alanına \(roomName) odası açıldı.", false, nil, nil)
            }
            return (toast ?? "Oda açılamadı.", false, nil, nil)
        }
        if lower.hasSuffix(" yönetici yap") || lower.hasSuffix(" yonetici yap") {
            guard !admins.isEmpty else { return ("Yönetici yapmak için bir Alan yöneticisi olmalısın.", false, nil, nil) }
            let suffix = lower.hasSuffix(" yönetici yap") ? " yönetici yap" : " yonetici yap"
            let person = String(text.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !person.isEmpty else { return ("Kişi adı yaz: <kişi> yönetici yap", false, nil, nil) }
            if alanID == nil && admins.count > 1 { return ("Hangi Alan için yönetici yapayım?", true, nil, nil) }
            guard let alan = admins.first(where: { $0.id == (alanID ?? admins[0].id) }) else {
                return ("Bu Alan için yetkin yok.", false, nil, nil)
            }
            let matches = alan.members.filter {
                $0.id != kodeID && $0.displayName.localizedCaseInsensitiveContains(person)
            }
            if matches.isEmpty { return ("\(alan.name) içinde \(person) bulunamadı.", false, nil, nil) }
            if matches.count > 1 { return ("Birden fazla eşleşme var. Tam adı yaz.", false, nil, nil) }
            let member = matches[0]
            if member.role == .admin { return ("\(member.displayName) zaten yönetici.", false, nil, nil) }
            return ("\(member.displayName) kişisini \(alan.name) alanında yönetici yapayım mı?", false, member.id, alan.id)
        }
        return nil
    }

    func jumpToAlanInvite(code: String) {
        let normalized = AlanInvite.normalize(code)
        selectedTab = 3
        if let alan = alanlar.first(where: { AlanInvite.normalize($0.inviteCode) == normalized }) {
            pendingOpenAlanID = alan.id
            return
        }
        joinAlan(code: normalized)
    }

    func publishFeed(caption: String, imageJPEG: Data?, story: Bool, alanInvite: KodeAlan? = nil, inviteHotspot: StoryInviteHotspot? = nil) async -> Bool {
        guard KodeLegal.termsAccepted else {
            toast = "Paylaşmak için Kullanım Koşulları'nı kabul etmelisin"
            return false
        }
        let kind = story ? "story" : "post"
        let baseID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let item = KodeFeedItem(
            id: inviteHotspot?.tagged(baseID) ?? baseID,
            authorID: kodeID,
            authorName: ownFeedAuthorName(),
            kind: kind,
            caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
            imageJPEG: imageJPEG,
            createdAt: Date(),
            expiresAt: FeedTTL.expiry(kind: kind),
            liked: false,
            comments: [],
            viewCount: 0,
            alanInviteCode: story ? alanInvite?.inviteCode : nil,
            alanInviteName: story ? alanInvite?.name : nil
        )
        var prepared = item
        if story, let alanInvite {
            publishAlanInvite(alanInvite)
        }
        if let imageJPEG {
            guard let compressed = MediaSanitizer.feedJPEG(from: imageJPEG) else {
                toast = "Fotoğraf hazırlanamadı"
                return false
            }
            prepared.imageJPEG = compressed
        }
        guard let plain = try? JSONEncoder().encode(prepared),
              let sealed = try? FeedCrypto.seal(plain, feedKey: localFeedKey()) else {
            toast = "Gönderi şifrelenemedi"
            return false
        }
        if sealed.count > 1_400_000 {
            toast = "Fotoğraf çok büyük. Daha küçük bir görsel seçin."
            return false
        }
        var upload = sealed
        var result = await relay.putFeedDetailed(id: prepared.id, kind: kind, blob: upload)
        if !result.ok, result.code == "too_large", let image = prepared.imageJPEG,
           let smaller = MediaSanitizer.feedJPEG(from: image, maxSide: 960, maxBytes: 420_000) {
            prepared.imageJPEG = smaller
            if let plain2 = try? JSONEncoder().encode(prepared),
               let sealed2 = try? FeedCrypto.seal(plain2, feedKey: localFeedKey()) {
                upload = sealed2
                result = await relay.putFeedDetailed(id: prepared.id, kind: kind, blob: upload)
            }
        }
        if !result.ok {
            try? await Task.sleep(nanoseconds: 700_000_000)
            result = await relay.putFeedDetailed(id: prepared.id, kind: kind, blob: upload)
        }
        if !result.ok {
            toast = feedUploadError(result.code, story: story)
            return false
        }
        feedItems.insert(prepared, at: 0)
        persist()
        shareFeedKeyAndNotice(prepared)
        return true
    }

    func feedUploadError(_ code: String?, story: Bool) -> String {
        switch code {
        case "too_large": return "Fotoğraf sunucu sınırını aşıyor"
        case "feed_unavailable": return "Akış şu an kullanılamıyor"
        case "region_not_allowed": return "KODE şu an yalnızca Türkiye'de kullanılabilir."
        case "rate_limited": return "Çok hızlı denendi. Biraz sonra yeniden deneyin."
        default: return story ? "Hikâye yüklenemedi. Yeniden deneyin." : "Gönderi yüklenemedi. Yeniden deneyin."
        }
    }

    func acceptWorldRules() {
        worldRulesAccepted = true
        UserDefaults.standard.set(true, forKey: "kode.worldRulesAccepted")
        showWorldRules = false
    }

    func publishWorldStory(caption: String, imageJPEG: Data, alanInvite: KodeAlan? = nil, inviteHotspot: StoryInviteHotspot? = nil) async -> Bool {
        guard KodeLegal.termsAccepted else {
            toast = "Paylaşmak için Kullanım Koşulları'nı kabul etmelisin"
            return false
        }
        guard worldRulesAccepted else {
            showWorldRules = true
            toast = "KODE World kurallarını kabul etmelisin"
            return false
        }
        guard let compressed = MediaSanitizer.feedJPEG(from: imageJPEG, maxSide: 1280, maxBytes: WorldStories.maxBytes) else {
            toast = "Fotoğraf hazırlanamadı"
            return false
        }
        let baseID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let id = inviteHotspot?.tagged(baseID) ?? baseID
        var worldCaption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        if let alanInvite {
            publishAlanInvite(alanInvite)
            let link = AlanInvite.link(for: alanInvite.inviteCode)
            worldCaption = worldCaption.isEmpty ? link : String((link + "\n" + worldCaption).prefix(280))
        }
        let result = await relay.putWorldStory(
            id: id,
            name: ownFeedAuthorName(),
            caption: worldCaption,
            jpeg: compressed,
            acceptRules: true
        )
        if !result.ok {
            toast = worldUploadError(result.code)
            return false
        }
        reportQuestEvent("world_story")
        await refreshWorldStories(reset: true)
        return true
    }

    private func worldUploadError(_ code: String?) -> String {
        switch code {
        case "too_large": return "Fotoğraf sunucu sınırını aşıyor"
        case "world_daily_limit": return "Bugün en fazla 10 KODE World hikâyesi paylaşabilirsin"
        case "world_rules_required": return "KODE World kurallarını kabul etmelisin"
        case "feed_unavailable": return "KODE World şu an kullanılamıyor"
        case "rate_limited": return "Çok hızlı denendi. Biraz sonra yeniden deneyin."
        default: return "KODE World hikâyesi yüklenemedi"
        }
    }

    func refreshWorldStories(reset: Bool) async {
        if reset {
            worldCursor = nil
            worldStories = []
        }
        worldLoading = true
        defer { worldLoading = false }
        worldBlockedIDs = Set(await relay.listWorldBlocks())
        let page = await relay.listWorldStories(cursor: reset ? nil : worldCursor, limit: WorldStories.pageSize)
        worldCursor = page.nextCursor
        for row in page.items {
            guard let id = row["id"] as? String, !worldStories.contains(where: { $0.id == id }) else { continue }
            let author = row["author"] as? String ?? ""
            if worldBlockedIDs.contains(author) { continue }
            worldStories.append(
                WorldStory(
                    id: id,
                    authorID: author,
                    authorName: row["name"] as? String ?? "KODE",
                    caption: row["caption"] as? String ?? "",
                    imageJPEG: nil,
                    createdAt: Self.worldDate(row["createdAt"]),
                    expiresAt: Self.worldDate(row["expiresAt"]),
                    sparkCount: RelayClient.jsonInt(row["sparkCount"]) ?? 0,
                    sparkedByMe: row["sparkedByMe"] as? Bool ?? false,
                    isOwn: row["isOwn"] as? Bool
                )
            )
        }
        if let first = worldStories.first {
            await prefetchWorld(around: first.id)
        }
    }

    private static func worldDate(_ value: Any?) -> Date {
        let raw: Double
        if let number = value as? Double { raw = number }
        else if let number = value as? Int { raw = Double(number) }
        else if let number = value as? NSNumber { raw = number.doubleValue }
        else { raw = 0 }
        return Date(timeIntervalSince1970: raw / 1000)
    }

    func prefetchWorld(around id: String) async {
        guard let index = worldStories.firstIndex(where: { $0.id == id }) else { return }
        let targets = [index, index + 1, index + 2].filter { worldStories.indices.contains($0) }
        for target in targets where worldStories[target].imageJPEG == nil {
            if let data = await relay.getWorldStory(id: worldStories[target].id) {
                worldStories[target].imageJPEG = data
            }
        }
        if index >= worldStories.count - 2, worldCursor != nil, !worldLoading {
            await refreshWorldStories(reset: false)
        }
    }

    func isOwnWorldStory(_ story: WorldStory) -> Bool {
        WorldStories.isOwnStory(authorID: story.authorID, ownIdentity: ownRelayIdentity, serverIsOwn: story.isOwn)
    }

    /// Sends one Spark to another person's KODE World story. Each World Spark is worth 0,2 Spark point.
    func sparkWorldStory(_ story: WorldStory) {
        guard let idx = worldStories.firstIndex(where: { $0.id == story.id }) else { return }
        let live = worldStories[idx]
        guard WorldStories.canSpark(authorID: live.authorID, ownIdentity: ownRelayIdentity, sparkedByMe: live.sparkedByMe, serverIsOwn: live.isOwn) else { return }
        worldStories[idx].sparkedByMe = true
        worldStories[idx].sparkCount += 1
        haptics.softTick()
        playSparkCollect(messageID: "world-spark-\(story.id)", credit: false)
        Task {
            let result = await relay.sparkWorldStory(id: story.id)
            if result.ok || result.code == "duplicate_spark" {
                if let count = result.sparkCount, let i = worldStories.firstIndex(where: { $0.id == story.id }) {
                    worldStories[i].sparkCount = max(count, worldStories[i].sparkedByMe ? 1 : 0)
                }
                return
            }
            if let i = worldStories.firstIndex(where: { $0.id == story.id }) {
                worldStories[i].sparkedByMe = false
                worldStories[i].sparkCount = max(0, worldStories[i].sparkCount - 1)
            }
            switch result.code {
            case "self_spark":
                break
            case "world_missing":
                toast = "Bu hikâye artık kullanılamıyor"
            case "rate_limited":
                toast = "Çok hızlı denendi. Biraz sonra yeniden deneyin."
            default:
                toast = "Spark gönderilemedi. Yeniden deneyin."
            }
        }
    }

    func deleteWorldStory(_ story: WorldStory) async {
        guard isOwnWorldStory(story) else { return }
        if await relay.deleteWorldStory(id: story.id) {
            worldStories.removeAll { $0.id == story.id }
        }
    }

    func reportWorldStory(_ story: WorldStory, reason: String) async {
        let result = await relay.reportWorldStory(id: story.id, reason: reason)
        if result.code == "duplicate_report" {
            toast = "Bu hikâyeyi zaten şikayet ettin"
            return
        }
        if result.ok {
            toast = "Şikayet alındı"
            worldStories.removeAll { $0.id == story.id }
        } else {
            toast = "Şikayet gönderilemedi"
        }
    }

    func blockWorldAuthor(_ authorID: String) async {
        worldBlockedIDs.insert(authorID)
        worldStories.removeAll { $0.authorID == authorID }
        await relay.setWorldBlock(target: authorID, blocked: true)
        if let contact = contacts.first(where: { $0.id == authorID }) {
            setBlocked(contact, true)
        }
        toast = "Engellendi"
    }

    func syncWorldBlock(_ target: String, blocked: Bool) async {
        await relay.setWorldBlock(target: target, blocked: blocked)
        if blocked {
            worldBlockedIDs.insert(target)
            worldStories.removeAll { $0.authorID == target }
        } else {
            worldBlockedIDs.remove(target)
        }
    }

    func refreshFeed() async {
        feedLoading = feedItems.isEmpty
        defer { feedLoading = false }
        feedItems.removeAll { $0.isExpired }
        shareFeedKeyWithFriends()
        for notice in pendingFeedNotices {
            await fetchFeedItem(notice)
        }
        for contact in mutualFeedFriends() {
            await pullFriendFeed(contact)
        }
        for item in feedItems where !item.isExpired {
            await refreshFeedReactions(item)
        }
        await refreshSparkCount()
        persist()
    }

    private func mutualFeedFriends() -> [Contact] {
        let peers = contacts.map { FeedVisibility.Peer(id: $0.id, friendship: $0.friendship, blocked: $0.blocked) }
        let ids = Set(FeedVisibility.fanOutIDs(peers))
        return contacts.filter { ids.contains($0.id) }
    }

    private func shareFeedKeyWithFriends() {
        let keyCard = FeedKeyCard(authorID: kodeID, feedKey: localFeedKey())
        guard let data = try? JSONEncoder().encode(keyCard) else { return }
        for contact in mutualFeedFriends() {
            transmit(kind: .feed, body: data, to: contact, replyTo: nil, messageID: nil)
        }
    }

    private func pullFriendFeed(_ contact: Contact) async {
        guard let author = relayIdentity(for: contact.signingPub) else { return }
        let ids = await relay.listFeed(author: author)
        for id in ids {
            await fetchFeedItem(FeedNotice(postID: id, authorID: contact.id, kind: "post"))
        }
    }

    func deleteFeedItem(_ item: KodeFeedItem) {
        feedItems.removeAll { $0.id == item.id }
        persist()
        toast = "Silindi"
    }

    func likeFeed(_ item: KodeFeedItem) {
        sparkFeed(item)
    }

    func sparkStory(_ item: KodeFeedItem) {
        sparkFeed(item)
    }

    private func feedKey(for authorID: String) -> Data? {
        if WorldStories.isOwnStory(authorID: authorID, ownIdentity: kodeID) {
            return localFeedKey()
        }
        if let direct = feedKeys[authorID] { return direct }
        let norm = FeedReactionMath.normalizedID(authorID)
        return feedKeys.first(where: { FeedReactionMath.normalizedID($0.key) == norm })?.value
    }

    func sparkFeed(_ item: KodeFeedItem) {
        guard let idx = feedItems.firstIndex(where: { $0.id == item.id }) else { return }
        let live = feedItems[idx]
        guard WorldStories.canSpark(authorID: live.authorID, ownIdentity: kodeID, sparkedByMe: live.liked) else { return }
        let previousLiked = live.liked
        let previousCount = live.likeCount
        feedItems[idx].liked = true
        feedItems[idx].likeCount = max(1, (live.likeCount ?? 0) + 1)
        haptics.softTick()
        playSparkCollect(messageID: "spark-\(item.id)", credit: false)
        persist()
        Task {
            var result = await putFeedReact(parent: item.id, text: "spark")
            if !result.ok,
               result.code != "duplicate_spark",
               result.code != "self_spark",
               result.code != "spark_locked",
               result.code != "feed_missing",
               result.code != "feed_expired",
               result.code != "missing_key" {
                try? await Task.sleep(nanoseconds: 500_000_000)
                result = await putFeedReact(parent: item.id, text: "spark")
            }
            if result.ok || result.code == "duplicate_spark" {
                if live.kind == "story" {
                    notifyFeedAuthor(live, kind: "spark", text: "hikâyene Spark gönderdi")
                    sendStoryCard(live, body: "Hikâyene Spark gönderdi ✨", spark: true)
                } else {
                    notifyFeedAuthor(live, kind: "spark", text: "gönderine Spark gönderdi")
                }
                await refreshFeedReactions(live)
                await refreshSparkCount()
                return
            }
            if let i = feedItems.firstIndex(where: { $0.id == item.id }) {
                feedItems[i].liked = previousLiked
                feedItems[i].likeCount = previousCount
                persist()
            }
            switch result.code {
            case "self_spark":
                toast = "Kendi gönderine Spark gönderemezsin"
            case "feed_missing", "feed_expired":
                toast = "Bu gönderinin süresi dolmuş"
            case "missing_key":
                toast = "Gönderi anahtarı yenileniyor, biraz sonra tekrar dene"
            default:
                toast = "Spark gönderilemedi, yeniden dene"
            }
        }
    }

    func messageAuthor(about item: KodeFeedItem) {
        let normAuthor = FeedReactionMath.normalizedID(item.authorID)
        let contact = contacts.first(where: { FeedReactionMath.normalizedID($0.id) == normAuthor })
        switch FeedReactionMath.canMessageAuthor(
            authorID: item.authorID,
            ownIdentity: kodeID,
            contactFriendship: contact?.friendship,
            contactBlocked: contact?.blocked ?? false
        ) {
        case .selfPost:
            return
        case .blocked:
            toast = "Bu kişi engelli"
            return
        case .notFriends:
            toast = "Yalnızca arkadaşlara mesaj gönderilebilir"
            return
        case .allowed:
            guard let contact else {
                toast = "Yalnızca arkadaşlara mesaj gönderilebilir"
                return
            }
            pendingFeedQuote = quoteWire(for: item, body: "", spark: false)
            pendingOpenGroupID = nil
            selectedTab = 0
            pendingOpenChatID = contact.id
        }
    }

    func sendStoryEmoji(_ emoji: String, about item: KodeFeedItem) {
        sendStoryCard(item, body: emoji, spark: false)
    }

    func markFeedViewed(_ item: KodeFeedItem) {
        guard item.authorID != kodeID else { return }
        Task { await putFeedReact(parent: item.id, text: "view") }
    }

    func refreshFeedReactions(_ item: KodeFeedItem) async {
        let ids = await relay.listFeed(parent: item.id)
        guard let key = resolvedFeedKey(for: item) else {
            if item.authorID != kodeID { noteFeedRepair(authorID: item.authorID) }
            return
        }
        var events: [FeedReactionMath.Event] = []
        var emojiEntries: [StoryEmojiEntry] = []
        for id in ids {
            guard let blob = await relay.getFeed(id: id),
                  let plain = try? FeedCrypto.open(blob, feedKey: key) else { continue }
            let wire = try? JSONDecoder().decode(FeedReactWire.self, from: plain)
            let text = wire?.kind ?? String(data: plain, encoding: .utf8) ?? ""
            let name = shownFeedName(authorID: wire?.authorID ?? "", stored: wire?.authorName ?? "Arkadaş")
            if text == "emoji", let emoji = wire?.text, !emoji.isEmpty {
                emojiEntries.append(StoryEmojiEntry(
                    authorID: wire?.authorID ?? name,
                    authorName: name,
                    emoji: emoji,
                    createdAt: wire?.createdAt
                ))
                continue
            }
            events.append(FeedReactionMath.Event(
                authorID: wire?.authorID ?? name,
                authorName: name,
                kind: text.hasPrefix("comment") ? "comment" : text,
                createdAt: wire?.createdAt
            ))
        }
        let snap = FeedReactionMath.aggregate(events, selfID: kodeID)
        let emojiAgg = StoryEmojiReactionRules.aggregate(emojiEntries, selfID: kodeID)
        let sparkers = snap.sparkerIDs.compactMap { id -> StorySparkPerson? in
            guard let event = events.last(where: { $0.authorID == id && $0.kind == "spark" }) else { return nil }
            return StorySparkPerson(id: id, name: event.authorName, createdAt: event.createdAt)
        }
        let viewerPeople = snap.viewerIDs.map { id in
            StoryViewerPerson(id: id, name: events.last(where: { $0.authorID == id && $0.kind == "view" })?.authorName ?? id)
        }
        let emojiPeople = emojiAgg.latestPerAuthor.map {
            StoryEmojiPerson(id: $0.authorID, name: $0.authorName, emoji: $0.emoji, createdAt: $0.createdAt)
        }
        storyAudience[item.id] = StoryAudience(
            viewers: snap.viewers,
            likers: item.kind == "story" ? sparkers.map(\.name) : snap.likers,
            sparkers: sparkers,
            viewerPeople: viewerPeople,
            emojiReactions: emojiPeople,
            emojiSummaries: emojiAgg.summaries
        )
        guard let idx = feedItems.firstIndex(where: { $0.id == item.id }) else { return }
        let merged = FeedReactionMath.mergeItemReactions(
            existingLiked: feedItems[idx].liked,
            existingLikeCount: feedItems[idx].likeCount,
            existingViewCount: feedItems[idx].viewCount,
            snapshot: snap
        )
        feedItems[idx].liked = merged.liked
        feedItems[idx].likeCount = merged.likeCount
        feedItems[idx].viewCount = merged.viewCount
        persist()
    }

    func refreshSparkCount() async {
        await refreshSparkStore()
    }

    func refreshSparkStore() async {
        if let inventory = await relay.fetchStoreInventory() {
            sparkCount = FeedScore.sparkCount(from: inventory.balance)
            sparkBalanceFifths = inventory.balanceFifths ?? sparkCount * SparkPoints.fifthsPerPoint
            ownedSparkItems = SparkStoreCatalog.mergedOwnedItems(
                local: ownedSparkItems,
                serverOwned: inventory.owned,
                catalogIDs: inventory.catalog.map(\.id)
            )
            UserDefaults.standard.set(Array(ownedSparkItems).sorted(), forKey: "kode.ownedSparkItems")
            if let required = profile.avatarPreset.requiredStoreItemID, !ownedSparkItems.contains(required) {
                profile.avatarPreset = .classicOne
                persist()
            } else if profile.avatarPreset.sparkCharacter != nil {
                persist()
            }
            syncWishlistFromServer(inventory.wishlist)
            if !inventory.catalog.isEmpty {
                let mapped = inventory.catalog.map { entry -> SparkStoreItem in
                    if let ch = SparkStoreCatalog.character(forItemID: entry.id) {
                        return SparkStoreItem(
                            id: entry.id,
                            title: ch.displayName,
                            detail: ch.bundleDetail,
                            price: entry.price
                        )
                    }
                    return SparkStoreItem(
                        id: entry.id,
                        title: entry.id == SparkStoreCatalog.sparkAvatarItemID ? "Spark avatar" : entry.id,
                        detail: "Animasyonlu profil ve kendi çerçevesi",
                        price: entry.price
                    )
                }
                let order = [SparkStoreCatalog.kaptanAvatarItemID, SparkStoreCatalog.lopAvatarItemID, SparkStoreCatalog.minderAvatarItemID, SparkStoreCatalog.sakalAvatarItemID, SparkStoreCatalog.mistikAvatarItemID, SparkStoreCatalog.dumanAvatarItemID, SparkStoreCatalog.peraAvatarItemID, SparkStoreCatalog.sparkAvatarItemID]
                sparkCatalog = mapped.filter { SparkStoreCatalog.isLiveItem($0.id) }.sorted { (order.firstIndex(of: $0.id) ?? 99) < (order.firstIndex(of: $1.id) ?? 99) }
            }
            if let req = profile.avatarPreset.requiredStoreItemID, !ownedSparkItems.contains(req) {
                profile.avatarPreset = .classicOne
                persist()
            }
            return
        }
        if let fifths = await relay.fetchScoreFifths() {
            sparkBalanceFifths = max(0, fifths)
            sparkCount = SparkPoints.wholePoints(fifths: sparkBalanceFifths)
        } else {
            sparkCount = FeedScore.sparkCount(from: await relay.fetchScore())
            sparkBalanceFifths = sparkCount * SparkPoints.fifthsPerPoint
        }
    }

    @discardableResult
    func purchaseSparkItem(_ itemID: String) async -> Bool {
        let requestId = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        guard let result = await relay.purchaseStoreItem(item: itemID, requestId: requestId) else {
            toast = "Satın alma tamamlanamadı"
            return false
        }
        if result.code == "insufficient_sparks" {
            toast = "Yeterli Spark yok"
            await refreshSparkStore()
            return false
        }
        guard result.ok else {
            toast = "Satın alma tamamlanamadı"
            return false
        }
        sparkCount = FeedScore.sparkCount(from: result.balance)
        sparkBalanceFifths = result.balanceFifths ?? sparkCount * SparkPoints.fifthsPerPoint
        ownedSparkItems = SparkStoreCatalog.sanitizedOwnedItems(result.owned)
        UserDefaults.standard.set(Array(ownedSparkItems), forKey: "kode.ownedSparkItems")
        syncWishlistFromServer(result.wishlist)
        if let ch = SparkStoreCatalog.character(forItemID: itemID) {
            equipSparkAvatar(itemID: itemID)
            if ch == .mistik {
                haptics.playMistikNudgeBurst()
            } else {
                haptics.sparkCharacterNudgeBurst(ch)
                haptics.playSparkCharacterNudgeSound(ch)
            }
            return true
        }
        if itemID == SparkStoreCatalog.sparkAvatarItemID {
            equipSparkAvatar(itemID: itemID)
            return true
        }
        return true
    }

    func equipSparkAvatar(itemID: String = SparkStoreCatalog.sparkAvatarItemID) {
        guard ownedSparkItems.contains(itemID) else {
            showSpark = true
            return
        }
        let targetPreset: AvatarPreset
        if let ch = SparkStoreCatalog.character(forItemID: itemID) {
            targetPreset = AvatarPreset.parse(ch.avatarPresetRaw)
        } else {
            targetPreset = .spark
        }
        updateProfile {
            $0.avatarPreset = targetPreset
            $0.avatarSymbol = targetPreset.symbol
            $0.frontFace = ProfileFace.avatar.rawValue
        }
        toast = targetPreset.sparkCharacter.map { "\($0.displayName) kullanılıyor" } ?? "Spark avatar kullanılıyor"
    }

    func chooseAvatarPreset(_ preset: AvatarPreset) {
        if let req = preset.requiredStoreItemID, !ownedSparkItems.contains(req) {
            showSpark = true
            return
        }
        updateProfile {
            $0.avatarPreset = preset
            $0.avatarSymbol = preset.symbol
            $0.frontFace = preset == .classicOne ? ProfileFace.photo.rawValue : ProfileFace.avatar.rawValue
        }
    }

    func sendGroupMistikSticker(_ sticker: MistikSticker, group: KodeGroup, replyTo: String? = nil) {
        guard KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: ownedSparkItems) else {
            toast = "Bu çıkartmalar Sparkle Mıstık paketiyle açılır"
            showSpark = true
            return
        }
        haptics.playMistikEffectSound()
        sendGroupText(KODEStickerWire.encode(sticker), group: group, replyTo: replyTo)
    }

    func sendAlanSparkSticker(_ sticker: SparkSticker, alan: KodeAlan, room: KodeAlanRoom, replyTo: String? = nil) {
        guard KODEStickerWire.canSend(pack: sticker.packID, ownedItems: ownedSparkItems) else {
            toast = "Bu çıkartmalar \(sticker.character.displayName) paketiyle açılır"
            showSpark = true
            return
        }
        haptics.playSparkCharacterEffectSound(sticker.character)
        sendAlanRoomText(KODEStickerWire.encode(sticker), alan: alan, room: room, replyTo: replyTo)
    }

    func sendAlanMistikSticker(_ sticker: MistikSticker, alan: KodeAlan, room: KodeAlanRoom, replyTo: String? = nil) {
        guard KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: ownedSparkItems) else {
            toast = "Bu çıkartmalar Sparkle Mıstık paketiyle açılır"
            showSpark = true
            return
        }
        haptics.playMistikEffectSound()
        sendAlanRoomText(KODEStickerWire.encode(sticker), alan: alan, room: room, replyTo: replyTo)
    }

    /// Oldest still-live story authored by this account, if any.
    var ownActiveStory: KodeFeedItem? {
        feedItems
            .filter { $0.kind == "story" && !$0.isExpired && $0.authorID == kodeID }
            .sorted { $0.createdAt < $1.createdAt }
            .first
    }

    /// Opens the author's own story viewer from an avatar mark outside the feed.
    func openOwnActiveStory() {
        guard let story = ownActiveStory else { return }
        showFeedActivity = false
        showWorldViewer = false
        worldHubSection = .feed
        selectedTab = 2
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            NotificationCenter.default.post(name: Notification.Name("kode.openFeed"), object: story.id)
        }
    }

    func ownFeedAuthorName() -> String {
        FeedAuthorName.shown(
            authorID: kodeID,
            storedName: profile.displayName,
            localID: kodeID,
            localDisplayName: profile.displayName,
            localUsername: UserDefaults.standard.string(forKey: "kode.username") ?? "",
            contactName: nil
        )
    }

    func shownFeedName(authorID: String, stored: String) -> String {
        let contact = contacts.first(where: { $0.id == authorID })
        return FeedAuthorName.shown(
            authorID: authorID,
            storedName: stored,
            localID: kodeID,
            localDisplayName: profile.displayName,
            localUsername: UserDefaults.standard.string(forKey: "kode.username") ?? "",
            contactName: contact?.shownName
        )
    }

    func feedAuthorImage(_ item: KodeFeedItem) -> UIImage? {
        let id = canonicalPersonID(item.authorID)
        guard profileFace(personID: id) == .photo else { return nil }
        if id == kodeID { return profileImage() }
        guard let contact = contacts.first(where: { $0.id == id }) else { return nil }
        return contactImage(contact)
    }

    private func quoteWire(for item: KodeFeedItem, body: String, spark: Bool) -> FeedQuoteWire {
        let thumb = item.imageJPEG.flatMap { MediaSanitizer.squareThumbnail(from: $0, side: 96) }?.base64EncodedString()
        return FeedQuoteWire(
            body: body,
            postID: item.id,
            caption: item.caption,
            story: item.kind == "story",
            spark: spark,
            thumbB64: thumb
        )
    }

    private func sendStoryCard(_ item: KodeFeedItem, body: String, spark: Bool) {
        guard let contact = contacts.first(where: { $0.id == item.authorID && $0.friendship == "friends" }) else { return }
        sendFeedQuote(body, quote: quoteWire(for: item, body: body, spark: spark), to: contact)
    }

    func sendFeedQuote(_ text: String, quote: FeedQuoteWire, to contact: Contact) {
        var wire = quote
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        wire.body = trimmed.isEmpty ? (quote.spark ? "Hikâyene Spark gönderdi ✨" : (quote.caption.isEmpty ? "Gönderi" : quote.caption)) : trimmed
        guard let payload = wire.pack(), let json = String(data: payload, encoding: .utf8) else { return }
        sendTextPlain(wire.body, to: contact, replyTo: nil, payloadJSON: json, suppressPush: wire.spark)
        if wire.spark {
            playSparkCollect(messageID: "out-\(contact.id)-\(wire.postID)", credit: false)
        }
    }

    func playSparkCollect(messageID: String, credit: Bool) {
        var seen = Set(UserDefaults.standard.stringArray(forKey: "kode.spark.seen") ?? [])
        guard !seen.contains(messageID) else { return }
        seen.insert(messageID)
        UserDefaults.standard.set(Array(seen.suffix(80)), forKey: "kode.spark.seen")
        sparkCollectTick += 1
        if credit {
            Task { await refreshSparkCount() }
        }
    }

    private func reportFeedScore(item: KodeFeedItem, kind: String) async {
        guard item.authorID != kodeID,
              contacts.contains(where: { $0.id == item.authorID && $0.friendship == "friends" && !$0.blocked }),
              let author = relayIdentity(for: contacts.first(where: { $0.id == item.authorID })?.signingPub) else { return }
        await relay.addScore(author: author, item: item.id, kind: kind)
    }

    func notifyFeedAuthor(_ item: KodeFeedItem, kind: String, text: String) {
        guard item.authorID != kodeID, let contact = contacts.first(where: { $0.id == item.authorID }) else { return }
        let notice = FeedActivityNotice(postID: item.id, kind: kind, text: "\(profile.displayName) \(text)")
        if let data = try? JSONEncoder().encode(notice) {
            let pushOverride: PushNotificationKind? = (kind == "spark" || kind == "like") ? .spark : nil
            let eventId = "spark:\(item.id.prefix(32)):\(ownRelayIdentity.prefix(12))"
            transmit(kind: .alan, body: data, to: contact, replyTo: nil, messageID: eventId, pushKindOverride: pushOverride)
        }
    }

    func handleSocialPayload(_ payload: InnerPayload, from contact: Contact) -> Bool {
        switch payload.kind {
        case .group:
            if let obj = try? JSONSerialization.jsonObject(with: payload.body) as? [String: String] {
                if let inviteID = obj["decline"] {
                    updateInvite(inviteID, status: "declined")
                    persist()
                    toast = "Davet reddedildi"
                    return true
                }
                if let id = obj["destroy"] ?? obj["kick"] {
                    groups.removeAll { $0.id == id }
                    clearThread("g:\(id)")
                    persist()
                    watchSocialMailboxes()
                    toast = obj["destroy"] != nil ? "Grup silindi" : "Gruptan çıkarıldınız"
                    return true
                }
            }
            if let card = try? JSONDecoder().decode(GroupInviteCard.self, from: payload.body) {
                if card.inviteID != nil, !card.group.members.contains(where: { $0.id == kodeID }) {
                    receiveInvite(
                        PendingInvite(
                            id: card.inviteID ?? UUID().uuidString,
                            kind: "group",
                            title: card.group.name,
                            peerID: contact.id,
                            peerName: contact.shownName,
                            outgoing: false,
                            createdAt: Date(),
                            expiresAt: card.expiresAt ?? Date().addingTimeInterval(7 * 24 * 3600),
                            group: card.group,
                            alan: nil,
                            status: "pending"
                        ),
                        from: contact
                    )
                    return true
                }
                if let idx = groups.firstIndex(where: { $0.id == card.group.id }) {
                    groups[idx] = card.group
                } else if card.group.members.contains(where: { $0.id == kodeID }) {
                    groups.insert(card.group, at: 0)
                }
                if let inviteID = card.inviteID, card.group.members.contains(where: { $0.id == contact.id }) {
                    updateInvite(inviteID, status: "accepted")
                }
                markMatchingOutgoingInvitesAccepted(kind: "group", circleID: card.group.id, members: card.group.members)
                persist()
                watchSocialMailboxes()
                return true
            }
            return true
        case .feed:
            if let card = try? JSONDecoder().decode(FeedKeyCard.self, from: payload.body) {
                feedKeys[card.authorID] = card.feedKey
                persist()
                let waiting = pendingFeedNotices.filter { $0.authorID == card.authorID }
                Task {
                    for notice in waiting { await fetchFeedItem(notice) }
                    if let contact = contacts.first(where: { $0.id == card.authorID }) {
                        await pullFriendFeed(contact)
                    }
                }
                return true
            }
            if let notice = try? JSONDecoder().decode(FeedNotice.self, from: payload.body) {
                pendingFeedNotices.append(notice)
                Task { await fetchFeedItem(notice) }
                return true
            }
            return true
        case .alan:
            if let obj = try? JSONSerialization.jsonObject(with: payload.body) as? [String: String] {
                if let inviteID = obj["decline"] {
                    updateInvite(inviteID, status: "declined")
                    persist()
                    toast = "Davet reddedildi"
                    return true
                }
                if let id = obj["destroy"] ?? obj["kick"] {
                    if let alan = alanlar.first(where: { $0.id == id }) {
                        leaveAlan(alan, force: true)
                    }
                    toast = obj["destroy"] != nil ? "Alan silindi" : "Alandan çıkarıldınız"
                    return true
                }
            }
            if let notice = try? JSONDecoder().decode(FeedActivityNotice.self, from: payload.body),
               !notice.postID.isEmpty, !notice.kind.isEmpty {
                recordActivity(notice, from: contact)
                if notice.kind == "spark" {
                    playSparkCollect(messageID: "spark-\(notice.postID)-\(contact.id)", credit: true)
                }
                if notice.kind == "comment", let item = feedItems.first(where: { $0.id == notice.postID }) {
                    Task { await refreshFeedReactions(item) }
                }
                return true
            }
            if let card = try? JSONDecoder().decode(AlanInviteCard.self, from: payload.body),
               !card.alan.id.isEmpty {
                let incomingAlan = normalizedAlan(card.alan)
                if let inviteID = card.inviteID, !alanlar.contains(where: { $0.id == incomingAlan.id }) {
                    receiveInvite(
                        PendingInvite(
                            id: inviteID,
                            kind: "alan",
                            title: incomingAlan.name,
                            peerID: contact.id,
                            peerName: contact.shownName,
                            outgoing: false,
                            createdAt: Date(),
                            expiresAt: card.expiresAt ?? Date().addingTimeInterval(7 * 24 * 3600),
                            group: nil,
                            alan: incomingAlan,
                            status: "pending"
                        ),
                        from: contact
                    )
                    return true
                }
                if let idx = alanlar.firstIndex(where: { $0.id == incomingAlan.id }) {
                    alanlar[idx] = mergeIncomingAlan(incomingAlan, into: alanlar[idx])
                    if let inviteID = card.inviteID, incomingAlan.members.contains(where: { $0.id == contact.id }) {
                        updateInvite(inviteID, status: "accepted")
                    }
                    persist()
                    watchSocialMailboxes()
                    retryPendingAlanKodiWelcomes()
                }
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
        if let obj = try? JSONSerialization.jsonObject(with: plain) as? [String: String], obj["from"] != kodeID {
            let callID = obj["callId"] ?? obj["room"] ?? ""
            if obj["kind"] == "call" {
                presentSharedCall(contactID: "g:\(group.id)", title: obj["title"] ?? group.name, callID: callID)
                return true
            }
            if obj["kind"] == "call-end" {
                endSharedCallRing(callID: callID)
                return true
            }
        }
        if let card = try? JSONDecoder().decode(GroupInviteCard.self, from: plain), card.group.id == group.id {
            if let idx = groups.firstIndex(where: { $0.id == card.group.id }) {
                groups[idx] = card.group
                markMatchingOutgoingInvitesAccepted(kind: "group", circleID: card.group.id, members: card.group.members)
                persist()
            }
            return true
        }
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
            signature: wire.signature,
            poll: wire.poll,
            pollVote: wire.pollVote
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
                if let obj = try? JSONSerialization.jsonObject(with: plain) as? [String: String], obj["from"] != kodeID {
                    let callID = obj["callId"] ?? obj["room"] ?? ""
                    if obj["kind"] == "call" {
                        if SharedCallRing.ringsOnJoin(contactID: thread) {
                            presentSharedCall(contactID: thread, title: obj["title"] ?? room.name, callID: callID)
                        } else {
                            noteSilentAlanVoiceJoin(alanID: alan.id, roomID: room.id)
                        }
                        return true
                    }
                    if obj["kind"] == "call-end" {
                        if SharedCallRing.ringsOnJoin(contactID: thread) {
                            endSharedCallRing(callID: callID)
                        } else {
                            noteSilentAlanVoiceJoin(alanID: alan.id, roomID: room.id)
                        }
                        return true
                    }
                }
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
                    signature: wire.signature,
                    poll: wire.poll,
                    pollVote: wire.pollVote,
                    claimedKodi: wire.alanKodi == true,
                    lightningTo: wire.lightningTo,
                    lightningSig: wire.lightningSig
                )
                return true
            }
        }
        return false
    }

    private func ingestThreadViewOnce(
        _ wire: ViewOncePhotoWire,
        threadID: String,
        retention: ConversationRetention,
        members: [GroupMember],
        messageID: String,
        senderName: String,
        senderID: String?,
        createdAt: Double?
    ) async {
        guard let sealed = await relay.getFeed(id: wire.mediaID),
              let jpeg = try? GroupCrypto.open(sealed, groupKey: wire.key) else { return }
        guard !messages.contains(where: { $0.id == messageID }) else { return }
        let created = Date(timeIntervalSince1970: createdAt ?? Date().timeIntervalSince1970)
        let meta = GroupSenderMeta(senderID: senderID ?? "", senderName: senderName)
        messages.append(ChatMessage(
            id: messageID,
            contactID: threadID,
            kind: .viewOncePhoto,
            text: ViewOncePhoto.bubbleLabel,
            audioFile: nil,
            mediaFile: vault.writeBlob(jpeg, name: "once-\(UUID().uuidString).jpg"),
            outgoing: senderID == kodeID,
            createdAt: created,
            expiresAt: ConversationRetentionPolicy.expiry(createdAt: created, retention: retention, sharedThread: true),
            status: .delivered,
            replyTo: nil,
            reaction: nil,
            listened: true,
            collapsed: false,
            payloadJSON: (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
        ))
        persist()
    }

    /// İmza, yükteki kimliği üye anahtarıyla doğrular. Doğrulanamayan denetim uygulanmaz.
    private func verifiedSharedSender(
        members: [GroupMember],
        messageID: String,
        senderName: String,
        senderID: String?,
        text: String,
        createdAt: Double?,
        replyTo: String?,
        kind: String?,
        signature: Data?,
        targetID: String? = nil
    ) -> String? {
        guard let senderID, !senderID.isEmpty,
              let signature, !signature.isEmpty,
              let createdAt,
              let member = members.first(where: { $0.id == senderID }),
              let signingPub = member.signingPub,
              !signingPub.isEmpty else { return nil }
        if RoomHistoryAuth.bindsTarget(kind), targetID == nil || targetID?.isEmpty == true { return nil }
        let item = SignedHistoryItem(
            messageID: messageID,
            senderID: senderID,
            senderName: senderName,
            text: text,
            createdAt: createdAt,
            replyTo: replyTo,
            kind: kind ?? "text",
            signature: signature
        )
        let signedTarget = RoomHistoryAuth.bindsTarget(kind) ? targetID : nil
        guard RoomHistoryAuth.verifyMessage(item, senderPublicKey: signingPub, targetID: signedTarget) else { return nil }
        return senderID
    }

    func markMessageEdited(_ index: Int, senderID: String, senderName: String) {
        var meta = messages[index].payloadJSON
            .flatMap { $0.data(using: .utf8) }
            .flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
            ?? GroupSenderMeta(senderID: senderID, senderName: senderName)
        if meta.senderID.isEmpty { meta.senderID = senderID }
        if meta.senderName.isEmpty { meta.senderName = senderName }
        meta.edited = true
        messages[index].payloadJSON = (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
    }

    func messageShowsEdited(_ message: ChatMessage) -> Bool {
        guard let data = message.payloadJSON?.data(using: .utf8),
              let meta = try? JSONDecoder().decode(GroupSenderMeta.self, from: data) else { return false }
        return meta.edited == true
    }

    private func sharedMessageAuthor(_ message: ChatMessage) -> String? {
        if message.outgoing { return kodeID }
        guard let data = message.payloadJSON?.data(using: .utf8),
              let meta = try? JSONDecoder().decode(GroupSenderMeta.self, from: data),
              !meta.senderID.isEmpty else { return nil }
        return meta.senderID
    }

    private func canApplySharedPin(threadID: String, senderID: String) -> Bool {
        if let alan = alan(forThread: threadID) {
            return alan.canModerate(senderID)
        }
        return groups.contains { "g:\($0.id)" == threadID && $0.members.contains(where: { $0.id == senderID }) }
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
        signature: Data?,
        poll: KodePollWire? = nil,
        pollVote: KodePollVoteWire? = nil,
        notify: Bool = true,
        claimedKodi: Bool = false,
        lightningTo: [String]? = nil,
        lightningSig: Data? = nil
    ) {
        if kind == "pin" || kind == "unpin" {
            guard let sender = verifiedSharedSender(members: members, messageID: messageID, senderName: senderName, senderID: senderID, text: text, createdAt: createdAt, replyTo: replyTo, kind: kind, signature: signature, targetID: targetID),
                  canApplySharedPin(threadID: threadID, senderID: sender) else { return }
            if let targetID {
                applyIncomingPin(conversationID: threadID, messageID: targetID, pinned: kind == "pin")
            }
            return
        }
        if kind == "pollVote", let pollVote {
            ingestIncomingPollVote(pollVote)
            return
        }
        if kind == "edit", let targetID = targetID ?? Optional(messageID) {
            guard let sender = verifiedSharedSender(members: members, messageID: messageID, senderName: senderName, senderID: senderID, text: text, createdAt: createdAt, replyTo: replyTo, kind: kind, signature: signature, targetID: targetID) else { return }
            if let idx = messages.firstIndex(where: { $0.id == (targetID) }) {
                guard sharedMessageAuthor(messages[idx]) == sender else { return }
                if let alanID = CallChrome.alanRoomIDs(from: threadID)?.alanID,
                   let alan = alanlar.first(where: { $0.id == alanID }),
                   showsAlanKodiCard(messages[idx], alan: alan) {
                    let stamp = createdAt ?? messages[idx].createdAt.timeIntervalSince1970
                    guard alanKodiWireAllowed(senderID: senderID, signature: signature, members: members, messageID: messageID, senderName: senderName, text: text, createdAt: stamp, replyTo: replyTo, kind: kind, staffOnly: true) else { return }
                }
                messages[idx].text = text
                markMessageEdited(idx, senderID: sender, senderName: senderName)
                persist()
            }
            return
        }
        if kind == "delete" {
            guard let sender = verifiedSharedSender(members: members, messageID: messageID, senderName: senderName, senderID: senderID, text: text, createdAt: createdAt, replyTo: replyTo, kind: kind, signature: signature) else { return }
            let target = text.isEmpty ? messageID : text
            let author = messages.first(where: { $0.id == target && $0.contactID == threadID }).flatMap(sharedMessageAuthor)
            let moderator = alan(forThread: threadID)?.canModerate(sender) == true
            guard sender == author || moderator else { return }
            tombstone(target, contactID: threadID)
            return
        }
        if kind == "reaction", let targetID {
            guard let sender = verifiedSharedSender(members: members, messageID: messageID, senderName: senderName, senderID: senderID, text: text, createdAt: createdAt, replyTo: replyTo, kind: kind, signature: signature, targetID: targetID),
                  members.contains(where: { $0.id == sender }) else { return }
            if let idx = messages.firstIndex(where: { $0.id == targetID }) {
                messages[idx].reaction = text
                persist()
            }
            return
        }
        if kind == "voiceListened" {
            markSenderTelsizListened(targetID ?? text)
            return
        }
        if messages.contains(where: { $0.id == messageID }) { return }
        if kind == "alanLightning" {
            guard acceptAlanTableLightning(
                threadID: threadID,
                members: members,
                messageID: messageID,
                text: text,
                senderName: senderName,
                senderID: senderID,
                createdAt: createdAt,
                signature: signature,
                replyTo: replyTo,
                targets: lightningTo,
                lightningSig: lightningSig,
                live: notify
            ) else { return }
        }
        if kind == "avatar", let data = text.data(using: .utf8), let wire = try? JSONDecoder().decode(MemberAvatarWire.self, from: data) {
            applyMemberAvatar(wire)
            return
        }
        if kind == "viewOnce", let data = text.data(using: .utf8), let wire = try? JSONDecoder().decode(ViewOncePhotoWire.self, from: data) {
            Task { await ingestThreadViewOnce(wire, threadID: threadID, retention: retention, members: members, messageID: messageID, senderName: senderName, senderID: senderID, createdAt: createdAt) }
            return
        }
        let stamp = createdAt ?? Date().timeIntervalSince1970
        let created = Date(timeIntervalSince1970: stamp)
        if CallChrome.alanRoomIDs(from: threadID) != nil,
           AlanKodi.claimsKodi(kind: kind, senderID: senderID, claimedKodi: claimedKodi) {
            guard alanKodiWireAllowed(senderID: senderID, signature: signature, members: members, messageID: messageID, senderName: senderName, text: text, createdAt: stamp, replyTo: replyTo, kind: kind) else { return }
        } else {
            guard let senderID, !senderID.isEmpty,
                  let signature, !signature.isEmpty,
                  let pub = members.first(where: { $0.id == senderID })?.signingPub,
                  !pub.isEmpty else { return }
            let item = SignedHistoryItem(messageID: messageID, senderID: senderID, senderName: senderName, text: text, createdAt: stamp, replyTo: replyTo, kind: kind ?? "text", signature: signature)
            guard RoomHistoryAuth.verifyMessage(item, senderPublicKey: pub) else { return }
        }
        if kind == "poll", let poll {
            ingestIncomingPoll(poll, threadID: threadID, creatorID: senderID ?? "", createdAt: created, retention: retention)
        }
        let resolved = resolveIncomingAlanKodi(kind: kind, senderID: senderID, senderName: senderName, members: members, claimedKodi: claimedKodi)
        let resolvedName = resolved.senderName
        if let alanID = CallChrome.alanRoomIDs(from: threadID)?.alanID {
            maybeAlanAutoReply(text: text, messageID: messageID, alanID: alanID, senderID: senderID)
        }
        var meta = GroupSenderMeta(senderID: senderID ?? "", senderName: resolved.kodi ? AlanKodi.botName : resolvedName, alanKodi: resolved.kodi ? true : nil, alanLightning: kind == "alanLightning" ? true : nil)
        if messageID.hasPrefix("kodi-intro:") {
            meta.alanKodi = true
            meta.kodiScope = "intro"
            meta.senderName = AlanKodi.botName
        }
        messages.append(hydrateMediaMessage(ChatMessage(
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
            listened: senderID == kodeID,
            collapsed: false,
            payloadJSON: (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
        )))
        if ChatRenderRules.isVoiceMedia(text) {
            resolveVoiceDuration(messages[messages.count - 1])
        }
        if activeChatID == threadID {
            markChatRead(threadID)
        } else {
            refreshAppBadge()
        }
        let isMention = MentionParse.mentioned(text: text, myName: profile.displayName)
        let threadNotifPreview: String
        if let poll {
            threadNotifPreview = "📊 Anket: \(poll.question)"
        } else if ChatRenderRules.isVoiceMedia(text) {
            threadNotifPreview = "🎤 Ses İzi mesajı"
        } else {
            threadNotifPreview = KODEStickerWire.previewText(for: text) ?? text
        }
        if notify {
            postDecryptedThreadNotification(
                threadID: threadID,
                messageID: messageID,
                senderID: senderID,
                senderName: senderName,
                preview: threadNotifPreview,
                isMention: isMention,
                createdAt: created
            )
        }
        if settings.notifyMentions, isMention {
            feedActivity.insert(FeedActivityItem(
                id: UUID().uuidString,
                postID: threadID,
                kind: "mention",
                actorID: senderID ?? "",
                actorName: senderName,
                text: "senden bahsetti",
                createdAt: created,
                read: false
            ), at: 0)
        }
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
                kind: meta?.alanKodi == true ? "alanKodi" : "text",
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
                signature: item.signature,
                notify: false
            )
        }
    }

    func publishAlanInvite(_ alan: KodeAlan) {
        let safeAlan = styledAlanForOutgoing(alan)
        guard let plain = try? JSONEncoder().encode(AlanInviteCard(alan: safeAlan, inviteID: nil, expiresAt: Date().addingTimeInterval(7 * 24 * 3600))),
              let blob = try? PacketPadding.pad(plain) else { return }
        relay.putAlanInvite(slot: alanSlot(alan.inviteCode), blob: blob) { [weak self] ok in
            if !ok {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    self?.relay.putAlanInvite(slot: self?.alanSlot(alan.inviteCode) ?? "", blob: blob)
                }
            }
        }
    }

    private func markMatchingOutgoingInvitesAccepted(kind: String, circleID: String, members: [GroupMember]) {
        let memberIDs = Set(members.map(\.id))
        for invite in pendingInvites where invite.outgoing && invite.status == "pending" && invite.kind == kind {
            let matchesCircle = (kind == "group" && invite.group?.id == circleID)
                || (kind == "alan" && invite.alan?.id == circleID)
            if matchesCircle && memberIDs.contains(invite.peerID) {
                updateInvite(invite.id, status: "accepted")
            }
        }
    }

    func retryPendingInvites() {
        let beforeCount = pendingInvites.count
        pendingInvites.removeAll { $0.isExpired && $0.status == "pending" }
        var changed = pendingInvites.count != beforeCount
        for invite in pendingInvites where invite.outgoing && invite.status == "pending" {
            if invite.kind == "group", let groupID = invite.group?.id {
                guard let liveGroup = groups.first(where: { $0.id == groupID }) else {
                    continue
                }
                if liveGroup.members.contains(where: { $0.id == invite.peerID }) {
                    updateInvite(invite.id, status: "accepted")
                    changed = true
                    continue
                }
            } else if invite.kind == "alan", let alanID = invite.alan?.id {
                guard let liveAlan = alanlar.first(where: { $0.id == alanID }) else {
                    continue
                }
                if liveAlan.members.contains(where: { $0.id == invite.peerID }) {
                    updateInvite(invite.id, status: "accepted")
                    changed = true
                    continue
                }
            }
            if let contact = contacts.first(where: { $0.id == invite.peerID }), !contact.blocked {
                // Automatic resends keep E2EE delivery reliable without re-triggering push alerts.
                sendInviteCard(invite, to: contact, sendPush: false)
            }
        }
        if changed {
            persist()
        }
        for alan in alanlar where alan.members.contains(where: { $0.id == kodeID && $0.role == .admin }) {
            publishAlanInvite(alan)
        }
    }

    func reconcileSocialState() {
        groups.removeAll { $0.members.isEmpty || !$0.members.contains(where: { $0.id == kodeID }) }
        alanlar.removeAll { $0.members.isEmpty || !$0.members.contains(where: { $0.id == kodeID }) }
        pendingInvites.removeAll { $0.isExpired }
        persist()
        watchSocialMailboxes()
        syncCirclesFromServer()
    }

    func relayIdentity(for signingPub: Data?) -> String? {
        guard let signingPub else { return nil }
        return SHA256.hash(data: signingPub).map { String(format: "%02x", $0) }.joined()
    }

    var ownRelayIdentity: String {
        SHA256.hash(data: identity.publicIdentity.signing).map { String(format: "%02x", $0) }.joined()
    }

    func publishCircle(_ group: KodeGroup) {
        let ownerMember = group.members.first(where: { $0.role == .admin }) ?? group.members.first
        guard let owner = relayIdentity(for: ownerMember?.signingPub) else { return }
        let members = group.members.compactMap { relayIdentity(for: $0.signingPub) }
        let slot = group.inviteCode.isEmpty ? [] : [alanSlot("group-\(group.inviteCode)")]
        relay.putCircle(id: group.id, kind: "group", owner: owner, members: members, slots: slot)
    }

    func publishCircle(_ alan: KodeAlan) {
        let ownerMember = alan.members.first(where: { $0.role == .admin }) ?? alan.members.first
        guard let owner = relayIdentity(for: ownerMember?.signingPub) else { return }
        let members = alan.members.compactMap { relayIdentity(for: $0.signingPub) }
        var roles: [String: String] = [:]
        for member in alan.members {
            if let identity = relayIdentity(for: member.signingPub) {
                roles[identity] = member.role.rawValue
            }
        }
        relay.putCircle(id: alan.id, kind: "alan", owner: owner, members: members, slots: [alanSlot(alan.inviteCode)], roles: roles)
    }

    func syncCirclesFromServer() {
        relay.syncCircles { [weak self] json in
            guard let self, let json else { return }
            let gone = json["gone"] as? [[String: String]] ?? []
            for item in gone {
                guard let id = item["id"], let kind = item["kind"] else { continue }
                self.relayDidCircle(event: kind == "alan" ? "alan_deleted" : "group_deleted", id: id, kind: kind, member: nil)
            }
            let serverCircles = json["circles"] as? [[String: Any]] ?? []
            let localGroupIDs = Set(self.groups.map(\.id))
            let localAlanIDs = Set(self.alanlar.map(\.id))
            let missingGroups = serverCircles.filter { ($0["kind"] as? String) == "group" && !localGroupIDs.contains(($0["id"] as? String) ?? "") }
            let missingAlanlar = serverCircles.filter { ($0["kind"] as? String) == "alan" && !localAlanIDs.contains(($0["id"] as? String) ?? "") }
            let missingGroupsLive = missingGroups.filter { !self.circleTombstones.contains(($0["id"] as? String) ?? "") }
            let missingAlanlarLive = missingAlanlar.filter { !self.circleTombstones.contains(($0["id"] as? String) ?? "") }
            if (!missingGroupsLive.isEmpty || !missingAlanlarLive.isEmpty) && !self.circleRecoveryNotified {
                self.circleRecoveryNotified = true
                Task { @MainActor in
                    let recovered = await self.pullNewerCloudBackup()
                    let stillMissing = self.groups.isEmpty && self.alanlar.isEmpty && !recovered
                    if stillMissing && self.backupPendingRestore {
                        self.toast = "Alanlar ve gruplar bu cihaza yüklenemedi. Bağlantını kontrol edip Ayarlar'dan yedeği yeniden dene."
                    }
                }
            }
            for group in self.groups { self.publishCircle(group) }
            for alan in self.alanlar { self.publishCircle(alan) }
            self.applyAlanKodiSync(json)
        }
    }

    func dropCircleMember(kind: String, id: String, identity: String) {
        if kind == "group", let idx = groups.firstIndex(where: { $0.id == id }) {
            groups[idx].members.removeAll { relayIdentity(for: $0.signingPub) == identity }
            persist()
        }
        if kind == "alan", let idx = alanlar.firstIndex(where: { $0.id == id }) {
            alanlar[idx].members.removeAll { relayIdentity(for: $0.signingPub) == identity }
            persist()
        }
    }

    func retryInviteMessage(_ message: ChatMessage, to contact: Contact) {
        if let idx = pendingInvites.firstIndex(where: { $0.id == message.id }) {
            var invite = pendingInvites[idx]
            if invite.isExpired {
                updateInvite(invite.id, status: "expired")
                markStatus(message.id, .failed)
                persist()
                toast = "Davetin süresi dolmuş"
                return
            }
            if invite.kind == "alan", let alanID = invite.alan?.id,
               let latest = alanlar.first(where: { $0.id == alanID }) {
                invite.alan = normalizedAlan(latest)
                invite.title = latest.name
            } else if invite.kind == "alan", let alan = invite.alan {
                invite.alan = normalizedAlan(alan)
            } else if invite.kind == "group", let groupID = invite.group?.id,
                      let latest = groups.first(where: { $0.id == groupID }) {
                invite.group = latest
                invite.title = latest.name
            }
            if invite.status == "superseded" {
                invite.status = "pending"
            }
            pendingInvites[idx] = invite
            if let mIdx = messages.firstIndex(where: { $0.id == message.id }) {
                messages[mIdx].payloadJSON = invite.status
            }
            markStatus(message.id, .sending)
            sendInviteCard(invite, to: contact, sendPush: true, pushEventIDOverride: "\(invite.id):retry:\(Int(Date().timeIntervalSince1970))")
            if invite.kind == "alan", let alan = invite.alan {
                publishAlanInvite(alan)
            }
            persist()
            return
        }
        // Recover an older failed Alan invite whose PendingInvite was removed before this fix.
        let inferredKind = InviteCardDisplay.inferredKind(inviteKind: nil, messageText: message.text)
        let title = InviteCardDisplay.cleanTitle(explicitTitle: nil, messageText: message.text)
        if inferredKind == "alan" {
            let matches = alanlar.filter {
                $0.name.caseInsensitiveCompare(title) == .orderedSame
                && $0.members.contains(where: { $0.id == kodeID && $0.role == .admin })
            }
            if matches.count == 1, let matched = matches.first {
                let safeAlan = normalizedAlan(matched)
                let recovered = PendingInvite(
                    id: message.id,
                    kind: "alan",
                    title: safeAlan.name,
                    peerID: contact.id,
                    peerName: contact.shownName,
                    outgoing: true,
                    createdAt: message.createdAt,
                    expiresAt: Date().addingTimeInterval(7 * 24 * 3600),
                    group: nil,
                    alan: safeAlan,
                    status: "pending"
                )
                pendingInvites.insert(recovered, at: 0)
                if let mIdx = messages.firstIndex(where: { $0.id == message.id }) {
                    messages[mIdx].payloadJSON = "pending"
                }
                markStatus(message.id, .sending)
                sendInviteCard(recovered, to: contact, sendPush: true, pushEventIDOverride: "\(recovered.id):retry:\(Int(Date().timeIntervalSince1970))")
                publishAlanInvite(safeAlan)
                persist()
                return
            }
        }
        toast = "Bu davet artık geçerli değil, yeni davet gönder"
    }

    private func sendInviteCard(
        _ invite: PendingInvite,
        to contact: Contact,
        sendPush: Bool = true,
        pushEventIDOverride: String? = nil
    ) {
        if invite.kind == "group", let group = invite.group,
           let data = try? JSONEncoder().encode(GroupInviteCard(group: group, inviteID: invite.id, expiresAt: invite.expiresAt)) {
            transmit(
                kind: .group,
                body: data,
                to: contact,
                replyTo: nil,
                messageID: invite.id,
                pushKindOverride: sendPush ? .invite : nil,
                suppressPush: !sendPush,
                pushEventIDOverride: pushEventIDOverride
            )
        } else if invite.kind == "alan", let alan = invite.alan,
                  let data = try? JSONEncoder().encode(AlanInviteCard(alan: styledAlanForOutgoing(alan), inviteID: invite.id, expiresAt: invite.expiresAt)) {
            transmit(
                kind: .alan,
                body: data,
                to: contact,
                replyTo: nil,
                messageID: invite.id,
                pushKindOverride: sendPush ? .invite : nil,
                suppressPush: !sendPush,
                pushEventIDOverride: pushEventIDOverride
            )
        }
    }

    private func receiveInvite(_ invite: PendingInvite, from contact: Contact) {
        if settings.blockUnknownInvites && !contact.verified {
            return
        }
        if invite.isExpired { return }
        if pendingInvites.contains(where: { $0.id == invite.id }) { return }
        pendingInvites.insert(invite, at: 0)
        appendInviteMessage(invite, contactID: contact.id, outgoing: false)
        feedActivity.removeAll { $0.id == "invite-\(invite.id)" || $0.kind == "groupInvite" || $0.kind == "alanInvite" }
        persist()
    }

    private func updateInvite(_ id: String, status: String) {
        if let idx = pendingInvites.firstIndex(where: { $0.id == id }) {
            pendingInvites[idx].status = status
        }
        if let idx = messages.firstIndex(where: { $0.id == id }) {
            messages[idx].payloadJSON = status
        }
    }

    private func appendInviteMessage(_ invite: PendingInvite, contactID: String, outgoing: Bool) {
        if messages.contains(where: { $0.id == invite.id }) { return }
        messages.append(ChatMessage(
            id: invite.id,
            contactID: contactID,
            kind: .invite,
            text: invite.kind == "alan" ? "\(invite.title) Alan daveti" : "\(invite.title) grup daveti",
            audioFile: nil,
            mediaFile: nil,
            outgoing: outgoing,
            createdAt: invite.createdAt,
            expiresAt: invite.expiresAt,
            status: outgoing ? .sent : .delivered,
            replyTo: nil,
            reaction: nil,
            listened: true,
            collapsed: false,
            payloadJSON: invite.status
        ))
    }

    private func recordActivity(_ notice: FeedActivityNotice, from contact: Contact) {
        if notice.kind == "like", !settings.notifyLikes { return }
        let id = "\(notice.kind)-\(notice.postID)-\(contact.id)-\(notice.text)"
        if feedActivity.contains(where: { $0.id == id }) { return }
        feedActivity.insert(
            FeedActivityItem(
                id: id,
                postID: notice.postID,
                kind: notice.kind,
                actorID: contact.id,
                actorName: contact.shownName,
                text: notice.text,
                createdAt: Date(),
                read: false
            ),
            at: 0
        )
        persist()
    }

    func markActivityRead() {
        for idx in feedActivity.indices { feedActivity[idx].read = true }
        persist()
    }

    func markActivityRead(postID: String) {
        for idx in feedActivity.indices where feedActivity[idx].postID == postID {
            feedActivity[idx].read = true
        }
        persist()
    }

    func deleteActivity(postID: String) {
        feedActivity.removeAll { $0.postID == postID }
        persist()
    }

    func restoreNotifications(_ items: [FeedActivityItem], missedCallIDs: Set<String>) {
        let present = Set(feedActivity.map(\.id))
        feedActivity.append(contentsOf: items.filter { !present.contains($0.id) })
        feedActivity.sort { $0.createdAt > $1.createdAt }
        for idx in calls.indices where missedCallIDs.contains(calls[idx].id) {
            calls[idx].missed = true
        }
        persist()
    }

    func clearNotifications() {
        feedActivity.removeAll()
        for idx in calls.indices where calls[idx].missed {
            calls[idx].missed = false
        }
        persist()
    }

    private func appendNotice(_ notice: FeedActivityNotice, from contact: Contact) {
        let id = "notice-\(notice.postID)-\(notice.kind)-\(contact.id)"
        if messages.contains(where: { $0.id == id }) { return }
        messages.append(ChatMessage(
            id: id,
            contactID: contact.id,
            kind: .notice,
            text: notice.text,
            audioFile: nil,
            mediaFile: nil,
            outgoing: false,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(24 * 3600),
            status: .delivered,
            replyTo: nil,
            reaction: nil,
            listened: true,
            collapsed: false,
            payloadJSON: notice.postID
        ))
        persist()
    }

    func clearThread(_ threadID: String) {
        for msg in messages where msg.contactID == threadID {
            if let file = msg.audioFile { vault.deleteBlob(file) }
            if let file = msg.mediaFile { vault.deleteBlob(file) }
        }
        messages.removeAll { $0.contactID == threadID }
        persist()
    }

    func leaveGroup(_ group: KodeGroup, force: Bool = false) {
        if !force, group.role(of: kodeID) == .admin, group.members.count > 1 {
            toast = "Yönetici gruptan ayrılamaz. Önce yöneticiliği devret veya grubu sil."
            return
        }
        rememberCircleTombstone(group.id)
        relay.moderateCircle(id: group.id, action: "leave", target: ownRelayIdentity, role: nil)
        groups.removeAll { $0.id == group.id }
        clearThread("g:\(group.id)")
        watchSocialMailboxes()
        scheduleBackupSync(immediate: true)
    }

    func destroyGroup(_ group: KodeGroup) {
        guard group.role(of: kodeID) == .admin else { return }
        for member in group.members where member.id != kodeID {
            if let contact = contacts.first(where: { $0.id == member.id }),
               let data = try? JSONEncoder().encode(["destroy": group.id]) {
                transmit(kind: .group, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
        relay.moderateCircle(id: group.id, action: "delete", target: ownRelayIdentity, role: nil)
        leaveGroup(group, force: true)
    }

    func setGroupAdmin(_ memberID: String, admin: Bool, in group: KodeGroup) {
        guard group.role(of: kodeID) == .admin, let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        guard let memberIdx = groups[idx].members.firstIndex(where: { $0.id == memberID }) else { return }
        groups[idx].members[memberIdx].role = admin ? .admin : .member
        persist()
        broadcastGroupMembership(groups[idx])
    }

    func kickMember(_ memberID: String, from group: KodeGroup) {
        guard group.role(of: kodeID) == .admin, memberID != kodeID else { return }
        guard let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[idx].members.removeAll { $0.id == memberID }
        persist()
        if let contact = contacts.first(where: { $0.id == memberID }),
           let data = try? JSONEncoder().encode(["kick": group.id]) {
            transmit(kind: .group, body: data, to: contact, replyTo: nil, messageID: nil)
        }
        let updated = groups[idx]
        for member in updated.members where member.id != kodeID {
            if let contact = contacts.first(where: { $0.id == member.id }),
               let data = try? JSONEncoder().encode(GroupInviteCard(group: updated)) {
                transmit(kind: .group, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
    }

    func leaveAlan(_ alan: KodeAlan, force: Bool = false) {
        if !force, alan.members.first(where: { $0.id == kodeID })?.role == .admin, alan.members.count > 1 {
            toast = "Yönetici Alan'dan ayrılamaz. Önce yöneticiliği devret veya Alan'ı sil."
            return
        }
        rememberCircleTombstone(alan.id)
        relay.moderateCircle(id: alan.id, action: "leave", target: ownRelayIdentity, role: nil)
        alanlar.removeAll { $0.id == alan.id }
        for room in alan.rooms {
            clearThread(CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id))
        }
        if hangoutAlanID == alan.id { endCall(localOnly: false, missed: false, reason: "left-alan", path: "leaveAlan") }
        if viewingAlanID == alan.id { viewingAlanID = nil }
        pendingOpenAlanID = nil
        pendingOpenRoomID = nil
        showsAlanList = true
        alanListResetTick += 1
        watchSocialMailboxes()
        scheduleBackupSync(immediate: true)
    }

    func rememberCircleTombstone(_ id: String) {
        circleTombstones.insert(id)
        UserDefaults.standard.set(Array(circleTombstones), forKey: "kode.circleTombstones")
    }

    func destroyAlan(_ alan: KodeAlan) {
        guard alan.members.first(where: { $0.id == kodeID })?.role == .admin else { return }
        if let data = try? JSONEncoder().encode(["destroy": alan.id]),
           let sealed = try? GroupCrypto.seal(data, groupKey: alan.key) {
            relay.put(
                mailbox: alanMembershipMailbox(alan),
                id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })),
                blob: sealed
            )
        }
        for member in alan.members where member.id != kodeID {
            if let contact = contacts.first(where: { $0.id == member.id }),
               let data = try? JSONEncoder().encode(["destroy": alan.id]) {
                transmit(kind: .alan, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
        relay.moderateCircle(id: alan.id, action: "delete", target: ownRelayIdentity, role: nil)
        if let coverID = alan.coverObjectID {
            Task { await relay.dropAlanCover(id: coverID) }
        }
        leaveAlan(alan, force: true)
    }

    func alan(forThread threadID: String) -> KodeAlan? {
        alanlar.first { alan in
            alan.rooms.contains { CallChrome.alanRoomContactID(alanID: alan.id, roomID: $0.id) == threadID }
        }
    }

    func canModerateThread(_ threadID: String) -> Bool {
        guard let alan = alan(forThread: threadID) else { return false }
        return alan.canModerate(kodeID)
    }

    func canPinThread(_ threadID: String) -> Bool {
        alan(forThread: threadID) == nil || canModerateThread(threadID)
    }

    func moderateAlanVoice(alan: KodeAlan, roomID: String, target: String, action: String) {
        guard alan.canModerate(kodeID), target != localCallIdentity, target != kodeID else { return }
        let seed = "alan-\(alan.id)-\(roomID)"
        let room = String(SHA256.hash(data: Data(seed.utf8)).map { String(format: "%02x", $0) }.joined().prefix(32))
        relay.moderateSFU(room: room, alanID: alan.id, alanRoom: roomID, target: target, action: action) { [weak self] ok in
            guard let self else { return }
            self.toast = ok
                ? (action == "mute" ? "Kişi susturuldu" : "Kişi masadan çıkarıldı")
                : "Masa işlemi uygulanamadı"
        }
    }

    func kickAlanMember(_ memberID: String, alan: KodeAlan) {
        guard alan.canModerate(kodeID), memberID != kodeID else { return }
        let targetRole = alan.role(of: memberID)
        if !alan.canAdminister(kodeID), targetRole != .member { return }
        if targetRole == .admin { return }
        guard let idx = alanlar.firstIndex(where: { $0.id == alan.id }) else { return }
        let targetIdentity = relayIdentity(for: alan.members.first(where: { $0.id == memberID })?.signingPub)
        alanlar[idx].members.removeAll { $0.id == memberID }
        if let targetIdentity {
            relay.moderateCircle(id: alan.id, action: "kick", target: targetIdentity, role: nil)
        }
        persist()
        publishAlanInvite(alanlar[idx])
        if let contact = contacts.first(where: { $0.id == memberID }),
           let data = try? JSONEncoder().encode(["kick": alan.id]) {
            transmit(kind: .alan, body: data, to: contact, replyTo: nil, messageID: nil)
        }
        let updated = normalizedAlan(alanlar[idx])
        for member in updated.members where member.id != kodeID {
            if let contact = contacts.first(where: { $0.id == member.id }),
               let data = try? JSONEncoder().encode(AlanInviteCard(alan: updated)) {
                transmit(kind: .alan, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
    }

    private func alanSlot(_ code: String) -> String {
        SHA256.hash(data: Data(AlanInvite.normalize(code).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func shareFeedKeyAndNotice(_ item: KodeFeedItem) {
        let keyCard = FeedKeyCard(authorID: kodeID, feedKey: localFeedKey())
        let notice = FeedNotice(postID: item.id, authorID: kodeID, kind: item.kind)
        let friends = mutualFeedFriends()
        for contact in friends {
            if let data = try? JSONEncoder().encode(keyCard) {
                transmit(kind: .feed, body: data, to: contact, replyTo: nil, messageID: nil)
            }
            if let data = try? JSONEncoder().encode(notice) {
                transmit(kind: .feed, body: data, to: contact, replyTo: nil, messageID: nil)
            }
        }
        let recipients = friends.compactMap { relayIdentity(for: $0.signingPub) }
        if !recipients.isEmpty {
            let eventId = "story:\(item.id.prefix(48))"
            Task {
                await self.relay.sendPushNotify(
                    to: recipients,
                    kind: PushNotificationKind.story.rawValue,
                    eventId: eventId
                )
            }
        }
    }

    private func fetchFeedItem(_ notice: FeedNotice) async {
        let friendship = contacts.first(where: { $0.id == notice.authorID })?.friendship
        let blocked = contacts.first(where: { $0.id == notice.authorID })?.blocked ?? false
        guard FeedVisibility.canShow(authorID: notice.authorID, viewerID: kodeID, friendship: friendship, blocked: blocked) else { return }
        if reportedFeedIDs.contains(notice.postID) { return }
        if let itemKey = notice.itemKey {
            feedItemKeys[notice.postID] = itemKey
        }
        let authorKey = feedKeys[notice.authorID] ?? (notice.authorID == kodeID ? localFeedKey() : nil)
        let key = CloseFriendsStoryRules.resolveKey(
            itemID: notice.postID,
            authorID: notice.authorID,
            itemKeys: feedItemKeys,
            authorKey: authorKey
        )
        guard let blob = await relay.getFeed(id: notice.postID) else { return }
        guard let key else {
            noteFeedRepair(authorID: notice.authorID)
            if !pendingFeedNotices.contains(where: { $0.postID == notice.postID }) {
                pendingFeedNotices.append(notice)
            }
            return
        }
        guard let plain = try? FeedCrypto.open(blob, feedKey: key),
              let item = try? JSONDecoder().decode(KodeFeedItem.self, from: plain) else {
            // Close-friends stories use a per-story key; do not spam friendship repair when a general friend cannot decrypt them.
            if authorKey == nil {
                noteFeedRepair(authorID: notice.authorID)
            }
            return
        }
        guard !item.isExpired else { return }
        pendingFeedNotices.removeAll { $0.postID == notice.postID }
        if let idx = feedItems.firstIndex(where: { $0.id == item.id }) {
            var mergedItem = item
            let preserved = FeedReactionMath.preserveReactions(
                incomingLiked: item.liked,
                incomingLikeCount: item.likeCount,
                incomingViewCount: item.viewCount,
                existingLiked: feedItems[idx].liked,
                existingLikeCount: feedItems[idx].likeCount,
                existingViewCount: feedItems[idx].viewCount
            )
            mergedItem.liked = preserved.liked
            mergedItem.likeCount = preserved.likeCount
            mergedItem.viewCount = preserved.viewCount
            feedItems[idx] = mergedItem
        } else {
            feedItems.insert(item, at: 0)
        }
        persist()
    }

    private func noteFeedRepair(authorID: String) {
        guard authorID != kodeID else { return }
        beginSilentFriendshipHeal(contactID: authorID, mailbox: authorID)
    }

    func noteSilentAlanVoiceJoin(alanID: String, roomID: String) {
        let room = alanRoomKey(alanID: alanID, roomID: roomID)
        rosterSummaries[room] = nil
        Task { @MainActor in
            _ = await refreshRoomSummary(alanID: alanID, roomID: roomID)
        }
    }

    @discardableResult
    func putFeedReact(parent: String, text: String) async -> (ok: Bool, code: String?) {
        guard let item = feedItems.first(where: { $0.id == parent }) else {
            return (false, "feed_missing")
        }
        guard let key = resolvedFeedKey(for: item) else {
            noteFeedRepair(authorID: item.authorID)
            return (false, "missing_key")
        }
        let isComment = text.hasPrefix("comment:")
        let isEmoji = text.hasPrefix("emoji:")
        let wireKind = isComment ? "comment" : (isEmoji ? "emoji" : text)
        let wireText = isComment ? String(text.dropFirst(8)) : (isEmoji ? String(text.dropFirst(6)) : nil)
        guard let payload = try? JSONEncoder().encode(FeedReactWire(
                kind: wireKind,
                authorID: kodeID,
                authorName: ownFeedAuthorName(),
                text: wireText,
                createdAt: Date()
              )),
              let sealed = try? FeedCrypto.seal(payload, feedKey: key) else {
            return (false, "seal_failed")
        }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let reactKind = (isComment || isEmoji) ? nil : text
        return await relay.putFeedDetailed(id: id, kind: "react", blob: sealed, parent: parent, reactKind: reactKind)
    }

    private func startSharedSFUCall(title: String, roomSeed: String, contactID: String, announce: Bool = true, callID: String? = nil) {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                KODESignpost.event("alan-microphone")
                guard granted else {
                    self.micDenied = true
                    self.toast = "KODE şifreli arama için mikrofon izni gerekli"
                    if contactID.hasPrefix("a:") { self.finishMasaConnect(success: false) }
                    return
                }
                self.beginSharedVoice(title: title, roomSeed: roomSeed, contactID: contactID, announce: announce, callID: callID)
            }
        }
    }

    private func beginSharedVoice(title: String, roomSeed: String, contactID: String, announce: Bool, callID: String?) {
        let room = String(SHA256.hash(data: Data(roomSeed.utf8)).map { String(format: "%02x", $0) }.joined().prefix(32))
        callRoom = room
        callContactID = contactID
        if contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == contactID }) {
            callKey = group.key
        } else if let ids = CallChrome.alanRoomIDs(from: contactID), let alan = alanlar.first(where: { $0.id == ids.alanID }) {
            callKey = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
        } else {
            callKey = CallFrame.freshCallKey()
        }
        let recordID = callID ?? UUID().uuidString
        if announce, SharedCallRing.announcesJoin(contactID: contactID) {
            announceSharedCall(contactID: contactID, title: title, callID: recordID)
        }
        let record = CallRecord(
            id: recordID,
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
        callMinimized = contactID.hasPrefix("a:")
        markChatRead(record.contactID)
        callPhase = "connecting"
        callMuted = false
        mediaEpoch = 1
        beginCallAudio(callID: record.id, handle: title, outgoing: true)
        restoreCallAudio()
        Task { @MainActor in
            let status = await SFUClient.status()
            let mediaKey = CallMediaKey.derive(callKey: self.callKey, room: self.callRoom, epoch: 1)
            if CallTransportPolicy.choose(sfuAvailable: status.available, frameE2EEReady: mediaKey.count == 32) == .sfu {
                await self.startSFU(mediaKey: mediaKey)
            } else {
                await self.startFrameGroupVoice()
            }
        }
    }

    private func startFrameGroupVoice() async {
        guard let joined = await SFUClient.join(room: callRoom) else {
            toast = "Ses odasına katılınamadı"
            if isAlanHangout { finishMasaConnect(success: false) }
            endCall(localOnly: true, missed: false, reason: "frame-voice-join-failed", path: "startFrameGroupVoice")
            return
        }
        KODESignpost.event("alan-join")
        usingFrameVoice = true
        frameVoiceSession = joined.sessionId
        sfuRoster = joined.roster
        KODESignpost.event("alan-roster")
        rosterSummaries[callRoom] = (
            RosterSummary(
                room: callRoom,
                count: joined.roster.participants.count,
                cameras: joined.roster.cameras,
                identities: joined.roster.participants.map(\.identity)
            ),
            Date()
        )
        callPathStatus = "Şifreli ses"
        callRelay.onFrame = { [weak self] pcm in
            Task { @MainActor in
                self?.callEngine.play(pcm)
            }
        }
        callRelay.connect(relayURL: Self.liveRelayURL, room: callRoom, secret: callKey)
        startRelayMedia()
        markCallMediaConnected()
        frameVoiceRosterTask?.cancel()
        frameVoiceRosterTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.usingFrameVoice, self.activeCall != nil {
                if let snapshot = await SFUClient.roster(room: self.callRoom) {
                    if !snapshot.participants.contains(where: { $0.identity == self.localCallIdentity || $0.identity == self.kodeID }) {
                        CallDiagnosticLog.shared.record("roster-omitted-self", detail: "path=frame-voice")
                    }
                    self.sfuRoster = snapshot
                    self.rosterSummaries[self.callRoom] = (
                        RosterSummary(
                            room: self.callRoom,
                            count: snapshot.participants.count,
                            cameras: snapshot.cameras,
                            identities: snapshot.participants.map(\.identity)
                        ),
                        Date()
                    )
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private func announceSharedCall(contactID: String, title: String, callID: String) {
        let payload = ["kind": "call", "title": title, "room": callRoom, "from": kodeID, "callId": callID]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        guard SharedCallRing.announcesJoin(contactID: contactID) else { return }
        if contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == contactID }),
           let sealed = try? GroupCrypto.seal(data, groupKey: group.key) {
            relay.put(mailbox: group.mailbox, id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed)
        }
    }

    func announceSharedCallEnd(contactID: String, callID: String) {
        let payload = ["kind": "call-end", "callId": callID, "from": kodeID]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        guard SharedCallRing.announcesJoin(contactID: contactID) else { return }
        if contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == contactID }),
           let sealed = try? GroupCrypto.seal(data, groupKey: group.key) {
            relay.put(mailbox: group.mailbox, id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })), blob: sealed)
        }
    }

    func ingestAlanMembership(mailbox: String, blob: Data) -> Bool {
        guard let alan = alanlar.first(where: { alanMembershipMailbox($0).lowercased() == mailbox.lowercased() }) else { return false }
        guard let plain = try? GroupCrypto.open(blob, groupKey: alan.key) else { return false }
        if let obj = try? JSONSerialization.jsonObject(with: plain) as? [String: String],
           obj["destroy"] == alan.id {
            leaveAlan(alan, force: true)
            toast = "Alan silindi"
            return true
        }
        guard let card = try? JSONDecoder().decode(AlanInviteCard.self, from: plain),
              card.alan.id == alan.id else { return false }
        if let idx = alanlar.firstIndex(where: { $0.id == alan.id }) {
            alanlar[idx] = mergeIncomingAlan(card.alan, into: alanlar[idx])
            persist()
            watchSocialMailboxes()
        }
        return true
    }
}
