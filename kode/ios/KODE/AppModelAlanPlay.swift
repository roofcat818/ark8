import Foundation
import KODECore
import UserNotifications

struct AlanKodiPlayState: Equatable {
    var giveawayOpen = false
    var giveawayPrize = ""
    var giveawayID = ""
    var rulesOn = false
    var rulesText = ""
    var rulesAccepted = true
    var autoReplies: [AlanAutoReply] = []
    var filterOn = false
    var bannedWords: [String] = []
    var activity: [String: Int] = [:]
    var events: [AlanKodiEvent] = []
}

struct AlanAutoReply: Equatable, Codable {
    var trigger: String
    var reply: String
}

struct AlanKodiEvent: Equatable {
    var id: String
    var fireAt: Double
    var title: String
    var announced: Bool
}

extension AppModel {
    func applyAlanKodiPlay(_ json: [String: Any]) {
        guard let play = json["kodiPlay"] as? [String: [String: Any]] else { return }
        for alan in alanlar {
            guard let row = play[alan.id] else { continue }
            var state = AlanKodiPlayState()
            if let giveaway = row["giveaway"] as? [String: Any] {
                state.giveawayOpen = giveaway["open"] as? Bool ?? false
                state.giveawayID = giveaway["id"] as? String ?? ""
                state.giveawayPrize = openAlanCipher(giveaway["prize"] as? String, alan: alan) ?? ""
            }
            state.rulesOn = row["rulesOn"] as? Bool ?? false
            state.rulesAccepted = row["rulesAccepted"] as? Bool ?? true
            state.rulesText = openAlanCipher(row["rules"] as? String, alan: alan) ?? ""
            state.filterOn = row["filterOn"] as? Bool ?? false
            if let filterJSON = openAlanCipher(row["filter"] as? String, alan: alan),
               let data = filterJSON.data(using: .utf8),
               let words = try? JSONDecoder().decode([String].self, from: data) {
                state.bannedWords = words
            }
            if let autoJSON = openAlanCipher(row["auto"] as? String, alan: alan),
               let data = autoJSON.data(using: .utf8),
               let replies = try? JSONDecoder().decode([AlanAutoReply].self, from: data) {
                state.autoReplies = replies
            }
            if let activity = row["activity"] as? [String: Int] {
                state.activity = activity
            } else if let activity = row["activity"] as? [String: Double] {
                state.activity = activity.mapValues { Int($0) }
            }
            let events = row["events"] as? [[String: Any]] ?? []
            state.events = events.compactMap { event in
                guard let id = event["id"] as? String else { return nil }
                let fire = event["fireAt"] as? Double ?? Double(event["fireAt"] as? Int ?? 0)
                let title = openAlanCipher(event["title"] as? String, alan: alan) ?? "Alan etkinliği"
                return AlanKodiEvent(id: id, fireAt: fire, title: title, announced: event["announced"] as? Bool ?? false)
            }
            alanKodiPlay[alan.id] = state
            scheduleAlanEventReminders(alan: alan, events: state.events)
            announceDueAlanEvents(alan: alan, events: state.events)
        }
    }

    func alanOutgoingBlocked(_ alanID: String, text: String, kind: String) -> Bool {
        guard kind == "text" || kind == "gif", let state = alanKodiPlay[alanID], state.filterOn else { return false }
        if AlanKodi.containsBannedWord(text, words: state.bannedWords) {
            toast = "Bu ileti Alan filtresine takıldı"
            return true
        }
        let thread = alanlar.first(where: { $0.id == alanID }).flatMap { alan in
            (alan.chatRooms.first ?? alan.rooms.first).map { CallChrome.alanRoomContactID(alanID: alan.id, roomID: $0.id) }
        }
        let recent = messages.filter { $0.contactID == thread && $0.outgoing && Date().timeIntervalSince($0.createdAt) < 20 }.map { $0.text.lowercased() }
        if AlanKodi.looksLikeSpam(text, recent: recent) {
            toast = "Çok hızlı ileti, biraz bekle"
            return true
        }
        return false
    }

    func acceptAlanRules(_ alan: KodeAlan) {
        relay.alanKodiPlay(id: alan.id, action: "rules-accept") { [weak self] ok, _ in
            guard ok else { return }
            self?.alanKodiPlay[alan.id]?.rulesAccepted = true
        }
    }

    func joinAlanGiveaway(_ alan: KodeAlan) {
        if settings.demoMode {
            toast = "Çekilişe katıldın"
            return
        }
        relay.alanKodiPlay(id: alan.id, action: "play-join") { [weak self] ok, _ in
            self?.toast = ok ? "Çekilişe katıldın" : "Çekilişe katılınamadı"
            if ok { self?.syncAlanKodi() }
        }
    }

