import XCTest
@testable import KODECore

final class QuestProgressionTests: XCTestCase {
    func testProfileLevelProgression() {
        let l1 = ProfileLevelCalculator.computeLevel(totalXP: 0)
        XCTAssertEqual(l1.level, 1)
        XCTAssertEqual(l1.currentLevelXP, 0)
        XCTAssertEqual(l1.nextLevelXP, 150)

        let l2 = ProfileLevelCalculator.computeLevel(totalXP: 150)
        XCTAssertEqual(l2.level, 2)
        XCTAssertEqual(l2.currentLevelXP, 0)
        XCTAssertEqual(l2.nextLevelXP, 250)

        let l3 = ProfileLevelCalculator.computeLevel(totalXP: 400)
        XCTAssertEqual(l3.level, 3)
        XCTAssertEqual(l3.currentLevelXP, 0)
        XCTAssertEqual(l3.nextLevelXP, 350)
    }

    func testRecurringTargetsEscalateContinuously() {
        XCTAssertEqual(QuestIdentifiers.recurringTarget(questID: QuestIdentifiers.recurringInvites, tier: 1), 1)
        XCTAssertEqual(QuestIdentifiers.recurringTarget(questID: QuestIdentifiers.recurringInvites, tier: 2), 3)
        XCTAssertEqual(QuestIdentifiers.recurringTarget(questID: QuestIdentifiers.recurringInvites, tier: 10), 150)
        XCTAssertEqual(QuestIdentifiers.recurringTarget(questID: QuestIdentifiers.recurringAlanLive, tier: 1), 15)
        XCTAssertEqual(QuestIdentifiers.recurringTarget(questID: QuestIdentifiers.recurringVoiceCall, tier: 1), 10)
    }

    func testEverySparkCharacterHasEquivalentUniqueUpgrades() {
        var seenIDs = Set<String>()
        var seenTitles = Set<String>()
        var seenDetails = Set<String>()

        for character in SparkCharacterID.allCases {
            let list = SparkCharacterUpgrade.upgrades(for: character)
            XCTAssertEqual(list.count, 3, "Every character must have 3 upgrades")
            XCTAssertEqual(list.map(\.requiredLevel), [2, 4, 6])
            XCTAssertEqual(list.map(\.kind), [.accessory, .movement, .accessory])
            for upgrade in list {
                XCTAssertTrue(seenIDs.insert(upgrade.id).inserted, "Duplicate upgrade ID: \(upgrade.id)")
                XCTAssertTrue(seenTitles.insert(upgrade.title).inserted, "Duplicate upgrade title: \(upgrade.title)")
                XCTAssertTrue(seenDetails.insert(upgrade.detail).inserted, "Duplicate upgrade detail: \(upgrade.detail)")
            }
        }
    }

    func testSparkHistoryFormatting() {
        let earned = SparkHistoryEntry(id: "1", kind: "quest_reward", direction: "earned", amount: 1, amountFifths: 5, label: "Görev", detail: "İlk Alan", at: 1000)
        XCTAssertEqual(earned.formattedDelta, "+1")
        let spent = SparkHistoryEntry(id: "2", kind: "store_purchase", direction: "spent", amount: 1, amountFifths: 5, label: "Mıstık", detail: "Mağaza", at: 1000)
        XCTAssertEqual(spent.formattedDelta, "-1")
        let world = SparkHistoryEntry(id: "3", kind: "world_spark", direction: "earned", amount: 0, amountFifths: 1, label: "World", detail: "World", at: 1000)
        XCTAssertEqual(world.formattedDelta, "+0,2")
        let unlock = SparkHistoryEntry(id: "4", kind: "quest_unlock", direction: "earned", amount: 0, amountFifths: 0, label: "Klasik", detail: "Davet", at: 1000)
        XCTAssertEqual(unlock.formattedDelta, "Açıldı")
    }
}
