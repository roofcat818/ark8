import XCTest
@testable import KODECore

final class SparkHelperTests: XCTestCase {
    func testHelperQuestAndMasaCommandsStayCountOnly() {
        let context = SparkHelperContext(
            remainingQuestTitles: ["Bir hikayedeki Açık Masa'ya zıpla"],
            claimableQuestCount: 0,
            sparkBalanceText: "4,2",
            alanlar: [SparkHelperAlanSnapshot(name: "akks", memberCount: 6, roomCount: 2, seatedCount: 3, seatMax: 8)],
            ownedAlanCount: 1
        )
        let quests = SparkHelper.reply(command: "/gorevler", voice: .klasik, context: context)
        XCTAssertTrue(quests.contains("Açık Masa"))
        let masa = SparkHelper.reply(command: "/masa-durumu", voice: .mistik, context: context)
        XCTAssertTrue(masa.contains("3/8"))
        XCTAssertFalse(masa.localizedCaseInsensitiveContains("özet"))
        XCTAssertEqual(SparkHelper.canonicalCommand("/gorev"), "/gorevler")
        XCTAssertNil(SparkHelper.canonicalCommand("/pre-ilani"))
        XCTAssertNil(SparkHelper.canonicalCommand("/pre-bul"))
    }

    func testHelperRefusesMessageAndTableSummaries() {
        let context = SparkHelperContext()
        let reply = SparkHelper.reply(command: "masa özeti ver", voice: .klasik, context: context)
        XCTAssertEqual(reply, SparkHelper.privacyLine)
        let mistik = SparkHelper.reply(command: "/mesaj özeti", voice: .mistik, context: context)
        XCTAssertTrue(mistik.contains(SparkHelper.privacyLine))
        XCTAssertTrue(SparkHelper.asksForSummary("sohbet özeti"))
    }
}
