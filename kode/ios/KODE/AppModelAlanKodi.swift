import Foundation
import KODECore

struct AlanKodiNotice: Equatable {
    var id: String
    var alan: String
    var member: String
    var at: Double
    var welcome: String
}

struct AlanKodiLine: Identifiable, Codable, Equatable {
    var id: String
    var command: String
    var reply: String
}

struct AlanKodiSavedItem: Identifiable, Codable, Equatable {
    var id: String
    var text: String
    var savedAt: Date
}

struct AlanKodiResult: Equatable {
    enum Audience: Equatable {
        case publicPosted
        case publicPending
        case privateOnly
        case failed
    }

    var text: String
    var audience: Audience

    static func publicPosted(_ text: String) -> AlanKodiResult { AlanKodiResult(text: text, audience: .publicPosted) }
    static func publicPending(_ text: String) -> AlanKodiResult { AlanKodiResult(text: text, audience: .publicPending) }
    static func `private`(_ text: String) -> AlanKodiResult { AlanKodiResult(text: text, audience: .privateOnly) }
    static func failed(_ text: String) -> AlanKodiResult { AlanKodiResult(text: text, audience: .failed) }
}

extension AppModel {
    func alanKodiEnabled(_ alanID: String) -> Bool {
        alanKodiOn[alanID] == true
    }

    func canUseAlanKodi(_ alan: KodeAlan) -> Bool {
        alanKodiEnabled(alan.id) && alan.canModerate(kodeID)
    }

    func alanKodiAccess(_ alan: KodeAlan) -> AlanKodi.Access {
        AlanKodi.access(isAdmin: alan.canAdminister(kodeID), isModerator: alan.canModerate(kodeID))
    }

