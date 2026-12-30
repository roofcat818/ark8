import CryptoKit
import Foundation
import KODECore

/// Pinned messages, group/Alan polls, story emoji reactions, and close-friends E2EE stories.
extension AppModel {

    // MARK: - Pinned Messages (1:1, Group, Alan)

    func pinnedMessage(for conversationID: String) -> ChatMessage? {
        guard let msgID = pinnedMessageIDs[conversationID] else { return nil }
        return messages.first(where: { $0.id == msgID && $0.contactID == conversationID })
    }

    func isMessagePinned(_ message: ChatMessage) -> Bool {
        pinnedMessageIDs[message.contactID] == message.id
    }

    func togglePin(message: ChatMessage) {
        guard canPinThread(message.contactID) else { return }
        if isMessagePinned(message) {
            unpinMessage(in: message.contactID)
        } else {
            pinMessage(message)
        }
    }

    func pinMessage(_ message: ChatMessage) {
        let convID = message.contactID
        pinnedMessageIDs[convID] = message.id
        persist()
        toast = "Mesaj sabitlendi"
        broadcastPinState(conversationID: convID, messageID: message.id, pinned: true)
    }

    func unpinMessage(in conversationID: String) {
        guard let existingID = pinnedMessageIDs.removeValue(forKey: conversationID) else { return }
        persist()
        toast = "Sabitleme kaldırıldı"
        broadcastPinState(conversationID: conversationID, messageID: existingID, pinned: false)
    }

    func applyIncomingPin(conversationID: String, messageID: String, pinned: Bool) {
        if pinned {
            if messages.contains(where: { $0.id == messageID && $0.contactID == conversationID }) {
                pinnedMessageIDs[conversationID] = messageID
                persist()
            }
        } else {
            if pinnedMessageIDs[conversationID] == messageID || messageID.isEmpty {
                pinnedMessageIDs.removeValue(forKey: conversationID)
                persist()
            }
        }
    }

    func pruneStalePinsAndPolls() {
        let liveIDs = Set(messages.map(\.id))
        let prunedPins = PinnedMessageRules.prune(pins: pinnedMessageIDs, liveMessageIDs: liveIDs)
        if prunedPins != pinnedMessageIDs {
            pinnedMessageIDs = prunedPins
        }
        let now = Date()
        let beforeCount = threadPolls.count
        threadPolls = threadPolls.filter { key, state in
            state.expiresAt > now && liveIDs.contains(key)
        }
        _ = beforeCount
    }

