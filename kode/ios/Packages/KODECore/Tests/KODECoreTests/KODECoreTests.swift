import XCTest
@testable import KODECore
import Crypto

final class KODECoreTests: XCTestCase {
    func testIdentityCodeFormat() {
        let id = LocalIdentity.generate()
        XCTAssertTrue(IdentityCode.isWellFormed(id.kodeID))
        XCTAssertEqual(id.kodeID, IdentityCode.derive(from: id.publicIdentity))
    }

    func testInviteSlotIsOpaqueAndStable() {
        let code = "K7M2-9QPL-4XWA"
        let a = InviteCode.slotToken(for: code)
        let b = InviteCode.slotToken(for: "k7m29qpl4xwa")
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 32)
        XCTAssertNotEqual(a, InviteCode.slotToken(for: "AAAA-BBBB-CCCC"))
    }

    func testPaddingBucketsAndRoundTrip() throws {
        let payload = Data("merhaba kode".utf8)
        let padded = try PacketPadding.pad(payload)
        XCTAssertEqual(padded.count, 4096)
        XCTAssertEqual(try PacketPadding.unpad(padded), payload)

        let big = Data(repeating: 7, count: 5000)
        let paddedBig = try PacketPadding.pad(big)
        XCTAssertEqual(paddedBig.count, 16384)
        XCTAssertEqual(try PacketPadding.unpad(paddedBig), big)
    }

    func testMailboxTokensRotateAndIsolateDirections() {
        let secret = Data(repeating: 9, count: 32)
        let a = BlindMailbox.token(sharedSecret: secret, epoch: 10, direction: .initiatorToResponder)
        let b = BlindMailbox.token(sharedSecret: secret, epoch: 10, direction: .responderToInitiator)
        let c = BlindMailbox.token(sharedSecret: secret, epoch: 11, direction: .initiatorToResponder)
        XCTAssertEqual(a.count, 32)
        XCTAssertNotEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testPairwiseRatchetSealedSenderRoundTrip() throws {
        let alice = LocalIdentity.generate()
        let bob = LocalIdentity.generate()
        let aliceSecret = try PairwiseSession.sharedSecret(
            myAgreementPrivate: alice.agreementPrivate,
            theirAgreementPublic: bob.publicIdentity.agreement
        )
        let bobSecret = try PairwiseSession.sharedSecret(
            myAgreementPrivate: bob.agreementPrivate,
            theirAgreementPublic: alice.publicIdentity.agreement
        )
        XCTAssertEqual(aliceSecret, bobSecret)

        let rootA = PairwiseSession.rootKey(
            sharedSecret: aliceSecret,
            initiatorID: alice.kodeID,
            responderID: bob.kodeID
        )
        let rootB = PairwiseSession.rootKey(
            sharedSecret: bobSecret,
            initiatorID: alice.kodeID,
            responderID: bob.kodeID
        )
        var aliceState = SymmetricRatchet.initialize(root: rootA, initiator: true)
        var bobState = SymmetricRatchet.initialize(root: rootB, initiator: false)

        let payload = InnerPayload(
            kind: .text,
            senderKodeID: alice.kodeID,
            senderAgreementPub: alice.publicIdentity.agreement,
            senderSigningPub: alice.publicIdentity.signing,
            body: Data("gizli".utf8)
        )
        let packet = try SealedSender.seal(
            payload: payload,
            state: &aliceState,
            mailboxHex: BlindMailbox.tokenHex(
                sharedSecret: aliceSecret,
                epoch: 1,
                direction: .initiatorToResponder
            )
        )
        XCTAssertTrue([4096, 16384, 65536].contains(packet.blob.count))
        XCTAssertFalse(String(data: packet.blob, encoding: .utf8)?.contains(alice.kodeID) ?? false)

        let opened = try SealedSender.open(blob: packet.blob, state: &bobState)
        XCTAssertEqual(opened.kind, .text)
        XCTAssertEqual(opened.senderKodeID, alice.kodeID)
        XCTAssertEqual(opened.body, Data("gizli".utf8))
    }

    func testForwardSecrecyMessageKeysDiffer() throws {
        let root = SymmetricKey(size: .bits256)
        var state = SymmetricRatchet.initialize(root: root, initiator: true)
        let first = SymmetricRatchet.nextSend(&state)
        let second = SymmetricRatchet.nextSend(&state)
        let a = first.key.withUnsafeBytes { Data($0) }
        let b = second.key.withUnsafeBytes { Data($0) }
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(first.header.n, 0)
        XCTAssertEqual(second.header.n, 1)
    }

    func testVoiceDestructRule() {
        XCTAssertTrue(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .afterListenThenReply,
                isInbound: true,
                listened: true,
                userStartedReply: true
            )
        )
        XCTAssertFalse(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .afterListenThenReply,
                isInbound: true,
                listened: true,
                userStartedReply: false
            )
        )
        XCTAssertTrue(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .immediatelyAfterListen,
                isInbound: true,
                listened: true,
                userStartedReply: false
            )
        )
        XCTAssertFalse(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .standardTTL,
                isInbound: true,
                listened: true,
                userStartedReply: true
            )
        )
    }

    func testDuressPINSilentWipeDecision() {
        let unlockSalt = PINHasher.randomSalt()
        let duressSalt = PINHasher.randomSalt()
        let unlock = PINHasher.hash(pin: "1234", salt: unlockSalt)
        let duress = PINHasher.hash(pin: "9999", salt: duressSalt)
        XCTAssertEqual(
            DuressPIN.evaluate(
                entered: "1234",
                unlockHash: unlock,
                unlockSalt: unlockSalt,
                duressHash: duress,
                duressSalt: duressSalt
            ),
            .unlock
        )
        XCTAssertEqual(
            DuressPIN.evaluate(
                entered: "9999",
                unlockHash: unlock,
                unlockSalt: unlockSalt,
                duressHash: duress,
                duressSalt: duressSalt
            ),
            .silentWipe
        )
        XCTAssertEqual(
            DuressPIN.evaluate(
                entered: "0000",
                unlockHash: unlock,
                unlockSalt: unlockSalt,
                duressHash: duress,
                duressSalt: duressSalt
            ),
            .reject
        )
    }

    func testHybridPQSlotIsPresentButDisabled() {
        let slot = PQKEMSlot(enabled: false)
        XCTAssertEqual(slot.algorithmID, "pq-slot-v0")
        XCTAssertThrowsError(try slot.encapsulate(to: Data(repeating: 1, count: 32)))
        let classical = X25519KEM()
        XCTAssertEqual(classical.algorithmID, "x25519-v1")
    }

    func testSafetyNumberSymmetric() {
        let a = LocalIdentity.generate().publicIdentity
        let b = LocalIdentity.generate().publicIdentity
        XCTAssertEqual(SafetyNumber.hex(local: a, remote: b), SafetyNumber.hex(local: b, remote: a))
    }

    func testZeroizeClearsBuffer() {
        var data = Data(repeating: 0xAB, count: 64)
        MemoryZeroize.wipe(&data)
        XCTAssertTrue(data.isEmpty)
    }

    func testAutoDestructEngineHonorsTTLAndHardCeiling() {
        let created = Date(timeIntervalSince1970: 1_700_000_000)
        let five = AutoDestructEngine.expiry(createdAt: created, interval: .fiveMinutes)
        XCTAssertEqual(five.timeIntervalSince(created), 5 * 60, accuracy: 0.001)

        let day = AutoDestructEngine.expiry(createdAt: created, interval: .twentyFourHours)
        XCTAssertEqual(day.timeIntervalSince(created), 24 * 60 * 60, accuracy: 0.001)

        let live = TimedRecord(id: "a", createdAt: created, expiresAt: day)
        XCTAssertFalse(AutoDestructEngine.isExpired(live, now: created.addingTimeInterval(23 * 3600)))
        XCTAssertTrue(AutoDestructEngine.isExpired(live, now: created.addingTimeInterval(24 * 3600)))

        let stale = TimedRecord(
            id: "b",
            createdAt: created,
            expiresAt: created.addingTimeInterval(60)
        )
        let result = AutoDestructEngine.purge([live, stale], now: created.addingTimeInterval(120))
        XCTAssertEqual(result.kept.map(\.id), ["a"])
        XCTAssertEqual(result.removed.map(\.id), ["b"])
        XCTAssertEqual(AutoDestructEngine.remaining(live, now: created.addingTimeInterval(24 * 3600 + 10)), 0)
    }

    func testUnheardVoiceNotesSurviveUntilReplyRule() {
        XCTAssertFalse(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .afterListenThenReply,
                isInbound: true,
                listened: false,
                userStartedReply: true
            )
        )
        XCTAssertFalse(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .afterListenThenReply,
                isInbound: false,
                listened: true,
                userStartedReply: true
            )
        )
    }

    func testDuressPINTakesPrecedenceOverUnlockPIN() {
        let saltA = PINHasher.randomSalt()
        let saltB = PINHasher.randomSalt()
        // Distinct salts; same digits must still be evaluated as duress first.
        let unlock = PINHasher.hash(pin: "4242", salt: saltA)
        let duress = PINHasher.hash(pin: "4242", salt: saltB)
        XCTAssertEqual(
            DuressPIN.evaluate(
                entered: "4242",
                unlockHash: unlock,
                unlockSalt: saltA,
                duressHash: duress,
                duressSalt: saltB
            ),
            .silentWipe
        )
    }

    func testCoverTrafficDelayIncludesJitter() {
        let delay = CoverTraffic.nextDelay(base: 10, jitter: 5)
        XCTAssertGreaterThanOrEqual(delay, 10)
        XCTAssertLessThanOrEqual(delay, 15)
    }

    func testMSNShortcutsConvertClassicEmoticons() {
        XCTAssertEqual(MSNShortcuts.convert("selam :D"), "selam 😃")
        XCTAssertEqual(MSNShortcuts.convert(":) :( :p ;) <3"), "🙂 🙁 😛 😉 ❤️")
        XCTAssertEqual(MSNShortcuts.convert("(L) (K) (Y) (N) B)"), "❤️ 💋 👍 👎 😎")
        XCTAssertEqual(MSNShortcuts.convert(":'( :O :@ O:) :/"), "😢 😮 😡 😇 😕")
    }

    func testIntroMailboxIsStableAndOpaque() {
        let id = LocalIdentity.generate()
        let a = BlindMailbox.introToken(agreementPublic: id.publicIdentity.agreement)
        let b = BlindMailbox.introToken(agreementPublic: id.publicIdentity.agreement)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 32)
        XCTAssertNotEqual(a, BlindMailbox.introToken(agreementPublic: LocalIdentity.generate().publicIdentity.agreement))
    }

    func testFixedBucketsAreExactly4_16_64KB() {
        XCTAssertEqual(PacketBucket.kb4.rawValue, 4096)
        XCTAssertEqual(PacketBucket.kb16.rawValue, 16384)
        XCTAssertEqual(PacketBucket.kb64.rawValue, 65536)
        XCTAssertNil(PacketBucket.fitting(70000))
    }
}