    func maybeAlanAutoReply(text: String, messageID: String, alanID: String, senderID: String?) {
        guard senderID != kodeID,
              let alan = alanlar.first(where: { $0.id == alanID }),
              alan.canModerate(kodeID),
              let state = alanKodiPlay[alanID],
              let reply = AlanKodi.matchedAutoReply(text, replies: state.autoReplies.map { ($0.trigger, $0.reply) }) else { return }
        relay.alanKodiPlay(id: alanID, action: "claim", body: ["key": "reply:\(messageID)"]) { [weak self] ok, json in
            guard ok, json?["claimed"] as? Bool == true, let self,
                  let room = alan.chatRooms.first ?? alan.rooms.first else { return }
            self.sendAlanKodiAnnouncement(reply, alan: alan, room: room)
        }
    }

    func startAlanGiveaway(_ prize: String, alan: KodeAlan) async -> String {
        if settings.demoMode {
            var state = alanKodiPlay[alan.id] ?? AlanKodiPlayState()
            state.giveawayOpen = true
            state.giveawayPrize = prize
            alanKodiPlay[alan.id] = state
            if let room = alan.chatRooms.first ?? alan.rooms.first {
                sendAlanKodiAnnouncement("Çekiliş başladı: \(prize). Katılmak için ana sohbetteki düğmeyi kullan.", alan: alan, room: room)
            }
            return "Çekiliş başladı."
        }
        guard let cipher = sealAlanText(prize, alan: alan) else { return "Ödül yazılamadı." }
        let ok = await playCall(alan.id, "play-giveaway", ["cipher": cipher])
        guard ok else { return "Çekiliş başlatılamadı." }
        if let room = alan.chatRooms.first ?? alan.rooms.first {
            sendAlanKodiAnnouncement("Çekiliş başladı: \(prize). Katılmak için ana sohbetteki düğmeyi kullan.", alan: alan, room: room)
        }
        syncAlanKodi()
        return "Çekiliş başladı."
    }

    func finishAlanGiveaway(_ alan: KodeAlan) async -> String {
        let result = await playResult(alan.id, "play-draw")
        guard let winner = result?["winner"] as? String else { return "Çekiliş bitirilemedi." }
        let name = alan.members.first(where: { relayIdentity(for: $0.signingPub) == winner })?.displayName ?? "bir üye"
        if let room = alan.chatRooms.first ?? alan.rooms.first {
            sendAlanKodiAnnouncement("Çekilişi @\(name) kazandı.", alan: alan, room: room)
        }
        syncAlanKodi()
        return "Kazanan: \(name)"
    }

    func scheduleAlanEvent(_ raw: String, alan: KodeAlan) async -> String {
        let parts = raw.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2, let seconds = AlanKodi.muteSeconds(parts[0]) else { return "Kullanım: /etkinlik 10dk Başlık" }
        guard let cipher = sealAlanText(parts[1], alan: alan) else { return "Başlık yazılamadı." }
        let fireAt = Date().addingTimeInterval(seconds).timeIntervalSince1970 * 1000
        let ok = await playCall(alan.id, "play-event", ["cipher": cipher, "fireAt": fireAt])
        if ok { syncAlanKodi() }
        return ok ? "Hatırlatma kuruldu." : "Hatırlatma kurulamadı."
    }

    func alanLevelReply(_ alan: KodeAlan) -> String {
        let count = alanKodiPlay[alan.id]?.activity[ownRelayIdentity] ?? 0
        if !KODELevelDisplay.isVisible {
            return "Aktivite: \(count) ileti"
        }
        return "Seviye \(AlanKodi.activityLevel(count: count)) · \(count) ileti"
    }

    func alanLeaderboardReply(_ alan: KodeAlan) -> String {
        let activity = alanKodiPlay[alan.id]?.activity ?? [:]
        let rows = alan.members.compactMap { member -> (String, Int)? in
            guard let id = relayIdentity(for: member.signingPub) else { return nil }
            return (member.displayName, activity[id] ?? 0)
        }.sorted { $0.1 > $1.1 }.prefix(8)
        if rows.isEmpty { return "Sıralama boş." }
        return rows.enumerated().map { "\($0.offset + 1). \($0.element.0) · \($0.element.1)" }.joined(separator: "\n")
    }

    func setAlanRules(_ text: String, alan: KodeAlan) async -> String {
        guard alan.canAdminister(kodeID) else { return "Kuralları yalnızca yönetici koyar." }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "kapat" {
            let ok = await playCall(alan.id, "play-rules", ["on": false])
            if ok { syncAlanKodi() }
            return ok ? "Kural kapısı kapandı." : "Kural kapısı kapanmadı."
        }
        guard let cipher = sealAlanText(text, alan: alan) else { return "Kural metni yazılamadı." }
        let ok = await playCall(alan.id, "play-rules", ["on": true, "cipher": cipher])
        if ok { syncAlanKodi() }
        return ok ? "Yeni üyeler kuralları kabul etmeden yazamaz. Mevcut üyeler etkilenmez." : "Kurallar kaydedilemedi."
    }

