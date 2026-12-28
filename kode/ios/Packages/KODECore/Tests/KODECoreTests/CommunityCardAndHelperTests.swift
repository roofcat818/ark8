import XCTest
@testable import KODECore

final class CommunityCardAndHelperTests: XCTestCase {
    func testLegacyCaptionDecodesWithoutCard() {
        let decoded = CommunityCardWire.decode("Bu akşam masadayız")
        XCTAssertEqual(decoded.caption, "Bu akşam masadayız")
        XCTAssertNil(decoded.card)
    }

    func testCommunityCardRoundTripKeepsVisibleCaption() {
        let card = CommunityCardPayload(
            kind: .masaJump,
            title: "akks · Canlı Masa",
            meta: "3/8 koltuk dolu",
            alanID: "alan-1",
            alanName: "akks",
            inviteCode: "abc123",
            seatCount: 3,
            seatMax: 8
        )
        let wired = CommunityCardWire.encode(caption: "Masamı açtım, tek dokunuşla gelin!", card: card)
        let decoded = CommunityCardWire.decode(wired)
        XCTAssertEqual(decoded.caption, "Masamı açtım, tek dokunuşla gelin!")
        XCTAssertEqual(decoded.card, card)
        XCTAssertFalse(decoded.caption.contains("kode-card"))
    }

    func testMalformedCardFallsBackToVisibleCaption() {
        let raw = "Selam\n⟦kode-card:v1:not-valid-base64⟧"
        let decoded = CommunityCardWire.decode(raw)
        XCTAssertEqual(decoded.caption, "Selam")
        XCTAssertNil(decoded.card)
    }

    func testUnknownCardVersionIsIgnored() {
        var card = CommunityCardPayload(kind: .alanInvite, title: "Atölye", meta: "12 üye")
        card.v = 9
        let wired = CommunityCardWire.encode(caption: "Davet", card: card)
        XCTAssertNil(CommunityCardWire.card(from: wired))
        XCTAssertEqual(CommunityCardWire.visibleCaption(wired), "Davet")
    }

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
        XCTAssertEqual(SparkHelper.canonicalCommand("/pre-bul"), "/pre-ilani")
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