    func alanKodiHelpText(_ alan: KodeAlan) -> String {
        let text = AlanKodi.helpText(access: alanKodiAccess(alan))
        guard !KODELevelDisplay.isVisible else { return text }
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix("/seviye") }
            .joined(separator: "\n")
    }

    func canRunAlanKodi(_ alan: KodeAlan) -> Bool {
        alanKodiEnabled(alan.id) && alan.members.contains(where: { $0.id == kodeID })
    }

    func showsAlanKodiCard(_ message: ChatMessage, alan: KodeAlan) -> Bool {
        let meta = alanKodiMeta(message)
        let local = meta?.kodiScope == "welcome" || meta?.kodiScope == "private" || meta?.kodiScope == "intro"
        let staff = alan.members.first(where: { $0.id == (meta?.senderID ?? "") })?.role.canModerateAlan == true
        return AlanKodi.showsCard(localOnly: local, claimedKodi: meta?.alanKodi == true, senderIsStaff: staff)
    }

    func alanKodiWireAllowed(
        senderID: String?,
        signature: Data?,
        members: [GroupMember],
        messageID: String,
        senderName: String,
        text: String,
        createdAt: Double,
        replyTo: String?,
        kind: String?,
        staffOnly: Bool = false
    ) -> Bool {
        guard let senderID, senderID != AlanKodi.memberID, !senderID.isEmpty else { return false }
        guard let signature, !signature.isEmpty else { return false }
        guard let member = members.first(where: { $0.id == senderID }),
              let pub = member.signingPub else { return false }
        if staffOnly, !member.role.canModerateAlan { return false }
        let item = SignedHistoryItem(messageID: messageID, senderID: senderID, senderName: senderName, text: text, createdAt: createdAt, replyTo: replyTo, kind: kind ?? "text", signature: signature)
        return RoomHistoryAuth.verifyMessage(item, senderPublicKey: pub)
    }

    func alanKodiMeta(_ message: ChatMessage) -> GroupSenderMeta? {
        message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
    }

    func alanKodiWelcome(_ alanID: String) -> String {
        let stored = alanKodiWelcomes[alanID] ?? ""
        return stored.isEmpty ? AlanKodi.defaultWelcome : stored
    }

    func alanKodiLines(for alanID: String) -> [AlanKodiLine] {
        alanKodiLogs[alanID] ?? []
    }

    func canInviteAlanKodi(_ alan: KodeAlan) -> Bool {
        alan.canAdminister(kodeID)
    }

    func inviteAlanKodi(_ alan: KodeAlan) {
        guard canInviteAlanKodi(alan) else {
            toast = "Alan Kodi'yi yalnızca yönetici ekleyebilir"
            return
        }
        if alanKodiEnabled(alan.id) {
            toast = "Alan Kodi zaten bu Alan'da"
            return
        }
        setAlanKodiEnabled(alan, on: true)
    }

    func setAlanKodiEnabled(_ alan: KodeAlan, on: Bool) {
        guard alan.canAdminister(kodeID) else {
            toast = "Alan Kodi'yi yalnızca yönetici ekleyebilir"
            return
        }
        if !on && !AlanKodi.removalEnabled {
            toast = "Alan Kodi kaldırma şimdilik kapalı"
            return
        }
        if on, alanKodiEnabled(alan.id) {
            toast = "Alan Kodi zaten bu Alan'da"
            return
        }
        if on { pendingAlanKodiIntroIDs.insert(alan.id) }
        if alanKodiUsesLocalApply {
            applyAlanKodiSet(alan, on: on, welcome: nil)
            return
        }
        relay.alanKodi(id: alan.id, action: "set", on: on, welcome: nil) { [weak self] ok, json in
            guard let self else { return }
            guard ok else {
                self.pendingAlanKodiIntroIDs.remove(alan.id)
                self.toast = "Alan Kodi güncellenemedi"
                return
            }
            let enabled = (json?["on"] as? Bool) ?? on
            let welcome = json?["welcome"] as? String
            self.applyAlanKodiSet(alan, on: enabled, welcome: welcome)
            self.syncAlanKodi()
        }
    }

    /// Applies a confirmed Kodi on/off change. Only the inviting device posts the intro card.
    func applyAlanKodiSet(_ alan: KodeAlan, on: Bool, welcome: String?) {
        alanKodiOn[alan.id] = on
        if let welcome { alanKodiWelcomes[alan.id] = welcome }
        toast = on ? "Alan Kodi eklendi" : (AlanKodi.removalEnabled ? "Alan Kodi kaldırıldı" : "Alan Kodi kaldırma şimdilik kapalı")
        if on, pendingAlanKodiIntroIDs.remove(alan.id) != nil {
            postAlanKodiIntro(alan, join: nextAlanKodiJoin(alan.id))
        }
        if !on {
            pendingAlanKodiIntroIDs.remove(alan.id)
            clearAlanKodiIntroPost(alan.id)
        }
    }

    func alanKodiIntroCards(alanID: String) -> [ChatMessage] {
        messages.filter { message in
            guard message.id.hasPrefix("kodi-intro:\(alanID):") else { return false }
            return alanKodiMeta(message)?.kodiScope == "intro" || alanKodiMeta(message)?.alanKodi == true
        }
    }

    private var alanKodiUsesLocalApply: Bool {
        if NSClassFromString("XCTestCase") != nil { return true }
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-KODEAlanDemo")
            || ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo")
            || ProcessInfo.processInfo.arguments.contains("-KODEAlanInviteDemo")
            || ProcessInfo.processInfo.arguments.contains("-KODEAlanKodiIntroDemo")
        #else
        return false
        #endif
    }

    private func postAlanKodiIntro(_ alan: KodeAlan, join: Int) {
        let messageID = AlanKodi.introMessageID(alanID: alan.id, join: join)
        if messages.contains(where: { $0.id == messageID }) {
            rememberAlanKodiIntroPost(alan.id, join: join)
            return
        }
        if alanKodiIntroPostedJoin(alan.id) >= join { return }
        guard let room = alan.chatRooms.first ?? alan.rooms.first else { return }
        let text = AlanKodi.introCardText(alanName: alan.name)
        sendThreadPayload(
            threadID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id),
            mailbox: alanRoomMailbox(alan: alan, roomID: room.id),
            key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id),
            retention: room.retention,
            text: text,
            replyTo: nil,
            kind: "alanKodi",
            alanID: alan.id,
            roomID: room.id,
            customMessageID: messageID,
            alanKodi: true
        )
        if let index = messages.firstIndex(where: { $0.id == messageID }) {
            var meta = alanKodiMeta(messages[index]) ?? GroupSenderMeta(senderID: kodeID, senderName: AlanKodi.botName, alanKodi: true)
            meta.alanKodi = true
            meta.kodiScope = "intro"
            meta.senderName = AlanKodi.botName
            messages[index].payloadJSON = (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
            persist()
        }
        rememberAlanKodiIntroPost(alan.id, join: join)
    }

    private func nextAlanKodiJoin(_ alanID: String) -> Int {
        let key = "kode.alanKodi.joinSeq.\(alanID)"
        let next = UserDefaults.standard.integer(forKey: key) + 1
        UserDefaults.standard.set(next, forKey: key)
        return next
    }

    private func alanKodiIntroPostedJoin(_ alanID: String) -> Int {
        UserDefaults.standard.integer(forKey: "kode.alanKodi.introPosted.\(alanID)")
    }

    private func rememberAlanKodiIntroPost(_ alanID: String, join: Int) {
        UserDefaults.standard.set(join, forKey: "kode.alanKodi.introPosted.\(alanID)")
    }

    private func clearAlanKodiIntroPost(_ alanID: String) {
        UserDefaults.standard.removeObject(forKey: "kode.alanKodi.introPosted.\(alanID)")
    }

    func syncAlanKodi() {
        relay.syncCircles { [weak self] json in
            guard let self, let json else { return }
            self.applyAlanKodiSync(json)
        }
    }

    func applyAlanKodiSync(_ json: [String: Any]) {
        if let map = json["kodi"] as? [String: [String: Any]] {
            for (id, row) in map {
                alanKodiOn[id] = row["on"] as? Bool ?? false
                if let welcome = row["welcome"] as? String { alanKodiWelcomes[id] = welcome }
            }
        }
        if let bans = json["kodiBans"] as? [String: [String]] {
            alanKodiBans = bans
        }
        if let mutes = json["kodiMutes"] as? [String: [String: Double]] {
            alanKodiMutes = mutes
        } else if let mutes = json["kodiMutes"] as? [String: [String: Int]] {
            alanKodiMutes = mutes.mapValues { row in row.mapValues(Double.init) }
        }
        registerAlanKodiMailboxes()
        applyAlanKodiPlay(json)
        let raw = json["kodiNotices"] as? [[String: Any]] ?? []
        let notices = raw.compactMap { row -> AlanKodiNotice? in
            guard let id = row["id"] as? String,
                  let alan = row["alan"] as? String,
                  let member = row["member"] as? String else { return nil }
            let at = row["at"] as? Double ?? (row["at"] as? Int).map(Double.init) ?? Date().timeIntervalSince1970 * 1000
            let welcome = row["welcome"] as? String ?? AlanKodi.defaultWelcome
            return AlanKodiNotice(id: id, alan: alan, member: member, at: at > 10_000_000_000 ? at / 1000 : at, welcome: welcome)
        }
        applyAlanKodiNotices(notices)
        retryPendingAlanKodiWelcomes()
    }

    func applyAlanKodiNotices(_ notices: [AlanKodiNotice]) {
        var seen = Set(UserDefaults.standard.stringArray(forKey: "kode.alanKodi.seen") ?? [])
        var pending = pendingAlanKodiNotices
        var changed = false
        for notice in notices {
            if let index = messages.firstIndex(where: { $0.id == notice.id }) {
                if refreshAlanKodiWelcomeIfNeeded(at: index, notice: notice) { changed = true }
                seen.insert(notice.id)
                pending.removeAll { $0.id == notice.id }
                continue
            }
            guard !seen.contains(notice.id) else { continue }
            guard let alan = alanlar.first(where: { $0.id == notice.alan }),
                  let room = alan.chatRooms.first ?? alan.rooms.first else {
                if !pending.contains(where: { $0.id == notice.id }) { pending.append(notice) }
                continue
            }
            guard let name = alanKodiWelcomeName(alan: alan, member: notice.member) else {
                if !pending.contains(where: { $0.id == notice.id }) { pending.append(notice) }
                continue
            }
            let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
            let text = alanKodiWelcomeBody(alan: alan, template: notice.welcome, name: name)
            let created = Date(timeIntervalSince1970: notice.at)
            let meta = GroupSenderMeta(senderID: AlanKodi.memberID, senderName: AlanKodi.botName, alanKodi: true, kodiScope: "welcome")
            messages.append(ChatMessage(
                id: notice.id,
                contactID: thread,
                kind: .text,
                text: text,
                audioFile: nil,
                mediaFile: nil,
                outgoing: false,
                createdAt: created,
                expiresAt: ConversationRetentionPolicy.expiry(createdAt: created, retention: room.retention, sharedThread: true),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false,
                payloadJSON: (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
            ))
            seen.insert(notice.id)
            pending.removeAll { $0.id == notice.id }
            changed = true
        }
        pendingAlanKodiNotices = pending
        if changed {
            UserDefaults.standard.set(Array(seen.suffix(400)), forKey: "kode.alanKodi.seen")
            persist()
        }
    }

    func retryPendingAlanKodiWelcomes() {
        guard !pendingAlanKodiNotices.isEmpty else { return }
        applyAlanKodiNotices(pendingAlanKodiNotices)
    }

    private func alanKodiWelcomeName(alan: KodeAlan, member: String) -> String? {
        guard let found = alan.members.first(where: { relayIdentity(for: $0.signingPub) == member }) else { return nil }
        let name = found.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    private func alanKodiWelcomeBody(alan: KodeAlan, template: String, name: String) -> String {
        let title = AlanKodi.welcomeTitle(name: name)
        let custom = template.trimmingCharacters(in: .whitespacesAndNewlines)
        let subtitle = AlanKodi.welcomeSubtitle(alanName: alan.name, custom: custom, name: name)
        if custom.isEmpty || custom == AlanKodi.defaultWelcome || AlanKodi.renderWelcome(custom, name: name) == AlanKodi.renderWelcome("", name: name) {
            return "\(title)\n\(subtitle)"
        }
        return AlanKodi.renderWelcome(custom, name: name)
    }

    private func refreshAlanKodiWelcomeIfNeeded(at index: Int, notice: AlanKodiNotice) -> Bool {
        guard let alan = alanlar.first(where: { $0.id == notice.alan }),
              let name = alanKodiWelcomeName(alan: alan, member: notice.member) else { return false }
        let text = alanKodiWelcomeBody(alan: alan, template: notice.welcome, name: name)
        let current = messages[index].text
        guard current != text, current.contains("yeni üye") || current.contains("@üye") || current.contains("Hoş geldin") else { return false }
        if current.contains(name) { return false }
        messages[index].text = text
        return true
    }

    func runAlanKodi(_ raw: String, alan: KodeAlan, room: KodeAlanRoom? = nil) async -> String {
        await alanKodiRun(raw, alan: alan, room: room).text
    }

    func alanKodiRun(_ raw: String, alan: KodeAlan, room: KodeAlanRoom? = nil) async -> AlanKodiResult {
        guard canRunAlanKodi(alan) else { return .failed("Alan Kodi bu Alan'da kapalı.") }
        let command = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = AlanKodi.parse(command)
        if parsed != .unknown, let spec = AlanKodi.spec(for: command), !AlanKodi.allowed(spec, access: alanKodiAccess(alan)) {
            let result = AlanKodiResult.failed("Bu komut yalnızca yönetici ve moderatör içindir.")
            rememberAlanKodi(command, reply: result.text, alanID: alan.id)
            return result
        }
        if case .welcomeSet = parsed, !alan.canAdminister(kodeID) {
            let result = AlanKodiResult.failed("Karşılamayı yalnızca yönetici değiştirir.")
            rememberAlanKodi(command, reply: result.text, alanID: alan.id)
            return result
        }
        if case .rules(let text) = parsed, !text.isEmpty, !alan.canAdminister(kodeID) {
            let result = AlanKodiResult.failed("Kuralları yalnızca yönetici koyar.")
            rememberAlanKodi(command, reply: result.text, alanID: alan.id)
            return result
        }
        let result: AlanKodiResult
        switch parsed {
        case .help:
            result = .private(alanKodiHelpText(alan))
        case .welcomeShow:
            result = .private("Karşılama: \(alanKodiWelcome(alan.id))")
        case .welcomeSet(let text):
            result = alanKodiStatus(await setAlanKodiWelcome(text, alan: alan), ok: "Karşılama kaydedildi:")
        case .members:
            result = .private(alanMemberList(alan))
        case .online:
            result = .private(await alanOnlineList(alan))
        case .invite:
            let reply = alanInviteReply(alan)
            result = reply.hasPrefix("Davet kodu:") ? .private(reply) : .failed(reply)
        case .announce(let text):
            let reply = announceWithAlanKodi(text, alan: alan, room: room)
            result = reply == "Duyuru odaya yazıldı." ? .publicPosted(reply) : .failed(reply)
        case .kick(let name):
            let reply = kickWithAlanKodi(name, alan: alan)
            result = reply.hasSuffix("Alan'dan çıkarıldı.") ? .private(reply) : .failed(reply)
        case .mute(let name):
            let reply = await muteWithAlanKodi(name, alan: alan)
            result = reply.contains("dakika susturuldu.") ? .private(reply) : .failed(reply)
        case .warn(let name):
            let reply = warnWithAlanKodi(name, alan: alan, room: room)
            result = reply == "Uyarı odaya yazıldı." ? .publicPosted(reply) : .failed(reply)
        case .ban(let name):
            let reply = await moderateAlanKodi(name, alan: alan, action: "ban")
            result = reply.hasSuffix("yasaklandı.") ? .private(reply) : .failed(reply)
        case .unban(let token):
            let reply = await unbanWithAlanKodi(token, alan: alan)
            result = reply == "Yasak kaldırıldı." ? .private(reply) : .failed(reply)
        case .bans:
            let reply = banListReply(alan)
            result = reply == "Bu komut yalnızca yönetici ve moderatör içindir." ? .failed(reply) : .private(reply)
        case .poll(let raw):
            let reply = pollWithAlanKodi(raw, alan: alan, room: room)
            result = reply.hasPrefix("Anket açıldı:") ? .publicPending(reply) : .failed(reply)
        case .save(let text):
            let reply = saveAlanKodiItem(text, alanID: alan.id)
            result = reply.hasPrefix("Kaydedildi.") ? .private(reply) : .failed(reply)
        case .saved:
            result = .private(savedAlanKodiReply(alan.id))
        case .deleteSaved(let token):
            let reply = deleteAlanKodiItem(token, alanID: alan.id)
            result = reply == "Kayıt silindi." ? .private(reply) : .failed(reply)
        case .giveaway(let prize):
            let reply = await startAlanGiveaway(prize, alan: alan)
            result = reply == "Çekiliş başladı." ? .publicPosted(reply) : .failed(reply)
        case .giveawayEnd:
            let reply = await finishAlanGiveaway(alan)
            result = reply.hasPrefix("Kazanan:") ? .publicPosted(reply) : .failed(reply)
        case .event(let raw):
            let reply = await scheduleAlanEvent(raw, alan: alan)
            result = reply == "Hatırlatma kuruldu." ? .publicPending(reply) : .failed(reply)
        case .level:
            result = .private(alanLevelReply(alan))
        case .leaderboard:
            result = .private(alanLeaderboardReply(alan))
        case .rules(let text):
            if text.isEmpty {
                result = .private(alanRulesReply(alan))
            } else {
                let reply = await setAlanRules(text, alan: alan)
                let ok = reply == "Kural kapısı kapandı." || reply.hasPrefix("Yeni üyeler")
                result = ok ? .publicPending(reply) : .failed(reply)
            }
        case .autoReply(let raw):
            result = alanKodiStatus(await setAlanAutoReply(raw, alan: alan), ok: "Otomatik yanıt kaydedildi")
        case .autoReplies:
            result = .private(alanAutoReplyList(alan))
        case .autoReplyDelete(let trigger):
            result = alanKodiStatus(await deleteAlanAutoReply(trigger, alan: alan), ok: "Otomatik yanıt silindi")
        case .filter(let raw):
            let reply = await setAlanFilter(raw, alan: alan)
            result = (reply.hasPrefix("Filtre açık") || reply == "Filtre kapalı.") ? .private(reply) : .failed(reply)
        case .unknown:
            result = .failed("Bu komutu bilmiyorum. /yardim seç.")
        }
        rememberAlanKodi(command, reply: result.text, alanID: alan.id)
        return result
    }

    private func alanKodiStatus(_ reply: String, ok: String) -> AlanKodiResult {
        reply.hasPrefix(ok) || reply.contains(ok) ? .private(reply) : .failed(reply)
    }

    /// Composer send. Returns true when the draft was consumed.
    func submitAlanRoomComposer(_ raw: String, alan: KodeAlan, room: KodeAlanRoom, replyTo: String?) async -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        alanKodiComposerHint = nil
        guard AlanKodi.looksLikeSlash(trimmed), canRunAlanKodi(alan) else {
            sendAlanRoomText(trimmed, alan: alan, room: room, replyTo: replyTo)
            return true
        }
        let parsed = AlanKodi.parse(trimmed)
        if parsed == .unknown {
            if let spec = AlanKodi.spec(for: trimmed), spec.argument == .required {
                alanKodiComposerHint = "Kullanım: \(spec.usage)"
            } else {
                alanKodiComposerHint = AlanKodi.unknownHint
            }
            return false
        }
        let result = await alanKodiRun(trimmed, alan: alan, room: room)
        switch result.audience {
        case .publicPosted:
            break
        case .publicPending:
            if case .rules = parsed {
                sendAlanKodiAnnouncement(result.text, alan: alan, room: alan.chatRooms.first ?? room)
            } else {
                sendAlanKodiAnnouncement(result.text, alan: alan, room: room)
            }
        case .privateOnly, .failed:
            insertPrivateAlanKodi(result.text, alan: alan, room: room)
        }
        return true
    }

    private func alanRulesReply(_ alan: KodeAlan) -> String {
        let text = alanKodiPlay[alan.id]?.rulesText ?? ""
        return text.isEmpty ? "Bu Alan için kural yazılmamış." : text
    }

    func postLocalOrPublicKodi(_ text: String, alan: KodeAlan, room: KodeAlanRoom, publicRoom: Bool) {
        if publicRoom {
            sendAlanKodiAnnouncement(text, alan: alan, room: room)
            return
        }
        insertPrivateAlanKodi(text, alan: alan, room: room)
    }

    func insertPrivateAlanKodi(_ text: String, alan: KodeAlan, room: KodeAlanRoom) {
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        let now = Date()
        let meta = GroupSenderMeta(senderID: AlanKodi.memberID, senderName: AlanKodi.botName, alanKodi: true, kodiScope: "private")
        messages.append(ChatMessage(
            id: "kodi-local-\(UUID().uuidString)",
            contactID: thread,
            kind: .text,
            text: text,
            audioFile: nil,
            mediaFile: nil,
            outgoing: false,
            createdAt: now,
            expiresAt: ConversationRetentionPolicy.expiry(createdAt: now, retention: room.retention, sharedThread: true),
            status: .delivered,
            replyTo: nil,
            reaction: nil,
            listened: true,
            collapsed: false,
            payloadJSON: (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
        ))
        persist()
    }

    func resolveIncomingAlanKodi(kind: String?, senderID: String?, senderName: String, members: [GroupMember], claimedKodi: Bool) -> (kind: String, senderName: String, kodi: Bool) {
        let wantsKodi = kind == "alanKodi" || claimedKodi
        guard wantsKodi else { return (kind ?? "text", senderName, false) }
        let role = members.first(where: { $0.id == senderID })?.role
        if role == .admin || role == .moderator {
            return ("alanKodi", AlanKodi.botName, true)
        }
        let real = members.first(where: { $0.id == senderID })?.displayName ?? senderName
        return ("text", real, false)
    }

    private func setAlanKodiWelcome(_ text: String, alan: KodeAlan) async -> String {
        guard alan.canAdminister(kodeID) else { return "Karşılamayı yalnızca yönetici değiştirir." }
        guard let clean = AlanKodi.sanitizedWelcome(text) else { return "Karşılama 1–180 karakter olmalı." }
        return await withCheckedContinuation { continuation in
            relay.alanKodi(id: alan.id, action: "welcome", on: nil, welcome: clean) { [weak self] ok, json in
                if ok, let welcome = json?["welcome"] as? String {
                    self?.alanKodiWelcomes[alan.id] = welcome
                    continuation.resume(returning: "Karşılama kaydedildi: \(welcome)")
                } else {
                    continuation.resume(returning: "Karşılama kaydedilemedi.")
                }
            }
        }
    }

    private func alanMemberList(_ alan: KodeAlan) -> String {
        var lines = alan.members.map { member in
            "\(member.displayName) · \(member.role.turkishLabel)"
        }
        if alanKodiEnabled(alan.id) {
            lines.append("\(AlanKodi.botName) · \(AlanKodi.botLabel)")
        }
        return lines.isEmpty ? "Üye yok." : lines.joined(separator: "\n")
    }

    private func alanOnlineList(_ alan: KodeAlan) async -> String {
        var onlineIDs = Set<String>()
        for member in alan.members {
            if member.id == kodeID {
                onlineIDs.insert(member.id)
            } else if contacts.first(where: { $0.id == member.id })?.displayedPresence != .offline,
                      contacts.contains(where: { $0.id == member.id }) {
                onlineIDs.insert(member.id)
            }
        }
        for room in alan.rooms where room.isVoice {
            if let summary = await refreshRoomSummary(alanID: alan.id, roomID: room.id) {
                for identity in summary.identities {
                    if let member = alan.members.first(where: { relayIdentity(for: $0.signingPub) == identity }) {
                        onlineIDs.insert(member.id)
                    }
                }
            }
        }
        let names = alan.members.filter { onlineIDs.contains($0.id) }.map(\.displayName)
        return names.isEmpty ? "Şu an çevrimiçi görünen üye yok." : "Çevrimiçi: " + names.joined(separator: ", ")
    }

    private func alanInviteReply(_ alan: KodeAlan) -> String {
        guard alan.canAdminister(kodeID) else { return "Davet kodunu yalnızca yönetici görür." }
        guard !alan.inviteCode.isEmpty else { return "Bu Alanın davet kodu yok." }
        return "Davet kodu: \(alan.inviteCode)"
    }

    private func announceWithAlanKodi(_ text: String, alan: KodeAlan, room: KodeAlanRoom? = nil) -> String {
        guard alan.canModerate(kodeID) else { return "Duyuruyu yalnızca yönetici ve moderatör yazar." }
        guard let target = room ?? alan.chatRooms.first ?? alan.rooms.first else { return "Ana sohbet bulunamadı." }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Duyuru metni yaz." }
        sendAlanKodiAnnouncement(trimmed, alan: alan, room: target)
        return "Duyuru odaya yazıldı."
    }

    private func kickWithAlanKodi(_ name: String, alan: KodeAlan) -> String {
        guard alan.canModerate(kodeID) else { return "Bu komut yalnızca yönetici ve moderatör içindir." }
        guard let member = matchAlanMember(name, alan: alan) else { return "Bu adda bir üye yok." }
        if member.id == kodeID { return "Kendini çıkaramazsın." }
        let role = alan.role(of: member.id)
        if role == .admin { return "Yönetici çıkarılamaz." }
        if !alan.canAdminister(kodeID), role != .member { return "Moderatör yalnızca üyeyi çıkarabilir." }
        kickAlanMember(member.id, alan: alan)
        return "\(member.displayName) Alan'dan çıkarıldı."
    }

    private func muteWithAlanKodi(_ raw: String, alan: KodeAlan) async -> String {
        guard alan.canModerate(kodeID) else { return "Bu komut yalnızca yönetici ve moderatör içindir." }
        let split = AlanKodi.splitMute(raw)
        guard let member = matchAlanMember(split.name, alan: alan) else { return "Bu adda bir üye yok." }
        guard let denied = moderationDenied(member, alan: alan) else {
            guard let target = relayIdentity(for: member.signingPub) else { return "Üyenin kimliği yok." }
            let ok = await alanKodiAction(alan.id, action: "mute", target: target, seconds: split.seconds)
            guard ok else { return "Susturma uygulanamadı." }
            for room in alan.rooms where room.isVoice {
                if let summary = await refreshRoomSummary(alanID: alan.id, roomID: room.id),
                   summary.identities.contains(target) {
                    moderateAlanVoice(alan: alan, roomID: room.id, target: target, action: "mute")
                }
            }
            let minutes = Int(split.seconds / 60)
            return "\(member.displayName) \(minutes) dakika susturuldu."
        }
        return denied
    }

    private func warnWithAlanKodi(_ raw: String, alan: KodeAlan, room: KodeAlanRoom? = nil) -> String {
        guard alan.canModerate(kodeID) else { return "Bu komut yalnızca yönetici ve moderatör içindir." }
        let name = raw.split(separator: " ").first.map(String.init) ?? raw
        guard let member = matchAlanMember(raw, alan: alan) ?? matchAlanMember(name, alan: alan) else { return "Bu adda bir üye yok." }
        let reason = raw.lowercased().hasPrefix(member.displayName.lowercased())
            ? String(raw.dropFirst(member.displayName.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
        guard let denied = moderationDenied(member, alan: alan) else {
            let text = reason.isEmpty ? "@\(member.displayName) uyarıldı." : "@\(member.displayName) uyarıldı: \(reason)"
            guard let target = room ?? alan.chatRooms.first ?? alan.rooms.first else { return "Ana sohbet bulunamadı." }
            sendAlanKodiAnnouncement(text, alan: alan, room: target)
            return "Uyarı odaya yazıldı."
        }
        return denied
    }

    private func moderateAlanKodi(_ name: String, alan: KodeAlan, action: String) async -> String {
        guard alan.canModerate(kodeID) else { return "Bu komut yalnızca yönetici ve moderatör içindir." }
        guard let member = matchAlanMember(name, alan: alan) else { return "Bu adda bir üye yok." }
        if let denied = moderationDenied(member, alan: alan) { return denied }
        guard let target = relayIdentity(for: member.signingPub) else { return "Üyenin kimliği yok." }
        let ok = await alanKodiAction(alan.id, action: action, target: target, seconds: nil)
        guard ok else { return "İşlem uygulanamadı." }
        if action == "ban" { kickAlanMember(member.id, alan: alan) }
        return "\(member.displayName) yasaklandı."
    }

    private func unbanWithAlanKodi(_ token: String, alan: KodeAlan) async -> String {
        guard alan.canModerate(kodeID) else { return "Bu komut yalnızca yönetici ve moderatör içindir." }
        let needle = token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let bans = alanKodiBans[alan.id] ?? []
        let target = bans.first(where: { $0 == needle || $0.hasPrefix(needle) })
            ?? alan.members.first(where: { $0.displayName.compare(token, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }).flatMap { relayIdentity(for: $0.signingPub) }
        guard let target else { return "Bu yasak bulunamadı. /yasaklar ile kimliğe bak." }
        let ok = await alanKodiAction(alan.id, action: "unban", target: target, seconds: nil)
        return ok ? "Yasak kaldırıldı." : "Yasak kaldırılamadı."
    }

    private func banListReply(_ alan: KodeAlan) -> String {
        guard alan.canModerate(kodeID) else { return "Bu komut yalnızca yönetici ve moderatör içindir." }
        let bans = alanKodiBans[alan.id] ?? []
        if bans.isEmpty { return "Yasaklı kimse yok." }
        return bans.map { id in
            let name = alan.members.first(where: { relayIdentity(for: $0.signingPub) == id })?.displayName
            return name.map { "\($0) · \(id.prefix(8))" } ?? String(id.prefix(12))
        }.joined(separator: "\n")
    }

    private func pollWithAlanKodi(_ raw: String, alan: KodeAlan, room: KodeAlanRoom? = nil) -> String {
        guard alan.canModerate(kodeID) else { return "Bu komut yalnızca yönetici ve moderatör içindir." }
        guard let parts = AlanKodi.pollParts(raw) else { return "Kullanım: /anket Soru | seçenek | seçenek" }
        guard let target = room ?? alan.chatRooms.first ?? alan.rooms.first else { return "Ana sohbet bulunamadı." }
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: target.id)
        sendThreadPoll(question: parts.question, optionTexts: parts.options, allowsMultiple: false, threadID: thread)
        return "Anket açıldı: \(parts.question)"
    }

    private func moderationDenied(_ member: GroupMember, alan: KodeAlan) -> String? {
        if member.id == kodeID { return "Kendine işlem yapamazsın." }
        let role = alan.role(of: member.id)
        if role == .admin { return "Yöneticiye işlem yapılamaz." }
        if !alan.canAdminister(kodeID), role != .member { return "Moderatör yalnızca üyeye işlem yapabilir." }
        return nil
    }

    func alanSendBlocked(_ alanID: String) -> Bool {
        let me = ownRelayIdentity
        if (alanKodiBans[alanID] ?? []).contains(me) {
            toast = "Bu Alan'dan yasaklandın"
            return true
        }
        if let until = alanKodiMutes[alanID]?[me], until > Date().timeIntervalSince1970 * 1000 {
            toast = "Bu Alan'da susturuldun"
            return true
        }
        return false
    }

    private func alanKodiAction(_ alanID: String, action: String, target: String, seconds: TimeInterval?) async -> Bool {
        await withCheckedContinuation { continuation in
            relay.alanKodiModerate(id: alanID, action: action, target: target, seconds: seconds) { ok in
                continuation.resume(returning: ok)
            }
        }
    }

    private func registerAlanKodiMailboxes() {
        for alan in alanlar where alan.members.contains(where: { $0.id == kodeID }) {
            let boxes = alan.rooms.map { alanRoomMailbox(alan: alan, roomID: $0.id) }
            relay.alanKodiMailboxes(id: alan.id, mailboxes: boxes)
        }
    }

    private func saveAlanKodiItem(_ text: String, alanID: String) -> String {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return "Kaydedilecek metin yaz." }
        var items = alanKodiSaved[alanID] ?? []
        items.append(AlanKodiSavedItem(id: UUID().uuidString, text: String(clean.prefix(500)), savedAt: Date()))
        alanKodiSaved[alanID] = items
        persistAlanKodiSaved()
        scheduleBackupSync(immediate: true)
        return "Kaydedildi. 24 saat temizliğinden sonra da bu panelde durur."
    }

    private func savedAlanKodiReply(_ alanID: String) -> String {
        let items = alanKodiSaved[alanID] ?? []
        if items.isEmpty { return "Kayıt yok." }
        return items.enumerated().map { "\($0.offset + 1). \($0.element.text)" }.joined(separator: "\n")
    }

    private func deleteAlanKodiItem(_ token: String, alanID: String) -> String {
        guard let index = Int(token.trimmingCharacters(in: .whitespacesAndNewlines)), index >= 1 else { return "Silinecek numarayı yaz." }
        var items = alanKodiSaved[alanID] ?? []
        guard items.indices.contains(index - 1) else { return "Bu numarada kayıt yok." }
        let removed = items.remove(at: index - 1)
        alanKodiSaved[alanID] = items
        noteAlanKodiSavedDeleted(removed.id)
        persistAlanKodiSaved()
        scheduleBackupSync(immediate: true)
        return "Kayıt silindi."
    }

    func deleteAlanKodiSaved(id: String, alanID: String) {
        alanKodiSaved[alanID]?.removeAll { $0.id == id }
        noteAlanKodiSavedDeleted(id)
        persistAlanKodiSaved()
        scheduleBackupSync(immediate: true)
    }

    func persistAlanKodiSaved() {
        persist()
    }

    func loadAlanKodiSaved() {
        if !plaintextSecretsMigrated, !vaultStoredAlanKodiSaved, alanKodiSaved.isEmpty,
           let data = UserDefaults.standard.data(forKey: "kode.alanKodi.saved.\(kodeID)"),
           let saved = try? JSONDecoder().decode([String: [AlanKodiSavedItem]].self, from: data) {
            alanKodiSaved = saved
        }
        if !plaintextSecretsMigrated, !vaultStoredAlanKodiSavedDeletedIDs, alanKodiSavedDeletedIDs.isEmpty {
            alanKodiSavedDeletedIDs = UserDefaults.standard.stringArray(forKey: "kode.alanKodi.savedDeleted.\(kodeID)") ?? alanKodiSavedDeletedIDs
        }
        let deleted = Set(alanKodiSavedDeletedIDs)
        if !deleted.isEmpty {
            for alanID in alanKodiSaved.keys {
                alanKodiSaved[alanID]?.removeAll { deleted.contains($0.id) }
            }
        }
    }

    private func noteAlanKodiSavedDeleted(_ id: String) {
        if !alanKodiSavedDeletedIDs.contains(id) {
            alanKodiSavedDeletedIDs.append(id)
        }
        if alanKodiSavedDeletedIDs.count > 400 {
            alanKodiSavedDeletedIDs.removeFirst(alanKodiSavedDeletedIDs.count - 400)
        }
    }

    private func matchAlanMember(_ name: String, alan: KodeAlan) -> GroupMember? {
        let needle = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = alan.members.first(where: { $0.displayName.compare(needle, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            return exact
        }
        let hits = alan.members.filter { $0.displayName.localizedCaseInsensitiveContains(needle) }
        return hits.count == 1 ? hits[0] : nil
    }

    private func rememberAlanKodi(_ command: String, reply: String, alanID: String) {
        var lines = alanKodiLogs[alanID] ?? []
        lines.append(AlanKodiLine(id: UUID().uuidString, command: command, reply: reply))
        if lines.count > 80 { lines.removeFirst(lines.count - 80) }
        alanKodiLogs[alanID] = lines
        persist()
    }

    func loadAlanKodiLogs() {
        if plaintextSecretsMigrated || vaultStoredAlanKodiLogs { return }
        if !alanKodiLogs.isEmpty { return }
        guard let data = UserDefaults.standard.data(forKey: alanKodiLogKey),
              let logs = try? JSONDecoder().decode([String: [AlanKodiLine]].self, from: data) else { return }
        alanKodiLogs = logs
    }

    private var alanKodiLogKey: String { "kode.alanKodi.logs.\(kodeID)" }

    func sendAlanKodiAnnouncement(_ text: String, alan: KodeAlan, room: KodeAlanRoom) {
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        sendThreadPayload(
            threadID: thread,
            mailbox: alanRoomMailbox(alan: alan, roomID: room.id),
            key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id),
            retention: room.retention,
            text: text,
            replyTo: nil,
            kind: "alanKodi",
            alanID: alan.id,
            roomID: room.id,
            alanKodi: true
        )
    }
}

extension AppModel {
    static let alanLightningFreshness: TimeInterval = 45

    func alanTableIdentities(_ alan: KodeAlan) -> [String] {
        if isSeatedAtMasa(alanID: alan.id), let ids = sfuRoster?.participants.map(\.identity), !ids.isEmpty {
            return ids
        }
        guard let room = masaRoom(for: alan) else { return [] }
        let key = alanRoomKey(alanID: alan.id, roomID: room.id)
        if let demo = demoRoomOccupancy[key]?.identities, !demo.isEmpty { return demo }
        return rosterSummaries[key]?.0.identities ?? []
    }

    func alanLightningTargets(_ alan: KodeAlan) -> [String] {
        let mine = Set([kodeID, localCallIdentity, ownRelayIdentity])
        return alanTableIdentities(alan).filter { !mine.contains($0) && canonicalPersonID($0) != kodeID }
    }

    func alanLightningLine(senderName: String) -> String {
        "\(senderName) masaya Lightning gönderdi"
    }

    static func alanLightningCanonical(messageID: String, targets: [String]) -> Data {
        Data("lightning|\(messageID)|\(targets.sorted().joined(separator: ","))".utf8)
    }

    func sendAlanTableLightning(alan: KodeAlan, room: KodeAlanRoom) {
        guard isSeatedAtMasa(alanID: alan.id) else {
            toast = "Lightning için masada olmalısın"
            return
        }
        let targets = alanLightningTargets(alan)
        guard !targets.isEmpty else {
            toast = "Masada kimse yok"
            return
        }
        let decision = nudgeDecision(for: "alan-lightning:\(alan.id)")
        guard decision.allowed else {
            toast = "Lightning \(NudgePolicy.countdownLabel(decision.retryAfter)) sn sonra"
            return
        }
        let now = Date()
        nudgeSentAt["alan-lightning:\(alan.id)", default: []].append(now)
        let name = profile.displayName.isEmpty ? "Bir üye" : profile.displayName
        let text = alanLightningLine(senderName: name)
        let messageID = UUID().uuidString
        let signature = (try? RoomHistoryAuth.sign(Self.alanLightningCanonical(messageID: messageID, targets: targets), privateKey: identity.identity.signingPrivate)) ?? Data()
        sendThreadPayload(
            threadID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id),
            mailbox: alanRoomMailbox(alan: alan, roomID: room.id),
            key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id),
            retention: room.retention,
            text: text,
            replyTo: nil,
            kind: "alanLightning",
            alanID: alan.id,
            roomID: room.id,
            customMessageID: messageID,
            lightningTo: targets,
            lightningSig: signature
        )
    }

    /// Stores the quiet line when the sender and target signature are valid. Plays only for a seated, addressed receiver.
    @discardableResult
    func acceptAlanTableLightning(
        threadID: String,
        members: [GroupMember],
        messageID: String,
        text: String,
        senderName: String,
        senderID: String?,
        createdAt: Double?,
        signature: Data?,
        replyTo: String?,
        targets: [String]?,
        lightningSig: Data?,
        live: Bool,
        now: Date = Date()
    ) -> Bool {
        guard let ids = CallChrome.alanRoomIDs(from: threadID),
              let alan = alanlar.first(where: { $0.id == ids.alanID }) else { return false }
        guard alanKodiWireAllowed(senderID: senderID, signature: signature, members: members, messageID: messageID, senderName: senderName, text: text, createdAt: createdAt ?? now.timeIntervalSince1970, replyTo: replyTo, kind: "alanLightning") else { return false }
        guard let senderID, let targets, !targets.isEmpty, let lightningSig, !lightningSig.isEmpty,
              let pub = members.first(where: { $0.id == senderID })?.signingPub,
              RoomHistoryAuth.verify(Self.alanLightningCanonical(messageID: messageID, targets: targets), signature: lightningSig, publicKey: pub) else { return false }
        guard live, settings.nudgeEnabled else { return true }
        let stamp = createdAt ?? 0
        guard now.timeIntervalSince1970 - stamp <= Self.alanLightningFreshness, stamp <= now.timeIntervalSince1970 + 5 else { return true }
        guard alanLightningAddressed(targets) else { return true }
        let seated = alanTableIdentities(alan)
        let selfIDs = Set([kodeID, localCallIdentity, ownRelayIdentity])
        guard seated.contains(where: { selfIDs.contains($0) || canonicalPersonID($0) == kodeID }) else { return true }
        if !seated.isEmpty, let senderIdentity = alanLightningSenderIdentity(senderID: senderID, alan: alan) {
            let senderSeated = seated.contains { $0 == senderIdentity || canonicalPersonID($0) == senderID }
            guard senderSeated else { return true }
        }
        let playedKey = "kode.alanLightning.played"
        var played = Set(UserDefaults.standard.stringArray(forKey: playedKey) ?? [])
        guard !played.contains(messageID) else { return true }
        let coolKey = "alan-lightning-in:\(senderID)"
        let previous = lightningCooldownDates(for: coolKey)
        let decision = NudgePolicy.evaluate(sentAt: previous, now: now)
        guard decision.allowed else { return true }
        rememberLightningCooldown(coolKey, at: now, previous: previous)
        played.insert(messageID)
        UserDefaults.standard.set(Array(played.suffix(200)), forKey: playedKey)
        playAlanTableLightning(senderID: senderID, senderName: senderName, alan: alan)
        return true
    }

    private func alanLightningSenderIdentity(senderID: String, alan: KodeAlan) -> String? {
        guard let pub = alan.members.first(where: { $0.id == senderID })?.signingPub else { return nil }
        return relayIdentity(for: pub)
    }

    private func lightningCooldownDates(for key: String) -> [Date] {
        if let memory = nudgeSentAt[key], !memory.isEmpty { return memory }
        let stored = UserDefaults.standard.array(forKey: "kode.\(key)") as? [Double] ?? []
        return stored.map { Date(timeIntervalSince1970: $0) }
    }

    private func rememberLightningCooldown(_ key: String, at now: Date, previous: [Date]) {
        let next = (previous + [now]).filter { now.timeIntervalSince($0) < NudgePolicy.window }
        nudgeSentAt[key] = next
        UserDefaults.standard.set(next.map(\.timeIntervalSince1970), forKey: "kode.\(key)")
    }

    private func alanLightningAddressed(_ targets: [String]) -> Bool {
        let selfIDs = Set([kodeID, localCallIdentity, ownRelayIdentity])
        return targets.contains { selfIDs.contains($0) || canonicalPersonID($0) == kodeID }
    }

    private func playAlanTableLightning(senderID: String, senderName: String, alan: KodeAlan) {
        let member = alan.members.first(where: { $0.id == senderID })
        let contact = contacts.first(where: { $0.id == senderID }) ?? Contact(
            id: senderID,
            displayName: member?.displayName ?? senderName,
            statusText: "",
            agreementPub: Data(),
            signingPub: member?.signingPub ?? Data(),
            verified: false,
            blockedUnknown: false,
            isDemo: false,
            avatarPreset: "classic_1"
        )
        if NSClassFromString("XCTestCase") != nil {
            nudgeBurst = NudgeBurstState(contactID: contact.id, name: contact.shownName, trigger: (nudgeBurst?.trigger ?? 0) + 1, spark: false, mistik: false, sparkCharacter: nil, received: true)
            return
        }
        playNudgeBurst(from: contact)
    }
}
