import XCTest
import Crypto
@testable import KODECore

final class ChatHistoryCryptoTests: XCTestCase {
    func testDirectConversationIDIsOrderIndependent() {
        let a = String(repeating: "a", count: 64)
        let b = String(repeating: "b", count: 64)
        XCTAssertEqual(ChatHistoryID.direct(a, b), ChatHistoryID.direct(b, a))
        XCTAssertEqual(ChatHistoryID.direct(b, a), "d:\(a)_\(b)")
        XCTAssertNil(ChatHistoryID.direct(a, a))
        XCTAssertEqual(ChatHistoryID.group("AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"), "g:AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")
        XCTAssertEqual(ChatHistoryID.alan(alanID: "alan-1", roomID: "room-2"), "a:alan-1:room-2")
    }

    func testDirectHistoryRoundTripAndWrongKeyFails() throws {
        let alice = Curve25519.KeyAgreement.PrivateKey()
        let bob = Curve25519.KeyAgreement.PrivateKey()
        let conversation = ChatHistoryID.direct(String(repeating: "1", count: 64), String(repeating: "2", count: 64))!
        let aliceKey = try ChatHistoryCrypto.directKey(
            myAgreementPrivate: alice,
            theirAgreementPublic: bob.publicKey.rawRepresentation,
            conversation: conversation
        )
        let bobKey = try ChatHistoryCrypto.directKey(
            myAgreementPrivate: bob,
            theirAgreementPublic: alice.publicKey.rawRepresentation,
            conversation: conversation
        )
        XCTAssertEqual(aliceKey, bobKey)
        let plain = ChatHistoryPlain(
            id: "m1",
            kind: ChatHistoryRecordKind.message,
            text: "selam",
            senderID: "KODE-AAAA",
            senderName: "Ayşe",
            createdAt: 10
        )
        let sealed = try ChatHistoryCrypto.seal(try JSONEncoder().encode(plain), key: aliceKey)
        let opened = try JSONDecoder().decode(ChatHistoryPlain.self, from: try ChatHistoryCrypto.open(sealed, key: bobKey))
        XCTAssertEqual(opened.text, "selam")
        XCTAssertThrowsError(try ChatHistoryCrypto.open(sealed, key: Data(repeating: 7, count: 32)))
    }

    func testGroupHistoryKeyDiffersByConversation() {
        let groupKey = Data(repeating: 9, count: 32)
        let one = ChatHistoryCrypto.sharedKey(groupKey: groupKey, conversation: "g:one")
        let two = ChatHistoryCrypto.sharedKey(groupKey: groupKey, conversation: "g:two")
        XCTAssertNotEqual(one, two)
        XCTAssertEqual(one, ChatHistoryCrypto.sharedKey(groupKey: groupKey, conversation: "g:one"))
    }

    func testPushPreviewSealAndGenericFallbackCopy() throws {
        let key = Data(repeating: 3, count: 32)
        let preview = PushPreviewPlain(senderName: "Ece", text: "Akşam görüşürüz", target: "dm", contactID: "c1")
        let sealed = try PushPreviewSeal.seal(preview, key: key)
        let opened = try PushPreviewSeal.open(sealed, key: key)
        XCTAssertEqual(opened.senderName, "Ece")
        let shown = PushPreviewSeal.banner(preview: opened, hidePreview: false)
        XCTAssertEqual(shown.title, "Ece")
        XCTAssertEqual(shown.body, "Akşam görüşürüz")
        let hidden = PushPreviewSeal.banner(preview: opened, hidePreview: true)
        XCTAssertEqual(hidden.title, "KODE")
        XCTAssertEqual(hidden.body, "Yeni mesaj")
        XCTAssertEqual(PushPreviewSeal.genericBody, "Yeni mesajın var")
    }

    func testPersistentDirectExpiryIsNotCappedAtOneDay() {
        let created = Date(timeIntervalSince1970: 1_000)
        let expiry = ConversationRetentionPolicy.expiry(createdAt: created, retention: .forever, sharedThread: false)
        XCTAssertEqual(expiry, .distantFuture)
        XCTAssertTrue(ConversationRetentionPolicy.needsHistorySync(lastLocalMessageAt: created, now: created.addingTimeInterval(25 * 3600)))
        XCTAssertTrue(ChatHistorySyncPlan.shouldLoadOlder(oldestSeq: 80, hasMoreBefore: true))
        XCTAssertFalse(ChatHistorySyncPlan.shouldLoadOlder(oldestSeq: 1, hasMoreBefore: true))
    }
}
