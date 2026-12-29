import XCTest
@testable import KODECore

final class AlanRoomRulesTests: XCTestCase {
    func testDeleteRules() {
        let chat = ["genel", "iki"]
        let all = ["genel", "ses", "iki"]
        XCTAssertTrue(AlanRoomRules.canDelete(roomID: "iki", chatRoomIDs: chat, allRoomIDs: all, isAdmin: true))
        XCTAssertFalse(AlanRoomRules.canDelete(roomID: "genel", chatRoomIDs: chat, allRoomIDs: all, isAdmin: true))
        XCTAssertFalse(AlanRoomRules.canDelete(roomID: "iki", chatRoomIDs: chat, allRoomIDs: all, isAdmin: false))
        XCTAssertFalse(AlanRoomRules.canDelete(roomID: "ses", chatRoomIDs: [], allRoomIDs: ["ses"], isAdmin: true))
    }

    func testTombstones() {
        XCTAssertEqual(AlanRoomRules.mergeTombstones(["a", "b"], ["b", "c"]), ["a", "b", "c"])
        XCTAssertEqual(AlanRoomRules.surviving(["a", "b"], deleted: ["b"]), ["a"])
        XCTAssertEqual(AlanRoomRules.surviving(["a"], deleted: ["a"]), ["a"])
    }
}
