import XCTest
import SwiftUI
import UIKit
import CryptoKit
@testable import KODE
import KODECore

final class KODEAppTests: XCTestCase {
    func testDefaultThemeIsGraphiteAndCrimson() {
        let settings = KODESettings()
        XCTAssertEqual(settings.theme, .paper)
        XCTAssertEqual(settings.accentHex, "2DD4BF")
        XCTAssertEqual(AppThemeKind.allCases.count, 5)
        XCTAssertEqual(settings.language, "system")
        XCTAssertEqual(settings.relayURL, RelayConfig.baseURL)
        XCTAssertEqual(KodeRelayConfig.baseURL, KodeRelayConfig.KODE_API_BASE)
        XCTAssertEqual(KodeRelayConfig.linkBase, KodeRelayConfig.KODE_LINK_BASE)
        XCTAssertEqual(KODEIdentifiers.appGroup, "group.app.kode.messenger.R2LHCCP78B")
        XCTAssertTrue(KODEIdentifiers.broadcastBundleID.hasSuffix(".broadcast"))
        XCTAssertFalse(settings.demoMode)
        XCTAssertEqual(MSNShortcuts.convert(":)"), "🙂")
        var contact = Contact(id: "KODE-AAAA-BBBB", displayName: "KODE-AAAA-BBBB", statusText: "", agreementPub: Data(), signingPub: Data(), verified: false, blockedUnknown: false, isDemo: false)
        XCTAssertEqual(contact.shownName, "KODE-AAAA-BBBB")
        contact.localNickname = "Ayşe"
        XCTAssertEqual(contact.shownName, "Ayşe")
        XCTAssertEqual(contact.resolvedInbox.count, 64)
        XCTAssertTrue(MeetCode.isWellFormed("kizil-482-kurt"))
        XCTAssertEqual(MeetCode.normalize("kode://meet/KIZIL-482-KURT"), "KIZIL-482-KURT")
        XCTAssertEqual(PresenceStatus.online.pillLabel, "Çevrimiçi")
        XCTAssertEqual(PresenceStatus.away.pillLabel, "Uzakta")
        XCTAssertEqual(PresenceStatus.online.semanticHex, "5FD3B3")
        XCTAssertEqual(PresenceStatus.away.semanticHex, "FFB36B")
        XCTAssertEqual(PresenceStatus.dnd.semanticHex, "FF5A6E")
        XCTAssertEqual(PresenceStatus.invisible.semanticHex, "9B8CFF")
        XCTAssertEqual(PresenceStatus.offline.semanticHex, "8A90B0")
        XCTAssertTrue(JumboEmoji.isJumbo("❤️"))
        XCTAssertTrue(JumboEmoji.isJumbo("💋 💦"))
        XCTAssertTrue(JumboEmoji.isJumbo("😡🎄❄️"))
        XCTAssertFalse(JumboEmoji.isJumbo("❤️ merhaba"))
        XCTAssertFalse(JumboEmoji.isJumbo("❤️💋💦😡"))
        XCTAssertEqual(PresenceLifecycle.afterActivity(current: .away, manual: false), .online)
        XCTAssertEqual(PresenceLifecycle.afterActivity(current: .dnd, manual: true), .dnd)
        XCTAssertEqual(PresenceLifecycle.afterIdle(current: .online, idle: 10 * 60, manual: false, backgrounded: false), .away)
        XCTAssertEqual(PresenceLifecycle.afterIdle(current: .invisible, idle: 16 * 60, manual: true, backgrounded: false), .invisible)
        let seen = Date()
        XCTAssertEqual(PresenceLifecycle.displayed(reported: .online, lastSeen: seen.addingTimeInterval(-3 * 3600), now: seen), .offline)
        XCTAssertEqual(PresenceStatus.switcherCases.map(\.pillLabel), ["Çevrimiçi", "Uzakta", "Rahatsız etmeyin", "Görünmez"])
        XCTAssertEqual(PresenceStatus.away.englishLabel, "Away")
        XCTAssertEqual(VoiceNoteFormat.durationLabel(4), "0:04")
        XCTAssertEqual(VoiceNoteFormat.fallbackBars(seed: "voice").count, 28)
    }

    func testAirPodsSessionAllowsHFPAndKeepsSpeakerOffExternalRoutes() {
        let speaker = KODEAudioSession.options(preferSpeaker: true, externalRouteActive: false)
        XCTAssertTrue(speaker.contains(.allowBluetoothHFP))
        XCTAssertTrue(speaker.contains(.allowBluetoothA2DP))
        XCTAssertTrue(speaker.contains(.defaultToSpeaker))

        let airpods = KODEAudioSession.options(preferSpeaker: true, externalRouteActive: true)
        XCTAssertTrue(airpods.contains(.allowBluetoothHFP))
        XCTAssertTrue(airpods.contains(.allowBluetoothA2DP))
        XCTAssertFalse(airpods.contains(.defaultToSpeaker))
    }

    func testLocalizationCoversTabsAndArabicRTL() {
        for language in AppLanguage.allCases where language != .system {
            XCTAssertFalse(L10n.t("tab.chats", language: language).isEmpty)
            XCTAssertFalse(L10n.t("tab.settings", language: language).isEmpty)
            XCTAssertFalse(L10n.t("settings.language", language: language).isEmpty)
            XCTAssertFalse(L10n.t("profile.photo", language: language).isEmpty)
        }
        XCTAssertEqual(L10n.t("tab.chats", language: .tr), "Sohbetler")
        XCTAssertEqual(L10n.t("tab.chats", language: .en), "Chats")
        XCTAssertTrue(AppLanguage.ar.isRTL)
        XCTAssertFalse(AppLanguage.tr.isRTL)
        XCTAssertEqual(AppLanguage.allCases.count, 11)
        XCTAssertEqual(L10n.t("settings.destroy", language: .tr), "Hesabı sil")
        XCTAssertEqual(L10n.t("settings.destroy", language: .en), "Delete Account")
    }

