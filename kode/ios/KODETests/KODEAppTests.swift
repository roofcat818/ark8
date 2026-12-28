import XCTest
import UIKit
@testable import KODE
import KODECore

final class KODEAppTests: XCTestCase {
    func testDefaultThemeIsGraphiteAndCrimson() {
        let settings = KODESettings()
        XCTAssertEqual(settings.theme, .graphite)
        XCTAssertEqual(settings.accentHex, "2DD4BF")
        XCTAssertEqual(AccentChoice.crimson.rawValue, "C81E32")
        XCTAssertEqual(AccentChoice.crimson.pressedHex, "A81628")
        XCTAssertEqual(AppThemeKind.allCases.count, 4)
        XCTAssertEqual(AccentChoice.allCases.count, 5)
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
        XCTAssertEqual(PresenceStatus.online.semanticHex, "2DD4BF")
        XCTAssertEqual(PresenceStatus.away.semanticHex, "F59E0B")
        XCTAssertEqual(PresenceStatus.dnd.semanticHex, "EF4444")
        XCTAssertEqual(PresenceStatus.invisible.semanticHex, "71717A")
        XCTAssertEqual(PresenceStatus.offline.semanticHex, "71717A")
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

    func testAccentPaletteAvoidsMessengerGreensAndBlues() {
        let forbidden = ["25D366", "128C7E", "34B7F1", "2AABEE", "3A76F0", "2090EA"]
        for accent in AccentChoice.allCases {
            XCTAssertFalse(forbidden.contains(accent.rawValue))
        }
        XCTAssertTrue(AccentChoice.allCases.map(\.rawValue).contains("E5A03B"))
        XCTAssertTrue(AccentChoice.allCases.map(\.rawValue).contains("D4D8E0"))
        XCTAssertTrue(AccentChoice.allCases.map(\.rawValue).contains("9B72F2"))
        XCTAssertTrue(AccentChoice.allCases.map(\.rawValue).contains("D4B483"))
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
