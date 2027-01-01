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
    func clearChat(_ contact: Contact) {
        for msg in messages where msg.contactID == contact.id {
            if let file = msg.audioFile { vault.deleteBlob(file) }
            if let file = msg.mediaFile { vault.deleteBlob(file) }
        }
        messages.removeAll { $0.contactID == contact.id }
        persist()
    }

    func deleteChat(_ contact: Contact) {
        clearChat(contact)
        if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
            contacts[idx].chatHidden = true
        }
        persist()
    }

    func deleteAllChats() {
        for contact in contacts where contact.friendship == "friends" {
            clearChat(contact)
            if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                contacts[idx].chatHidden = true
            }
        }
        persist()
    }

    func removeContact(_ contact: Contact) {
        clearChat(contact)
        calls.removeAll { $0.contactID == contact.id }
        contacts.removeAll { $0.id == contact.id }
        sessions[contact.id] = nil
        persist()
    }

    func unhideChat(for contactID: String) {
        guard let idx = contacts.firstIndex(where: { $0.id == contactID }), contacts[idx].chatHidden else { return }
        contacts[idx].chatHidden = false
        persist()
    }

    func setHideUsername(_ contact: Contact, _ hidden: Bool) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].hideUsername = hidden
        persist()
    }

    func setArchived(_ contact: Contact, _ archived: Bool) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].archived = archived
        persist()
    }

    func setGroupArchived(_ group: KodeGroup, _ archived: Bool) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[idx].archived = archived
        persist()
        toast = archived ? "Grup arşivlendi" : "Grup arşivden çıkarıldı"
    }

    func setNickname(_ contact: Contact, _ nickname: String) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].localNickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        persist()
    }

    func setBlocked(_ contact: Contact, _ blocked: Bool) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].blocked = blocked
        persist()
        syncPushPreferencesIfNeeded()
        Task { await syncWorldBlock(contact.id, blocked: blocked) }
    }

    var activeContacts: [Contact] {
        let live = contacts.filter { !$0.archived && !$0.chatHidden && $0.friendship == "friends" }
        let pinned = pinnedChatIDs.compactMap { id in live.first(where: { $0.id == id }) }
        let rest = live.filter { !pinnedChatIDs.contains($0.id) }
        return pinned + rest
    }

    var chatsUnreadTotal: Int {
        activeContacts.reduce(0) { $0 + unreadCount(for: $1.id) }
            + groups.reduce(0) { $0 + unreadCount(for: "g:\($1.id)") }
    }

    func togglePin(_ threadID: String) {
        if let idx = pinnedChatIDs.firstIndex(of: threadID) {
            pinnedChatIDs.remove(at: idx)
        } else if ChatPinPolicy.canPin(currentCount: pinnedChatIDs.count, alreadyPinned: false) {
            pinnedChatIDs.append(threadID)
        } else {
            toast = "En fazla 3 sohbet sabitlenebilir"
        }
        persistChatPrefs()
    }

    func muteChat(_ threadID: String, option: String) {
        let value = ChatMute.until(option: option)
        mutedUntil[threadID] = value.forever ? Date.distantFuture : value.until
        persistChatPrefs()
        syncPushPreferencesIfNeeded()
    }

    func isChatMuted(_ threadID: String) -> Bool {
        ChatMute.isMuted(until: mutedUntil[threadID], forever: mutedUntil[threadID] == Date.distantFuture)
    }

    private func persistChatPrefs() {
        UserDefaults.standard.set(pinnedChatIDs, forKey: "kode.pins")
        UserDefaults.standard.set(Array(nudgeMutedChatIDs), forKey: "kode.nudgeMutes")
        let raw = mutedUntil.mapValues { $0.timeIntervalSince1970 }
        UserDefaults.standard.set(raw, forKey: "kode.mutes")
        let reads = chatLastRead.mapValues { $0.timeIntervalSince1970 }
        UserDefaults.standard.set(reads, forKey: "kode.chatLastRead")
    }

    func loadChatPrefs() {
        pinnedChatIDs = UserDefaults.standard.stringArray(forKey: "kode.pins") ?? []
        nudgeMutedChatIDs = Set(UserDefaults.standard.stringArray(forKey: "kode.nudgeMutes") ?? [])
        if let raw = UserDefaults.standard.dictionary(forKey: "kode.mutes") as? [String: Double] {
            mutedUntil = raw.mapValues { Date(timeIntervalSince1970: $0) }
        }
        if let raw = UserDefaults.standard.dictionary(forKey: "kode.chatLastRead") as? [String: Double] {
            chatLastRead = raw.mapValues { Date(timeIntervalSince1970: $0) }
        } else {
            var seeded: [String: Date] = [:]
            for message in messages {
                let stamp = message.createdAt
                if let existing = seeded[message.contactID] {
                    seeded[message.contactID] = max(existing, stamp)
                } else {
                    seeded[message.contactID] = stamp
                }
            }
            chatLastRead = seeded
            persistChatPrefs()
        }
    }
    var archivedContacts: [Contact] { contacts.filter(\.archived) }
    var activeGroups: [KodeGroup] {
        groups.filter { !$0.archived }.sorted { lhs, rhs in
            let lp = pinnedChatIDs.contains("g:\(lhs.id)")
            let rp = pinnedChatIDs.contains("g:\(rhs.id)")
            if lp != rp { return lp }
            let ld = messages(for: "g:\(lhs.id)").last?.createdAt ?? lhs.createdAt
            let rd = messages(for: "g:\(rhs.id)").last?.createdAt ?? rhs.createdAt
            return ld > rd
        }
    }
    var archivedGroups: [KodeGroup] { groups.filter(\.archived) }
    var totalArchivedChatsCount: Int { archivedContacts.count + archivedGroups.count }
    var archivedUnreadTotal: Int {
        archivedContacts.reduce(0) { $0 + unreadCount(for: $1.id) }
            + archivedGroups.reduce(0) { $0 + unreadCount(for: "g:\($1.id)") }
    }
    var blockedContacts: [Contact] { contacts.filter(\.blocked) }

    /// Kabul çekimi için ui-02 / ui-04 / ui-07 / ui-08 örnek yerleşimi. Yalnız başlatma argümanıyla.
    func ensureKagitHomeDemo() {
        onboarded = true
        locked = false
        settings.theme = .paper
        settings.demoMode = true
        settings.nowPlayingSource = "manual"
        KODETheme.shared.apply(.paper)
        profile.displayName = "Kaan"
        profile.setupComplete = true
        profile.presence = .online
        profile.avatarPreset = .mistik
        profile.mistikFrameStyle = SparkFrameStyle.mistikPrismatic.rawValue
        profile.notes = ["Akşam buradayım", "", ""]
        profile.selectedNoteIndex = 0
        applyLocalNowPlaying(NowPlayingTrack(title: "Gece", artist: "", source: "manual", url: ""))
        UserDefaults.standard.set("kaan", forKey: "kode.username")
        ownedSparkItems.insert(SparkStoreCatalog.mistikAvatarItemID)
        sparkBalanceFifths = 128 * SparkPoints.fifthsPerPoint
        questState = QuestStateSnapshot(
            level: 12,
            xp: 1200,
            currentLevelXP: 1000,
            nextLevelXP: 1400,
            progress: 0.5,
            referralCount: 0,
            alanLiveSeconds: 0,
            voiceCallSeconds: 0,
            claimableCount: 2,
            quests: []
        )
        peerProfileLevels = [
            "KODE-KAGIT-ECE": 8,
            "KODE-KAGIT-LARA": 5,
            "KODE-KAGIT-MERT": 11,
            "KODE-KAGIT-CAN": 4,
            "KODE-KAGIT-ARDA": 6,
        ]
        settings.biometricLock = true
        settings.powerSaving = false
        settings.preferSpeaker = true
        settings.hideNotificationPreview = false

        let now = Date()
        let expiry = now.addingTimeInterval(60 * 60 * 20)
        func peer(_ id: String, _ name: String, _ preset: AvatarPreset, online: Bool) -> Contact {
            var contact = Contact(
                id: id,
                displayName: name,
                statusText: "",
                agreementPub: Data(repeating: 3, count: 32),
                signingPub: Data(repeating: 4, count: 32),
                verified: true,
                blockedUnknown: false,
                isDemo: true
            )
            contact.friendship = "friends"
            contact.avatarPreset = preset.rawValue
            contact.avatarFrame = preset.sparkCharacter?.defaultFrameStyle.rawValue
            contact.presence = online ? .online : .offline
            return contact
        }
        var ece = peer("KODE-KAGIT-ECE", "Ece", .pera, online: true)
        ece.avatarFrame = SparkFrameStyle.peraSwing.rawValue
        var lara = peer("KODE-KAGIT-LARA", "Lara", .lop, online: true)
        lara.avatarFrame = SparkFrameStyle.lopZigzag.rawValue
        var mert = peer("KODE-KAGIT-MERT", "Mert", .sakal, online: false)
        mert.avatarFrame = SparkFrameStyle.sakalCoffee.rawValue
        var can = peer("KODE-KAGIT-CAN", "Can", .minder, online: false)
        can.avatarFrame = SparkFrameStyle.minderWave.rawValue
        var arda = peer("KODE-KAGIT-ARDA", "Arda", .duman, online: false)
        arda.avatarFrame = SparkFrameStyle.dumanSmoke.rawValue
        arda.chatHidden = true
        contacts = [ece, lara, mert, can, arda]

        func message(_ id: String, thread: String, text: String, outgoing: Bool, at: Date) -> ChatMessage {
            ChatMessage(
                id: id,
                contactID: thread,
                kind: .text,
                text: text,
                audioFile: nil,
                mediaFile: nil,
                outgoing: outgoing,
                createdAt: at,
                expiresAt: expiry,
                status: .read,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            )
        }
        let cal = Calendar.current
        let t2102 = now.addingTimeInterval(-120)
        let t2041 = now.addingTimeInterval(-400)
        let t1918 = now.addingTimeInterval(-900)
        let yesterday = cal.date(byAdding: .day, value: -1, to: now) ?? now
        messages = [
            message("k-ece-1", thread: ece.id, text: "Akşam Pera sahnesindeyim", outgoing: false, at: t2102),
            message("k-ece-2", thread: ece.id, text: "Akşam Pera sahnesindeyim", outgoing: false, at: t2102.addingTimeInterval(1)),
            message("k-lara-1", thread: lara.id, text: "Ses İzi · 0:12", outgoing: false, at: t1918),
            message("k-mert-1", thread: mert.id, text: "Anket: yarın hangi oyun?", outgoing: false, at: yesterday),
            message("k-can-1", thread: can.id, text: "Cevapsız arama", outgoing: false, at: yesterday),
            message("k-grp-1", thread: "g:kod-ekibi", text: "Arda: oda açıldı", outgoing: false, at: t2041)
        ]
        keptMessageIDs.formUnion(["k-mert-1", "k-can-1"])
        chatLastRead[ece.id] = t2102.addingTimeInterval(-30)
        chatLastRead[lara.id] = t1918.addingTimeInterval(-30)
        chatLastRead[mert.id] = now
        chatLastRead[can.id] = now
        chatLastRead["g:kod-ekibi"] = t2041
        messageQueryCache.removeAll()

        groups = [
            KodeGroup(
                id: "kod-ekibi",
                name: "Kod Ekibi",
                key: Data(repeating: 9, count: 32),
                members: [
                    GroupMember(id: kodeID, role: .admin, displayName: "Kaan"),
                    GroupMember(id: arda.id, role: .member, displayName: "Arda")
                ],
                createdAt: now
            )
        ]
        var members = [GroupMember(id: kodeID, role: .admin, displayName: "Kaan")]
        for contact in contacts {
            members.append(GroupMember(id: contact.id, role: .member, displayName: contact.displayName))
        }
        while members.count < 18 {
            let n = members.count
            members.append(GroupMember(id: "KODE-KAGIT-UYE-\(n)", role: .member, displayName: "Üye \(n)"))
        }
        alanlar = [
            KodeAlan(
                id: "alan-kod-ekibi",
                name: "Kod Ekibi",
                key: Data(repeating: 7, count: 32),
                inviteCode: "KODEKIBI",
                members: members,
                rooms: [
                    KodeAlanRoom(id: "genel", name: "genel"),
                    KodeAlanRoom(id: "duyuru", name: "duyuru"),
                    KodeAlanRoom(id: "oyun", name: "oyun"),
                    KodeAlanRoom(id: "gece", name: "Gece odası", kind: "voice"),
                    KodeAlanRoom(id: "sakin", name: "Sakin oda", kind: "voice")
                ],
                createdAt: now
            )
        ]
        if let cover = UIImage(named: "MistikProfileCover")?.jpegData(compressionQuality: 0.86) {
            alanlar[0].coverJPEG = cover
        }
        if let icon = UIImage(named: "MistikAvatar_static")?.jpegData(compressionQuality: 0.9) {
            alanlar[0].iconJPEG = MediaSanitizer.alanIconJPEG(from: icon) ?? icon
        }
        let geceMembers = Array(members.prefix(6))
        var gece = KodeAlan(
            id: "alan-gece-atolyesi",
            name: "Gece Atölyesi",
            key: Data(repeating: 8, count: 32),
            inviteCode: "GECEATO",
            members: geceMembers,
            rooms: [
                KodeAlanRoom(id: "gece-genel", name: "genel"),
                KodeAlanRoom(id: "gece-ses", name: "Ses", kind: "voice")
            ],
            createdAt: now.addingTimeInterval(-3600)
        )
        if let cover = UIImage(named: "LopProfileCover")?.jpegData(compressionQuality: 0.86) {
            gece.coverJPEG = cover
        }
        if let icon = UIImage(named: "PeraAvatar_static")?.jpegData(compressionQuality: 0.9) {
            gece.iconJPEG = MediaSanitizer.alanIconJPEG(from: icon) ?? icon
        }
        alanlar.append(gece)
        let geceThread = CallChrome.alanRoomContactID(alanID: gece.id, roomID: "gece-genel")
        messages.append(
            message("k-gece-1", thread: geceThread, text: "Kodi: Oylama 18:00'de kapanır.", outgoing: false, at: now.addingTimeInterval(-1800))
        )
        messages.append(
            message("k-gece-2", thread: geceThread, text: "Atölye bu akşam açık.", outgoing: false, at: now.addingTimeInterval(-1700))
        )
        let kodThread = CallChrome.alanRoomContactID(alanID: "alan-kod-ekibi", roomID: "genel")
        messages.append(
            message("k-alan-1", thread: kodThread, text: "Oda açık. Gelen yazsın.", outgoing: false, at: now.addingTimeInterval(-200))
        )
        chatLastRead[kodThread] = now.addingTimeInterval(-400)
        let geceVoice = alanRoomKey(alanID: "alan-kod-ekibi", roomID: "gece")
        demoRoomOccupancy[geceVoice] = RosterSummary(room: geceVoice, count: 3, cameras: 0, identities: ["KODE-KAGIT-ECE", "KODE-KAGIT-ARDA", "KODE-KAGIT-LARA"])
        demoRoomOccupancy["gece"] = demoRoomOccupancy[geceVoice]
        calls = [
            CallRecord(
                id: "kagit-call-ece",
                contactID: ece.id,
                contactName: ece.displayName,
                outgoing: true,
                missed: false,
                startedAt: t2102,
                duration: 4 * 60 + 12,
                relayed: false,
                expiresAt: now.addingTimeInterval(60 * 60 * 20)
            ),
            CallRecord(
                id: "kagit-call-can",
                contactID: can.id,
                contactName: can.displayName,
                outgoing: false,
                missed: true,
                startedAt: yesterday,
                duration: 0,
                relayed: false,
                expiresAt: now.addingTimeInterval(60 * 60 * 20)
            ),
            CallRecord(
                id: "kagit-call-arda",
                contactID: arda.id,
                contactName: arda.displayName,
                outgoing: false,
                missed: false,
                startedAt: yesterday.addingTimeInterval(-600),
                duration: 68,
                relayed: false,
                expiresAt: now.addingTimeInterval(60 * 60 * 20)
            )
        ]
        feedActivity = (0..<3).map { index in
            FeedActivityItem(
                id: "kagit-note-\(index)",
                postID: "kagit",
                kind: "friend",
                actorID: ece.id,
                actorName: "Ece",
                text: "Bildirim",
                createdAt: now,
                read: false
            )
        }
        showsAlanList = true
        lastVisitedAlanID = "alan-kod-ekibi"
        latestAlanIsNew = false
        UserDefaults.standard.set("alan-kod-ekibi", forKey: "kode.lastVisitedAlanID")
        UserDefaults.standard.set(false, forKey: "kode.latestAlanIsNew")
        if let tabArg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-KODEKagitTab=") }) {
            switch tabArg.dropFirst("-KODEKagitTab=".count) {
            case "alan": selectedTab = 3
            case "sahne": selectedTab = 2
            case "sen": selectedTab = 4
            default: selectedTab = 0
            }
        } else {
            selectedTab = 0
        }
        persist()
    }

    /// Sahne sekmesine ilk giriş çekimi. Karakter yok; ui-16 atlanır.
    func ensureKagitFirstSahneVisit() {
        onboarded = true
        locked = false
        settings.theme = .paper
        settings.demoMode = true
        KODETheme.shared.apply(.paper)
        profile.displayName = "Kaan"
        profile.setupComplete = true
        profile.presence = .online
        profile.avatarPreset = .classicOne
        profile.frontFace = ProfileFace.photo.rawValue
        settings.biometricLock = false
        settings.pinLock = false
        locked = false
        UserDefaults.standard.set(true, forKey: "kode.guide.seen")
        UserDefaults.standard.removeObject(forKey: AppModel.sahneFirstOpenOwnedKey)
        ownedSparkItems = []
        UserDefaults.standard.set([String](), forKey: "kode.ownedSparkItems")
        if ProcessInfo.processInfo.arguments.contains("-KODEKagitTab=sahne") {
            selectedTab = 2
        } else {
            selectedTab = 0
        }
        persist()
    }

    func ensureDemoPeer() {
        if contacts.contains(where: { $0.isDemo }) { return }
        let peer = LocalIdentity.generate()
        demoPeer = peer
        persistDemoPeer(peer)
        let contact = Contact(
            id: peer.kodeID,
            displayName: "Deneme Kişisi",
            statusText: "Tek cihaz döngüsü",
            agreementPub: peer.publicIdentity.agreement,
            signingPub: peer.publicIdentity.signing,
            verified: true,
            blockedUnknown: false,
            isDemo: true
        )
        contacts.append(contact)
        _ = session(for: contact, initiator: true)
        persist()
    }

    func ensureDestroyScreenshotDemo() {
        onboarded = true
        locked = false
        profile.displayName = "Kaan"
        profile.setupComplete = true
        UserDefaults.standard.set("kaan", forKey: "kode.username")
        selectedTab = 4
    }

    /// Simulator screenshots for Spark store, profile card, stickers, and frames.
    func ensureIntegrationScreenshotDemo() {
        onboarded = true
        locked = false
        profile.displayName = "Kaan"
        profile.setupComplete = true
        ownedSparkItems.formUnion(SparkCharacterID.allCases.map(\.storeItemID))
        UserDefaults.standard.set(Array(ownedSparkItems).sorted(), forKey: "kode.ownedSparkItems")
        updateProfile {
            $0.avatarPreset = .duman
            $0.dumanFrameStyle = SparkFrameStyle.dumanEmber.rawValue
            $0.ozelPoses[SparkCharacterID.duman.rawValue] = 1
            $0.profileCoverStyle = SparkProfileCoverStyle.dumanCanavar.rawValue
            $0.profileCoverEnabled = true
        }
        questState = QuestStateSnapshot(
            level: 13,
            xp: 1200,
            currentLevelXP: 1000,
            nextLevelXP: 1400,
            progress: 0.5,
            referralCount: 0,
            alanLiveSeconds: 0,
            voiceCallSeconds: 0,
            claimableCount: 0,
            quests: []
        )
        if ProcessInfo.processInfo.arguments.contains("-KODEIntegrationSpark") {
            showSpark = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.showSpark = true }
        }
        if ProcessInfo.processInfo.arguments.contains("-KODEIntegrationProfile") {
            showOwnProfileCard = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.showOwnProfileCard = true }
        }
        if ProcessInfo.processInfo.arguments.contains("-KODEIntegrationTusStudio") {
            updateProfile {
                $0.avatarPreset = .kaptan
                $0.kaptanFrameStyle = SparkFrameStyle.kaptanPaperGold.rawValue
                $0.profileCoverStyle = SparkProfileCoverStyle.kaptanHarbor.rawValue
                $0.profileCoverEnabled = true
            }
            showSpark = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.showSpark = true }
        }
        if ProcessInfo.processInfo.arguments.contains("-KODEIntegrationStickers") {
            ensureDemoPeer()
            selectedTab = 0
            pendingOpenChatID = contacts.first(where: { $0.isDemo })?.id
        }
    }

    func ensureAlanScreenshotDemo() {
        onboarded = true
        locked = false
        profile.displayName = "Kaan"
        profile.setupComplete = true
        settings.demoMode = true
        settings.theme = .paper
        KODETheme.shared.apply(.paper)
        selectedTab = 3
        if alanlar.contains(where: { $0.name == "Kod Ekibi" }) {
            if (ProcessInfo.processInfo.arguments.contains("-KODEStoryInviteCardPreviewCover")
                || ProcessInfo.processInfo.arguments.contains("-KODEStoryInvitePublishedDemo")
                || ProcessInfo.processInfo.arguments.contains("-KODEAlanStoryShareDemo")),
               let idx = alanlar.firstIndex(where: { $0.name == "Kod Ekibi" }) {
                alanlar[idx].coverJPEG = Self.storyInviteDemoJPEG(size: CGSize(width: 720, height: 360), hue: 0.58)
                alanlar[idx].iconJPEG = Self.storyInviteDemoJPEG(size: CGSize(width: 240, height: 240), hue: 0.08)
            } else if ProcessInfo.processInfo.arguments.contains("-KODEStoryInviteCardPreview"),
                      let idx = alanlar.firstIndex(where: { $0.name == "Kod Ekibi" }) {
                alanlar[idx].coverJPEG = nil
                alanlar[idx].iconJPEG = nil
            } else if ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo"),
                      let idx = alanlar.firstIndex(where: { $0.name == "Kod Ekibi" }) {
                alanlar[idx].coverJPEG = Self.storyInviteDemoJPEG(size: CGSize(width: 720, height: 360), hue: 0.58)
                alanlar[idx].iconJPEG = nil
            }
            if ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo")
                || ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo")
                || ProcessInfo.processInfo.arguments.contains("-KODEAlanInviteDemo")
                || ProcessInfo.processInfo.arguments.contains("-KODEAlanKodiIntroDemo") {
                pendingOpenAlanID = alanlar.first(where: { $0.name == "Kod Ekibi" })?.id
            }
            if ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo") {
                pendingOpenRoomID = "room-genel"
            }
            if ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo") {
                pendingAlanSettingsID = pendingOpenAlanID
            }
            if ProcessInfo.processInfo.arguments.contains("-KODEAlanInviteDemo") {
                pendingAlanInviteID = pendingOpenAlanID
            }
            if let alan = alanlar.first(where: { $0.name == "Kod Ekibi" }) {
                let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: "room-genel")
                seedAlanKodiScreenshotCards(alan: alan, thread: thread, now: Date())
                seedAlanDemoOccupancy(alan: alan)
                seedAlanDemoPoll(alan: alan, thread: thread)
                var play = alanKodiPlay[alan.id] ?? AlanKodiPlayState()
                play.giveawayOpen = true
                play.giveawayPrize = "Spark avatar"
                alanKodiPlay[alan.id] = play
                if ProcessInfo.processInfo.arguments.contains("-KODEAlanKodiIntroDemo") {
                    seedAlanKodiIntroCard(alan: alan, thread: thread, now: Date())
                    pendingOpenRoomID = "room-genel"
                }
                if ProcessInfo.processInfo.arguments.contains("-KODEAlanMasaJoinedDemo") {
                    pendingOpenAlanID = alan.id
                    pendingOpenRoomID = "room-genel"
                    previewAlanMasaID = alan.id
                    alanMasaPresentation = .buyuk
                    showsAlanList = false
                }
            }
            return
        }
        let members = [
            GroupMember(id: kodeID, role: .admin, displayName: "Kaan", signingPub: identity.publicIdentity.signing),
            GroupMember(id: "demo-ayse", role: .admin, displayName: "Ayşe"),
            GroupMember(id: "demo-deniz", role: .member, displayName: "Deniz"),
            GroupMember(id: "demo-mert", role: .member, displayName: "Mert"),
            GroupMember(id: "demo-ece", role: .member, displayName: "Ece"),
        ]
        let rooms = [
            KodeAlanRoom(id: "room-genel", name: "genel", kind: "text"),
            KodeAlanRoom(id: "room-duyuru", name: "duyurular", kind: "text"),
            KodeAlanRoom(id: "room-tasarim", name: "tasarım", kind: "text"),
            KodeAlanRoom(id: "room-sohbet", name: "Sohbet", kind: "voice"),
        ]
        let alan = KodeAlan(
            id: "alan-kod-ekibi",
            name: "Kod Ekibi",
            detail: "Tasarım, yayın ve oda sohbeti.",
            key: GroupCrypto.freshKey(),
            inviteCode: "kod123",
            members: members,
            rooms: rooms,
            createdAt: Date()
        )
        var seeded = alan
        if ProcessInfo.processInfo.arguments.contains("-KODEStoryInviteCardPreviewCover")
            || ProcessInfo.processInfo.arguments.contains("-KODEStoryInvitePublishedDemo")
            || ProcessInfo.processInfo.arguments.contains("-KODEAlanStoryShareDemo") {
            seeded.coverJPEG = Self.storyInviteDemoJPEG(size: CGSize(width: 720, height: 360), hue: 0.58)
            seeded.iconJPEG = Self.storyInviteDemoJPEG(size: CGSize(width: 240, height: 240), hue: 0.08)
        } else if ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo") {
            seeded.coverJPEG = Self.storyInviteDemoJPEG(size: CGSize(width: 720, height: 360), hue: 0.58)
        }
        alanlar.insert(seeded, at: 0)
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: "room-genel")
        let now = Date()
        func meta(_ id: String, _ name: String) -> String {
            let data = (try? JSONEncoder().encode(GroupSenderMeta(senderID: id, senderName: name))) ?? Data()
            return String(data: data, encoding: .utf8) ?? ""
        }
        let samples: [(String, String, String, Bool, TimeInterval)] = [
            ("m1", "demo-ayse", "Ayşe", false, -420),
            ("m2", "demo-ayse", "Ayşe", false, -400),
            ("m3", "demo-deniz", "Deniz", false, -240),
            ("m4", kodeID, "Kaan", true, -180),
            ("m5", "demo-mert", "Mert", false, -90),
            ("m6", "demo-mert", "Mert", false, -70),
        ]
        let texts = [
            "Sabah derlemesi yeşil, TestFlight’a hazırız.",
            "Alan odalarını da yeni düzene çekelim.",
            "Ben #genel’deyim, ses odasına da bakacağım.",
            "Tamam, pinlediğim notu üste koydum.",
            "Sohbet odasında iki kişiyiz.",
            "Katılmak isteyen yazsın.",
        ]
        for (index, sample) in samples.enumerated() {
            messages.append(
                ChatMessage(
                    id: sample.0,
                    contactID: thread,
                    kind: .text,
                    text: texts[index],
                    audioFile: nil,
                    mediaFile: nil,
                    outgoing: sample.3,
                    createdAt: now.addingTimeInterval(sample.4),
                    expiresAt: now.addingTimeInterval(20 * 3600),
                    status: .delivered,
                    replyTo: nil,
                    reaction: nil,
                    listened: true,
                    collapsed: false,
                    payloadJSON: meta(sample.1, sample.2)
                )
            )
        }
        pinnedThreadMessages[thread] = ["m4"]
        threadTyping[thread] = [(id: "demo-deniz", name: "Deniz")]
        seedAlanDemoOccupancy(alan: alan)
        seedAlanDemoPoll(alan: alan, thread: thread)
        if ProcessInfo.processInfo.arguments.contains("-KODEAlanMasaJoinedDemo") {
            pendingOpenAlanID = alan.id
            pendingOpenRoomID = "room-genel"
            previewAlanMasaID = alan.id
            alanMasaPresentation = .buyuk
            showsAlanList = false
        }
        if ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo")
            || ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo")
            || ProcessInfo.processInfo.arguments.contains("-KODEAlanInviteDemo")
            || ProcessInfo.processInfo.arguments.contains("-KODEAlanKodiIntroDemo") {
            pendingOpenAlanID = alan.id
        }
        if ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo") {
            pendingOpenRoomID = "room-genel"
        }
        if ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo") {
            pendingAlanSettingsID = alan.id
        }
        if ProcessInfo.processInfo.arguments.contains("-KODEAlanInviteDemo") {
            pendingAlanInviteID = alan.id
        }
        persist()
        seedAlanKodiScreenshotCards(alan: alan, thread: thread, now: now)
        var play = alanKodiPlay[alan.id] ?? AlanKodiPlayState()
        play.giveawayOpen = true
        play.giveawayPrize = "Spark avatar"
        alanKodiPlay[alan.id] = play
        if ProcessInfo.processInfo.arguments.contains("-KODEAlanKodiIntroDemo") {
            seedAlanKodiIntroCard(alan: alan, thread: thread, now: now)
            pendingOpenRoomID = "room-genel"
        }
    }

    private static func storyInviteDemoJPEG(size: CGSize, hue: CGFloat) -> Data? {
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(hue: hue, saturation: 0.55, brightness: 0.72, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(hue: hue + 0.08, saturation: 0.4, brightness: 0.9, alpha: 1).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: size.width * 0.18, y: size.height * 0.16, width: size.width * 0.42, height: size.height * 0.62))
        }
        return image.jpegData(compressionQuality: 0.86)
    }

    func seedAlanKodiIntroCard(alan: KodeAlan, thread: String, now: Date) {
        alanKodiOn[alan.id] = true
        let messageID = AlanKodi.introMessageID(alanID: alan.id, join: 1)
        if messages.contains(where: { $0.id == messageID }) { return }
        let intro = GroupSenderMeta(senderID: AlanKodi.memberID, senderName: AlanKodi.botName, alanKodi: true, kodiScope: "intro")
        messages.append(ChatMessage(
            id: messageID,
            contactID: thread,
            kind: .text,
            text: AlanKodi.introCardText(alanName: alan.name),
            audioFile: nil, mediaFile: nil, outgoing: false,
            createdAt: now.addingTimeInterval(-30),
            expiresAt: now.addingTimeInterval(20 * 3600),
            status: .delivered, replyTo: nil, reaction: nil, listened: true, collapsed: false,
            payloadJSON: (try? JSONEncoder().encode(intro)).flatMap { String(data: $0, encoding: .utf8) }
        ))
    }

    func seedAlanDemoOccupancy(alan: KodeAlan) {
        let voiceKey = alanRoomKey(alanID: alan.id, roomID: "room-sohbet")
        demoRoomOccupancy[voiceKey] = RosterSummary(room: voiceKey, count: 2, cameras: 0, identities: ["demo-mert", "demo-ece"])
    }

    func seedAlanDemoPoll(alan: KodeAlan, thread: String) {
        let pollID = "kodi-demo-poll"
        guard threadPolls[pollID] == nil else { return }
        let poll = KodePollWire(
            id: pollID,
            question: "Bu hafta sonu piknik?",
            options: [
                KodePollOption(id: "evet", text: "Evet"),
                KodePollOption(id: "hayir", text: "Hayır"),
            ]
        )
        let now = Date()
        threadPolls[pollID] = KodePollState(
            poll: poll,
            threadID: thread,
            creatorID: kodeID,
            createdAt: now.addingTimeInterval(-190),
            expiresAt: now.addingTimeInterval(20 * 3600),
            votes: ["demo-mert": ["evet"], "demo-ece": ["evet"], "demo-deniz": ["hayir"]]
        )
        if !messages.contains(where: { $0.id == pollID }) {
            let meta = GroupSenderMeta(senderID: kodeID, senderName: AlanKodi.botName, alanKodi: true)
            messages.append(ChatMessage(
                id: pollID,
                contactID: thread,
                kind: .text,
                text: poll.fallbackText(),
                audioFile: nil, mediaFile: nil, outgoing: false,
                createdAt: now.addingTimeInterval(-190),
                expiresAt: now.addingTimeInterval(20 * 3600),
                status: .delivered, replyTo: nil, reaction: nil, listened: true, collapsed: false,
                payloadJSON: (try? JSONEncoder().encode(meta)).flatMap { String(data: $0, encoding: .utf8) }
            ))
        }
    }

    func seedAlanKodiScreenshotCards(alan: KodeAlan, thread: String, now: Date) {
        let inviteOnly = ProcessInfo.processInfo.arguments.contains("-KODEAlanInviteDemo")
            && !ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo")
            && !ProcessInfo.processInfo.arguments.contains("-KODEAlanKodiIntroDemo")
        if inviteOnly {
            alanKodiOn[alan.id] = false
            return
        }
        alanKodiOn[alan.id] = true
        if ProcessInfo.processInfo.arguments.contains("-KODEThemePaper") {
            settings.theme = .paper
            KODETheme.shared.apply(.paper)
        }
        if messages.contains(where: { $0.id == "kodi-demo-welcome" }) { return }
        let welcome = GroupSenderMeta(senderID: AlanKodi.memberID, senderName: AlanKodi.botName, alanKodi: true, kodiScope: "welcome")
        let announce = GroupSenderMeta(senderID: kodeID, senderName: AlanKodi.botName, alanKodi: true)
        messages.insert(ChatMessage(
            id: "kodi-demo-welcome",
            contactID: thread,
            kind: .text,
            text: "Hoş geldin @Selin!\n\(alan.name)\(AlanKodi.dativeSuffix(alan.name)) katıldın. Masada konuşabilir, burada yazışabilirsin.",
            audioFile: nil, mediaFile: nil, outgoing: false,
            createdAt: now.addingTimeInterval(-480),
            expiresAt: now.addingTimeInterval(20 * 3600),
            status: .delivered, replyTo: nil, reaction: nil, listened: true, collapsed: false,
            payloadJSON: (try? JSONEncoder().encode(welcome)).flatMap { String(data: $0, encoding: .utf8) }
        ), at: 0)
        messages.append(ChatMessage(
            id: "kodi-demo-announce",
            contactID: thread,
            kind: .text,
            text: "Bu hafta sonu piknik için oylama açıldı. Oyun odasından oy verebilirsiniz.",
            audioFile: nil, mediaFile: nil, outgoing: false,
            createdAt: now.addingTimeInterval(-200),
            expiresAt: now.addingTimeInterval(20 * 3600),
            status: .delivered, replyTo: nil, reaction: nil, listened: true, collapsed: false,
            payloadJSON: (try? JSONEncoder().encode(announce)).flatMap { String(data: $0, encoding: .utf8) }
        ))
    }

    private func persistDemoPeer(_ peer: LocalIdentity) {
        KeychainStore.set(peer.agreementPrivate.rawRepresentation, account: "demo.agreement")
        KeychainStore.set(peer.signingPrivate.rawRepresentation, account: "demo.signing")
    }

    private func loadDemoPeer() -> LocalIdentity? {
        guard
            let a = KeychainStore.get("demo.agreement"),
            let s = KeychainStore.get("demo.signing"),
            let agreement = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: a),
            let signing = try? Curve25519.Signing.PrivateKey(rawRepresentation: s)
        else { return nil }
        return LocalIdentity(agreementPrivate: agreement, signingPrivate: signing)
    }

    func openChat(forCall call: CallRecord) {
        if let groupID = CallChrome.groupID(from: call.contactID) {
            selectedTab = 0
            pendingOpenChatID = nil
            pendingOpenGroupID = groupID
            return
        }
        if let room = CallChrome.alanRoomIDs(from: call.contactID) {
            selectedTab = 3
            pendingOpenAlanID = room.alanID
            pendingOpenRoomID = room.roomID
            return
        }
        if call.contactID.hasPrefix("a:") {
            selectedTab = 3
            pendingOpenAlanID = String(call.contactID.dropFirst(2))
            return
        }
        selectedTab = 0
        pendingOpenGroupID = nil
        pendingOpenChatID = call.contactID
    }

    func markChatUnread(_ threadID: String) {
        chatLastRead[threadID] = .distantPast
        refreshAppBadge()
        persistChatPrefs()
    }

    func markChatRead(_ threadID: String) {
        let unread = messages(for: threadID).filter { !$0.outgoing && $0.status != .read }
        chatLastRead[threadID] = Date()
        refreshAppBadge()
        persistChatPrefs()
        guard PrivacyShare.shouldPublish(localEnabled: settings.readReceipts),
              let contact = contacts.first(where: { $0.id == threadID }) else { return }
        for message in unread {
            if let body = MessageControl.encode(.init(op: "read", id: message.id)) {
                transmit(kind: .receipt, body: body, to: contact, replyTo: nil, messageID: nil)
            }
        }
    }

    func playNextUnplayedVoice(after id: String) {
        guard settings.radioAutoPlay else { return }
        guard let current = messages.first(where: { $0.id == id }) else { return }
        let next = messages(for: current.contactID).first {
            $0.kind == .voice && !$0.outgoing && !$0.listened && $0.createdAt > current.createdAt
        }
        if let next { playVoice(next) }
    }

    func firstUnreadID(in threadID: String) -> String? {
        let last = chatLastRead[threadID]
        return messages(for: threadID).first(where: { !$0.outgoing && (last == nil || $0.createdAt > last!) })?.id
    }

    func unreadCount(for threadID: String) -> Int {
        let stamps = messages(for: threadID).filter { !$0.outgoing }.map(\.createdAt)
        let counted = CallChrome.unreadCount(incomingCreatedAt: stamps, lastRead: chatLastRead[threadID])
        if counted == 0, chatLastRead[threadID] == .distantPast {
            return 1
        }
        return counted
    }

    func voiceCount(for threadID: String) -> Int {
        if activeCall?.contactID == threadID {
            return max(1, sfuRoster?.participants.count ?? 1)
        }
        if threadID.hasPrefix("g:") {
            let room = groupCallRoom(String(threadID.dropFirst(2)))
            return rosterSummaries[room]?.0.count ?? 0
        }
        return 0
    }
}
