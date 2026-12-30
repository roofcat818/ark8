import XCTest
@testable import KODECore

final class AlanKodiTests: XCTestCase {
    func testAlanCommandsStaySeparateFromChatKodi() {
        XCTAssertEqual(AlanKodi.parse("/yardim"), .help)
        XCTAssertEqual(AlanKodi.parse("/hosgeldin"), .welcomeShow)
        XCTAssertEqual(AlanKodi.parse("/hosgeldin Hoş geldin {ad}"), .welcomeSet("Hoş geldin {ad}"))
        XCTAssertEqual(AlanKodi.parse("/duyuru Toplantı 20:00"), .announce("Toplantı 20:00"))
        XCTAssertEqual(AlanKodi.parse("/at Ayşe"), .kick("Ayşe"))
        XCTAssertEqual(AlanKodi.parse("/gorevler"), .unknown)
        XCTAssertNil(SparkHelper.canonicalCommand("/uyeler"))
        XCTAssertNil(SparkHelper.canonicalCommand("/sustur"))
    }

    func testIntroCardNamesTheAlanOncePerJoin() {
        XCTAssertEqual(AlanKodi.introMessageID(alanID: "alan-1", join: 2), "kodi-intro:alan-1:2")
        XCTAssertTrue(AlanKodi.introCardText(alanName: "Kod Ekibi").contains("Kod Ekibi"))
        XCTAssertTrue(AlanKodi.introCardText(alanName: "Kod Ekibi").contains("/yardim"))
    }

    func testWelcomeMentionsTheNewcomer() {
        XCTAssertEqual(AlanKodi.renderWelcome("", name: "Ece"), "Hoş geldin @Ece!")
        XCTAssertEqual(AlanKodi.renderWelcome("Selam {ad}", name: "Ece"), "Selam @Ece")
        XCTAssertEqual(AlanKodi.sanitizedWelcome("  Hoş geldin {ad}  "), "Hoş geldin {ad}")
        XCTAssertNil(AlanKodi.sanitizedWelcome(""))
    }

    func testRegistryAndRemovalStayClosed() {
        XCTAssertFalse(AlanKodi.removalEnabled)
        XCTAssertEqual(AlanKodi.registry.map(\.names.first), ["yardim", "hosgeldin", "uyeler", "cevrimici", "davet", "duyuru", "at", "sustur", "uyar", "yasakla", "yasak-kaldir", "yasaklar", "anket", "sakla", "saklananlar", "sil", "cekilis", "cekilis-bitir", "etkinlik", "seviye", "siralama", "kurallar", "yanit", "yanitlar", "yanit-sil", "filtre"])
        XCTAssertEqual(AlanKodi.parse("/uyar Ece"), .warn("Ece"))
        XCTAssertEqual(AlanKodi.parse("/anket Renk | mavi | yeşil"), .poll("Renk | mavi | yeşil"))
        XCTAssertEqual(AlanKodi.splitMute("Ayşe 10dk").seconds, 600)
        XCTAssertEqual(AlanKodi.pollParts("Renk | mavi | yeşil")?.options, ["mavi", "yeşil"])
        XCTAssertEqual(AlanKodi.parse("/cekilis kitap"), .giveaway("kitap"))
        XCTAssertEqual(AlanKodi.activityLevel(count: 8), 2)
        XCTAssertTrue(AlanKodi.looksLikeSpam("aaaaaaaabbbbbbbb", recent: []))
        XCTAssertEqual(AlanKodi.matchedAutoReply("selam kodi", replies: [("kodi", "buradayım")]), "buradayım")
        XCTAssertTrue(AlanKodi.containsBannedWord("bu yasak", words: ["yasak"]))
        XCTAssertEqual(AlanKodi.parse("hosgeldin"), .welcomeShow)
        XCTAssertFalse(AlanKodi.helpText(isAdmin: false).contains("/duyuru"))
        XCTAssertFalse(AlanKodi.helpText(isAdmin: false).contains("/davet"))
        XCTAssertTrue(AlanKodi.helpText(isAdmin: true).contains("/davet"))
        XCTAssertTrue(AlanKodi.helpText(access: .moderator).contains("/duyuru"))
        XCTAssertFalse(AlanKodi.helpText(access: .moderator).contains("/davet"))
        XCTAssertEqual(AlanKodi.parse("/kurallar"), .rules(""))
        XCTAssertEqual(AlanKodi.parse("/kurallar Nazik ol"), .rules("Nazik ol"))
    }

    func testMemberSeesOnlyHarmlessCommands() {
        let member = AlanKodi.suggestions(draft: "/", access: .member).map(\.names.first)
        XCTAssertTrue(member.contains("yardim"))
        XCTAssertTrue(member.contains("kurallar"))
        XCTAssertTrue(member.contains("seviye"))
        XCTAssertTrue(member.contains("siralama"))
        XCTAssertFalse(member.contains("at"))
        XCTAssertFalse(member.contains("sustur"))
        XCTAssertFalse(member.contains("uyar"))
        XCTAssertFalse(member.contains("yasakla"))
        XCTAssertFalse(member.contains("filtre"))
        XCTAssertFalse(member.contains("davet"))
        let filtered = AlanKodi.suggestions(draft: "/ya", access: .member).compactMap(\.names.first)
        XCTAssertEqual(filtered, ["yardim"])
        XCTAssertEqual(AlanKodi.suggestions(draft: "/at", access: .moderator).map(\.names.first), ["at"])
        XCTAssertTrue(AlanKodi.allowed(AlanKodi.registry.first { $0.names[0] == "at" }!, access: .moderator))
        XCTAssertFalse(AlanKodi.allowed(AlanKodi.registry.first { $0.names[0] == "at" }!, access: .member))
        XCTAssertTrue(AlanKodi.isPublic(.announce("x")))
        XCTAssertFalse(AlanKodi.isPublic(.invite))
        XCTAssertFalse(AlanKodi.isPublic(.help))
        XCTAssertEqual(AlanKodi.unknownHint, "Bu komutu bilmiyorum. /yardim yaz.")
    }

    func testKodiCardRequiresStaffOrLocalWelcome() {
        XCTAssertTrue(AlanKodi.showsCard(localOnly: true, claimedKodi: true, senderIsStaff: false))
        XCTAssertFalse(AlanKodi.showsCard(localOnly: false, claimedKodi: true, senderIsStaff: false))
        XCTAssertTrue(AlanKodi.showsCard(localOnly: false, claimedKodi: true, senderIsStaff: true))
        XCTAssertFalse(AlanKodi.showsCard(localOnly: false, claimedKodi: false, senderIsStaff: true))
        XCTAssertTrue(AlanKodi.claimsKodi(kind: "text", senderID: AlanKodi.memberID, claimedKodi: false))
    }

    func testWelcomeUsesNameAndAdminTextWins() {
        XCTAssertEqual(AlanKodi.welcomeTitle(name: "Selin"), "Hoş geldin @Selin!")
        XCTAssertTrue(AlanKodi.welcomeSubtitle(alanName: "Kıyı Alanı", custom: "", name: "Selin").contains("Selin") || AlanKodi.welcomeSubtitle(alanName: "Kıyı Alanı", custom: "", name: "Selin").contains("Kıyı Alanı"))
        XCTAssertEqual(AlanKodi.welcomeSubtitle(alanName: "Kıyı Alanı", custom: "Selam {ad}", name: "Selin"), "Selam @Selin")
        XCTAssertEqual(AlanKodi.dativeSuffix("Kıyı Alanı"), "'na")
        XCTAssertEqual(AlanKodi.dativeSuffix("Kod Ekibi"), "'ne")
    }
}
