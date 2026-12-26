import XCTest
@testable import KODE
import KODECore

final class KODEAppTests: XCTestCase {
    func testDefaultThemeIsGraphiteAndCrimson() {
        let settings = KODESettings()
        XCTAssertEqual(settings.theme, .graphite)
        XCTAssertEqual(settings.accentHex, "C81E32")
        XCTAssertEqual(AccentChoice.crimson.rawValue, "C81E32")
        XCTAssertEqual(AccentChoice.crimson.pressedHex, "A81628")
        XCTAssertEqual(AppThemeKind.allCases.count, 4)
        XCTAssertEqual(AccentChoice.allCases.count, 5)
        XCTAssertEqual(settings.language, "system")
        XCTAssertEqual(settings.alternateIcon, "AppIcon")
        XCTAssertEqual(settings.relayURL, "https://kode-relay.apps.grok.bot")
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
        XCTAssertEqual(PresenceStatus.available.pillLabel, "Müsait")
        XCTAssertEqual(PresenceStatus.switcherCases.map(\.pillLabel), ["Çevrimiçi", "Müsait", "Meşgul", "Görünmez"])
        XCTAssertEqual(PresenceStatus.available.englishLabel, "Available")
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
        XCTAssertTrue(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .afterListenThenReply,
                isInbound: true,
                listened: true,
                userStartedReply: true
            )
        )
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
