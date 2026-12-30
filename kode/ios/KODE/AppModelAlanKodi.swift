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

extension AppModel {
    func alanKodiEnabled(_ alanID: String) -> Bool {
        alanKodiOn[alanID] == true
    }

    func canUseAlanKodi(_ alan: KodeAlan) -> Bool {
        alanKodiEnabled(alan.id) && alan.canModerate(kodeID)
    }

    func alanKodiWelcome(_ alanID: String) -> String {
        let stored = alanKodiWelcomes[alanID] ?? ""
        return stored.isEmpty ? AlanKodi.defaultWelcome : stored
    }

    func alanKodiLines(for alanID: String) -> [AlanKodiLine] {
        alanKodiLogs[alanID] ?? []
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
        relay.alanKodi(id: alan.id, action: "set", on: on, welcome: nil) { [weak self] ok, json in
            guard let self else { return }
            guard ok else {
                self.toast = "Alan Kodi güncellenemedi"
                return
            }
            self.alanKodiOn[alan.id] = (json?["on"] as? Bool) ?? on
            if let welcome = json?["welcome"] as? String { self.alanKodiWelcomes[alan.id] = welcome }
            self.toast = on ? "Alan Kodi eklendi" : (AlanKodi.removalEnabled ? "Alan Kodi kaldırıldı" : "Alan Kodi kaldırma şimdilik kapalı")
            self.syncAlanKodi()
        }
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
    }

    func applyAlanKodiNotices(_ notices: [AlanKodiNotice]) {
        var seen = Set(UserDefaults.standard.stringArray(forKey: "kode.alanKodi.seen") ?? [])
        var changed = false
        for notice in notices {
            guard !seen.contains(notice.id) else { continue }
            guard let alan = alanlar.first(where: { $0.id == notice.alan }),
                  let room = alan.chatRooms.first ?? alan.rooms.first else { continue }
            let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
            if messages.contains(where: { $0.id == notice.id }) {
                seen.insert(notice.id)
                changed = true
                continue
            }
            let name = alan.members.first(where: { relayIdentity(for: $0.signingPub) == notice.member })?.displayName ?? "yeni üye"
            let text = AlanKodi.renderWelcome(notice.welcome, name: name)
            let created = Date(timeIntervalSince1970: notice.at)
            let meta = GroupSenderMeta(senderID: "alan-kodi", senderName: AlanKodi.botName, alanKodi: true)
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
            changed = true
        }
        if changed {
            UserDefaults.standard.set(Array(seen.suffix(400)), forKey: "kode.alanKodi.seen")
            persist()
        }
    }

    func runAlanKodi(_ raw: String, alan: KodeAlan) async -> String {
        guard canUseAlanKodi(alan) else { return "Alan Kodi yalnızca yönetici ve moderatör içindir." }
        let command = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let reply: String
        switch AlanKodi.parse(command) {
        case .help:
            reply = AlanKodi.helpText(isAdmin: alan.canAdminister(kodeID))
        case .welcomeShow:
            reply = "Karşılama: \(alanKodiWelcome(alan.id))"
        case .welcomeSet(let text):
            reply = await setAlanKodiWelcome(text, alan: alan)
        case .members:
            reply = alanMemberList(alan)
        case .online:
            reply = await alanOnlineList(alan)
        case .invite:
            reply = alanInviteReply(alan)
        case .announce(let text):
            reply = announceWithAlanKodi(text, alan: alan)
        case .kick(let name):
            reply = kickWithAlanKodi(name, alan: alan)
        case .mute(let name):
            reply = await muteWithAlanKodi(name, alan: alan)
        case .unknown:
            reply = "Bu komutu bilmiyorum. /yardim yaz."
        }
        rememberAlanKodi(command, reply: reply, alanID: alan.id)
        return reply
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

    private func announceWithAlanKodi(_ text: String, alan: KodeAlan) -> String {
        guard let room = alan.chatRooms.first ?? alan.rooms.first else { return "Ana sohbet bulunamadı." }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Duyuru metni yaz." }
        sendAlanKodiAnnouncement(trimmed, alan: alan, room: room)
        return "Duyuru ana sohbete yazıldı."
    }

    private func kickWithAlanKodi(_ name: String, alan: KodeAlan) -> String {
        guard let member = matchAlanMember(name, alan: alan) else { return "Bu adda bir üye yok." }
        if member.id == kodeID { return "Kendini çıkaramazsın." }
        let role = alan.role(of: member.id)
        if role == .admin { return "Yönetici çıkarılamaz." }
        if !alan.canAdminister(kodeID), role != .member { return "Moderatör yalnızca üyeyi çıkarabilir." }
        kickAlanMember(member.id, alan: alan)
        return "\(member.displayName) Alan'dan çıkarıldı."
    }

    private func muteWithAlanKodi(_ name: String, alan: KodeAlan) async -> String {
        guard let member = matchAlanMember(name, alan: alan) else { return "Bu adda bir üye yok." }
        guard let target = relayIdentity(for: member.signingPub) else { return "Üyenin kimliği yok." }
        for room in alan.rooms where room.isVoice {
            if let summary = await refreshRoomSummary(alanID: alan.id, roomID: room.id),
               summary.identities.contains(target) {
                moderateAlanVoice(alan: alan, roomID: room.id, target: target, action: "mute")
                return "\(member.displayName) susturuldu."
            }
        }
        return "\(member.displayName) şu an bir masada değil."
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
        if let data = try? JSONEncoder().encode(alanKodiLogs) {
            UserDefaults.standard.set(data, forKey: alanKodiLogKey)
        }
    }

    func loadAlanKodiLogs() {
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
