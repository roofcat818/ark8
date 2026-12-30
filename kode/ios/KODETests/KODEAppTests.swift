import XCTest
import SwiftUI
import UIKit
@testable import KODE
import KODECore

final class KODEAppTests: XCTestCase {
    func testDefaultThemeIsGraphiteAndCrimson() {
        let settings = KODESettings()
        XCTAssertEqual(settings.theme, .graphite)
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
        XCTAssertEqual(L10n.t("settings.destroy", language: .tr), "Hesabı İmha Et")
        XCTAssertEqual(L10n.t("settings.destroy", language: .en), "Destroy Account")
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
        XCTAssertTrue(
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
            character: .minder,
            cardStyle: .minderCushion,
            frameStyle: .minderLips,
            note: "Hikâye daveti",
            tileAsset: nil
        )
        let jpeg = KozStoryInviteRenderer.jpeg(card: card, model: model)
        XCTAssertNotNil(jpeg)
        XCTAssertGreaterThan(jpeg?.count ?? 0, 8_000)
        XCTAssertEqual(jpeg?.prefix(2), Data([0xFF, 0xD8]))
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
    func testAlanCoverSavePlanLeavesUntouchedCoverAlone() {
        XCTAssertEqual(AlanCoverEdit.unchanged, .unchanged)
        XCTAssertNotEqual(AlanCoverEdit.remove, .unchanged)
        let source = Data([0xFF, 0xD8, 0xFF])
        XCTAssertEqual(AlanCoverEdit.replace(source), .replace(source))
        let first = AppModel.freshAlanCoverObjectID()
        let second = AppModel.freshAlanCoverObjectID()
        XCTAssertEqual(first.count, 48)
        XCTAssertNotEqual(first, second)
        XCTAssertFalse(first.contains("-"))
    }

    @MainActor
    func testRenderInviteFramesAndAlanCovers() {
        let model = AppModel()
        let styles: [SparkInviteCardStyle] = [.mistikPrism, .dumanEmber, .peraRibbon, .kaptanOrigami, .lopLagoon, .minderCushion, .sakalGrove]
        let covers = ["MistikAlanCover", "DumanAlanCover", "PeraAlanCover", "KaptanAlanCover", "LopAlanCover", "MinderAlanCover", "SakalAlanCover"]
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
            XCTAssertEqual(image.size.width / image.size.height, 2, accuracy: 0.02)
            try? data.write(to: dir.appendingPathComponent("\(cover).jpg"))
        }
    }

    func testDuressDecision() {
        let salt = PINHasher.randomSalt()
        let hash = PINHasher.hash(pin: "1357", salt: salt)
        XCTAssertEqual(
            DuressPIN.evaluate(
                entered: "1357",
                unlockHash: hash,
                unlockSalt: salt,
                duressHash: nil,
                duressSalt: nil
            ),
            .unlock
        )
    }
}
