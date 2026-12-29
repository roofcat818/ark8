import XCTest
@testable import KODECore

final class ProfileFaceTests: XCTestCase {
    func testFaceResolution() {
        XCTAssertEqual(ProfileFace.resolved(preset: "classic_1", choice: "avatar"), .photo)
        XCTAssertEqual(ProfileFace.resolved(preset: "anonim", choice: nil), .photo)
        XCTAssertEqual(ProfileFace.resolved(preset: "sakal", choice: nil), .avatar)
        XCTAssertEqual(ProfileFace.resolved(preset: "sakal", choice: "photo"), .photo)
        XCTAssertFalse(ProfileFace.canFlip(preset: "classic_1"))
        XCTAssertTrue(ProfileFace.canFlip(preset: "lop"))
    }

    func testDefaultPhotoIsStable() {
        XCTAssertEqual(DefaultProfilePhoto.hex(for: "ABC"), DefaultProfilePhoto.hex(for: "abc"))
        XCTAssertTrue(DefaultProfilePhoto.palette.contains(DefaultProfilePhoto.hex(for: "user-1")))
    }

    func testDeliveryNeverRegresses() {
        XCTAssertEqual(DeliveryStatusRules.next(current: "delivered", proposed: "failed"), "delivered")
        XCTAssertEqual(DeliveryStatusRules.next(current: "read", proposed: "sent"), "read")
        XCTAssertEqual(DeliveryStatusRules.next(current: "sending", proposed: "failed"), "failed")
        XCTAssertEqual(DeliveryStatusRules.next(current: "failed", proposed: "sending"), "sending")
    }

    func testStoryHotspot() {
        let id = StoryInviteHotspot(x: 0.5, y: 0.75).tagged(String(repeating: "a", count: 32))
        XCTAssertEqual(StoryInviteHotspot.parse(storyID: id), StoryInviteHotspot(x: 0.5, y: 0.75))
        XCTAssertNil(StoryInviteHotspot.parse(storyID: String(repeating: "a", count: 32)))
    }

    func testLevelTier() {
        XCTAssertEqual(LevelBadgeTier.tier(for: 1), .ember)
        XCTAssertEqual(LevelBadgeTier.tier(for: 4), .bronze)
        XCTAssertEqual(LevelBadgeTier.tier(for: 20), .legend)
    }
}