    func testDestructEngineAndVoiceRuleStayWired() {
        let created = Date()
        let expiry = AutoDestructEngine.expiry(createdAt: created, interval: .fiveMinutes)
        XCTAssertEqual(expiry.timeIntervalSince(created), 300, accuracy: 0.5)
        let dayCap = MessageExpiry.clamped(createdAt: created, expiresAt: created.addingTimeInterval(48 * 3600))
        XCTAssertEqual(dayCap.timeIntervalSince(created), 24 * 3600, accuracy: 0.5)
        XCTAssertTrue(MessageExpiry.isExpired(createdAt: created, expiresAt: created.addingTimeInterval(48 * 3600), now: created.addingTimeInterval(24 * 3600)))
        XCTAssertFalse(MessageExpiry.isExpired(createdAt: created, expiresAt: created.addingTimeInterval(24 * 3600), now: created.addingTimeInterval(23 * 3600)))
        let first = ChatMessage(id: "1", contactID: "c", kind: .text, text: "a", audioFile: nil, mediaFile: nil, outgoing: true, createdAt: created, expiresAt: created.addingTimeInterval(86400), status: .sent, replyTo: nil, reaction: nil, listened: true, collapsed: false)
        let second = ChatMessage(id: "2", contactID: "c", kind: .text, text: "b", audioFile: nil, mediaFile: nil, outgoing: true, createdAt: created.addingTimeInterval(60), expiresAt: created.addingTimeInterval(86400), status: .delivered, replyTo: nil, reaction: nil, listened: true, collapsed: false)
        let third = ChatMessage(id: "3", contactID: "c", kind: .text, text: "c", audioFile: nil, mediaFile: nil, outgoing: false, createdAt: created.addingTimeInterval(20 * 60), expiresAt: created.addingTimeInterval(86400), status: .delivered, replyTo: nil, reaction: nil, listened: true, collapsed: false)
        let thread = [first, second, third]
        XCTAssertTrue(ChatTimeline.showsDivider(in: thread, at: 0))
        XCTAssertFalse(ChatTimeline.showsDivider(in: thread, at: 1))
        XCTAssertTrue(ChatTimeline.showsDivider(in: thread, at: 2))
        XCTAssertFalse(ChatTimeline.showsDeliveryTicks(in: thread, at: 0))
        XCTAssertTrue(ChatTimeline.showsDeliveryTicks(in: thread, at: 1))
        XCTAssertFalse(ChatTimeline.showsDeliveryTicks(in: thread, at: 2))
        XCTAssertFalse(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .afterListenThenReply,
                isInbound: true,
                listened: true,
                userStartedReply: true
            )
        )
    }

    func testFeedJPEGShrinksBelowWorkerLimit() {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800))
        let image = renderer.image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 2400, height: 1800))
        }
        let raw = image.jpegData(compressionQuality: 0.95)!
        let packed = MediaSanitizer.feedJPEG(from: raw)
        XCTAssertNotNil(packed)
        XCTAssertLessThan(packed!.count, 700_000)
    }

    func testScreenShareStartStopAndViewerGate() {
        XCTAssertTrue(ScreenShareCallLogic.isOneToOne("contact-1"))
        XCTAssertFalse(ScreenShareCallLogic.isOneToOne("g:group"))
        XCTAssertFalse(ScreenShareCallLogic.showsViewer(localOn: false, remoteOn: false, contactID: "contact-1"))
        XCTAssertFalse(ScreenShareCallLogic.showsViewer(localOn: true, remoteOn: false, contactID: "contact-1"))
        XCTAssertTrue(ScreenShareCallLogic.showsViewer(localOn: false, remoteOn: true, contactID: "contact-1"))
        XCTAssertFalse(ScreenShareCallLogic.showsViewer(localOn: true, remoteOn: true, contactID: "g:group"))
        let scaled = ScreenShareIPC.scaledSize(width: 1179, height: 2556)
        XCTAssertLessThanOrEqual(scaled.0, ScreenShareIPC.maxShortEdge)
        XCTAssertLessThanOrEqual(scaled.1, ScreenShareIPC.maxLongEdge)
        XCTAssertGreaterThanOrEqual(scaled.0, 720)
        XCTAssertGreaterThanOrEqual(scaled.1, 1400)
        XCTAssertEqual(scaled.0 % 2, 0)
        XCTAssertEqual(scaled.1 % 2, 0)
        let landscape = ScreenShareIPC.scaledSize(width: 2556, height: 1179)
        XCTAssertLessThanOrEqual(landscape.0, ScreenShareIPC.maxLongEdge)
        XCTAssertLessThanOrEqual(landscape.1, ScreenShareIPC.maxShortEdge)
        XCTAssertGreaterThanOrEqual(landscape.0, 1400)
        XCTAssertEqual(landscape.0 % 2, 0)
        XCTAssertEqual(landscape.1 % 2, 0)
        XCTAssertEqual(ScreenShareIPC.broadcastExtensionID, "app.kode.messenger.R2LHCCP78B.broadcast")
        XCTAssertNotNil(ScreenShareIPC.containerURL())
        XCTAssertNotNil(ScreenShareIPC.frameFileURL())
        XCTAssertNotNil(ScreenShareIPC.defaults())
        XCTAssertTrue(ScreenShareSafety.shareContinues(liveActivityStarted: false, appGroupAvailable: false))
        let voice = "kode-media:abc:\(Data(repeating: 3, count: 32).base64EncodedString()):voice.m4a"
        XCTAssertFalse(ChatRenderRules.showsAsPlainText(kind: "text", text: voice))
        XCTAssertTrue(ChatRenderRules.isVoiceMedia(voice))
        XCTAssertEqual(KodeLink.parse(url: URL(string: "https://k.kode-relay.workers.dev/a/ABCD1234")!), .alan("ABCD1234"))
        XCTAssertEqual(KodeLink.parse(url: URL(string: "https://k.kode-relay.workers.dev/a/MBY2QQ")!), .alan("MBY2QQ"))
        XCTAssertEqual(KodeLink.parse(url: URL(string: "kode://alan/MBY2QQ")!), .alan("MBY2QQ"))
    }

    func testScreenshotNoticesCollapseConsecutiveRows() {
        let now = Date()
        func notice(_ id: String) -> ChatMessage {
            ChatMessage(
                id: id,
                contactID: "peer",
                kind: .system,
                text: "Ekran görüntüsü alındı",
                audioFile: nil,
                mediaFile: nil,
                outgoing: false,
                createdAt: now,
                expiresAt: now.addingTimeInterval(3600),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            )
        }
        let collapsed = ChatTimeline.collapseScreenshotNotices([notice("1"), notice("2"), notice("3"), notice("4")])
        XCTAssertEqual(collapsed.count, 1)
        XCTAssertEqual(collapsed[0].text, "Ekran görüntüsü alındı ×4")
    }

    @MainActor
    func testStoryInviteCardRendersWithAppModelEnvironment() {
        let model = AppModel()
        let card = KozStoryInviteCard(
            name: "Deneme Alan",
            members: 3,
            rooms: 2,
            icon: nil,
            character: nil,
            cardStyle: .classic,
            frameStyle: nil,
            note: "Hikâye daveti",
            tileAsset: nil
        )
        let jpeg = KozStoryInviteRenderer.jpeg(card: card, model: model)
        XCTAssertNotNil(jpeg)
        XCTAssertGreaterThan(jpeg?.count ?? 0, 8_000)
        XCTAssertEqual(jpeg?.prefix(2), Data([0xFF, 0xD8]))
        XCTAssertLessThan(KozStoryInviteMetrics.joinButtonBottomY, KozStoryInviteMetrics.replyBarTopY)
        XCTAssertEqual(KozStoryInviteMetrics.avatarOverlap, 0)
    }

    @MainActor
    func testStoryInviteJoinOpensAlanAndAddsMember() {
        let model = AppModel()
        model.disableVaultWritesForUnitTests()
        let host = KodeAlan(
            id: "alan-join-test",
            name: "Davet Alanı",
            detail: "",
            key: Data(repeating: 7, count: 32),
            inviteCode: "join42",
            members: [GroupMember(id: "host-1", role: .admin, displayName: "Ev Sahibi")],
            rooms: [KodeAlanRoom(id: "room", name: "genel", kind: "text")],
            createdAt: Date()
        )
        model.alanlar = [host]
        model.jumpToAlanInvite(code: host.inviteCode)
        XCTAssertEqual(model.selectedTab, 3)
        XCTAssertEqual(model.pendingOpenAlanID, host.id)

        let outsider = AppModel()
        outsider.disableVaultWritesForUnitTests()
        outsider.acceptAlanInviteForTesting(host)
        XCTAssertTrue(outsider.alanlar.contains(where: { $0.id == host.id }))
        XCTAssertTrue(outsider.alanlar.first(where: { $0.id == host.id })?.members.contains(where: { $0.id == outsider.kodeID }) == true)
        XCTAssertEqual(outsider.pendingOpenAlanID, host.id)
        XCTAssertEqual(outsider.toast, "Alana katıldınız")

        let tagged = StoryInviteHotspot(x: 0.5, y: Double(KozStoryInviteMetrics.viewerJoinCenterY / KozStoryInviteMetrics.canvas.height))
            .tagged(String(repeating: "a", count: 32))
        XCTAssertNotNil(StoryInviteHotspot.parse(storyID: tagged))
        XCTAssertLessThanOrEqual(tagged.count, 80)
    }

    func testFailedRosterResponseIsNotTreatedAsEmptyRoom() {
        XCTAssertNil(SFUClient.decodeRosterResponse(nil, room: "oda"))
        XCTAssertNil(SFUClient.decodeRosterResponse(["ok": false, "c": "rate_limited"], room: "oda"))
        XCTAssertNil(SFUClient.decodeRosterResponse(["ok": true], room: "oda"))
        XCTAssertNil(SFUClient.decodeRosterResponse(["ok": true, "roster": "bozuk"], room: "oda"))
        let good: [String: Any] = [
            "ok": true,
            "roster": [
                "room": "oda",
                "participants": [[
                    "identity": "abc",
                    "sessionId": "sess",
                    "cameraOn": false,
                    "screenShare": true,
                    "tracks": [],
                ]],
                "cameras": 0,
                "epoch": 2,
            ],
        ]
        let decoded = SFUClient.decodeRosterResponse(good, room: "oda")
        XCTAssertEqual(decoded?.participants.count, 1)
        XCTAssertEqual(decoded?.participants.first?.screenShare, true)
        XCTAssertEqual(decoded?.epoch, 2)
    }

    @MainActor
    func testDraftSavesCoalesceUntilPauseOrFlush() async {
        let model = AppModel()
        let thread = "draft-coalesce-test"
        model.chatDrafts.removeValue(forKey: thread)
        model.flushPersist()
        let before = model.persistScheduleCount
        for index in 1...12 {
            model.saveDraft("taslak \(index)", threadID: thread)
        }
        XCTAssertEqual(model.chatDrafts[thread], "taslak 12")
        XCTAssertEqual(model.persistScheduleCount, before)
        XCTAssertNotEqual(model.vault.load()?.chatDrafts[thread], "taslak 12")
        try? await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertGreaterThan(model.persistScheduleCount, before)
        XCTAssertEqual(model.vault.load()?.chatDrafts[thread], "taslak 12")

        let afterPause = model.persistScheduleCount
        model.saveDraft("hemen yazıldı", threadID: thread)
        XCTAssertEqual(model.persistScheduleCount, afterPause)
        model.flushDraftPersist()
        let written = Date().addingTimeInterval(2)
        while Date() < written, model.vault.load()?.chatDrafts[thread] != "hemen yazıldı" {
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        XCTAssertEqual(model.vault.load()?.chatDrafts[thread], "hemen yazıldı")
        model.saveDraft("", threadID: thread)
        let cleared = Date().addingTimeInterval(2)
        while Date() < cleared, model.vault.load()?.chatDrafts[thread] != nil {
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        XCTAssertNil(model.vault.load()?.chatDrafts[thread])
    }

    func testPendingCoverPreviewFollowsUnsavedEdit() {
        let old = Data([1, 2, 3])
        let hq = Data([9, 9, 9])
        let next = Data([4, 5, 6])
        XCTAssertEqual(AlanCoverEdit.unchanged.previewData(pending: old, storedHQ: hq, storedPreview: old), hq)
        XCTAssertEqual(AlanCoverEdit.replace(next).previewData(pending: next, storedHQ: hq, storedPreview: old), next)
        XCTAssertNil(AlanCoverEdit.remove.previewData(pending: nil, storedHQ: hq, storedPreview: old))
    }

    @MainActor
    func testAlanCoverSaveBehaviour() async {
        let model = AppModel()
        let fake = FakeAlanCoverTransport()
        model.coverTransport = fake
        let preview = Data([1, 2, 3])
        let objectID = "oldcoverobjectid000000000000000000000000000001"
        let alan = makeAlan(model: model, preview: preview, objectID: objectID)
        model.alanlar = [alan]
        model.alanCoverHQ[objectID] = Data([9, 9, 9])

        model.updateAlanProfile(alanID: alan.id, name: "Yeni ad", detail: "", iconJPEG: nil, coverEdit: .unchanged)
        await model.syncAlanCoverObject(model.alanlar[0], previousID: objectID, previousPreview: preview, edit: .unchanged, generation: model.alanCoverSaveGeneration[alan.id] ?? 0)
        XCTAssertEqual(model.alanlar[0].coverObjectID, objectID)
        XCTAssertEqual(model.alanlar[0].coverJPEG, preview)
        XCTAssertTrue(fake.puts.isEmpty)
        XCTAssertTrue(fake.drops.isEmpty)

        model.alanCoverHQ.removeAll()
        model.updateAlanProfile(alanID: alan.id, name: "Yeni ad", detail: "", iconJPEG: nil, coverEdit: .unchanged)
        await model.syncAlanCoverObject(model.alanlar[0], previousID: objectID, previousPreview: preview, edit: .unchanged, generation: model.alanCoverSaveGeneration[alan.id] ?? 0)
        XCTAssertEqual(model.alanlar[0].coverObjectID, objectID)
        XCTAssertEqual(model.alanlar[0].coverJPEG, preview)
        XCTAssertTrue(fake.puts.isEmpty)

        model.alanlar[0].coverJPEG = nil
        model.updateAlanProfile(alanID: alan.id, name: "Yeni ad", detail: "", iconJPEG: nil, coverEdit: .unchanged)
        await model.syncAlanCoverObject(model.alanlar[0], previousID: objectID, previousPreview: nil, edit: .unchanged, generation: model.alanCoverSaveGeneration[alan.id] ?? 0)
        XCTAssertEqual(model.alanlar[0].coverObjectID, objectID)
        XCTAssertNil(model.alanlar[0].coverJPEG)
        XCTAssertTrue(fake.puts.isEmpty)

        model.alanlar[0].coverJPEG = preview
        let jpeg = Self.tinyJPEG()
        fake.putOK = false
        model.alanCoverSaveGeneration[alan.id] = 1
        await model.syncAlanCoverObject(model.alanlar[0], previousID: objectID, previousPreview: preview, edit: .replace(jpeg), generation: 1)
        XCTAssertEqual(model.alanlar[0].coverObjectID, objectID)
        XCTAssertEqual(model.alanlar[0].coverJPEG, preview)
        XCTAssertEqual(model.toast, "Kapak yüklenemedi. Eski kapak duruyor, yeniden deneyin.")

        model.toast = nil
        model.alanCoverSaveGeneration[alan.id] = 2
        await model.syncAlanCoverObject(model.alanlar[0], previousID: objectID, previousPreview: preview, edit: .replace(Data([0, 1, 2])), generation: 2)
        XCTAssertEqual(model.alanlar[0].coverObjectID, objectID)
        XCTAssertEqual(model.alanlar[0].coverJPEG, preview)
        XCTAssertEqual(model.toast, "Kapak yüklenemedi. Eski kapak duruyor, yeniden deneyin.")

        fake.putOK = true
        model.toast = nil
        model.alanCoverSaveGeneration[alan.id] = 3
        await model.syncAlanCoverObject(model.alanlar[0], previousID: objectID, previousPreview: preview, edit: .replace(jpeg), generation: 3)
        XCTAssertNotEqual(model.alanlar[0].coverObjectID, objectID)
        XCTAssertNotNil(model.alanlar[0].coverJPEG)
        XCTAssertEqual(model.alanlar[0].coverJPEG, MediaSanitizer.alanCoverPreviewJPEG(from: jpeg))
        XCTAssertEqual(fake.puts.count, 2)
        XCTAssertTrue(fake.drops.contains(objectID))
        let replacedID = model.alanlar[0].coverObjectID
        let replacedPreview = model.alanlar[0].coverJPEG

        fake.dropFails = true
        model.updateAlanProfile(alanID: alan.id, name: "Yeni ad", detail: "", iconJPEG: nil, coverEdit: .remove)
        XCTAssertNil(model.alanlar[0].coverObjectID)
        XCTAssertNil(model.alanlar[0].coverJPEG)
        await model.syncAlanCoverObject(model.alanlar[0], previousID: replacedID, previousPreview: replacedPreview, edit: .remove, generation: model.alanCoverSaveGeneration[alan.id] ?? 0)
        XCTAssertNil(model.alanlar[0].coverObjectID)
        XCTAssertNil(model.alanlar[0].coverJPEG)

        model.alanlar[0].coverJPEG = preview
        model.alanlar[0].coverObjectID = objectID
        fake.putOK = true
        fake.dropFails = false
        fake.putDelayNs = 120_000_000
        let first = Self.tinyJPEG(seed: 40)
        let second = Self.tinyJPEG(seed: 180)
        model.updateAlanProfile(alanID: alan.id, name: "Yeni ad", detail: "", iconJPEG: nil, coverEdit: .replace(first))
        model.updateAlanProfile(alanID: alan.id, name: "Yeni ad", detail: "", iconJPEG: nil, coverEdit: .replace(second))
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, model.alanlar[0].coverObjectID == objectID || model.alanlar[0].coverJPEG != MediaSanitizer.alanCoverPreviewJPEG(from: second) {
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        XCTAssertEqual(model.alanlar[0].coverJPEG, MediaSanitizer.alanCoverPreviewJPEG(from: second))
        XCTAssertNotEqual(model.alanlar[0].coverObjectID, objectID)
    }

    @MainActor
    func testUnchangedSaveDuringCoverUploadKeepsNewCover() async {
        let model = AppModel()
        let fake = FakeAlanCoverTransport()
        fake.putDelayNs = 180_000_000
        model.coverTransport = fake
        let preview = Data([1, 2, 3])
        let objectID = "oldcoverobjectid000000000000000000000000000001"
        let alan = makeAlan(model: model, preview: preview, objectID: objectID)
        model.alanlar = [alan]
        let jpeg = Self.tinyJPEG(seed: 90)
        model.updateAlanProfile(alanID: alan.id, name: "Yeni ad", detail: "", iconJPEG: nil, coverEdit: .replace(jpeg))
        model.updateAlanProfile(alanID: alan.id, name: "Sadece ad", detail: "", iconJPEG: nil, coverEdit: .unchanged)
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, model.alanlar[0].coverObjectID == objectID || model.alanlar[0].coverJPEG != MediaSanitizer.alanCoverPreviewJPEG(from: jpeg) {
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        XCTAssertEqual(model.alanlar[0].name, "Sadece ad")
        XCTAssertEqual(model.alanlar[0].coverJPEG, MediaSanitizer.alanCoverPreviewJPEG(from: jpeg))
        XCTAssertNotEqual(model.alanlar[0].coverObjectID, objectID)
        XCTAssertNil(model.toast)
    }

    @MainActor
    func testAlanCoverFillUsesRealWidthAtPhoneAndPadSizes() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 20)).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 80, height: 20))
        }
        for width in [375, 393, 430, 768] as [CGFloat] {
            let host = UIHostingController(rootView: AlanCoverFill(image: image).frame(width: width))
            let size = host.sizeThatFits(in: CGSize(width: width, height: 4000))
            XCTAssertEqual(size.width, width, accuracy: 1, "Kapak \(width) genişliğini doldurmalı")
            XCTAssertEqual(size.height, width / 2, accuracy: 1, "Kapak yüksekliği genişliğin yarısı olmalı")
        }
    }

    @MainActor
    func testAlanDisplayNameKeepsItsFullLineHeight() {
        let font = UIFont(name: "BricolageGrotesque-Bold", size: 20)
        XCTAssertNotNil(font)
        guard let font else { return }
        let text = "NemoyuArıyoruz" as NSString
        let bounds = text.boundingRect(
            with: CGSize(width: 320, height: 80),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font],
            context: nil
        )
        XCTAssertGreaterThanOrEqual(bounds.height, font.ascender - font.descender - 1)
        let host = UIHostingController(
            rootView: Text("NemoyuArıyoruz")
                .font(KozFont.display(20))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        )
        let size = host.sizeThatFits(in: CGSize(width: 320, height: 200))
        XCTAssertGreaterThanOrEqual(size.height, bounds.height + 3)
    }

    @MainActor
    func testObservedThemeUpdatesSharedTokens() {
        let theme = KODETheme.shared
        let original = theme.kind
        theme.apply(.paper)
        XCTAssertEqual(theme.kind, .paper)
        XCTAssertEqual(KozThemeStore.kind, .paper)
        theme.apply(.graphite)
        XCTAssertEqual(theme.kind, .graphite)
        XCTAssertEqual(KozThemeStore.kind, .graphite)
        theme.apply(original)
    }

    @MainActor
    func testAlanRoomHidesTabBarForComposer() {
        let model = AppModel()
        model.selectedTab = 3
        XCTAssertFalse(model.hidesTabBar)
        model.enterConversationChrome("alan-sahne")
        XCTAssertFalse(model.hidesTabBar)
        model.leaveConversationChrome("alan-sahne")
        model.enterConversationChrome("alan:a:alan-ui-0:room-0")
        XCTAssertFalse(model.hidesTabBar)
        model.previewAlanMasaID = "alan-ui-0"
        model.alanMasaPresentation = .buyuk
        XCTAssertTrue(model.hidesTabBar)
    }

    @MainActor
    func testPersistWritesStayInOrder() async {
        let model = AppModel()
        model.persistWriteEpochs.removeAll()
        model.saveDraft("eski", threadID: "order-thread")
        model.flushDraftPersist(sync: false)
        model.saveDraft("yeni", threadID: "order-thread")
        model.flushPersist(sync: true)
        try? await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(model.persistWriteEpochs, model.persistWriteEpochs.sorted())
        XCTAssertEqual(model.vault.load()?.chatDrafts["order-thread"], "yeni")
    }

    @MainActor
    func testDraftAndKodiNoteMigrationSurvivesRestartAndMerge() {
        let model = AppModel()
        let note = AlanKodiSavedItem(id: "not-1", text: "eski not", savedAt: Date())
        let deleted = AlanKodiSavedItem(id: "silinen-not", text: "silindi", savedAt: Date())
        UserDefaults.standard.set(["sohbet": "taslak"], forKey: "kode.drafts")
        UserDefaults.standard.set(try? JSONEncoder().encode(["alan-test": [note, deleted]]), forKey: "kode.alanKodi.saved.\(model.kodeID)")
        UserDefaults.standard.set(["silinen-not"], forKey: "kode.alanKodi.savedDeleted.\(model.kodeID)")

        model.plaintextSecretsMigrated = false
        model.vaultStoredChatDrafts = false
        model.vaultStoredAlanKodiSaved = false
        model.vaultStoredAlanKodiSavedDeletedIDs = false
        model.chatDrafts = [:]
        model.alanKodiSaved = [:]
        model.alanKodiSavedDeletedIDs = []
        model.loadAlanKodiSaved()
        if model.chatDrafts.isEmpty, let legacy = UserDefaults.standard.dictionary(forKey: "kode.drafts") as? [String: String] {
            model.chatDrafts = legacy
        }
        XCTAssertEqual(model.chatDrafts["sohbet"], "taslak")
        XCTAssertEqual(model.alanKodiSavedDeletedIDs, ["silinen-not"])
        XCTAssertEqual(model.alanKodiSaved["alan-test"]?.map(\.id), ["not-1"])

        model.migratePlaintextSecretsIfNeeded()
        XCTAssertTrue(model.plaintextSecretsMigrated)
        XCTAssertNil(UserDefaults.standard.object(forKey: "kode.drafts"))
        XCTAssertNil(UserDefaults.standard.data(forKey: "kode.alanKodi.saved.\(model.kodeID)"))
        XCTAssertNil(UserDefaults.standard.stringArray(forKey: "kode.alanKodi.savedDeleted.\(model.kodeID)"))
        let stored = model.vault.load()
        XCTAssertEqual(stored?.chatDrafts["sohbet"], "taslak")
        XCTAssertEqual(stored?.alanKodiSavedDeletedIDs, ["silinen-not"])
        XCTAssertEqual(stored?.alanKodiSaved["alan-test"]?.map(\.id), ["not-1"])

        let vaultBeforeStale = model.vault.load()
        model.chatDrafts = [:]
        model.alanKodiSaved = [:]
        model.alanKodiSavedDeletedIDs = []
        model.plaintextSecretsMigrated = false
        model.migratePlaintextSecretsIfNeeded()
        XCTAssertEqual(model.vault.load()?.chatDrafts, vaultBeforeStale?.chatDrafts)
        XCTAssertEqual(model.vault.load()?.alanKodiSaved["alan-test"]?.map(\.id), ["not-1"])
        XCTAssertEqual(model.vault.load()?.alanKodiSavedDeletedIDs, ["silinen-not"])

        model.restore()
        model.chatDrafts = [:]
        model.plaintextSecretsMigrated = true
        model.persist()
        model.flushPersist()
        UserDefaults.standard.set(["sohbet": "geri gelmesin"], forKey: "kode.drafts")
        let restarted = AppModel()
        XCTAssertTrue(restarted.chatDrafts.isEmpty)
        XCTAssertEqual(restarted.alanKodiSavedDeletedIDs, ["silinen-not"])
        XCTAssertNil(restarted.alanKodiSaved["alan-test"]?.first(where: { $0.id == "silinen-not" }))

        var local = SecureVault.CloudBackupPayload()
        local.alanKodiSavedDeletedIDs = ["silinen-not"]
        local.alanKodiSaved = ["alan-test": [note]]
        var server = SecureVault.CloudBackupPayload()
        server.alanKodiSavedDeletedIDs = ["baska-silinen"]
        server.alanKodiSaved = ["alan-test": [note, deleted, AlanKodiSavedItem(id: "baska-silinen", text: "x", savedAt: Date())]]
        let merged = SecureVault.CloudBackupPayload.merged(local: local, server: server)
        XCTAssertEqual(Set(merged.alanKodiSavedDeletedIDs), Set(["silinen-not", "baska-silinen"]))
        XCTAssertEqual(merged.alanKodiSaved["alan-test"]?.map(\.id), ["not-1"])

        restarted.alanKodiSavedDeletedIDs = ["silinen-not"]
        restarted.applyCloudBackup(merged, serverRev: 1)
        XCTAssertEqual(Set(restarted.alanKodiSavedDeletedIDs), Set(["silinen-not", "baska-silinen"]))
        XCTAssertEqual(restarted.alanKodiSaved["alan-test"]?.map(\.id), ["not-1"])

        UserDefaults.standard.removeObject(forKey: "kode.drafts")
        UserDefaults.standard.removeObject(forKey: "kode.alanKodi.saved.\(model.kodeID)")
        UserDefaults.standard.removeObject(forKey: "kode.alanKodi.savedDeleted.\(model.kodeID)")
    }

    @MainActor
    private func makeAlan(model: AppModel, preview: Data?, objectID: String?) -> KodeAlan {
        var alan = KodeAlan(
            id: "alan-test",
            name: "Alan",
            key: Data(repeating: 7, count: 32),
            inviteCode: "abcdef",
            members: [GroupMember(id: model.kodeID, role: .admin, displayName: "Ben")],
            rooms: [],
            createdAt: Date()
        )
        alan.coverJPEG = preview
        alan.coverObjectID = objectID
        return alan
    }

    private static func tinyJPEG(seed: UInt8 = 80) -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 16)).image { ctx in
            UIColor(white: CGFloat(seed) / 255, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 16))
        }
        return image.jpegData(compressionQuality: 0.8) ?? Data()
    }

    @MainActor
    func testRenderInviteFramesAndAlanCovers() {
        let model = AppModel()
        let styles: [SparkInviteCardStyle] = [.classic]
        let covers = ["MistikProfileCover", "DumanProfileCover", "DumanProfileCoverCanavar", "PeraProfileCover", "KaptanProfileCover", "LopProfileCover", "LopProfileCoverB", "MinderProfileCover", "MinderProfileCoverDalga", "SakalProfileCover", "SakalProfileCoverMandalina"]
        let dir = URL(fileURLWithPath: "/tmp/kode-review/renders", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for style in styles {
            for scheme in [ColorScheme.light, ColorScheme.dark] {
                let card = InviteCard(
                    title: "Deneme Alan",
                    detail: "3/50 üye",
                    initial: "D",
                    sparkCardStyle: style,
                    showsActions: true
                )
                .environmentObject(model)
                .environment(\.colorScheme, scheme)
                .frame(width: 276)
                let renderer = ImageRenderer(content: card)
                renderer.scale = 3
                guard let image = renderer.uiImage, let data = image.pngData() else {
                    XCTFail("frame \(style.rawValue)")
                    continue
                }
                let name = "\(style.rawValue)-\(scheme == .dark ? "dark" : "light").png"
                try? data.write(to: dir.appendingPathComponent(name))
                XCTAssertGreaterThan(data.count, 1000)
            }
        }
        for cover in covers {
            guard let image = UIImage(named: cover), let data = image.jpegData(compressionQuality: 0.9) else {
                XCTFail(cover)
                continue
            }
            XCTAssertGreaterThan(image.size.width, 0)
            XCTAssertGreaterThan(image.size.height, 0)
            try? data.write(to: dir.appendingPathComponent("\(cover).jpg"))
        }
    }

    final class FakeAlanCoverTransport: AlanCoverTransport {
        var putOK = true
        var dropFails = false
        var putDelayNs: UInt64 = 0
        var puts: [String] = []
        var drops: [String] = []

        func putAlanCover(id: String, blob: Data) async -> Bool {
            if putDelayNs > 0 {
                try? await Task.sleep(nanoseconds: putDelayNs)
            }
            puts.append(id)
            return putOK
        }

        func dropAlanCover(id: String) async {
            drops.append(id)
            _ = dropFails
        }

        func getAlanCover(id: String) async -> Data? { nil }
    }

    func testNewInstallDefaultsPreferOpenChatBehavior() {
        let settings = KODESettings()
        XCTAssertFalse(settings.viewOnceDefault)
        XCTAssertFalse(settings.hideNotificationPreview)
        XCTAssertFalse(settings.hideAppSwitcher)
        XCTAssertFalse(settings.screenshotAlerts)
        XCTAssertEqual(settings.voiceRule, .standardTTL)
    }

    @MainActor
    func testDiscordDefaultsMigrateOnceAndKeepLaterChoices() throws {
        UserDefaults.standard.removeObject(forKey: "kode.settings.discordDefaults.v1")
        let legacy = #"{"hideAppSwitcher":true,"screenshotAlerts":true,"hideNotificationPreview":true,"viewOnceDefault":true,"voiceRule":"afterListenThenReply"}"#.data(using: .utf8)!
        var decoded = try JSONDecoder().decode(KODESettings.self, from: legacy)
        XCTAssertTrue(decoded.hideAppSwitcher)
        XCTAssertTrue(decoded.screenshotAlerts)
        XCTAssertTrue(decoded.hideNotificationPreview)
        XCTAssertTrue(decoded.viewOnceDefault)

        let model = AppModel()
        UserDefaults.standard.removeObject(forKey: "kode.settings.discordDefaults.v1")
        model.settings = decoded
        model.migrateDiscordLikeDefaults()
        XCTAssertFalse(model.settings.hideAppSwitcher)
        XCTAssertFalse(model.settings.screenshotAlerts)
        XCTAssertFalse(model.settings.hideNotificationPreview)
        XCTAssertFalse(model.settings.viewOnceDefault)
        XCTAssertEqual(model.settings.voiceRule, .standardTTL)

        model.settings.hideNotificationPreview = true
        model.settings.viewOnceDefault = true
        model.migrateDiscordLikeDefaults()
        XCTAssertTrue(model.settings.hideNotificationPreview)
        XCTAssertTrue(model.settings.viewOnceDefault)
        decoded.language = "tr"
        let roundTrip = try JSONDecoder().decode(KODESettings.self, from: try JSONEncoder().encode(decoded))
        XCTAssertEqual(roundTrip.language, "tr")
        XCTAssertTrue(roundTrip.hideAppSwitcher)
    }

    @MainActor
    func testSahneCornerOpensOnFirstSahneVisitNotAtAccountSetup() {
        let model = AppModel()
        model.completeOnboarding()
        XCTAssertNil(model.activeSparkCharacter)
        XCTAssertEqual(model.profile.avatarPreset, .classicOne)
        model.openSahneCorner(.pera)
        XCTAssertEqual(model.activeSparkCharacter, .pera)
        XCTAssertTrue(model.ownsSparkCharacter(.pera))
        model.ownedSparkItems.remove(SparkCharacterID.pera.storeItemID)
        XCTAssertNil(model.activeSparkCharacter)
        model.restoreSahneFirstOpenOwned()
        XCTAssertTrue(model.ownsSparkCharacter(.pera))
        XCTAssertEqual(model.activeSparkCharacter, .pera)
        UserDefaults.standard.removeObject(forKey: AppModel.sahneFirstOpenOwnedKey)
    }

    @MainActor
    func testOldDecoyPINDoesNotWipeOrUnlock() {
        let model = AppModel()
        model.setPIN("1357")
        let decoySalt = PINHasher.randomSalt()
        KeychainStore.set(decoySalt, account: "pin.duress.salt")
        KeychainStore.set(PINHasher.hash(pin: "9999", salt: decoySalt), account: "pin.duress.hash")
        model.locked = true
        model.onboarded = true
        model.evaluatePIN("9999")
        XCTAssertTrue(model.locked)
        XCTAssertTrue(model.onboarded)
        XCTAssertNil(KeychainStore.get("pin.duress.hash"))
        model.evaluatePIN("1357")
        XCTAssertFalse(model.locked)
        KeychainStore.delete("pin.unlock.salt")
        KeychainStore.delete("pin.unlock.hash")
    }

    @MainActor
    func testSesIziStaysAfterListening() {
        let model = AppModel()
        let created = Date()
        let message = ChatMessage(
            id: "ses-izi-1",
            contactID: "friend-1",
            kind: .voice,
            text: "kode-media:abc:key:voice.m4a",
            audioFile: "voice-ses-izi-1.m4a",
            mediaFile: nil,
            outgoing: false,
            createdAt: created,
            expiresAt: created.addingTimeInterval(24 * 3600),
            status: .delivered,
            replyTo: nil,
            reaction: nil,
            listened: false,
            collapsed: false
        )
        model.messages = [message]
        model.noteTelsizPlaybackEnded(message.id)
        XCTAssertEqual(model.messages.count, 1)
        XCTAssertEqual(model.messages[0].kind, .voice)
        XCTAssertEqual(model.messages[0].audioFile, "voice-ses-izi-1.m4a")
        XCTAssertNotEqual(model.messages[0].text, TelsizLifecycle.destroyedCopy)
        model.noteTelsizPlaybackEnded(message.id)
        XCTAssertEqual(model.messages[0].kind, .voice)
        XCTAssertFalse(model.messages[0].collapsed)
    }

    func testGalleryPhotoDefaultIsNormalPhoto() {
        XCTAssertFalse(KODESettings().viewOnceDefault)
    }

    func testUnlockPINStillMatches() {
        let salt = PINHasher.randomSalt()
        let hash = PINHasher.hash(pin: "1357", salt: salt)
        XCTAssertTrue(ConstantTime.equal(PINHasher.hash(pin: "1357", salt: salt), hash))
        XCTAssertFalse(ConstantTime.equal(PINHasher.hash(pin: "0000", salt: salt), hash))
    }

    @MainActor
    func testSharedDeleteEditPinAndReactionRequireVerifiedSender() throws {
        let model = AppModel()
        model.disableVaultWritesForUnitTests()
        model.messages = []
        let authorKey = Curve25519.Signing.PrivateKey()
        let otherKey = Curve25519.Signing.PrivateKey()
        let group = KodeGroup(
            id: "grup-guvenlik",
            name: "Sahil",
            key: Data(repeating: 4, count: 32),
            members: [
                GroupMember(id: model.kodeID, role: .admin, displayName: "Ben", signingPub: model.identity.publicIdentity.signing),
                GroupMember(id: "uye-yazar", role: .member, displayName: "Deniz", signingPub: authorKey.publicKey.rawRepresentation),
                GroupMember(id: "uye-diger", role: .member, displayName: "Ece", signingPub: otherKey.publicKey.rawRepresentation),
            ],
            createdAt: Date()
        )
        model.groups = [group]
        let thread = "g:\(group.id)"
        try ingestGroup(model: model, group: group, messageID: "m1", senderID: "uye-yazar", senderName: "Deniz", text: "merhaba", kind: "text", key: authorKey)

        try ingestGroup(model: model, group: group, messageID: "edit-bad", senderID: "uye-diger", senderName: "Ece", text: "degisti", kind: "edit", targetID: "m1", key: otherKey)
        XCTAssertEqual(model.messages.first(where: { $0.id == "m1" })?.text, "merhaba")

        try ingestGroup(model: model, group: group, messageID: "edit-ok", senderID: "uye-yazar", senderName: "Deniz", text: "selam", kind: "edit", targetID: "m1", key: authorKey)
        XCTAssertEqual(model.messages.first(where: { $0.id == "m1" })?.text, "selam")
        XCTAssertTrue(model.messageShowsEdited(model.messages.first(where: { $0.id == "m1" })!))
        let editedMeta = model.messages.first(where: { $0.id == "m1" })?.payloadJSON?.data(using: .utf8).flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        XCTAssertEqual(editedMeta?.senderID, "uye-yazar")

        let unsigned = GroupWireMessage(groupID: group.id, messageID: "plain-unsigned", text: "imzasiz", senderName: "Deniz", senderID: "uye-yazar", kind: "text", replyTo: nil, targetID: nil, createdAt: 1_700_000_000, signature: nil)
        let unsignedBlob = try GroupCrypto.seal(try JSONEncoder().encode(unsigned), groupKey: group.key)
        XCTAssertTrue(model.ingestGroupBlob(mailbox: group.mailbox, blob: unsignedBlob))
        XCTAssertFalse(model.messages.contains(where: { $0.id == "plain-unsigned" }))

        let item = SignedHistoryItem(messageID: "edit-retarget", senderID: "uye-yazar", senderName: "Deniz", text: "baska", createdAt: 1_700_000_000, replyTo: nil, kind: "edit", signature: Data())
        let stolen = try RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item, targetID: "m1"), privateKey: authorKey)
        let retarget = GroupWireMessage(groupID: group.id, messageID: "edit-retarget", text: "baska", senderName: "Deniz", senderID: "uye-yazar", kind: "edit", replyTo: nil, targetID: "missing", createdAt: 1_700_000_000, signature: stolen)
        let retargetBlob = try GroupCrypto.seal(try JSONEncoder().encode(retarget), groupKey: group.key)
        XCTAssertTrue(model.ingestGroupBlob(mailbox: group.mailbox, blob: retargetBlob))
        XCTAssertEqual(model.messages.first(where: { $0.id == "m1" })?.text, "selam")

        try ingestGroup(model: model, group: group, messageID: "react-bad", senderID: "yabanci", senderName: "Yok", text: "👍", kind: "reaction", targetID: "m1", key: otherKey)
        XCTAssertNil(model.messages.first(where: { $0.id == "m1" })?.reaction)

        try ingestGroup(model: model, group: group, messageID: "react-ok", senderID: "uye-diger", senderName: "Ece", text: "👍", kind: "reaction", targetID: "m1", key: otherKey)
        XCTAssertEqual(model.messages.first(where: { $0.id == "m1" })?.reaction, "👍")

        try ingestGroup(model: model, group: group, messageID: "pin-bad", senderID: "uye-diger", senderName: "Ece", text: "", kind: "pin", targetID: "m1", key: authorKey)
        XCTAssertNil(model.pinnedMessageIDs[thread])

        try ingestGroup(model: model, group: group, messageID: "pin-ok", senderID: "uye-diger", senderName: "Ece", text: "", kind: "pin", targetID: "m1", key: otherKey)
        XCTAssertEqual(model.pinnedMessageIDs[thread], "m1")

        try ingestGroup(model: model, group: group, messageID: "del-bad", senderID: "uye-diger", senderName: "Ece", text: "m1", kind: "delete", key: otherKey)
        XCTAssertEqual(model.messages.first(where: { $0.id == "m1" })?.text, "selam")

        try ingestGroup(model: model, group: group, messageID: "del-ok", senderID: "uye-yazar", senderName: "Deniz", text: "m1", kind: "delete", key: authorKey)
        XCTAssertEqual(model.messages.first(where: { $0.id == "m1" })?.text, "Bu mesaj silindi")
    }

    @MainActor
    func testAlanModeratorCanDeleteSomeoneElsesMessage() throws {
        let model = AppModel()
        let authorKey = Curve25519.Signing.PrivateKey()
        let modKey = Curve25519.Signing.PrivateKey()
        let room = KodeAlanRoom(id: "room-1", name: "Genel", kind: "text")
        let alan = KodeAlan(
            id: "alan-guvenlik",
            name: "Kıyı",
            key: Data(repeating: 6, count: 32),
            inviteCode: "kiyi",
            members: [
                GroupMember(id: model.kodeID, role: .admin, displayName: "Ben", signingPub: model.identity.publicIdentity.signing),
                GroupMember(id: "uye-yazar", role: .member, displayName: "Deniz", signingPub: authorKey.publicKey.rawRepresentation),
                GroupMember(id: "uye-mod", role: .moderator, displayName: "Mod", signingPub: modKey.publicKey.rawRepresentation),
            ],
            rooms: [room],
            createdAt: Date()
        )
        model.alanlar = [alan]
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        try ingestAlan(model: model, alan: alan, room: room, messageID: "a1", senderID: "uye-yazar", senderName: "Deniz", text: "kalacak", kind: "text", key: authorKey)
        try ingestAlan(model: model, alan: alan, room: room, messageID: "a-del-uye", senderID: "uye-yazar", senderName: "Deniz", text: "a1", kind: "delete", key: authorKey)
        XCTAssertEqual(model.messages.first(where: { $0.id == "a1" })?.text, "Bu mesaj silindi")

        try ingestAlan(model: model, alan: alan, room: room, messageID: "a2", senderID: "uye-yazar", senderName: "Deniz", text: "ikinci", kind: "text", key: authorKey)
        try ingestAlan(model: model, alan: alan, room: room, messageID: "a-del-mod", senderID: "uye-mod", senderName: "Mod", text: "a2", kind: "delete", key: modKey)
        XCTAssertEqual(model.messages.first(where: { $0.id == "a2" })?.text, "Bu mesaj silindi")
        XCTAssertEqual(thread, CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id))
    }

    func testChatPickerMetricsStayRoomyAndAdaptive() {
        XCTAssertGreaterThanOrEqual(ChatPickerMetrics.tap, 44)
        XCTAssertEqual(ChatPickerMetrics.emojiColumns(width: 375), 6)
        XCTAssertEqual(ChatPickerMetrics.emojiColumns(width: 440), 7)
        XCTAssertEqual(ChatPickerMetrics.emojiColumns(width: 820), 8)
        XCTAssertEqual(ChatPickerMetrics.stickerColumns(width: 375), 3)
        XCTAssertEqual(ChatPickerMetrics.stickerColumns(width: 520), 4)
        XCTAssertEqual(ChatPickerMetrics.stickerColumns(width: 820), 5)
        let compact = ChatPickerMetrics.defaultHeight(screenHeight: 667, keyboardHeight: 0)
        XCTAssertGreaterThanOrEqual(compact, 260)
        XCTAssertLessThanOrEqual(compact, 667 - 220)
        let keyboard = ChatPickerMetrics.defaultHeight(screenHeight: 874, keyboardHeight: 336)
        XCTAssertEqual(keyboard, 336)
        XCTAssertGreaterThan(ChatPickerMetrics.expandedHeight(screenHeight: 874), keyboard)
        XCTAssertGreaterThan(ChatPickerMetrics.conversationSticker, 128)
        XCTAssertGreaterThan(ChatPickerMetrics.jumbo, 46)
    }

    func testKaptanFramesRoundTripThroughProfileAndSharedAvatar() throws {
        XCTAssertEqual(SparkFrameStyle.styles(for: .kaptan).count, 4)
        for frame in SparkFrameStyle.styles(for: .kaptan) {
            var profile = ProfileState()
            profile.avatarPreset = .kaptan
            profile.kaptanFrameStyle = frame.rawValue
            let data = try JSONEncoder().encode(profile)
            let decoded = try JSONDecoder().decode(ProfileState.self, from: data)
            XCTAssertEqual(decoded.avatarPreset, .kaptan)
            XCTAssertEqual(decoded.kaptanFrameStyle, frame.rawValue)
            XCTAssertEqual(decoded.frameStyle(for: .kaptan), frame)
            XCTAssertEqual(decoded.effectiveAvatarFrame, frame.rawValue)
            let shared = decoded.sharedProfile(photoJPEG: nil, shareAvatar: true, shareAbout: true, ownedSparkItems: [SparkStoreCatalog.kaptanAvatarItemID])
            XCTAssertEqual(shared.avatarStyle, AvatarPreset.kaptan.rawValue)
            XCTAssertEqual(shared.avatarFrame, frame.rawValue)
            XCTAssertEqual(SparkFrameStyle.resolved(shared.avatarFrame, for: .kaptan), frame)
        }
        XCTAssertEqual(SparkFrameStyle.resolved("kaptan_hands", for: .kaptan), .kaptanPaperGoldYeni)
        XCTAssertEqual(SparkFrameStyle.resolved("kaptan_tide", for: .kaptan), .kaptanPaperGoldYeni)
        XCTAssertEqual(SparkFrameStyle.resolved("kaptan_origami", for: .kaptan), .kaptanPaperGoldYeni)
    }

    @MainActor
    func testOwnedKaptanFrameSelectionPersistsAndLockMatchesOtherPacks() {
        let model = AppModel()
        model.disableVaultWritesForUnitTests()
        model.ownedSparkItems = []
        model.profile.avatarPreset = .classicOne
        model.profile.kaptanFrameStyle = SparkFrameStyle.kaptanPaperGoldYeni.rawValue
        model.setSparkFrameStyle(.kaptanPianoKeys, for: .kaptan)
        XCTAssertEqual(model.profile.kaptanFrameStyle, SparkFrameStyle.kaptanPaperGoldYeni.rawValue)
        XCTAssertTrue(model.showSpark)

        model.showSpark = false
        model.ownedSparkItems = [SparkStoreCatalog.kaptanAvatarItemID]
        model.profile.avatarPreset = .kaptan
        for frame in SparkFrameStyle.styles(for: .kaptan) {
            model.setSparkFrameStyle(frame, for: .kaptan)
            XCTAssertEqual(model.profile.frameStyle(for: .kaptan), frame)
            XCTAssertEqual(model.profile.effectiveAvatarFrame, frame.rawValue)
            XCTAssertFalse(model.showSpark)
        }

        model.ownedSparkItems = [SparkStoreCatalog.lopAvatarItemID]
        model.setSparkFrameStyle(.dumanSmoke, for: .lop)
        XCTAssertEqual(model.profile.frameStyle(for: .lop), .dumanSmoke)
        XCTAssertEqual(SparkFrameStyle.dumanSmoke.title, "Mor Akıntı")
        model.setSparkFrameStyle(.lopNight, for: .lop)
        XCTAssertEqual(model.profile.frameStyle(for: .lop), .dumanSmoke)
        let lockedKaptanFrame = model.profile.kaptanFrameStyle
        model.setSparkFrameStyle(.kaptanMaestro, for: .kaptan)
        XCTAssertEqual(model.profile.kaptanFrameStyle, lockedKaptanFrame)
        XCTAssertTrue(model.showSpark)
        model.showSpark = false
        model.ownedSparkItems = [SparkStoreCatalog.dumanAvatarItemID, SparkStoreCatalog.kaptanAvatarItemID]
        model.setSparkFrameStyle(.kaptanMaestro, for: .kaptan)
        XCTAssertEqual(model.profile.kaptanFrameStyle, SparkFrameStyle.kaptanMaestroYeni.rawValue)

        model.ownedSparkItems = []
        model.profile.avatarPreset = .kaptan
        model.profile.kaptanFrameStyle = SparkFrameStyle.kaptanPianoKeys.rawValue
        model.retireWithdrawnSparkAvatar()
        XCTAssertEqual(model.profile.avatarPreset, .kaptan)
        XCTAssertEqual(model.profile.frameStyle(for: .kaptan), .kaptanPianoKeysYeni)
    }

    @MainActor
    func testEveryAvatarPoseCombinesWithEveryCoverAndKeepsItsOwnAnimation() {
        let model = AppModel()
        model.disableVaultWritesForUnitTests()
        model.ownedSparkItems = Set(SparkCharacterID.allCases.map(\.storeItemID) + [SparkStoreCatalog.sparkAvatarItemID])

        let avatars: [AvatarPreset] = [.classicOne, .spark] + SparkCharacterID.allCases.map { AvatarPreset.parse($0.avatarPresetRaw) }
        var checked = 0
        for avatar in avatars {
            let poses: [Int?] = avatar.sparkCharacter.map { character in
                SparkProfilePose.all(for: character).map(\.index)
            } ?? [nil]
            for pose in poses {
                for cover in SparkProfileCoverStyle.allCases {
                    model.profile.avatarPreset = avatar
                    if let character = avatar.sparkCharacter, let pose {
                        model.profile.ozelPoses[character.rawValue] = pose
                    }
                    model.setProfileCoverStyle(cover)
                    XCTAssertEqual(model.profile.avatarPreset, avatar, "Kapak avatarı değiştirmemeli")
                    if cover.isRetired {
                        XCTAssertNotEqual(model.activeProfileCover, cover, "Emekli kapak seçili kalmamalı")
                    } else {
                        XCTAssertEqual(model.activeProfileCover, cover, "\(avatar.rawValue) + \(cover.rawValue)")
                    }
                    if let character = avatar.sparkCharacter, let pose {
                        XCTAssertEqual(model.profile.ozelPose(for: character), pose)
                        let poseVideo = SparkProfilePose.resolved(pose, for: character)?.videoResource
                        if let poseVideo {
                            XCTAssertNotNil(SparkVideoLocator.url(for: poseVideo), poseVideo)
                        }
                    }
                    if let coverVideo = cover.videoResource {
                        XCTAssertNotNil(SparkVideoLocator.url(for: coverVideo), coverVideo)
                    }
                    // Switching cover must not keep the previous cover identity.
                    if !cover.isRetired {
                        XCTAssertEqual(model.profile.profileCoverStyle, cover.rawValue)
                    }
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 180)
        model.setProfileCoverEnabled(false)
        XCTAssertNil(model.activeProfileCover)
        model.setProfileCoverEnabled(true)
        XCTAssertNotNil(model.activeProfileCover)
    }

    @MainActor
    private func ingestGroup(model: AppModel, group: KodeGroup, messageID: String, senderID: String, senderName: String, text: String, kind: String, targetID: String? = nil, key: Curve25519.Signing.PrivateKey) throws {
        let item = SignedHistoryItem(messageID: messageID, senderID: senderID, senderName: senderName, text: text, createdAt: 1_700_000_000, replyTo: nil, kind: kind, signature: Data())
        let signedTarget = RoomHistoryAuth.bindsTarget(kind) ? targetID : nil
        let signature = try RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item, targetID: signedTarget), privateKey: key)
        let wire = GroupWireMessage(groupID: group.id, messageID: messageID, text: text, senderName: senderName, senderID: senderID, kind: kind, replyTo: nil, targetID: targetID, createdAt: 1_700_000_000, signature: signature)
        let blob = try GroupCrypto.seal(try JSONEncoder().encode(wire), groupKey: group.key)
        XCTAssertTrue(model.ingestGroupBlob(mailbox: group.mailbox, blob: blob))
    }

    @MainActor
    private func ingestAlan(model: AppModel, alan: KodeAlan, room: KodeAlanRoom, messageID: String, senderID: String, senderName: String, text: String, kind: String, key: Curve25519.Signing.PrivateKey) throws {
        let item = SignedHistoryItem(messageID: messageID, senderID: senderID, senderName: senderName, text: text, createdAt: 1_700_000_000, replyTo: nil, kind: kind, signature: Data())
        let signature = try RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item, targetID: nil), privateKey: key)
        let wire = AlanRoomWireMessage(alanID: alan.id, roomID: room.id, messageID: messageID, text: text, senderName: senderName, senderID: senderID, kind: kind, replyTo: nil, targetID: nil, createdAt: 1_700_000_000, signature: signature)
        let blob = try GroupCrypto.seal(try JSONEncoder().encode(wire), groupKey: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id))
        XCTAssertTrue(model.ingestAlanRoomBlob(mailbox: model.alanRoomMailbox(alan: alan, roomID: room.id), blob: blob))
    }
}
