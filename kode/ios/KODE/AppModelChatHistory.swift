import Foundation
import CryptoKit
import KODECore

extension AppModel {
    func conversationID(for threadID: String) -> String? {
        if threadID.hasPrefix("g:") {
            return ChatHistoryID.group(String(threadID.dropFirst(2)))
        }
        if threadID.hasPrefix("a:") {
            let parts = threadID.split(separator: ":").map(String.init)
            guard parts.count >= 3 else { return nil }
            return ChatHistoryID.alan(alanID: parts[1], roomID: parts[2])
        }
        guard let contact = contacts.first(where: { $0.id == threadID }),
              let peer = relayIdentity(for: contact.signingPub)
        else { return nil }
        return ChatHistoryID.direct(ownRelayIdentity, peer)
    }

    func historyKey(for threadID: String, conversation: String) -> Data? {
        if threadID.hasPrefix("g:") {
            let groupID = String(threadID.dropFirst(2))
            guard let group = groups.first(where: { $0.id == groupID }) else { return nil }
            return ChatHistoryCrypto.sharedKey(groupKey: group.key, conversation: conversation)
        }
        if threadID.hasPrefix("a:") {
            let parts = threadID.split(separator: ":").map(String.init)
            guard parts.count >= 3,
                  let alan = alanlar.first(where: { $0.id == parts[1] })
            else { return nil }
            let roomKey = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: parts[2])
            return ChatHistoryCrypto.sharedKey(groupKey: roomKey, conversation: conversation)
        }
        guard let contact = contacts.first(where: { $0.id == threadID }) else { return nil }
        return try? ChatHistoryCrypto.directKey(
            myAgreementPrivate: identity.identity.agreementPrivate,
            theirAgreementPublic: contact.agreementPub,
            conversation: conversation
        )
    }

    func publishChatHistory(
        threadID: String,
        messageID: String,
        kind: String,
        text: String,
        senderName: String,
        replyTo: String? = nil,
        targetID: String? = nil,
        reaction: String? = nil
    ) {
        guard let conversation = conversationID(for: threadID),
              let key = historyKey(for: threadID, conversation: conversation)
        else { return }
        let plain = ChatHistoryPlain(
            id: messageID,
            kind: kind,
            text: text,
            senderID: kodeID,
            senderName: senderName,
            createdAt: Date().timeIntervalSince1970,
            replyTo: replyTo,
            targetID: targetID,
            reaction: reaction
        )
        guard let encoded = try? JSONEncoder().encode(plain),
              let cipher = try? ChatHistoryCrypto.seal(encoded, key: key)
        else { return }
        Task {
            _ = await ChatHistoryClient.send(
                conversation: conversation,
                clientId: messageID,
                kind: kind,
                cipher: cipher,
                replyTo: replyTo,
                targetId: targetID
            )
        }
    }

    func publishChatHistoryEdit(threadID: String, messageID: String, text: String) {
        guard let conversation = conversationID(for: threadID),
              let key = historyKey(for: threadID, conversation: conversation),
              let remoteID = chatHistoryRemoteIDs[messageID]
        else { return }
        let plain = ChatHistoryPlain(
            id: messageID,
            kind: ChatHistoryRecordKind.edit,
            text: text,
            senderID: kodeID,
            senderName: profile.displayName.isEmpty ? kodeID : profile.displayName,
            createdAt: Date().timeIntervalSince1970
        )
        guard let encoded = try? JSONEncoder().encode(plain),
              let cipher = try? ChatHistoryCrypto.seal(encoded, key: key)
        else { return }
        Task { _ = await ChatHistoryClient.edit(conversation: conversation, id: remoteID, cipher: cipher) }
    }

    func publishChatHistoryDelete(threadID: String, messageID: String) {
        guard let conversation = conversationID(for: threadID),
              let remoteID = chatHistoryRemoteIDs[messageID]
        else { return }
        Task { _ = await ChatHistoryClient.delete(conversation: conversation, id: remoteID) }
    }

    func syncChatHistoryFromServer() {
        guard onboarded else { return }
        publishNotificationKeyring()
        Task { await self.pullChatHistory() }
    }

    func loadOlderChatHistory(threadID: String) {
        Task { await self.pullOlder(threadID: threadID) }
    }

    func chatHistoryHasOlder(_ threadID: String) -> Bool {
        guard let conversation = conversationID(for: threadID),
              let cursor = chatHistoryCursors[conversation]
        else { return false }
        return ChatHistorySyncPlan.shouldLoadOlder(oldestSeq: cursor.oldestSeq, hasMoreBefore: cursor.hasMoreBefore)
    }

    func sealedPushPreview(
        threadID: String,
        senderName: String,
        text: String,
        target: String,
        threadTitle: String? = nil
    ) -> String? {
        guard !settings.hideNotificationPreview,
              let conversation = conversationID(for: threadID),
              let key = historyKey(for: threadID, conversation: conversation)
        else { return nil }
        var preview = PushPreviewPlain(senderName: senderName, text: text, threadTitle: threadTitle, target: target)
        if target == "dm" {
            preview.contactID = threadID
        } else if threadID.hasPrefix("g:") {
            preview.groupID = String(threadID.dropFirst(2))
        } else if threadID.hasPrefix("a:") {
            let parts = threadID.split(separator: ":").map(String.init)
            if parts.count >= 3 {
                preview.alanID = parts[1]
                preview.roomID = parts[2]
            }
        }
        guard let sealed = try? PushPreviewSeal.seal(preview, key: key) else { return nil }
        return sealed.base64EncodedString()
    }

    func publishNotificationKeyring() {
        var contactsKeys: [NotificationKeyring.ContactKey] = []
        for contact in contacts {
            guard let relay = relayIdentity(for: contact.signingPub) else { continue }
            contactsKeys.append(
                NotificationKeyring.ContactKey(
                    contactID: contact.id,
                    relayIdentity: relay,
                    agreementPub: contact.agreementPub,
                    displayName: contact.shownName
                )
            )
        }
        var shared: [NotificationKeyring.SharedKey] = []
        for group in groups {
            guard let conversation = ChatHistoryID.group(group.id) else { continue }
            shared.append(.init(conversation: conversation, key: group.key, title: group.name))
        }
        for alan in alanlar {
            for room in alan.rooms where !room.isVoice {
                guard let conversation = ChatHistoryID.alan(alanID: alan.id, roomID: room.id) else { continue }
                let roomKey = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                shared.append(.init(conversation: conversation, key: roomKey, title: "\(alan.name) • \(room.name)"))
            }
        }
        NotificationKeyring.publish(
            snapshot: .init(hidePreview: settings.hideNotificationPreview, contacts: contactsKeys, shared: shared),
            agreementPrivate: identity.identity.agreementPrivate.rawRepresentation
        )
    }

    func migratePersistentChatRetention() {
        let flag = "kode.chat.persistent.v1"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        for index in messages.indices {
            messages[index].expiresAt = ConversationRetentionPolicy.persistentChatExpiry()
        }
        for index in groups.indices where groups[index].retention == .hours24 {
            groups[index].retention = .forever
        }
        for alanIndex in alanlar.indices {
            for roomIndex in alanlar[alanIndex].rooms.indices where alanlar[alanIndex].rooms[roomIndex].retention == .hours24 {
                alanlar[alanIndex].rooms[roomIndex].retention = .forever
            }
        }
        UserDefaults.standard.set(true, forKey: flag)
        if onboarded { persist() }
    }

    private func pullChatHistory() async {
        var conversations = await ChatHistoryClient.conversations()
        for contact in contacts {
            if let id = conversationID(for: contact.id), !conversations.contains(id) {
                conversations.append(id)
            }
        }
        for group in groups {
            if let id = conversationID(for: "g:\(group.id)"), !conversations.contains(id) {
                conversations.append(id)
            }
        }
        for alan in alanlar {
            for room in alan.rooms where !room.isVoice {
                if let id = conversationID(for: "a:\(alan.id):\(room.id)"), !conversations.contains(id) {
                    conversations.append(id)
                }
            }
        }
        for conversation in conversations {
            guard let threadID = threadID(forConversation: conversation) else { continue }
            if chatHistoryCursors[conversation] == nil,
               let page = await ChatHistoryClient.history(conversation: conversation, beforeSeq: nil) {
                apply(page: page, conversation: conversation, threadID: threadID, older: true)
            }
            await catchup(conversation: conversation, threadID: threadID)
        }
        persist()
    }

    private func pullOlder(threadID: String) async {
        guard let conversation = conversationID(for: threadID) else { return }
        let cursor = chatHistoryCursors[conversation] ?? ChatHistoryCursor()
        guard ChatHistorySyncPlan.shouldLoadOlder(oldestSeq: cursor.oldestSeq, hasMoreBefore: cursor.hasMoreBefore) else { return }
        guard let page = await ChatHistoryClient.history(conversation: conversation, beforeSeq: cursor.oldestSeq) else { return }
        apply(page: page, conversation: conversation, threadID: threadID, older: true)
        persist()
    }

    private func catchup(conversation: String, threadID: String) async {
        var after = chatHistoryCursors[conversation]?.newestSeq ?? 0
        var pages = 0
        while pages < 8 {
            guard let page = await ChatHistoryClient.catchup(conversation: conversation, afterSeq: after) else { break }
            apply(page: page, conversation: conversation, threadID: threadID, older: false)
            let newest = page.messages.map(\.seq).max() ?? after
            if !page.hasMore || newest <= after { break }
            after = newest
            pages += 1
        }
    }

    private func apply(page: ChatHistoryPage, conversation: String, threadID: String, older: Bool) {
        guard let key = historyKey(for: threadID, conversation: conversation) else { return }
        let ordered = older ? page.messages.sorted { $0.seq < $1.seq } : page.messages
        for remote in ordered {
            ingest(remote, threadID: threadID, key: key)
        }
        var cursor = chatHistoryCursors[conversation] ?? ChatHistoryCursor()
        let seqs = page.messages.map(\.seq)
        if let minSeq = seqs.min() {
            cursor.oldestSeq = cursor.oldestSeq == 0 ? minSeq : min(cursor.oldestSeq, minSeq)
        }
        if let maxSeq = seqs.max() {
            cursor.newestSeq = max(cursor.newestSeq, maxSeq)
        }
        if older { cursor.hasMoreBefore = page.hasMore }
        chatHistoryCursors[conversation] = cursor
    }

    private func ingest(_ remote: ChatHistoryRemoteMessage, threadID: String, key: Data) {
        chatHistoryRemoteIDs[remote.clientId] = remote.id
        if remote.deleted || remote.kind == ChatHistoryRecordKind.delete {
            if messages.contains(where: { $0.id == remote.clientId && $0.contactID == threadID }) {
                tombstone(remote.clientId, contactID: threadID)
            }
            return
        }
        guard !remote.cipher.isEmpty,
              let plainData = try? ChatHistoryCrypto.open(remote.cipher, key: key),
              let plain = try? JSONDecoder().decode(ChatHistoryPlain.self, from: plainData)
        else { return }
        if plain.kind == ChatHistoryRecordKind.edit || remote.kind == ChatHistoryRecordKind.edit {
            if let index = messages.firstIndex(where: { $0.id == plain.id && $0.contactID == threadID }) {
                messages[index].text = plain.text
                messages[index].payloadJSON = "{\"edited\":true}"
            }
            return
        }
        if plain.kind == ChatHistoryRecordKind.reaction {
            if let target = plain.targetID,
               let index = messages.firstIndex(where: { $0.id == target && $0.contactID == threadID }) {
                messages[index].reaction = plain.reaction ?? plain.text
            }
            return
        }
        guard !messages.contains(where: { $0.id == plain.id }) else { return }
        guard deletedMessageTombstones[plain.id] == nil else { return }
        let outgoing = plain.senderID == kodeID
        messages.append(
            ChatMessage(
                id: plain.id,
                contactID: threadID,
                kind: .text,
                text: plain.text,
                audioFile: nil,
                mediaFile: nil,
                outgoing: outgoing,
                createdAt: Date(timeIntervalSince1970: plain.createdAt),
                expiresAt: ConversationRetentionPolicy.persistentChatExpiry(),
                status: outgoing ? .sent : .delivered,
                replyTo: plain.replyTo,
                reaction: plain.reaction,
                listened: true,
                collapsed: false,
                payloadJSON: plain.payloadJSON
            )
        )
    }

    private func threadID(forConversation conversation: String) -> String? {
        if let peers = ChatHistoryID.directPeers(conversation) {
            let peer = peers.0 == ownRelayIdentity ? peers.1 : peers.0
            return contacts.first(where: { relayIdentity(for: $0.signingPub) == peer })?.id
        }
        if conversation.hasPrefix("g:") {
            let id = String(conversation.dropFirst(2))
            return groups.contains(where: { $0.id == id }) ? "g:\(id)" : nil
        }
        if conversation.hasPrefix("a:") {
            let parts = conversation.split(separator: ":").map(String.init)
            guard parts.count == 3 else { return nil }
            return "a:\(parts[1]):\(parts[2])"
        }
        return nil
    }
}
