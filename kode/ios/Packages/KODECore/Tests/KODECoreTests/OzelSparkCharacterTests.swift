import XCTest
@testable import KODECore

final class OzelSparkCharacterTests: XCTestCase {
    func testOzelTierAndPrices() {
        XCTAssertEqual(SparkCharacterID.ozelCases, [.lop, .minder, .sakal])
        XCTAssertEqual(SparkCharacterID.lop.displayName, "Dilbaz Löp")
        XCTAssertEqual(SparkCharacterID.minder.displayName, "Minder Bey")
        XCTAssertEqual(SparkCharacterID.sakal.displayName, "Keyifçi Sakal")
        for ch in SparkCharacterID.ozelCases {
            XCTAssertTrue(ch.isOzel)
            XCTAssertFalse(ch.isRare)
            XCTAssertEqual(ch.rarityLabel, "ÖZEL")
            XCTAssertEqual(ch.finalPrice, 75)
            XCTAssertEqual(ch.price, 3)
            XCTAssertEqual(SparkStoreCatalog.requiredItemID(forAvatarPreset: ch.rawValue), ch.storeItemID)
            XCTAssertEqual(SparkCharacterID.from(itemID: ch.storeItemID), ch)
            XCTAssertEqual(SparkFrameStyle.styles(for: ch).count, 3)
            XCTAssertEqual(ch.defaultFrameStyle.character, ch)
            XCTAssertEqual(ch.defaultInviteCardStyle.ownerCharacter, ch)
            XCTAssertEqual(ch.defaultProfileCoverStyle.character, ch)
            XCTAssertEqual(ch.defaultCallWallpaperStyle.character, ch)
            XCTAssertEqual(SparkSticker.all(for: ch).count, 10)
            let cards = SparkInviteCardStyle.styles(for: ch).filter(\.isPremium)
            XCTAssertEqual(cards.count, 3)
            XCTAssertTrue(cards.allSatisfy { $0.ozelBackgroundAsset != nil })
        }
        XCTAssertEqual(SparkCharacterID.sakal.defaultProfileCoverStyle.title, "Mandalina Bahçesi")
    }

    func testOzelPoses() {
        for ch in SparkCharacterID.ozelCases {
            let poses = OzelSparkPose.all(for: ch)
            XCTAssertEqual(poses.map(\.index), [0, 1, 2])
            XCTAssertEqual(Set(poses.map(\.avatarAsset)).count, 3)
            XCTAssertEqual(OzelSparkPose.resolved(2, for: ch)?.index, 2)
            XCTAssertEqual(OzelSparkPose.resolved(9, for: ch)?.index, 0)
            XCTAssertEqual(OzelSparkPose.resolved(nil, for: ch)?.index, 0)
        }
        XCTAssertEqual(OzelSparkPose.all(for: .sakal).map(\.title), ["Sakal Örgüsü", "Sandalye Keyfi", "Serinlik"])
        XCTAssertNil(OzelSparkPose.resolved(0, for: .kaptan))
    }

    func testSharedProfilePoseRoundTrip() throws {
        var shared = SharedProfile(displayName: "A", avatarStyle: "lop", avatarFrame: SparkFrameStyle.lopBubble.rawValue)
        shared.avatarPose = 2
        let decoded = try JSONDecoder().decode(SharedProfile.self, from: JSONEncoder().encode(shared))
        XCTAssertEqual(decoded.avatarPose, 2)
        let legacy = try JSONDecoder().decode(SharedProfile.self, from: JSONEncoder().encode(SharedProfile(displayName: "B")))
        XCTAssertNil(legacy.avatarPose)
    }
}
