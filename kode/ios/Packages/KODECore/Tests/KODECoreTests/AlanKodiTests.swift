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

    func testWelcomeMentionsTheNewcomer() {
        XCTAssertEqual(AlanKodi.renderWelcome("", name: "Ece"), "Hoş geldin @Ece!")
        XCTAssertEqual(AlanKodi.renderWelcome("Selam {ad}", name: "Ece"), "Selam @Ece")
        XCTAssertEqual(AlanKodi.sanitizedWelcome("  Hoş geldin {ad}  "), "Hoş geldin {ad}")
        XCTAssertNil(AlanKodi.sanitizedWelcome(""))
    }

    func testRegistryAndRemovalStayClosed() {
        XCTAssertFalse(AlanKodi.removalEnabled)
        XCTAssertEqual(AlanKodi.registry.map(\.names.first), ["yardim", "hosgeldin", "uyeler", "cevrimici", "davet", "duyuru", "at", "sustur"])
        XCTAssertEqual(AlanKodi.parse("hosgeldin"), .welcomeShow)
        XCTAssertTrue(AlanKodi.helpText(isAdmin: false).contains("/duyuru"))
        XCTAssertFalse(AlanKodi.helpText(isAdmin: false).contains("/davet"))
        XCTAssertTrue(AlanKodi.helpText(isAdmin: true).contains("/davet"))
    }
}