    func setAlanAutoReply(_ raw: String, alan: KodeAlan) async -> String {
        guard alan.canAdminister(kodeID) else { return "Otomatik yanıtı yalnızca yönetici ekler." }
        let parts = raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return "Kullanım: /yanit tetik | cevap" }
        var replies = alanKodiPlay[alan.id]?.autoReplies ?? []
        replies.removeAll { $0.trigger.compare(parts[0], options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        replies.append(AlanAutoReply(trigger: parts[0], reply: parts[1]))
        return await saveAutoReplies(replies, alan: alan) ? "Otomatik yanıt kaydedildi." : "Otomatik yanıt kaydedilemedi."
    }

    func deleteAlanAutoReply(_ trigger: String, alan: KodeAlan) async -> String {
        var replies = alanKodiPlay[alan.id]?.autoReplies ?? []
        replies.removeAll { $0.trigger.compare(trigger, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        return await saveAutoReplies(replies, alan: alan) ? "Otomatik yanıt silindi." : "Silinemedi."
    }

    func alanAutoReplyList(_ alan: KodeAlan) -> String {
        let replies = alanKodiPlay[alan.id]?.autoReplies ?? []
        if replies.isEmpty { return "Otomatik yanıt yok." }
        return replies.map { "\($0.trigger) → \($0.reply)" }.joined(separator: "\n")
    }

    private func saveAutoReplies(_ replies: [AlanAutoReply], alan: KodeAlan) async -> Bool {
        guard let data = try? JSONEncoder().encode(replies), let json = String(data: data, encoding: .utf8),
              let cipher = sealAlanText(json, alan: alan) else { return false }
        let ok = await playCall(alan.id, "play-auto", ["cipher": cipher])
        if ok { alanKodiPlay[alan.id]?.autoReplies = replies }
        return ok
    }

    func setAlanFilter(_ raw: String, alan: KodeAlan) async -> String {
        guard alan.canAdminister(kodeID) else { return "Filtreyi yalnızca yönetici değiştirir." }
        let folded = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var words = alanKodiPlay[alan.id]?.bannedWords ?? []
        var on = alanKodiPlay[alan.id]?.filterOn ?? false
        if folded == "ac" || folded == "aç" { on = true }
        else if folded == "kapat" { on = false }
        else if folded.hasPrefix("kelime ") {
            let word = String(raw.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty else { return "Kelime yaz." }
            if !words.contains(where: { $0.compare(word, options: .caseInsensitive) == .orderedSame }) { words.append(word) }
            on = true
        } else {
            return "Kullanım: /filtre ac, /filtre kapat, /filtre kelime <söz>"
        }
        guard let data = try? JSONEncoder().encode(words), let json = String(data: data, encoding: .utf8),
              let cipher = sealAlanText(json, alan: alan) else { return "Filtre kaydedilemedi." }
        let ok = await playCall(alan.id, "play-filter", ["on": on, "cipher": cipher])
        if ok {
            alanKodiPlay[alan.id]?.filterOn = on
            alanKodiPlay[alan.id]?.bannedWords = words
        }
        return ok ? (on ? "Filtre açık. Kelimeler cihazda denetlenir." : "Filtre kapalı.") : "Filtre kaydedilemedi."
    }

    private func sealAlanText(_ text: String, alan: KodeAlan) -> String? {
        guard let sealed = try? GroupCrypto.seal(Data(text.utf8), groupKey: alan.key) else { return nil }
        return sealed.base64EncodedString()
    }

    private func openAlanCipher(_ cipher: String?, alan: KodeAlan) -> String? {
        guard let cipher, let data = Data(base64Encoded: cipher),
              let plain = try? GroupCrypto.open(data, groupKey: alan.key) else { return nil }
        return String(data: plain, encoding: .utf8)
    }

    private func playCall(_ alanID: String, _ action: String, _ body: [String: Any]) async -> Bool {
        await playResult(alanID, action, body)?["ok"] as? Bool ?? false
    }

    private func playResult(_ alanID: String, _ action: String, _ body: [String: Any] = [:]) async -> [String: Any]? {
        await withCheckedContinuation { continuation in
            relay.alanKodiPlay(id: alanID, action: action, body: body) { ok, json in
                continuation.resume(returning: ok ? json : nil)
            }
        }
    }

    func scheduleAlanEventReminders(alan: KodeAlan, events: [AlanKodiEvent]) {
        let center = UNUserNotificationCenter.current()
        for event in events where event.fireAt > Date().timeIntervalSince1970 * 1000 {
            let content = UNMutableNotificationContent()
            content.title = alan.name
            content.body = event.title
            content.sound = .default
            let delay = max(1, event.fireAt / 1000 - Date().timeIntervalSince1970)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            center.add(UNNotificationRequest(identifier: "alan-event-\(event.id)", content: content, trigger: trigger))
        }
    }

    private func announceDueAlanEvents(alan: KodeAlan, events: [AlanKodiEvent]) {
        guard alan.canModerate(kodeID) else { return }
        let now = Date().timeIntervalSince1970 * 1000
        for event in events where event.fireAt <= now {
            relay.alanKodiPlay(id: alan.id, action: "claim", body: ["key": "event:\(event.id)"]) { [weak self] ok, json in
                guard ok, json?["claimed"] as? Bool == true, let self,
                      let room = alan.chatRooms.first ?? alan.rooms.first else { return }
                self.sendAlanKodiAnnouncement("Hatırlatma: \(event.title)", alan: alan, room: room)
            }
        }
    }
}
