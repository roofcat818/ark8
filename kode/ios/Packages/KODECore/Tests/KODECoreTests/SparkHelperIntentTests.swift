import XCTest
@testable import KODECore

final class SparkHelperIntentTests: XCTestCase {
    func testFreeFormTurkish() {
        XCTAssertEqual(SparkHelperIntent.resolve("görevlerim ne durumda")?.command, "/gorevler")
        XCTAssertEqual(SparkHelperIntent.resolve("GÖREVLER")?.command, "/gorevler")
        XCTAssertEqual(SparkHelperIntent.resolve("kim çevrimiçi")?.command, "/kim-cevrimici")
        XCTAssertEqual(SparkHelperIntent.resolve("KİM ÇEVRİMİÇİ?")?.command, "/kim-cevrimici")
        XCTAssertEqual(SparkHelperIntent.resolve("masada kim var")?.command, "/masa-durumu")
        XCTAssertEqual(SparkHelperIntent.resolve("mağazada ne alabilirim")?.command, "/magaza")
        XCTAssertEqual(SparkHelperIntent.resolve("yeni hikâyeler var mı")?.command, "/hikaye")
        XCTAssertEqual(SparkHelperIntent.resolve("durumumu değiştir")?.command, "/durum")
        XCTAssertEqual(SparkHelperIntent.resolve("arkadaşımı davet etmek istiyorum")?.command, "/alan-davet")
        XCTAssertEqual(SparkHelperIntent.resolve("oda aç")?.command, "/oda-ac")
        XCTAssertEqual(SparkHelperIntent.resolve("birini yönetici yapmak istiyorum")?.command, "/yonetici-yap")
        XCTAssertNil(SparkHelperIntent.resolve("pre ilanı ver"))
        XCTAssertNil(SparkHelperIntent.resolve("/pre-ilani"))
        XCTAssertEqual(SparkHelperIntent.resolve("spark nasıl kazanılır")?.command, "/spark-ipucu")
        XCTAssertNil(SparkHelperIntent.resolve("hava çok güzel"))
    }

    func testSlashArgumentsAndUnknownSlash() {
        XCTAssertEqual(SparkHelperIntent.resolve("/durum Maçtayım"), SparkHelperRequest(command: "/durum", argument: "Maçtayım"))
        XCTAssertEqual(SparkHelperIntent.resolve("/arkadasekle nubuntu"), SparkHelperRequest(command: "/arkadasekle", argument: "nubuntu"))
        XCTAssertEqual(SparkHelperIntent.resolve("arkadaş ekle")?.command, "/arkadasekle")
        XCTAssertEqual(SparkHelperIntent.resolve("/görevler")?.command, "/gorevler")
        XCTAssertNil(SparkHelperIntent.resolve("/bilinmeyen"))
        XCTAssertNil(SparkHelperIntent.resolve("sohbet özeti"))
    }

    func testSuggestions() {
        XCTAssertTrue(SparkHelperIntent.suggestions(for: "gorev", includeAdmin: true).isEmpty)
        XCTAssertEqual(SparkHelperIntent.suggestions(for: "/gör", includeAdmin: false).map(\.cmd), ["/gorevler"])
        XCTAssertFalse(SparkHelperIntent.suggestions(for: "/", includeAdmin: false).contains { $0.cmd == "/oda-ac" })
        XCTAssertTrue(SparkHelperIntent.suggestions(for: "/", includeAdmin: true).contains { $0.cmd == "/oda-ac" })
    }

    func testFallbackListsCommands() {
        let reply = SparkHelper.reply(command: "hava çok güzel", voice: .klasik, context: SparkHelperContext())
        for item in SparkHelper.commands {
            XCTAssertTrue(reply.contains(item.cmd))
        }
    }

    func testMasaReplyCoversEveryAlan() {
        let context = SparkHelperContext(alanlar: [
            SparkHelperAlanSnapshot(name: "Boş", memberCount: 2, roomCount: 1, seatedCount: 0),
            SparkHelperAlanSnapshot(name: "Dolu", memberCount: 4, roomCount: 2, seatedCount: 2),
            SparkHelperAlanSnapshot(name: "Kalabalık", memberCount: 9, roomCount: 3, seatedCount: 5),
        ])
        let reply = SparkHelper.reply(command: "/masa-durumu", voice: .klasik, context: context)
        XCTAssertFalse(reply.contains("Boş"))
        XCTAssertTrue(reply.contains("Dolu · 2/8"))
        XCTAssertTrue(reply.contains("Kalabalık · 5/8"))
    }

    func testQuestRanking() {
        func quest(_ id: String, _ progress: Int, _ target: Int, claimable: Bool = false, claimed: Bool = false) -> QuestItem {
            QuestItem(id: id, kind: .starter, title: id, subtitle: "", unit: .count, tier: 1,
                      progress: progress, target: target, claimable: claimable, claimed: claimed,
                      rewardXP: 10, rewardSparks: 1)
        }
        let board = SparkHelperQuests.board([
            quest("far", 1, 10),
            quest("near", 4, 5),
            quest("ready", 3, 3, claimable: true),
            quest("done", 2, 2, claimed: true),
            quest("mid", 1, 2),
        ])
        XCTAssertEqual(board.claimable.map(\.id), ["ready"])
        XCTAssertEqual(board.closest?.id, "near")
        XCTAssertEqual(board.others.map(\.id), ["mid", "far"])
    }

    func testStoreSummary() {
        let items = [
            SparkHelperStoreItem(id: "a", title: "Klasik", price: 5),
            SparkHelperStoreItem(id: "b", title: "Kaptan Tuş", price: 20),
            SparkHelperStoreItem(id: "c", title: "Mavi Yankı", price: 30),
        ]
        let balance = 6 * SparkPoints.fifthsPerPoint + 2
        let auto = SparkHelperStore.summary(items: items, balanceFifths: balance, wishlist: [])
        XCTAssertEqual(auto.affordable.map(\.id), ["a"])
        XCTAssertEqual(auto.target?.id, "b")
        XCTAssertEqual(auto.missingFifths, 20 * SparkPoints.fifthsPerPoint - balance)

        let wished = SparkHelperStore.summary(items: items, balanceFifths: balance, wishlist: ["c"])
        XCTAssertEqual(wished.target?.id, "c")

        let named = SparkHelperStore.summary(items: items, balanceFifths: balance, wishlist: ["c"], targetQuery: "kaptan")
        XCTAssertEqual(named.target?.id, "b")
    }
}