    private func broadcastPinState(conversationID: String, messageID: String, pinned: Bool) {
        if conversationID.hasPrefix("g:") {
            let groupID = String(conversationID.dropFirst(2))
            guard let group = groups.first(where: { $0.id == groupID }) else { return }
            sendThreadPayload(
                threadID: conversationID,
                mailbox: group.mailbox,
                key: group.key,
                retention: group.retention,
                text: pinned ? "📌 Mesaj sabitlendi" : "📌 Sabitleme kaldırıldı",
                replyTo: nil,
                kind: pinned ? "pin" : "unpin",
                groupID: group.id,
                targetID: messageID,
                storeLocal: false
            )
            return
        }
        if conversationID.hasPrefix("a:") {
            let parts = conversationID.split(separator: ":").map(String.init)
            guard parts.count >= 3,
                  let alan = alanlar.first(where: { $0.id == parts[1] }),
                  let room = alan.rooms.first(where: { $0.id == parts[2] }) else { return }
            sendThreadPayload(
                threadID: conversationID,
                mailbox: alanRoomMailbox(alan: alan, roomID: room.id),
                key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id),
                retention: room.retention,
                text: pinned ? "📌 Mesaj sabitlendi" : "📌 Sabitleme kaldırıldı",
                replyTo: nil,
                kind: pinned ? "pin" : "unpin",
                alanID: alan.id,
                roomID: room.id,
                targetID: messageID,
                storeLocal: false
            )
            return
        }
        // 1:1 DM via silent MessageControl inside PayloadKind.receipt (gracefully ignored on older versions).
        guard let contact = contacts.first(where: { $0.id == conversationID }),
              let data = MessageControl.encode(.init(op: pinned ? "pin" : "unpin", id: messageID)) else { return }
        transmit(kind: .receipt, body: data, to: contact, replyTo: nil, messageID: nil)
    }

    // MARK: - Polls (Groups & Alan Rooms)

    func pollState(for messageID: String) -> KodePollState? {
        threadPolls[messageID]
    }

    func sendThreadPoll(
        question: String,
        optionTexts: [String],
        allowsMultiple: Bool,
        threadID: String
    ) {
        let cleanQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let options = optionTexts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(KodePollWire.maxOptions)
            .map { KodePollOption(text: String($0.prefix(KodePollWire.maxOptionLength))) }
        let pollID = UUID().uuidString
        let poll = KodePollWire(
            id: pollID,
            question: String(cleanQuestion.prefix(KodePollWire.maxQuestionLength)),
            options: Array(options),
            allowsMultiple: allowsMultiple,
            closed: false
        )
        guard poll.isValid else {
            toast = "Anket sorusu ve en az 2 seçenek gerekli"
            return
        }

        let now = Date()
        if threadID.hasPrefix("g:") {
            let groupID = String(threadID.dropFirst(2))
            guard let group = groups.first(where: { $0.id == groupID }) else { return }
            let expiresAt = ConversationRetentionPolicy.expiry(createdAt: now, retention: group.retention, sharedThread: true)
            threadPolls[pollID] = KodePollState(poll: poll, threadID: threadID, creatorID: kodeID, createdAt: now, expiresAt: expiresAt)
            sendThreadPayload(
                threadID: threadID,
                mailbox: group.mailbox,
                key: group.key,
                retention: group.retention,
                text: poll.fallbackText(),
                replyTo: nil,
                kind: "poll",
                groupID: group.id,
                storeLocal: true,
                customMessageID: pollID,
                poll: poll
            )
            persist()
            return
        }

        if threadID.hasPrefix("a:") {
            let parts = threadID.split(separator: ":").map(String.init)
            guard parts.count >= 3,
                  let alan = alanlar.first(where: { $0.id == parts[1] }),
                  let room = alan.rooms.first(where: { $0.id == parts[2] }) else { return }
            let expiresAt = ConversationRetentionPolicy.expiry(createdAt: now, retention: room.retention, sharedThread: true)
            threadPolls[pollID] = KodePollState(poll: poll, threadID: threadID, creatorID: kodeID, createdAt: now, expiresAt: expiresAt)
            sendThreadPayload(
                threadID: threadID,
                mailbox: alanRoomMailbox(alan: alan, roomID: room.id),
                key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id),
                retention: room.retention,
                text: poll.fallbackText(),
                replyTo: nil,
                kind: "poll",
                alanID: alan.id,
                roomID: room.id,
                storeLocal: true,
                customMessageID: pollID,
                poll: poll
            )
            persist()
        }
    }

    func votePoll(pollID: String, optionID: String) {
        guard let existing = threadPolls[pollID], !existing.poll.closed else { return }
        let updated = existing.applyingToggle(voterID: kodeID, optionID: optionID)
        threadPolls[pollID] = updated
        KODEHaptics.soft()
        persist()
        let selected = updated.votes[kodeID] ?? []
        let voteWire = KodePollVoteWire(
            pollID: pollID,
            optionIDs: selected,
            voterID: kodeID,
            voterName: ownFeedAuthorName(),
            closePoll: false
        )
        broadcastPollVote(voteWire, threadID: existing.threadID, fallback: "📊 \(ownFeedAuthorName()) ankete oy verdi")
    }

    func closePoll(pollID: String) {
        guard var existing = threadPolls[pollID], !existing.poll.closed else { return }
        guard canClosePoll(existing) else { return }
        existing.poll.closed = true
        threadPolls[pollID] = existing
        persist()
        let voteWire = KodePollVoteWire(
            pollID: pollID,
            optionIDs: [],
            voterID: kodeID,
            voterName: ownFeedAuthorName(),
            closePoll: true
        )
        broadcastPollVote(voteWire, threadID: existing.threadID, fallback: "📊 Anket kapatıldı")
    }

    func canClosePoll(_ state: KodePollState) -> Bool {
        if state.creatorID == kodeID { return true }
        if state.threadID.hasPrefix("g:") {
            let gid = String(state.threadID.dropFirst(2))
            return groups.first(where: { $0.id == gid })?.role(of: kodeID) == .admin
        }
        if state.threadID.hasPrefix("a:") {
            let parts = state.threadID.split(separator: ":").map(String.init)
            if parts.count >= 2 {
                return alanlar.first(where: { $0.id == parts[1] })?.members.first(where: { $0.id == kodeID })?.role == .admin
            }
        }
        return false
    }

    func ingestIncomingPoll(
        _ poll: KodePollWire,
        threadID: String,
        creatorID: String,
        createdAt: Date,
        retention: ConversationRetention
    ) {
        guard poll.isValid else { return }
        let expiresAt = ConversationRetentionPolicy.expiry(createdAt: createdAt, retention: retention, sharedThread: true)
        if threadPolls[poll.id] == nil {
            threadPolls[poll.id] = KodePollState(
                poll: poll,
                threadID: threadID,
                creatorID: creatorID,
                createdAt: createdAt,
                expiresAt: expiresAt
            )
            persist()
        }
    }

    func ingestIncomingPollVote(_ vote: KodePollVoteWire) {
        guard let existing = threadPolls[vote.pollID] else { return }
        threadPolls[vote.pollID] = existing.applyingWireVote(vote)
        persist()
    }

    private func broadcastPollVote(_ vote: KodePollVoteWire, threadID: String, fallback: String) {
        if threadID.hasPrefix("g:") {
            let groupID = String(threadID.dropFirst(2))
            guard let group = groups.first(where: { $0.id == groupID }) else { return }
            sendThreadPayload(
                threadID: threadID,
                mailbox: group.mailbox,
                key: group.key,
                retention: group.retention,
                text: fallback,
                replyTo: nil,
                kind: "pollVote",
                groupID: group.id,
                targetID: vote.pollID,
                storeLocal: false,
                pollVote: vote
            )
            return
        }
        if threadID.hasPrefix("a:") {
            let parts = threadID.split(separator: ":").map(String.init)
            guard parts.count >= 3,
                  let alan = alanlar.first(where: { $0.id == parts[1] }),
                  let room = alan.rooms.first(where: { $0.id == parts[2] }) else { return }
            sendThreadPayload(
                threadID: threadID,
                mailbox: alanRoomMailbox(alan: alan, roomID: room.id),
                key: alan.key,
                retention: room.retention,
                text: fallback,
                replyTo: nil,
                kind: "pollVote",
                alanID: alan.id,
                roomID: room.id,
                targetID: vote.pollID,
                storeLocal: false,
                pollVote: vote
            )
        }
    }

    // MARK: - Story Emoji Reactions

    func reactStoryEmoji(_ emoji: String, on item: KodeFeedItem) {
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        KODEHaptics.soft()

        // Optimistic local update
        var audience = storyAudience[item.id] ?? StoryAudience(viewers: [], likers: [])
        var entries = audience.emojiReactions.map {
            StoryEmojiEntry(authorID: $0.id, authorName: $0.name, emoji: $0.emoji, createdAt: $0.createdAt)
        }
        entries.append(StoryEmojiEntry(authorID: kodeID, authorName: ownFeedAuthorName(), emoji: trimmed, createdAt: Date()))
        let agg = StoryEmojiReactionRules.aggregate(entries, selfID: kodeID)
        audience.emojiReactions = agg.latestPerAuthor.map {
            StoryEmojiPerson(id: $0.authorID, name: $0.authorName, emoji: $0.emoji, createdAt: $0.createdAt)
        }
        audience.emojiSummaries = agg.summaries
        storyAudience[item.id] = audience

        Task {
            let res = await putFeedReact(parent: item.id, text: "emoji:\(trimmed)")
            if res.ok, item.authorID != kodeID {
                notifyFeedAuthor(item, kind: "emoji", text: "hikâyene \(trimmed) tepkisi verdi")
            }
        }
    }

    // MARK: - Close-Friends Stories (Per-Story 256-bit E2EE Key)

    func isCloseFriend(_ contactID: String) -> Bool {
        closeFriendIDs.contains(contactID)
    }

    func toggleCloseFriend(_ contactID: String) {
        if closeFriendIDs.contains(contactID) {
            closeFriendIDs.remove(contactID)
        } else {
            closeFriendIDs.insert(contactID)
        }
        persist()
    }

    func eligibleCloseFriends() -> [Contact] {
        let peers = contacts.map { FeedVisibility.Peer(id: $0.id, friendship: $0.friendship, blocked: $0.blocked) }
        let ids = Set(CloseFriendsStoryRules.eligibleRecipients(closeFriendIDs: closeFriendIDs, peers: peers))
        return contacts.filter { ids.contains($0.id) }
    }

    func resolvedFeedKey(for item: KodeFeedItem) -> Data? {
        let authorKey: Data?
        if WorldStories.isOwnStory(authorID: item.authorID, ownIdentity: kodeID) {
            authorKey = localFeedKey()
        } else if let direct = feedKeys[item.authorID] {
            authorKey = direct
        } else {
            let norm = FeedReactionMath.normalizedID(item.authorID)
            authorKey = feedKeys.first(where: { FeedReactionMath.normalizedID($0.key) == norm })?.value
        }
        return CloseFriendsStoryRules.resolveKey(
            itemID: item.id,
            authorID: item.authorID,
            itemKeys: feedItemKeys,
            authorKey: authorKey
        )
    }

    @discardableResult
    func publishCloseFriendsStory(caption: String, imageJPEG: Data?, alanInvite: KodeAlan? = nil) async -> Bool {
        guard KodeLegal.termsAccepted else {
            toast = "Paylaşmak için Kullanım Koşulları'nı kabul etmelisin"
            return false
        }
        let recipients = eligibleCloseFriends()
        guard !recipients.isEmpty else {
            toast = "Önce en az bir yakın arkadaş seç"
            return false
        }
        let itemID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        var prepared = KodeFeedItem(
            id: itemID,
            authorID: kodeID,
            authorName: ownFeedAuthorName(),
            kind: "story",
            caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
            imageJPEG: imageJPEG,
            createdAt: Date(),
            expiresAt: FeedTTL.expiry(kind: "story"),
            liked: false,
            comments: [],
            viewCount: 0,
            likeCount: nil,
            audience: CloseFriendsStoryRules.closeFriendsTag,
            alanInviteCode: alanInvite?.inviteCode,
            alanInviteName: alanInvite?.name
        )
        if let alanInvite {
            publishAlanInvite(alanInvite)
        }
        if let imageJPEG {
            guard let compressed = MediaSanitizer.feedJPEG(from: imageJPEG) else {
                toast = "Fotoğraf hazırlanamadı"
                return false
            }
            prepared.imageJPEG = compressed
        }
        // Fresh 256-bit key per close-friends story so non-close friends can never decrypt it.
        let storyKey = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        guard let plain = try? JSONEncoder().encode(prepared),
              let sealed = try? FeedCrypto.seal(plain, feedKey: storyKey) else {
            toast = "Hikâye şifrelenemedi"
            return false
        }
        if sealed.count > 1_400_000 {
            toast = "Fotoğraf çok büyük. Daha küçük bir görsel seçin."
            return false
        }
        var upload = sealed
        var result = await relay.putFeedDetailed(id: prepared.id, kind: "story", blob: upload)
        if !result.ok, result.code == "too_large", let image = prepared.imageJPEG,
           let smaller = MediaSanitizer.feedJPEG(from: image, maxSide: 960, maxBytes: 420_000) {
            prepared.imageJPEG = smaller
            if let plain2 = try? JSONEncoder().encode(prepared),
               let sealed2 = try? FeedCrypto.seal(plain2, feedKey: storyKey) {
                upload = sealed2
                result = await relay.putFeedDetailed(id: prepared.id, kind: "story", blob: upload)
            }
        }
        if !result.ok {
            try? await Task.sleep(nanoseconds: 700_000_000)
            result = await relay.putFeedDetailed(id: prepared.id, kind: "story", blob: upload)
        }
        if !result.ok {
            toast = feedUploadError(result.code, story: true)
            return false
        }
        feedItemKeys[prepared.id] = storyKey
        feedItems.insert(prepared, at: 0)
        persist()

        // Deliver the per-story key ONLY to selected mutual close friends over 1:1 E2EE sealed channels.
        let notice = FeedNotice(postID: prepared.id, authorID: kodeID, kind: "story", itemKey: storyKey)
        if let noticeData = try? JSONEncoder().encode(notice) {
            for contact in recipients {
                transmit(kind: .feed, body: noticeData, to: contact, replyTo: nil, messageID: nil)
            }
        }
        let pushIDs = recipients.compactMap { relayIdentity(for: $0.signingPub) }
        if !pushIDs.isEmpty {
            let eventId = "story:\(prepared.id.prefix(48))"
            Task {
                await self.relay.sendPushNotify(
                    to: pushIDs,
                    kind: PushNotificationKind.story.rawValue,
                    eventId: eventId
                )
            }
        }
        return true
    }
}
