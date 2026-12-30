import XCTest
@testable import KODECore

final class OzelSparkCharacterTests: XCTestCase {
    func testOzelTierAndPrices() {
        XCTAssertEqual(SparkCharacterID.ozelCases, [.lop, .minder, .sakal])
        XCTAssertEqual(SparkCharacterID.lop.displayName, "Dilbaz Löp")
        XCTAssertEqual(SparkCharacterID.minder.displayName, "Çorapzade")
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
            XCTAssertEqual(ch.defaultProfileCoverStyle.character, ch)
            XCTAssertEqual(SparkSticker.all(for: ch).count, 10)
            XCTAssertEqual(SparkProfilePose.all(for: ch).count, 2)
            XCTAssertEqual(SparkProfileCoverStyle.covers(for: ch).count, 1)
            XCTAssertEqual(SparkPackArt.missingCoverCount(for: ch), 1)
        }
        XCTAssertEqual(SparkCharacterID.sakal.defaultProfileCoverStyle.title, "Mandalina Bahçesi")
    }

    func testOzelPoses() {
        for ch in SparkCharacterID.ozelCases {
            let poses = SparkProfilePose.all(for: ch)
            XCTAssertEqual(poses.map(\.index), [0, 1])
            XCTAssertEqual(Set(poses.map(\.avatarAsset)).count, 2)
            XCTAssertEqual(SparkProfilePose.resolved(1, for: ch)?.index, 1)
            XCTAssertEqual(SparkProfilePose.resolved(9, for: ch)?.index, 0)
            XCTAssertEqual(SparkProfilePose.resolved(nil, for: ch)?.index, 0)
            XCTAssertTrue(poses.allSatisfy(\.isTemporary))
        }
        XCTAssertEqual(SparkProfilePose.all(for: .sakal).map(\.title), ["Sakal Örgüsü", "Serinlik"])
        XCTAssertEqual(SparkProfilePose.all(for: .kaptan).map(\.title), ["Kayık", "Piyano"])
        XCTAssertTrue(SparkProfilePose.all(for: .kaptan).allSatisfy { !$0.isTemporary })
    }

    func testSharedProfilePoseRoundTrip() throws {
        var shared = SharedProfile(displayName: "A", avatarStyle: "lop", avatarFrame: SparkFrameStyle.lopBubble.rawValue)
        shared.avatarPose = 1
        let decoded = try JSONDecoder().decode(SharedProfile.self, from: JSONEncoder().encode(shared))
        XCTAssertEqual(decoded.avatarPose, 1)
        let legacy = try JSONDecoder().decode(SharedProfile.self, from: JSONEncoder().encode(SharedProfile(displayName: "B")))
        XCTAssertNil(legacy.avatarPose)
    }
}
