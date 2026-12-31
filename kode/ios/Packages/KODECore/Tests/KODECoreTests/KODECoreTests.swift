import XCTest
@testable import KODECore
import Crypto

final class KODECoreTests: XCTestCase {
    func testAccountCryptoRoundTrip() throws {
        XCTAssertEqual(AccountUsername.normalize("Kaan_1"), "kaan_1")
        XCTAssertNil(AccountUsername.normalize("admin"))
        let keys = try AccountCrypto.derive(password: "correct horse", username: "kaan_1", iterations: 1_000)
        let again = try AccountCrypto.derive(password: "correct horse", username: "kaan_1", iterations: 1_000)
        XCTAssertEqual(keys, again)
        let agreement = Data(repeating: 7, count: 32)
        let signing = Data(repeating: 9, count: 32)
        let blob = try AccountCrypto.sealIdentity(agreementPrivate: agreement, signingPrivate: signing, wrapKey: keys.wrapKey)
        let opened = try AccountCrypto.openIdentity(blob: blob, wrapKey: keys.wrapKey)
        XCTAssertEqual(opened.agreement, agreement)
        XCTAssertEqual(opened.signing, signing)
        XCTAssertThrowsError(try AccountCrypto.openIdentity(blob: blob, wrapKey: Data(repeating: 1, count: 32)))
    }

    func testIdentityCodeFormat() {
        let id = LocalIdentity.generate()
        XCTAssertTrue(IdentityCode.isWellFormed(id.kodeID))
        XCTAssertEqual(id.kodeID, IdentityCode.derive(from: id.publicIdentity))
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

    func testInboxTokenIsStableAndOpaque() {
        let id = LocalIdentity.generate()
        let a = BlindMailbox.inboxToken(agreementPublic: id.publicIdentity.agreement)
        let b = BlindMailbox.inboxToken(agreementPublic: id.publicIdentity.agreement)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 32)
        XCTAssertNotEqual(a, BlindMailbox.inboxToken(agreementPublic: LocalIdentity.generate().publicIdentity.agreement))
    }

    func testMeetCodeNormalizationAndOutboxRetryBudget() {
        XCTAssertEqual(MeetCode.normalize("kode://meet/kizil-482-kurt"), "KIZIL-482-KURT")
        XCTAssertEqual(MeetCode.normalize("https://kode-relay.kode-relay.workers.dev/l/meet/KIZIL-482-KURT"), "KIZIL-482-KURT")
        XCTAssertEqual(AlanInvite.code(from: "https://kode-relay.kode-relay.workers.dev/l/alan/ABCD1234"), "ABCD1234")
        XCTAssertEqual(AlanInvite.code(from: "https://k.example.workers.dev/a/ab12cd"), "AB12CD")
        XCTAssertTrue(MeetCode.isWellFormed("KIZIL-482-KURT"))
        XCTAssertEqual(MeetCode.slotToken(for: "kizil-482-kurt"), MeetCode.slotToken(for: "KIZIL-482-KURT"))
        XCTAssertTrue(OutboxRetry.shouldRetry(attempt: 3))
        XCTAssertFalse(OutboxRetry.shouldRetry(attempt: 4))
        XCTAssertEqual(OutboxRetry.delaySeconds(afterAttempt: 1), 0.35)
        XCTAssertEqual(OutboxRetry.delayMilliseconds(afterAttempt: 2), 700)
        XCTAssertEqual(OutboxRetry.delayMilliseconds(afterAttempt: 3), 1100)
        XCTAssertEqual(OutboxRetry.delayMilliseconds(afterAttempt: 4), 1500)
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
            mailboxHex: BlindMailbox.inboxTokenHex(agreementPublic: bob.publicIdentity.agreement)
        )
        XCTAssertTrue([4096, 16384, 65536, 524288, 1048576, 2097152, 4194304].contains(packet.blob.count))
        XCTAssertFalse(String(data: packet.blob, encoding: .utf8)?.contains(alice.kodeID) ?? false)

        let opened = try SealedSender.open(blob: packet.blob, state: &bobState)
        XCTAssertEqual(opened.kind, .text)
        XCTAssertEqual(opened.senderKodeID, alice.kodeID)
        XCTAssertEqual(opened.body, Data("gizli".utf8))

        let control = MessageControl.encode(.init(op: "delete", id: "m9"))!
        let controlPayload = InnerPayload(
            kind: .text,
            senderKodeID: alice.kodeID,
            senderAgreementPub: alice.publicIdentity.agreement,
            senderSigningPub: alice.publicIdentity.signing,
            body: control
        )
        let controlPacket = try SealedSender.seal(
            payload: controlPayload,
            state: &aliceState,
            mailboxHex: BlindMailbox.inboxTokenHex(agreementPublic: bob.publicIdentity.agreement)
        )
        XCTAssertNil(controlPacket.blob.range(of: Data("kode-ctrl".utf8)))
        let openedControl = try SealedSender.open(blob: controlPacket.blob, state: &bobState)
        XCTAssertEqual(MessageControl.decode(openedControl.body)?.op, "delete")
        XCTAssertEqual(MessageControl.decode(openedControl.body)?.id, "m9")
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
        XCTAssertFalse(
            VoiceNoteLifecycle.shouldDestruct(
                rule: .afterListenThenReply,
                isInbound: true,
                listened: true,
                userStartedReply: true
            )
        )
        XCTAssertFalse(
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

    func testUnlockPINHashMatchesOnlyTheSavedPIN() {
        let salt = PINHasher.randomSalt()
        let hash = PINHasher.hash(pin: "1234", salt: salt)
        XCTAssertTrue(ConstantTime.equal(PINHasher.hash(pin: "1234", salt: salt), hash))
        XCTAssertFalse(ConstantTime.equal(PINHasher.hash(pin: "9999", salt: salt), hash))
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

    func testOldDecoyPINDigitsDoNotMatchUnlockHash() {
        let unlockSalt = PINHasher.randomSalt()
        let decoySalt = PINHasher.randomSalt()
        let unlock = PINHasher.hash(pin: "4242", salt: unlockSalt)
        let decoy = PINHasher.hash(pin: "9999", salt: decoySalt)
        XCTAssertFalse(ConstantTime.equal(PINHasher.hash(pin: "9999", salt: unlockSalt), unlock))
        XCTAssertTrue(ConstantTime.equal(decoy, PINHasher.hash(pin: "9999", salt: decoySalt)))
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
        XCTAssertEqual(MSNShortcuts.convert("https://k.kode-relay.workers.dev/a/MBY2QQ"), "https://k.kode-relay.workers.dev/a/MBY2QQ")
        XCTAssertEqual(MSNShortcuts.convert("https://example.com/path"), "https://example.com/path")
        XCTAssertEqual(MSNShortcuts.convert("a:/b"), "a:/b")
        XCTAssertEqual(MSNShortcuts.convert(" :/ "), " 😕 ")
        XCTAssertEqual(MSNShortcuts.convert("bak https://example.com :/"), "bak https://example.com 😕")
    }

    func testTwoDeviceDeliveryDoesNotSelfStealAndDecryptsBothDirections() throws {
        let deviceA = LocalIdentity.generate()
        let deviceB = LocalIdentity.generate()
        let secretA = try PairwiseSession.sharedSecret(
            myAgreementPrivate: deviceA.agreementPrivate,
            theirAgreementPublic: deviceB.publicIdentity.agreement
        )
        let secretB = try PairwiseSession.sharedSecret(
            myAgreementPrivate: deviceB.agreementPrivate,
            theirAgreementPublic: deviceA.publicIdentity.agreement
        )
        XCTAssertEqual(secretA, secretB)

        let aInbox = BlindMailbox.inboxTokenHex(agreementPublic: deviceA.publicIdentity.agreement)
        let bInbox = BlindMailbox.inboxTokenHex(agreementPublic: deviceB.publicIdentity.agreement)
        XCTAssertNotEqual(aInbox, bInbox)
        let code = "KIZIL-482-KURT"
        let cardA = HandshakeCard(
            kodeID: deviceA.kodeID,
            displayName: "A",
            avatarStyle: "man",
            agreementPub: deviceA.publicIdentity.agreement,
            signingPub: deviceA.publicIdentity.signing,
            inboxToken: aInbox
        )
        let cardB = HandshakeCard(
            kodeID: deviceB.kodeID,
            displayName: "B",
            avatarStyle: "woman",
            agreementPub: deviceB.publicIdentity.agreement,
            signingPub: deviceB.publicIdentity.signing,
            inboxToken: bInbox
        )
        XCTAssertEqual(try HandshakeCard.open(blob: try cardA.sealedBlob()).inboxToken, aInbox)
        XCTAssertEqual(try HandshakeCard.open(blob: try cardB.sealedBlob()).displayName, "B")
        XCTAssertEqual(MeetCode.slotToken(for: code).count, 64)
        let aIsInitiator = PairwiseRole.isInitiator(localID: deviceA.kodeID, remoteID: deviceB.kodeID)
        let aReceive = Set([aInbox])
        let bReceive = Set([bInbox])

        var relay: [String: [(id: String, blob: Data)]] = [:]
        func put(_ mailbox: String, _ id: String, _ blob: Data) {
            relay[mailbox, default: []].append((id, blob))
        }
        func poll(_ subscriptions: Set<String>) -> [(mailbox: String, id: String, blob: Data)] {
            var delivered: [(String, String, Data)] = []
            for box in subscriptions {
                for env in relay[box] ?? [] {
                    delivered.append((box, env.id, env.blob))
                }
            }
            return delivered
        }
        func ack(_ mailbox: String, _ id: String) {
            relay[mailbox]?.removeAll { $0.id == id }
        }

        let initiatorID = aIsInitiator ? deviceA.kodeID : deviceB.kodeID
        let responderID = aIsInitiator ? deviceB.kodeID : deviceA.kodeID
        let root = PairwiseSession.rootKey(
            sharedSecret: secretA,
            initiatorID: initiatorID,
            responderID: responderID
        )
        var stateA = SymmetricRatchet.initialize(root: root, initiator: aIsInitiator)
        var stateB = SymmetricRatchet.initialize(root: root, initiator: !aIsInitiator)

        func send(
            kind: PayloadKind,
            body: Data,
            from sender: LocalIdentity,
            sendMailbox: String,
            state: inout RatchetState
        ) throws -> SealedPacket {
            let payload = InnerPayload(
                kind: kind,
                senderKodeID: sender.kodeID,
                senderAgreementPub: sender.publicIdentity.agreement,
                senderSigningPub: sender.publicIdentity.signing,
                body: body
            )
            let packet = try SealedSender.seal(payload: payload, state: &state, mailboxHex: sendMailbox)
            put(packet.mailboxHex, packet.envelopeID, packet.blob)
            return packet
        }

        func receive(
            packet: SealedPacket,
            subscriptions: Set<String>,
            state: inout RatchetState
        ) throws -> InnerPayload {
            XCTAssertTrue(subscriptions.contains(packet.mailboxHex))
            let inbox = poll(subscriptions)
            XCTAssertEqual(inbox.count, 1)
            XCTAssertEqual(inbox[0].id, packet.envelopeID)
            let opened = try SealedSender.open(blob: inbox[0].blob, state: &state)
            ack(packet.mailboxHex, packet.envelopeID)
            return opened
        }

        let text = try send(kind: .text, body: Data("selam".utf8), from: deviceA, sendMailbox: bInbox, state: &stateA)
        XCTAssertTrue(poll(aReceive).isEmpty, "A must not steal its own outbound text")
        XCTAssertEqual(try receive(packet: text, subscriptions: bReceive, state: &stateB).body, Data("selam".utf8))

        let reply = try send(kind: .text, body: Data("aleykum".utf8), from: deviceB, sendMailbox: aInbox, state: &stateB)
        XCTAssertTrue(poll(bReceive).isEmpty, "B must not steal its own outbound reply")
        XCTAssertEqual(try receive(packet: reply, subscriptions: aReceive, state: &stateA).kind, .text)

        let nudge = try send(kind: .nudge, body: Data("nudge".utf8), from: deviceA, sendMailbox: bInbox, state: &stateA)
        XCTAssertTrue(poll(aReceive).isEmpty)
        XCTAssertEqual(try receive(packet: nudge, subscriptions: bReceive, state: &stateB).kind, .nudge)

        let voice = try send(kind: .voice, body: Data(repeating: 7, count: 64), from: deviceB, sendMailbox: aInbox, state: &stateB)
        XCTAssertTrue(poll(bReceive).isEmpty)
        XCTAssertEqual(try receive(packet: voice, subscriptions: aReceive, state: &stateA).kind, .voice)

        let call = try send(kind: .callSignal, body: Data(#"{"type":"ring"}"#.utf8), from: deviceA, sendMailbox: bInbox, state: &stateA)
        XCTAssertTrue(poll(aReceive).isEmpty)
        XCTAssertEqual(try receive(packet: call, subscriptions: bReceive, state: &stateB).kind, .callSignal)

        let answer = try send(kind: .callSignal, body: Data(#"{"type":"answer"}"#.utf8), from: deviceB, sendMailbox: aInbox, state: &stateB)
        XCTAssertTrue(poll(bReceive).isEmpty)
        XCTAssertEqual(try receive(packet: answer, subscriptions: aReceive, state: &stateA).kind, .callSignal)

        var attempts = 0
        var delivered = false
        while OutboxRetry.shouldRetry(attempt: attempts) {
            attempts += 1
            if attempts == 3 { delivered = true; break }
        }
        XCTAssertTrue(delivered)
        XCTAssertEqual(attempts, 3)

        let destroyed = try send(kind: .accountDestroyed, body: Data("destroyed".utf8), from: deviceA, sendMailbox: bInbox, state: &stateA)
        XCTAssertEqual(try receive(packet: destroyed, subscriptions: bReceive, state: &stateB).kind, .accountDestroyed)
        XCTAssertTrue(relay.values.allSatisfy(\.isEmpty))
    }

    func testFixedBucketsAreExactly4_16_64KB() {
        XCTAssertEqual(PacketBucket.kb4.rawValue, 4096)
        XCTAssertEqual(PacketBucket.kb16.rawValue, 16384)
        XCTAssertEqual(PacketBucket.kb64.rawValue, 65536)
        XCTAssertEqual(PacketBucket.kb512.rawValue, 524288)
        XCTAssertEqual(PacketBucket.mb1.rawValue, 1048576)
        XCTAssertEqual(PacketBucket.mb2.rawValue, 2097152)
        XCTAssertEqual(PacketBucket.mb4.rawValue, 4194304)
        XCTAssertEqual(PacketBucket.fitting(70000), .kb512)
        XCTAssertNil(PacketBucket.fitting(4_194_304))
    }

    func testProfilePrivacyMaskingOmitsAvatarAndAbout() {
        let open = ProfilePrivacy.outgoing(
            displayName: "Ayşe",
            bio: "Güvenlik için KODE",
            presence: "available",
            avatarStyle: "woman",
            photoJPEG: Data([0xFF, 0xD8, 0xFF]),
            shareAvatar: true,
            shareAbout: true
        )
        XCTAssertEqual(open.bio, "Güvenlik için KODE")
        XCTAssertEqual(open.presence, "available")
        XCTAssertEqual(open.avatarStyle, "woman")
        XCTAssertEqual(open.photoJPEG, Data([0xFF, 0xD8, 0xFF]))
        XCTAssertFalse(open.avatarHidden)
        XCTAssertFalse(open.aboutHidden)

        let masked = ProfilePrivacy.outgoing(
            displayName: "Ayşe",
            bio: "Güvenlik için KODE",
            presence: "busy",
            avatarStyle: "man",
            photoJPEG: Data([0x01, 0x02]),
            shareAvatar: false,
            shareAbout: false
        )
        XCTAssertEqual(masked.displayName, "Ayşe")
        XCTAssertNil(masked.bio)
        XCTAssertNil(masked.presence)
        XCTAssertNil(masked.avatarStyle)
        XCTAssertNil(masked.photoJPEG)
        XCTAssertTrue(masked.avatarHidden)
        XCTAssertTrue(masked.aboutHidden)
    }

    func testVideoNoteTypingAndReactionPayloadsRoundTrip() throws {
        let video = VideoNoteWire(viewOnce: true, duration: 4.2, mp4: Data(repeating: 9, count: 32))
        let decoded = try XCTUnwrap(VideoNoteWire.decode(video.encode()))
        XCTAssertTrue(decoded.viewOnce)
        XCTAssertEqual(decoded.duration, 4.2, accuracy: 0.001)
        XCTAssertEqual(decoded.mp4, Data(repeating: 9, count: 32))

        XCTAssertEqual(TypingState.recordingAudio.rawValue, "recordingAudio")
        XCTAssertEqual(TypingState.recordingVideo.turkishLabel, "video kaydediyor…")
        XCTAssertTrue(ActivitySignal.shouldSend(lastSent: nil))
        XCTAssertFalse(ActivitySignal.shouldSend(lastSent: Date(), now: Date()))
        XCTAssertTrue(ActivitySignal.shouldSend(lastSent: Date().addingTimeInterval(-3), now: Date()))

        let reaction = ReactionSignal(messageID: "msg-1", emoji: "🔥")
        let encoded = try JSONEncoder().encode(reaction)
        XCTAssertEqual(try JSONDecoder().decode(ReactionSignal.self, from: encoded), reaction)
        XCTAssertEqual(PayloadKind.videoNote.rawValue, "videoNote")
        XCTAssertEqual(PayloadKind.typing.rawValue, "typing")
        XCTAssertEqual(PayloadKind.reaction.rawValue, "reaction")
    }

    func testHandshakeCardCarriesMaskedProfileAndDeadDropInboxFlow() throws {
        let deviceA = LocalIdentity.generate()
        let deviceB = LocalIdentity.generate()
        let aInbox = BlindMailbox.inboxTokenHex(agreementPublic: deviceA.publicIdentity.agreement)
        let shared = ProfilePrivacy.outgoing(
            displayName: "A",
            bio: "Güvenlik için KODE",
            presence: "available",
            avatarStyle: "man",
            photoJPEG: Data([0xFF, 0xD8]),
            shareAvatar: false,
            shareAbout: true
        )
        let card = HandshakeCard(
            kodeID: deviceA.kodeID,
            displayName: shared.displayName,
            avatarStyle: shared.avatarStyle ?? "anonim",
            agreementPub: deviceA.publicIdentity.agreement,
            signingPub: deviceA.publicIdentity.signing,
            inboxToken: aInbox,
            bio: shared.bio,
            presence: shared.presence,
            photoJPEG: shared.photoJPEG,
            avatarHidden: shared.avatarHidden,
            aboutHidden: shared.aboutHidden
        )
        let opened = try HandshakeCard.open(blob: try card.sealedBlob())
        XCTAssertEqual(opened.inboxToken, aInbox)
        XCTAssertTrue(opened.avatarHidden)
        XCTAssertNil(opened.photoJPEG)
        XCTAssertEqual(opened.bio, "Güvenlik için KODE")
        XCTAssertEqual(opened.presence, "available")

        let secretA = try PairwiseSession.sharedSecret(
            myAgreementPrivate: deviceA.agreementPrivate,
            theirAgreementPublic: deviceB.publicIdentity.agreement
        )
        let secretB = try PairwiseSession.sharedSecret(
            myAgreementPrivate: deviceB.agreementPrivate,
            theirAgreementPublic: deviceA.publicIdentity.agreement
        )
        XCTAssertEqual(secretA, secretB)
        let aIsInitiator = PairwiseRole.isInitiator(localID: deviceA.kodeID, remoteID: deviceB.kodeID)
        let root = PairwiseSession.rootKey(
            sharedSecret: secretA,
            initiatorID: aIsInitiator ? deviceA.kodeID : deviceB.kodeID,
            responderID: aIsInitiator ? deviceB.kodeID : deviceA.kodeID
        )
        var stateA = SymmetricRatchet.initialize(root: root, initiator: aIsInitiator)
        var stateB = SymmetricRatchet.initialize(root: root, initiator: !aIsInitiator)
        let bInbox = BlindMailbox.inboxTokenHex(agreementPublic: deviceB.publicIdentity.agreement)

        func seal(_ kind: PayloadKind, _ body: Data, from: LocalIdentity, mailbox: String, state: inout RatchetState, replyTo: String? = nil, messageID: String? = nil) throws -> SealedPacket {
            let payload = InnerPayload(
                kind: kind,
                senderKodeID: from.kodeID,
                senderAgreementPub: from.publicIdentity.agreement,
                senderSigningPub: from.publicIdentity.signing,
                body: body,
                replyTo: replyTo,
                messageID: messageID
            )
            return try SealedSender.seal(payload: payload, state: &state, mailboxHex: mailbox)
        }

        let profilePacket = try seal(.profile, try JSONEncoder().encode(shared), from: deviceA, mailbox: bInbox, state: &stateA)
        let profileOpened = try SealedSender.open(blob: profilePacket.blob, state: &stateB)
        XCTAssertEqual(profileOpened.kind, .profile)
        XCTAssertTrue(try JSONDecoder().decode(SharedProfile.self, from: profileOpened.body).avatarHidden)

        let typing = try seal(.typing, Data(TypingState.typing.rawValue.utf8), from: deviceB, mailbox: aInbox, state: &stateB)
        XCTAssertEqual(try SealedSender.open(blob: typing.blob, state: &stateA).kind, .typing)

        let videoBody = VideoNoteWire(viewOnce: false, duration: 3, mp4: Data(repeating: 3, count: 48)).encode()
        let video = try seal(.videoNote, videoBody, from: deviceA, mailbox: bInbox, state: &stateA, replyTo: "prev", messageID: "video-1")
        let videoOpened = try SealedSender.open(blob: video.blob, state: &stateB)
        XCTAssertEqual(videoOpened.kind, .videoNote)
        XCTAssertEqual(videoOpened.replyTo, "prev")
        XCTAssertEqual(videoOpened.messageID, "video-1")
        XCTAssertEqual(VideoNoteWire.decode(videoOpened.body)?.mp4.count, 48)

        let reactionBody = try JSONEncoder().encode(ReactionSignal(messageID: "video-1", emoji: "❤️"))
        let reaction = try seal(.reaction, reactionBody, from: deviceB, mailbox: aInbox, state: &stateB)
        XCTAssertEqual(try SealedSender.open(blob: reaction.blob, state: &stateA).kind, .reaction)
    }

    func testSevenHundredKilobyteVideoNoteSealsAndOpens() throws {
        let alice = LocalIdentity.generate()
        let bob = LocalIdentity.generate()
        let secret = try PairwiseSession.sharedSecret(
            myAgreementPrivate: alice.agreementPrivate,
            theirAgreementPublic: bob.publicIdentity.agreement
        )
        let aliceInitiator = PairwiseRole.isInitiator(localID: alice.kodeID, remoteID: bob.kodeID)
        let root = PairwiseSession.rootKey(
            sharedSecret: secret,
            initiatorID: aliceInitiator ? alice.kodeID : bob.kodeID,
            responderID: aliceInitiator ? bob.kodeID : alice.kodeID
        )
        var aliceState = SymmetricRatchet.initialize(root: root, initiator: aliceInitiator)
        var bobState = SymmetricRatchet.initialize(root: root, initiator: !aliceInitiator)
        let mp4 = Data(repeating: 7, count: 700_000)
        let body = VideoNoteWire(viewOnce: true, duration: 10, mp4: mp4).encode()
        let payload = InnerPayload(
            kind: .videoNote,
            senderKodeID: alice.kodeID,
            senderAgreementPub: alice.publicIdentity.agreement,
            senderSigningPub: alice.publicIdentity.signing,
            body: body,
            messageID: "video-700"
        )
        let packet = try SealedSender.seal(
            payload: payload,
            state: &aliceState,
            mailboxHex: BlindMailbox.inboxTokenHex(agreementPublic: bob.publicIdentity.agreement)
        )
        XCTAssertTrue([1_048_576, 2_097_152, 4_194_304].contains(packet.blob.count))
        let opened = try SealedSender.open(blob: packet.blob, state: &bobState)
        XCTAssertEqual(opened.kind, .videoNote)
        XCTAssertEqual(opened.messageID, "video-700")
        XCTAssertEqual(VideoNoteWire.decode(opened.body)?.mp4.count, 700_000)
        XCTAssertEqual(PayloadKind.viewOnceOpened.rawValue, "viewOnceOpened")
    }

    func testFriendshipRepairSurfacesUnknownMailAndRequiresPersistBeforeAccept() {
        XCTAssertEqual(FriendshipRepair.incoming(decrypted: true, knownContact: true, openedIntro: false), .deliver)
        XCTAssertEqual(FriendshipRepair.incoming(decrypted: false, knownContact: false, openedIntro: true), .pendingRequest)
        XCTAssertEqual(FriendshipRepair.incoming(decrypted: false, knownContact: false, openedIntro: false), .retryAfterIntro)
        XCTAssertEqual(FriendshipRepair.incoming(decrypted: false, knownContact: true, openedIntro: false), .retryAfterIntro)
        let sent = Date(timeIntervalSince1970: 1_000)
        XCTAssertFalse(FriendshipRepair.senderNeedsRepair(friendship: "friends", oldestUnackedSend: sent, now: sent.addingTimeInterval(5)))
        XCTAssertTrue(FriendshipRepair.senderNeedsRepair(friendship: "friends", oldestUnackedSend: sent, now: sent.addingTimeInterval(20)))
        XCTAssertFalse(FriendshipRepair.senderNeedsRepair(friendship: "pendingIn", oldestUnackedSend: sent, now: sent.addingTimeInterval(40)))
        XCTAssertFalse(FriendshipRepair.canShowAccepted(persistedFriendship: "pendingOut"))
        XCTAssertTrue(FriendshipRepair.canShowAccepted(persistedFriendship: "friends"))
        XCTAssertTrue(FriendshipRepair.shouldSendIntro(lastSent: nil))
        let sentIntro = Date(timeIntervalSince1970: 2_000)
        XCTAssertFalse(FriendshipRepair.shouldSendIntro(lastSent: sentIntro, now: sentIntro.addingTimeInterval(5)))
        XCTAssertTrue(FriendshipRepair.shouldSendIntro(lastSent: sentIntro, now: sentIntro.addingTimeInterval(30)))
        XCTAssertFalse(FriendshipRepair.shouldShowRepairBanner(introSent: false, keysUpdated: false, decryptStillFailing: true))
        XCTAssertFalse(FriendshipRepair.shouldShowRepairBanner(introSent: true, keysUpdated: true, decryptStillFailing: true))
        XCTAssertFalse(FriendshipRepair.shouldShowRepairBanner(introSent: true, keysUpdated: false, decryptStillFailing: false))
        XCTAssertTrue(FriendshipRepair.shouldShowRepairBanner(introSent: true, keysUpdated: false, decryptStillFailing: true))
        XCTAssertFalse(FriendshipRepair.shouldShowRepairBanner(introSent: true, keysUpdated: false, decryptStillFailing: true, messagingWorks: true))
        XCTAssertFalse(FriendshipRepair.shouldSurfaceRepair(decryptStillFailing: true, messagingWorks: true))
        XCTAssertTrue(FriendshipRepair.shouldSurfaceRepair(decryptStillFailing: true, messagingWorks: false))
        XCTAssertFalse(FriendshipRepair.shouldSurfaceRepair(decryptStillFailing: false, messagingWorks: false))
        XCTAssertFalse(FriendshipRepair.shouldNotifyRepair())
        XCTAssertFalse(FriendshipRepair.shouldSurfaceRepair(decryptStillFailing: true, messagingWorks: true))
        XCTAssertTrue(FriendshipRepair.shouldClearRepair(keysUpdated: true, decrypted: false))
        XCTAssertTrue(FriendshipRepair.shouldClearRepair(keysUpdated: false, decrypted: true))
        XCTAssertFalse(FriendshipRepair.shouldClearRepair(keysUpdated: false, decrypted: false))
    }

    func testFailedEnvelopeAcksOnceAndShowsBannerOncePerSender() {
        var failed: Set<String> = []
        var order: [String] = []
        FailedEnvelope.remember("Env-1", in: &failed, order: &order)
        XCTAssertTrue(FailedEnvelope.shouldSkip(id: "env-1", failedIDs: failed))
        XCTAssertTrue(FailedEnvelope.shouldAcknowledge(decryptFailed: true))
        XCTAssertFalse(FailedEnvelope.shouldAcknowledge(decryptFailed: false))

        let sender = FailedEnvelope.senderKey(contactID: nil, mailbox: "Inbox-A")
        XCTAssertEqual(sender, "mailbox:inbox-a")
        var shown: Set<String> = []
        XCTAssertTrue(FailedEnvelope.shouldShowBanner(senderKey: sender, shownThisSession: shown, alreadyFailed: false))
        shown.insert(sender)
        XCTAssertFalse(FailedEnvelope.shouldShowBanner(senderKey: sender, shownThisSession: shown, alreadyFailed: false))
        XCTAssertFalse(FailedEnvelope.shouldShowBanner(senderKey: sender, shownThisSession: [], alreadyFailed: true))
        XCTAssertEqual(FailedEnvelope.notice, "Arkadaşlık yenilenmeli")
        XCTAssertEqual(
            FailedEnvelope.senderKey(contactID: "peer-9", mailbox: "inbox-a"),
            "peer-9"
        )
    }

    func testPollBackoffDoesNotRepollImmediatelyOnSeenOnlyResults() {
        let seen = PollBackoff.delayAfterCycle(outcome: .seenOnly, elapsed: 0.04)
        XCTAssertGreaterThanOrEqual(seen, PollBackoff.defaultLongPoll)
        XCTAssertFalse(PollBackoff.repollsImmediately(outcome: .seenOnly, elapsed: 0.04))

        let failed = PollBackoff.delayAfterCycle(outcome: .failed, elapsed: 0.2)
        XCTAssertGreaterThanOrEqual(failed, PollBackoff.defaultLongPoll)
        XCTAssertFalse(PollBackoff.repollsImmediately(outcome: .failed, elapsed: 0.2))

        let fresh = PollBackoff.delayAfterCycle(outcome: .deliveredNew, elapsed: 0.1)
        XCTAssertGreaterThanOrEqual(fresh, 0.9)
        XCTAssertFalse(PollBackoff.repollsImmediately(outcome: .deliveredNew, elapsed: 0.1))

        let waited = PollBackoff.delayAfterCycle(outcome: .empty, elapsed: 8)
        XCTAssertEqual(waited, 0, accuracy: 0.001)
    }

    func testPersistenceFallbackRejectsUnsignedAccessGroupsAndKeepsExistingVault() {
        XCTAssertNil(PersistenceFallback.usableAccessGroup("app.kode.messenger.R2LHCCP78B"))
        XCTAssertNil(PersistenceFallback.usableAccessGroup("$(AppIdentifierPrefix)app.kode.messenger.R2LHCCP78B"))
        XCTAssertNil(PersistenceFallback.usableAccessGroup(""))
        XCTAssertEqual(
            PersistenceFallback.usableAccessGroup("R2LHCCP78B.app.kode.messenger.R2LHCCP78B"),
            "R2LHCCP78B.app.kode.messenger.R2LHCCP78B"
        )
        XCTAssertEqual(PersistenceFallback.accessGroupsToTry(configured: "app.kode.messenger.R2LHCCP78B"), [nil])
        XCTAssertEqual(
            PersistenceFallback.accessGroupsToTry(configured: "R2LHCCP78B.app.kode.messenger.R2LHCCP78B"),
            ["R2LHCCP78B.app.kode.messenger.R2LHCCP78B", nil]
        )
        XCTAssertNil(PersistenceFallback.usableAppGroup(""))
        XCTAssertEqual(PersistenceFallback.usableAppGroup("group.app.kode.messenger.R2LHCCP78B"), "group.app.kode.messenger.R2LHCCP78B")
        let support = URL(fileURLWithPath: "/tmp/support", isDirectory: true)
        let group = URL(fileURLWithPath: "/tmp/group", isDirectory: true)
        XCTAssertEqual(
            PersistenceFallback.vaultDirectory(appGroupContainer: nil, applicationSupport: support, existingSupportStore: false).path,
            "/tmp/support/KODEVault"
        )
        XCTAssertEqual(
            PersistenceFallback.vaultDirectory(appGroupContainer: group, applicationSupport: support, existingSupportStore: true).path,
            "/tmp/support/KODEVault"
        )
        XCTAssertEqual(
            PersistenceFallback.vaultDirectory(appGroupContainer: group, applicationSupport: support, existingSupportStore: false).path,
            "/tmp/group/KODEVault"
        )
    }

    func testIdentitySchemaV2ResetsLegacyDataAndKeepsFreshInstalls() {
        XCTAssertEqual(IdentitySchema.current, 2)
        XCTAssertEqual(IdentitySchema.versionKey, "kode_identity_schema_version")
        XCTAssertTrue(IdentitySchema.shouldReset(storedVersion: 1, legacyDataPresent: false))
        XCTAssertTrue(IdentitySchema.shouldReset(storedVersion: nil, legacyDataPresent: true))
        XCTAssertFalse(IdentitySchema.shouldReset(storedVersion: nil, legacyDataPresent: false))
        XCTAssertFalse(IdentitySchema.shouldReset(storedVersion: 2, legacyDataPresent: true))
    }

    func testNowPlayingHidesWhenInvisibleOrToggledOffAndExpires() throws {
        let track = NowPlayingTrack(title: "Karma Police", artist: "Radiohead", source: "lastfm", url: "https://example.invalid/song")
        XCTAssertEqual(track.line, "🎵 Radiohead – Karma Police")
        XCTAssertNotNil(NowPlayingPrivacy.visibleTrack(track, presence: "available", hideNowPlaying: false))
        XCTAssertNil(NowPlayingPrivacy.visibleTrack(track, presence: "invisible", hideNowPlaying: false))
        XCTAssertNil(NowPlayingPrivacy.visibleTrack(track, presence: "available", hideNowPlaying: true))
        let stale = NowPlayingTrack(
            title: "Old",
            artist: "Band",
            source: "manual",
            url: "",
            updatedAt: Date().addingTimeInterval(-11 * 60)
        )
        XCTAssertNil(NowPlayingPrivacy.visibleTrack(stale, presence: "online", hideNowPlaying: false))

        let visible = ProfilePrivacy.outgoing(
            displayName: "Ayşe",
            bio: "Güvenlik için KODE",
            presence: "available",
            avatarStyle: "woman",
            photoJPEG: nil,
            shareAvatar: true,
            shareAbout: true,
            nowPlaying: track,
            hideNowPlaying: false
        )
        XCTAssertEqual(visible.nowPlaying?.title, "Karma Police")

        let hidden = ProfilePrivacy.outgoing(
            displayName: "Ayşe",
            bio: "Güvenlik için KODE",
            presence: "invisible",
            avatarStyle: "woman",
            photoJPEG: nil,
            shareAvatar: true,
            shareAbout: true,
            nowPlaying: track,
            hideNowPlaying: false
        )
        XCTAssertNil(hidden.nowPlaying)
    }

    func testFeedVideoCardSealsAndOpensEndToEnd() throws {
        let alice = LocalIdentity.generate()
        let bob = LocalIdentity.generate()
        let secret = try PairwiseSession.sharedSecret(
            myAgreementPrivate: alice.agreementPrivate,
            theirAgreementPublic: bob.publicIdentity.agreement
        )
        let aliceInitiator = PairwiseRole.isInitiator(localID: alice.kodeID, remoteID: bob.kodeID)
        let root = PairwiseSession.rootKey(
            sharedSecret: secret,
            initiatorID: aliceInitiator ? alice.kodeID : bob.kodeID,
            responderID: aliceInitiator ? bob.kodeID : alice.kodeID
        )
        var aliceState = SymmetricRatchet.initialize(root: root, initiator: aliceInitiator)
        var bobState = SymmetricRatchet.initialize(root: root, initiator: !aliceInitiator)
        let card = FeedVideoCard(
            videoId: "dQw4w9wgGcQ",
            source: "youtube",
            title: "Test Clip",
            author: "KODE Lab",
            embedUrl: "https://www.youtube-nocookie.com/embed/dQw4w9wgGcQ?playsinline=1&rel=0&modestbranding=1&controls=1",
            videoUrl: "https://www.youtube.com/watch?v=dQw4w9wgGcQ",
            thumbnailUrl: "https://i.ytimg.com/vi/dQw4w9wgGcQ/hqdefault.jpg"
        )
        let payload = InnerPayload(
            kind: .feedVideo,
            senderKodeID: alice.kodeID,
            senderAgreementPub: alice.publicIdentity.agreement,
            senderSigningPub: alice.publicIdentity.signing,
            body: try JSONEncoder().encode(card),
            messageID: "feed-1"
        )
        let packet = try SealedSender.seal(
            payload: payload,
            state: &aliceState,
            mailboxHex: BlindMailbox.inboxTokenHex(agreementPublic: bob.publicIdentity.agreement)
        )
        let opened = try SealedSender.open(blob: packet.blob, state: &bobState)
        XCTAssertEqual(opened.kind, .feedVideo)
        XCTAssertEqual(opened.messageID, "feed-1")
        XCTAssertEqual(try JSONDecoder().decode(FeedVideoCard.self, from: opened.body), card)
        XCTAssertEqual(PayloadKind.feedVideo.rawValue, "feedVideo")
    }

    func testCallPCMResamplesHardwareAudioTo16kAndBack() {
        let sourceRate = 48_000.0
        let samples = (0..<480).map { i -> Float in
            sin(Float(i) / 12)
        }
        let wire = CallPCM.encode16k(samples: samples, sourceRate: sourceRate)
        XCTAssertEqual(wire.count, 160 * MemoryLayout<Int16>.size)
        let played = CallPCM.decode16k(wire, targetRate: sourceRate)
        XCTAssertEqual(played.count, 480)
        XCTAssertEqual(CallPCM.sampleRate, 16_000)
    }

    func testCallFrameRoundTripUsesMonotonicSequence() throws {
        let key = CallFrame.deriveKey(secret: Data(repeating: 9, count: 32), room: "room-token-abcdefgh")
        let pcm = Data([1, 2, 3, 4, 5, 6])
        let sealed = try XCTUnwrap(CallFrame.seal(pcm: pcm, sequence: 7, key: key))
        let opened = try XCTUnwrap(CallFrame.open(sealed, key: key))
        XCTAssertEqual(opened.sequence, 7)
        XCTAssertEqual(opened.pcm, pcm)
        XCTAssertNil(CallFrame.open(Data([0, 1]), key: key))
        XCTAssertEqual(CallFrame.roomToken().count >= 16, true)
    }

    func testCallSignalingRoundTripBindsDTLSFingerprint() throws {
        let alice = LocalIdentity.generate()
        let bob = LocalIdentity.generate()
        let sdp = """
        v=0
        o=- 1 1 IN IP4 127.0.0.1
        s=-
        t=0 0
        a=fingerprint:sha-256 11:22:33:44:55:66:77:88:99:00:AA:BB:CC:DD:EE:FF:11:22:33:44:55:66:77:88:99:00:AA:BB:CC:DD:EE:FF
        m=audio 9 UDP/TLS/RTP/SAVPF 111
        """
        let fingerprint = try XCTUnwrap(CallSignaling.extractFingerprint(from: sdp))
        XCTAssertEqual(fingerprint.count, 64)
        var offer = CallSignalMessage(
            callId: "call-1",
            type: "offer",
            sdp: sdp,
            sdpType: "offer",
            fingerprint: fingerprint,
            seq: 1
        )
        offer = try CallSignaling.sign(offer, privateKey: alice.signingPrivate)
        XCTAssertTrue(CallSignaling.verify(offer, publicKey: alice.publicIdentity.signing))
        XCTAssertFalse(CallSignaling.verify(offer, publicKey: bob.publicIdentity.signing))

        let encoded = try CallSignaling.encode(offer)
        let decoded = try CallSignaling.decode(encoded)
        XCTAssertEqual(decoded.type, "offer")
        XCTAssertEqual(decoded.fingerprint, fingerprint)
        XCTAssertTrue(CallSignaling.fingerprintMatchesSDP(decoded))

        let key = CallFrame.sharedKey(CallFrame.freshCallKey())
        let sealed = try CallSignaling.seal(offer, key: key, sequence: 9)
        let opened = try XCTUnwrap(CallSignaling.open(sealed, key: key))
        XCTAssertEqual(opened.sdp, sdp)
        XCTAssertTrue(CallSignaling.verify(opened, publicKey: alice.publicIdentity.signing))

        var tampered = opened
        tampered.sdp = sdp.replacingOccurrences(of: "11:22:33:44", with: "FF:EE:DD:CC")
        XCTAssertFalse(CallSignaling.fingerprintMatchesSDP(tampered))
        XCTAssertFalse(CallSignaling.verify(tampered, publicKey: alice.publicIdentity.signing))

        let ice = try CallSignaling.sign(
            CallSignalMessage(callId: "call-1", type: "ice", candidate: "candidate:1 1 UDP 1 1.1.1.1 9 typ host", sdpMid: "0", sdpMLineIndex: 0, fingerprint: fingerprint, seq: 2),
            privateKey: alice.signingPrivate
        )
        XCTAssertTrue(CallSignaling.verify(ice, publicKey: alice.publicIdentity.signing))
        XCTAssertEqual(CallSignaling.stunServers.count, 3)
        XCTAssertFalse(CallSignaling.stunServers.contains(where: { $0.contains("turn:") }))
    }

    func testCallFallbackMachineTimesOutThenRelayAndHangup() {
        var machine = CallFallbackMachine()
        machine.start(nowMs: 1_000)
        XCTAssertEqual(machine.phase, .connecting)
        XCTAssertEqual(machine.statusTR, "Doğrudan bağlantı kuruluyor")
        XCTAssertFalse(machine.tick(nowMs: 1_000 + 6_999))
        XCTAssertEqual(machine.phase, .connecting)
        XCTAssertTrue(machine.tick(nowMs: 1_000 + 7_000))
        XCTAssertEqual(machine.phase, .fallback)
        XCTAssertTrue(machine.usesRelayMedia)
        XCTAssertEqual(machine.statusTR, "Relay üzerinden")
        machine.hangup()
        XCTAssertEqual(machine.phase, .ended)

        var connected = CallFallbackMachine()
        connected.start(nowMs: 50)
        connected.iceConnected()
        XCTAssertEqual(connected.phase, .p2p)
        XCTAssertEqual(connected.statusTR, "Doğrudan bağlantı")
        XCTAssertFalse(connected.tick(nowMs: 50_000))
        connected.iceFailed()
        XCTAssertEqual(connected.phase, .fallback)
        connected.peerRequestedFallback()
        XCTAssertEqual(connected.phase, .fallback)
    }

    func testRelayConfigAndStunOnlyIceFallback() {
        XCTAssertEqual(KodeRelayConfig.workerName, "kode-relay")
        XCTAssertEqual(KodeRelayConfig.baseURL, KodeRelayConfig.KODE_API_BASE)
        XCTAssertEqual(KodeRelayConfig.linkBase, KodeRelayConfig.KODE_LINK_BASE)
        XCTAssertTrue(KodeRelayConfig.isAcceptedLinkHost("kode-relay.kode-relay.workers.dev"))
        XCTAssertEqual(IceServers.stunOnly.first?.urls, ["stun:stun.cloudflare.com:3478"])
        let parsed = IceServers.parse([
            "iceServers": [
                ["urls": ["stun:stun.cloudflare.com:3478"]],
                [
                    "urls": [
                        "turn:turn.cloudflare.com:3478?transport=udp",
                        "turns:turn.cloudflare.com:443?transport=tcp",
                    ],
                    "username": "user",
                    "credential": "pass",
                ],
            ],
        ])
        XCTAssertEqual(parsed.count, 2)
        XCTAssertEqual(parsed[1].username, "user")
        XCTAssertEqual(IceServers.parse([:]), IceServers.stunOnly)
    }

    func testCallSessionBuffersEarlyIceAndConnectsCaller() {
        var caller = CallSessionMachine()
        caller.begin(role: .caller, callId: "call-9", nowMs: 1_000)
        caller.markAnsweredByCaller()
        XCTAssertEqual(caller.phase, .connecting)

        let ice = CallSignalMessage(callId: "call-9", type: "ice", candidate: "candidate:1", sdpMid: "0", sdpMLineIndex: 0, seq: 2)
        XCTAssertEqual(caller.ingest(ice), .buffered)
        let answer = CallSignalMessage(callId: "call-9", type: "answer", sdp: "v=0", sdpType: "answer", fingerprint: String(repeating: "ab", count: 32), seq: 1)
        XCTAssertEqual(caller.ingest(answer), .buffered)

        let ready = caller.markLocalReady()
        XCTAssertEqual(ready.map(\.type), ["answer"])
        XCTAssertEqual(caller.pending.map(\.type), ["ice"])

        let flushedIce = caller.markRemoteDescriptionSet()
        XCTAssertEqual(flushedIce.map(\.seq), [2])
        XCTAssertTrue(caller.pending.isEmpty)

        XCTAssertEqual(caller.ingest(answer), .drop)
        caller.rememberLocalSDP(CallSignalMessage(callId: "call-9", type: "offer", seq: 1))
        XCTAssertTrue(caller.shouldRetransmitSDP)
        caller.iceConnected()
        XCTAssertEqual(caller.phase, .connected)
        XCTAssertTrue(caller.callerDidConnect)
        XCTAssertEqual(caller.statusTR, "Doğrudan bağlantı")
        XCTAssertFalse(caller.shouldRetransmitSDP)
    }

    func testCallSessionIgnoresWrongCallIdAndConvergesOnFallback() {
        var callee = CallSessionMachine()
        callee.begin(role: .callee, callId: "call-a", nowMs: 50)
        _ = callee.markLocalReady()
        let foreign = CallSignalMessage(callId: "other", type: "offer", sdp: "v=0", seq: 1)
        XCTAssertEqual(callee.ingest(foreign), .drop)

        XCTAssertTrue(callee.tick(nowMs: 50 + 7_000))
        XCTAssertEqual(callee.transport.phase, .fallback)
        XCTAssertEqual(callee.phase, .connected)
        XCTAssertEqual(callee.statusTR, "Relay üzerinden")

        var peer = CallSessionMachine()
        peer.begin(role: .caller, callId: "call-a", nowMs: 80)
        peer.markAnsweredByCaller()
        peer.peerRequestedFallback()
        XCTAssertEqual(peer.transport.phase, .fallback)
        XCTAssertEqual(peer.statusTR, "Relay üzerinden")
        peer.hangup()
        XCTAssertEqual(peer.phase, .ended)
        XCTAssertEqual(peer.ingest(CallSignalMessage(callId: "call-a", type: "ice", candidate: "x", seq: 3)), .drop)
    }

    func testDeliveryMetricsStayOffUntilDebugFlag() {
        KODEDebug.deliveryTiming = false
        DeliveryMetrics.reset()
        DeliveryMetrics.mark("send", startedAt: Date().addingTimeInterval(-0.2), detail: "ws")
        XCTAssertTrue(DeliveryMetrics.snapshot().isEmpty)
        KODEDebug.deliveryTiming = true
        DeliveryMetrics.mark("send", startedAt: Date().addingTimeInterval(-0.05), detail: "ws")
        XCTAssertEqual(DeliveryMetrics.snapshot().count, 1)
        KODEDebug.deliveryTiming = false
        DeliveryMetrics.reset()
    }

    func testSharedLimitsMatchProductCaps() {
        XCTAssertEqual(KodeLimits.groupMembersMax, 8)
        XCTAssertEqual(KodeLimits.voiceParticipantsMax, 8)
        XCTAssertEqual(KodeLimits.simultaneousCamerasMax, 4)
        XCTAssertEqual(KodeLimits.roomsPerAlanMax, 8)
        XCTAssertEqual(KodeLimits.alanMembersMax, 50)
        XCTAssertEqual(KodeLimits.cameraWidthPx, 320)
        XCTAssertEqual(KodeLimits.cameraFps, 9)
    }

    func testCallMediaKeyRotatesAndStaysBoundToRoom() {
        let callKey = CallFrame.freshCallKey()
        let first = CallMediaKey.derive(callKey: callKey, room: "room-a", epoch: 1)
        let again = CallMediaKey.derive(callKey: callKey, room: "room-a", epoch: 1)
        let otherRoom = CallMediaKey.derive(callKey: callKey, room: "room-b", epoch: 1)
        XCTAssertEqual(first, again)
        XCTAssertEqual(first.count, 32)
        XCTAssertNotEqual(first, otherRoom)
        let rotated = CallMediaKey.rotate(callKey: callKey, room: "room-a", epoch: 1)
        XCTAssertEqual(rotated.epoch, 2)
        XCTAssertNotEqual(rotated.key, first)
        XCTAssertEqual(CallMediaKey.keyIndex(for: 1), 0)
        XCTAssertEqual(CallMediaKey.keyIndex(for: 2), 1)
        XCTAssertEqual(CallMediaKey.keyIndex(for: 16), 15)
        XCTAssertEqual(CallMediaKey.keyIndex(for: 17), 0)
    }

    func testSFUNeverSelectedWithoutFrameE2EE() {
        XCTAssertEqual(CallTransportPolicy.choose(sfuAvailable: true, frameE2EEReady: true), .sfu)
        XCTAssertEqual(CallTransportPolicy.choose(sfuAvailable: true, frameE2EEReady: false), .p2p)
        XCTAssertEqual(CallTransportPolicy.choose(sfuAvailable: false, frameE2EEReady: true), .p2p)
        XCTAssertEqual(CallTransportPolicy.choose(sfuAvailable: true, frameE2EEReady: true, preferSFU: false), .p2p)
    }

    func testLateJoinerPullsAndLeaveClosesTracks() {
        let audioA = SFURosterTrack(trackName: "kode-audio", kind: "audio")
        let audioB = SFURosterTrack(trackName: "kode-audio", kind: "audio")
        let onlyA = SFURosterSnapshot(
            room: "alan",
            participants: [
                SFURosterParticipant(identity: "aa", sessionId: "sess-a", cameraOn: false, screenShare: false, tracks: [audioA]),
            ],
            cameras: 0,
            epoch: 1
        )
        XCTAssertTrue(SFUPullPlan.tracksToPull(snapshot: onlyA, localIdentity: "aa", alreadyPulled: []).isEmpty)

        let both = SFURosterSnapshot(
            room: "alan",
            participants: [
                SFURosterParticipant(identity: "aa", sessionId: "sess-a", cameraOn: false, screenShare: false, tracks: [audioA]),
                SFURosterParticipant(identity: "bb", sessionId: "sess-b", cameraOn: false, screenShare: false, tracks: [audioB]),
            ],
            cameras: 0,
            epoch: 2
        )
        let aPulls = SFUPullPlan.tracksToPull(snapshot: both, localIdentity: "aa", alreadyPulled: [])
        let bPulls = SFUPullPlan.tracksToPull(snapshot: both, localIdentity: "bb", alreadyPulled: [])
        XCTAssertEqual(aPulls, [SFUPullPlan.TrackRef(sessionId: "sess-b", trackName: "kode-audio")])
        XCTAssertEqual(bPulls, [SFUPullPlan.TrackRef(sessionId: "sess-a", trackName: "kode-audio")])

        let pulledByA: Set<String> = ["sess-b|kode-audio", "sess-c|kode-audio"]
        let afterCLeaves = SFUPullPlan.tracksToClose(snapshot: both, localIdentity: "aa", alreadyPulled: pulledByA)
        XCTAssertEqual(afterCLeaves, [SFUPullPlan.TrackRef(sessionId: "sess-c", trackName: "kode-audio")])
        XCTAssertTrue(SFUPullPlan.tracksToPull(snapshot: both, localIdentity: "aa", alreadyPulled: ["sess-b|kode-audio"]).isEmpty)
        XCTAssertFalse(SFUPullPlan.rotatesMediaKeyOnRosterChange(contactID: "a:alan:room"))
        XCTAssertFalse(SFUPullPlan.rotatesMediaKeyOnRosterChange(contactID: "g:group"))
        XCTAssertTrue(SFUPullPlan.rotatesMediaKeyOnRosterChange(contactID: "friend-1"))
        // 1:1 SFU calls must not rotate keys when the second peer joins (prevents startup key desync),
        // only when a peer departs.
        XCTAssertFalse(SFUPullPlan.shouldRotateMediaKey(contactID: "friend-1", previousCount: 0, currentCount: 1))
        XCTAssertFalse(SFUPullPlan.shouldRotateMediaKey(contactID: "friend-1", previousCount: 1, currentCount: 2))
        XCTAssertTrue(SFUPullPlan.shouldRotateMediaKey(contactID: "friend-1", previousCount: 2, currentCount: 1))
        XCTAssertFalse(SFUPullPlan.shouldRotateMediaKey(contactID: "a:alan:room", previousCount: 2, currentCount: 1))
        XCTAssertFalse(SFUPullPlan.shouldRotateMediaKey(contactID: "g:group", previousCount: 2, currentCount: 1))

        var room = FakeSFURoom(room: "group")
        room.join(identity: "aa", sessionId: "sess-a")
        XCTAssertTrue(room.pulledKeys(for: "aa").isEmpty)
        room.join(identity: "bb", sessionId: "sess-b")
        XCTAssertEqual(room.pulledKeys(for: "aa"), ["sess-b|kode-audio"])
        XCTAssertEqual(room.pulledKeys(for: "bb"), ["sess-a|kode-audio"])
        room.join(identity: "cc", sessionId: "sess-c")
        room.leave(identity: "cc")
        XCTAssertEqual(room.closedKeys(for: "aa"), ["sess-c|kode-audio"])
        XCTAssertEqual(room.pulledKeys(for: "aa"), ["sess-b|kode-audio"])
        XCTAssertFalse(room.pulledKeys(for: "bb").contains("sess-c|kode-audio"))
    }

    func testViewOncePhotoStateAndPointerSize() {
        XCTAssertTrue(ViewOncePhoto.canOpen(outgoing: false, opened: false, hasMedia: true))
        XCTAssertFalse(ViewOncePhoto.canOpen(outgoing: true, opened: false, hasMedia: true))
        XCTAssertFalse(ViewOncePhoto.canOpen(outgoing: false, opened: true, hasMedia: true))
        XCTAssertFalse(ViewOncePhoto.canOpen(outgoing: false, opened: false, hasMedia: false))
        XCTAssertEqual(ViewOncePhoto.label(opened: false), "Tek seferlik fotoğraf")
        XCTAssertEqual(ViewOncePhoto.label(opened: true), "Açıldı")
        let wire = ViewOncePhotoWire(mediaID: String(repeating: "a", count: 32), key: Data(repeating: 7, count: 32), caption: "selam")
        let encoded = try! JSONEncoder().encode(wire)
        XCTAssertTrue(ViewOncePhoto.pointerFitsEnvelope(encoded.count))
        XCTAssertFalse(ViewOncePhoto.pointerFitsEnvelope(70_000))
        XCTAssertEqual(ViewOncePhoto.maxSide, 1600)
        XCTAssertEqual(ViewOncePhoto.jpegQuality, 0.7)
    }

    func testContactDisplayNameFallsBackToKodeADI() {
        XCTAssertEqual(ContactDisplayName.shown(nickname: "Can", displayName: "Noyan", username: "noyan", id: "abc"), "Can")
        XCTAssertEqual(ContactDisplayName.shown(nickname: "", displayName: "Noyan", username: "noyan", id: "abc"), "Noyan")
        XCTAssertEqual(ContactDisplayName.shown(nickname: "", displayName: "", username: "noyan", id: "abc"), "noyan")
        XCTAssertEqual(ContactDisplayName.shown(nickname: "", displayName: "abc", username: "noyan", id: "abc"), "noyan")
        XCTAssertEqual(ContactDisplayName.shown(nickname: "", displayName: "", username: "", id: "abc"), "Arkadaş")
    }

    func testSharedCallRingsOnceAndStopsOnEnd() {
        XCTAssertTrue(SharedCallRing.ringsOnJoin(contactID: "g:crew"))
        XCTAssertTrue(SharedCallRing.announcesJoin(contactID: "g:crew"))
        XCTAssertFalse(SharedCallRing.ringsOnJoin(contactID: "a:alan:room"))
        XCTAssertFalse(SharedCallRing.announcesJoin(contactID: "a:alan:room"))
        XCTAssertFalse(SharedCallRing.ringsOnJoin(contactID: "peer-1"))
        XCTAssertTrue(SharedCallRing.shouldPresent(event: .ring, callID: "c1", seen: [], alreadyInCall: false, alreadyRinging: false, contactID: "g:crew"))
        XCTAssertFalse(SharedCallRing.shouldPresent(event: .ring, callID: "c1", seen: [], alreadyInCall: false, alreadyRinging: false, contactID: "a:alan:room"))
        XCTAssertFalse(SharedCallRing.shouldPresent(event: .ring, callID: "c1", seen: ["c1"], alreadyInCall: false, alreadyRinging: false))
        XCTAssertFalse(SharedCallRing.shouldPresent(event: .ring, callID: "c1", seen: [], alreadyInCall: true, alreadyRinging: false))
        XCTAssertFalse(SharedCallRing.shouldPresent(event: .ring, callID: "c1", seen: [], alreadyInCall: false, alreadyRinging: true))
        XCTAssertTrue(SharedCallRing.shouldStopRinging(event: .end, callID: "c1", ringingCallID: "c1"))
        XCTAssertFalse(SharedCallRing.shouldStopRinging(event: .end, callID: "c2", ringingCallID: "c1"))
        XCTAssertFalse(SharedCallRing.playsRingback(shared: true))
        XCTAssertTrue(SharedCallRing.playsRingback(shared: false))
        XCTAssertTrue(SharedCallRing.stopsToneOnConnect())
        XCTAssertEqual(CallAudioRouteLogic.initialOutput(video: false, headsetAvailable: false, shared: true), .speaker)
        XCTAssertEqual(CallAudioRouteLogic.initialOutput(video: false, headsetAvailable: false, shared: false), .receiver)
        XCTAssertEqual(CallAudioRouteLogic.initialOutput(video: false, headsetAvailable: true, shared: true), .headset)
    }

    func testRosterRemoteTracksAndCameraSlots() {
        let snapshot = SFURosterSnapshot(
            room: "room",
            participants: [
                SFURosterParticipant(identity: "aa", sessionId: "s1", cameraOn: true, screenShare: false, tracks: [
                    SFURosterTrack(trackName: "audio", kind: "audio"),
                    SFURosterTrack(trackName: "video", kind: "video"),
                ]),
                SFURosterParticipant(identity: "bb", sessionId: "s2", cameraOn: false, screenShare: true, tracks: [
                    SFURosterTrack(trackName: "audio", kind: "audio"),
                    SFURosterTrack(trackName: "screen", kind: "screen"),
                ]),
            ],
            cameras: 2,
            epoch: 3
        )
        let remote = snapshot.remoteTracks(excluding: "aa")
        XCTAssertEqual(remote.count, 2)
        XCTAssertEqual(remote.first?.sessionId, "s2")
        XCTAssertTrue(snapshot.cameraSlotsFree)
    }

    func testEmojiSearchAndAnyEmojiReaction() {
        XCTAssertTrue(EmojiSearch.search("kalp").contains("❤️"))
        XCTAssertTrue(EmojiSearch.search("").contains("😀"))
        XCTAssertTrue(EmojiSearch.isReaction("🔥"))
        XCTAssertTrue(EmojiSearch.isReaction("🫶"))
        XCTAssertFalse(EmojiSearch.isReaction("hello"))
    }

    func testGroupMailboxAndMemberCap() throws {
        let key = GroupCrypto.freshKey()
        let a = GroupCrypto.mailboxToken(groupKey: key, epochHour: 10)
        let b = GroupCrypto.mailboxToken(groupKey: key, epochHour: 10)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 64)
        XCTAssertNotEqual(a, GroupCrypto.mailboxToken(groupKey: key, epochHour: 11))
        let sealed = try GroupCrypto.seal(Data("merhaba grup".utf8), groupKey: key)
        XCTAssertEqual(try GroupCrypto.open(sealed, groupKey: key), Data("merhaba grup".utf8))
        XCTAssertFalse([4096, 16384, 65536].contains(sealed.count))
        XCTAssertGreaterThanOrEqual(sealed.count, 4096)
        let cover = Data(repeating: 7, count: 700_000)
        let paddedCover = try GroupCrypto.seal(cover, groupKey: key)
        XCTAssertEqual(paddedCover.count, 1_048_576 + 28)
        let rawCover = try GroupCrypto.sealRaw(cover, groupKey: key)
        XCTAssertEqual(rawCover.count, cover.count + 28)
        XCTAssertEqual(try GroupCrypto.open(rawCover, groupKey: key), cover)
        XCTAssertEqual(try GroupCrypto.open(paddedCover, groupKey: key), cover)
        let legacyBox = try AES.GCM.seal(Data("eski grup".utf8), using: SymmetricKey(data: key))
        let legacy = try XCTUnwrap(legacyBox.combined)
        XCTAssertEqual(try GroupCrypto.open(legacy, groupKey: key), Data("eski grup".utf8))
        XCTAssertTrue(GroupCrypto.canAddMember(currentCount: 7))
        XCTAssertFalse(GroupCrypto.canAddMember(currentCount: 8))
        XCTAssertEqual(GroupRole.admin.turkishLabel, "Yönetici")
        XCTAssertEqual(GroupRole.moderator.turkishLabel, "Moderatör")
        XCTAssertEqual(GroupRole.member.turkishLabel, "Üye")
        let unknown = try JSONDecoder().decode(GroupRole.self, from: Data("\"owner\"".utf8))
        XCTAssertEqual(unknown, .member)
    }

    func testFeedFanOutAndVisibilityRequireMutualFriends() {
        let peers = [
            FeedVisibility.Peer(id: "noyan", friendship: "friends", blocked: false),
            FeedVisibility.Peer(id: "pending", friendship: "pendingOut", blocked: false),
            FeedVisibility.Peer(id: "blocked", friendship: "friends", blocked: true),
            FeedVisibility.Peer(id: "incoming", friendship: "pendingIn", blocked: false),
        ]
        XCTAssertEqual(FeedVisibility.fanOutIDs(peers), ["noyan"])
        XCTAssertTrue(FeedVisibility.canShow(authorID: "core", viewerID: "core", friendship: nil, blocked: false))
        XCTAssertTrue(FeedVisibility.canShow(authorID: "noyan", viewerID: "core", friendship: "friends", blocked: false))
        XCTAssertFalse(FeedVisibility.canShow(authorID: "noyan", viewerID: "core", friendship: "pendingOut", blocked: false))
        XCTAssertFalse(FeedVisibility.canShow(authorID: "noyan", viewerID: "core", friendship: "friends", blocked: true))
        XCTAssertTrue(FeedVisibility.needsRepair(hasKey: false, decrypted: false))
        XCTAssertTrue(FeedVisibility.needsRepair(hasKey: true, decrypted: false))
        XCTAssertFalse(FeedVisibility.needsRepair(hasKey: true, decrypted: true))
    }

    func testAlanInviteLinksAndFeedTTL() {
        XCTAssertEqual(AlanInvite.code(from: "kode://alan/abcd1234"), "ABCD1234")
        XCTAssertTrue(AlanInvite.isWellFormed("ABCD1234"))
        XCTAssertTrue(AlanInvite.isWellFormed("AB12CD"))
        XCTAssertEqual(AlanInvite.link(for: "abcd1234"), "kode://a/ABCD1234")
        XCTAssertEqual(AlanInvite.code(from: "https://k.kode-relay.workers.dev/a/ABCD1234"), "ABCD1234")
        XCTAssertEqual(KodeLink.parse("https://k.kode-relay.workers.dev/kaan_1"), .profile("kaan_1"))
        XCTAssertEqual(KodeLink.parse("https://k.kode-relay.workers.dev/a/abcd1234"), .alan("ABCD1234"))
        XCTAssertEqual(KodeLink.parse("kode://u/kaan_1"), .profile("kaan_1"))
        XCTAssertEqual(KodeLink.profileURL(username: "kaan_1"), "https://k.kode-relay.workers.dev/kaan_1")
        XCTAssertEqual(KodeLink.alanURL(slug: "abcd1234"), "https://k.kode-relay.workers.dev/a/ABCD1234")
        XCTAssertEqual(AlanInvite.code(from: "MBY2QQ"), "MBY2QQ")
        XCTAssertEqual(AlanInvite.code(from: "kode://alan/MBY2QQ"), "MBY2QQ")
        XCTAssertEqual(AlanInvite.code(from: "kode://a/mby2qq"), "MBY2QQ")
        XCTAssertEqual(KodeLink.parse("https://k.kode-relay.workers.dev/a/MBY2QQ"), .alan("MBY2QQ"))
        XCTAssertEqual(KodeLink.parse("kode://alan/MBY2QQ"), .alan("MBY2QQ"))
        XCTAssertEqual(KodeLink.alanURL(slug: "mby2qq"), "https://k.kode-relay.workers.dev/a/MBY2QQ")
        XCTAssertNil(AlanInvite.code(from: "ABC"))
        XCTAssertEqual(ChatKodeLink.alanCode(in: "gel https://k.kode-relay.workers.dev/a/MBY2QQ"), "MBY2QQ")
        XCTAssertEqual(ChatKodeLink.alanCode(in: "kode://alan/MBY2QQ"), "MBY2QQ")
        XCTAssertNil(ChatKodeLink.alanCode(in: "Hikayene Spark gönderdi"))
        XCTAssertNil(ChatKodeLink.alanCode(in: "Hikayene kıvılcım gönderdi"))
        XCTAssertEqual(ChatKodeLink.profileUsername(in: "https://k.kode-relay.workers.dev/kaan_1"), "kaan_1")
        XCTAssertNil(ChatKodeLink.profileUsername(in: "https://k.kode-relay.workers.dev/a/MBY2QQ"))
        XCTAssertEqual(ChatKodeLink.profileUsername(in: "kode://u/kaan_1"), "kaan_1")
        for word in ["naber", "Hikayene", "napoypmn", "Titreşim", "kaan_1", "MBY2QQ"] {
            XCTAssertNil(ChatKodeLink.profileUsername(in: word), word)
            XCTAssertNil(ChatKodeLink.alanCode(in: word), word)
            XCTAssertFalse(ChatKodeLink.isRemoteMediaMessage(word), word)
        }
        XCTAssertNil(ChatKodeLink.profileUsername(in: "naber napoypmn"))
        XCTAssertNil(ChatRenderRules.contactCardUsername(kind: "text", payloadJSON: "naber"))
        XCTAssertNil(ChatRenderRules.contactCardUsername(kind: "text", payloadJSON: nil))
        XCTAssertEqual(ChatRenderRules.contactCardUsername(kind: "invite", payloadJSON: "{\"card\":\"contact\",\"username\":\"kaan_1\"}"), "kaan_1")
        XCTAssertTrue(ChatRenderRules.isLegacyNudge(kind: "nudge", text: "Titreşim"))
        XCTAssertTrue(ChatRenderRules.isLegacyNudge(kind: "text", text: "Titreşim"))
        XCTAssertTrue(ChatRenderRules.isLegacyNudge(kind: "text", text: "Yo-yo sana titreşim gönderdi"))
        XCTAssertTrue(ChatRenderRules.isLegacyNudge(kind: "nudge", text: "Spark titreşim"))
        XCTAssertTrue(ChatRenderRules.isLegacyNudge(kind: "text", text: "Spark titreşim gönderdin"))
        XCTAssertTrue(ChatRenderRules.isLegacyNudge(kind: "text", text: "Lightning"))
        XCTAssertTrue(ChatRenderRules.isLegacyNudge(kind: "text", text: "Lightning gönderdin"))
        XCTAssertTrue(ChatRenderRules.isLegacyNudge(kind: "text", text: "Lightning gönderdi"))
        XCTAssertFalse(ChatRenderRules.isLegacyNudge(kind: "text", text: "naber"))
        XCTAssertNil(ChatKodeLink.alanCode(in: "Hikayene Spark gönderdi"))
        XCTAssertNil(ChatKodeLink.profileUsername(in: "https://example.com/naber"))
        XCTAssertTrue(ChatKodeLink.isRemoteMediaMessage("https://static.klipy.com/a.gif"))
        let mediaKey = Data(repeating: 7, count: 32).base64EncodedString()
        let voiceCard = "kode-media:abc123:\(mediaKey):voice.m4a"
        let photoCard = "kode-media:abc123:\(mediaKey):photo.jpg"
        for chatType in ["direct", "group", "alan"] {
            XCTAssertFalse(ChatRenderRules.showsAsPlainText(kind: "text", text: voiceCard), chatType)
            XCTAssertFalse(ChatRenderRules.showsAsPlainText(kind: "text", text: photoCard), chatType)
            XCTAssertEqual(ChatRenderRules.mediaDisplay(text: voiceCard), .voice, chatType)
            XCTAssertTrue(ChatRenderRules.isVoiceMedia(voiceCard), chatType)
        }
        XCTAssertTrue(ChatRenderRules.showsAsPlainText(kind: "text", text: "naber"))
        XCTAssertFalse(ChatRenderRules.showsAsPlainText(kind: "text", text: "kode-media:broken"))
        XCTAssertEqual(TelsizLifecycle.maxDuration, 120)
        XCTAssertTrue(TelsizLifecycle.shouldAutoStop(duration: 120))
        XCTAssertFalse(TelsizLifecycle.shouldAutoStop(duration: 12))
        let ended = Date(timeIntervalSince1970: 2_000)
        XCTAssertFalse(TelsizLifecycle.shouldDestructAfterPlayback(playbackEndedAt: ended, lastReplayAt: nil, now: ended.addingTimeInterval(4)))
        XCTAssertFalse(TelsizLifecycle.shouldDestructAfterPlayback(playbackEndedAt: ended, lastReplayAt: nil, now: ended.addingTimeInterval(5)))
        XCTAssertFalse(TelsizLifecycle.shouldDestructAfterPlayback(playbackEndedAt: ended, lastReplayAt: ended.addingTimeInterval(1), now: ended.addingTimeInterval(6)))
        XCTAssertEqual(TelsizLifecycle.destroyedCopy, "Ses İzi mesajı imha edildi")
        XCTAssertEqual(TelsizLifecycle.listenedCopy, "Dinlendi")
        XCTAssertEqual(CallTimelineCopy.line(missed: false, outgoing: false, duration: 120), "Gelen arama · 2 dk")
        XCTAssertEqual(CallTimelineCopy.line(missed: false, outgoing: true, duration: 118), "Giden arama · 2 dk")
        XCTAssertEqual(CallTimelineCopy.line(missed: true, outgoing: false, duration: 0), "Cevapsız arama")
        XCTAssertEqual(NotificationCopy.action(kind: "spark", text: "hikâyene Spark gönderdi"), "Spark gönderdi ✨")
        XCTAssertFalse(NotificationCopy.belongsInInbox(kind: "groupInvite"))
        XCTAssertFalse(NotificationCopy.belongsInInbox(kind: "alanInvite"))
        XCTAssertTrue(NotificationCopy.belongsInInbox(kind: "spark"))
        XCTAssertTrue(NotificationCopy.belongsInInbox(kind: "nudge"))
        XCTAssertTrue(NotificationCopy.belongsInInbox(kind: "friend"))
        XCTAssertTrue(NotificationCopy.belongsInInbox(kind: "missed"))
        XCTAssertEqual(NotificationCopy.action(kind: "nudge", text: "Titreşim"), "Lightning gönderdi ⚡")
        XCTAssertFalse(NotificationCopy.action(kind: "spark", text: "Ayşe hikâyene Spark gönderdi").contains("Ayşe"))
        let stamp = Date(timeIntervalSince1970: 5_000)
        XCTAssertEqual(NotificationCopy.relativeTime(from: stamp, now: stamp.addingTimeInterval(10)), "şimdi")
        XCTAssertEqual(NotificationCopy.relativeTime(from: stamp, now: stamp.addingTimeInterval(5 * 60)), "5 dk")
        XCTAssertTrue(ScreenShareSafety.shareContinues(liveActivityStarted: false, appGroupAvailable: false))
        let fallback = ScreenShareSafety.resolvedContainer(groupURL: nil, fallbackRoot: URL(fileURLWithPath: "/tmp/kode"))
        XCTAssertEqual(fallback.path, "/tmp/kode/kode-screenshare-fallback")
        XCTAssertEqual(
            ScreenShareSafety.resolvedContainer(groupURL: URL(fileURLWithPath: "/tmp/group"), fallbackRoot: URL(fileURLWithPath: "/tmp/kode")).path,
            "/tmp/group"
        )
        XCTAssertEqual(KodeLinkConfig.KODE_LINK_BASE, "https://k.kode-relay.workers.dev")
        XCTAssertTrue(CallSignaling.allowedTypes.contains("screen"))
        let created = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(FeedTTL.expiry(kind: "story", createdAt: created).timeIntervalSince(created), 12 * 60 * 60)
        XCTAssertEqual(FeedTTL.expiry(kind: "post", createdAt: created).timeIntervalSince(created), 24 * 60 * 60)
    }

    func testNudgePolicyCooldownAndMinuteCap() {
        let start = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(NudgePolicy.evaluate(sentAt: [], now: start).allowed)
        let afterOne = NudgePolicy.evaluate(sentAt: [start], now: start.addingTimeInterval(5))
        XCTAssertFalse(afterOne.allowed)
        XCTAssertEqual(afterOne.retryAfter, 10, accuracy: 0.01)
        XCTAssertTrue(NudgePolicy.evaluate(sentAt: [start], now: start.addingTimeInterval(15)).allowed)
        let three = [start, start.addingTimeInterval(15), start.addingTimeInterval(30)]
        let cooling = NudgePolicy.evaluate(sentAt: three, now: start.addingTimeInterval(40))
        XCTAssertFalse(cooling.allowed)
        XCTAssertEqual(cooling.retryAfter, 5, accuracy: 0.01)
        let capped = NudgePolicy.evaluate(sentAt: three, now: start.addingTimeInterval(45))
        XCTAssertFalse(capped.allowed)
        XCTAssertEqual(capped.retryAfter, 15, accuracy: 0.01)
        XCTAssertTrue(NudgePolicy.evaluate(sentAt: three, now: start.addingTimeInterval(60)).allowed)
        XCTAssertEqual(NudgePolicy.countdownLabel(4.2), "5")
    }

    func testSparkStoreUsesSingleTestPriceConstant() {
        XCTAssertEqual(SparkStoreCatalog.sparkAvatarItemID, "spark_avatar")
        XCTAssertEqual(SparkStoreCatalog.sparkAvatarFinalPrice, 50)
        XCTAssertEqual(SparkStoreCatalog.sparkAvatarTestPrice, 3)
        XCTAssertEqual(SparkStoreCatalog.sparkAvatarPrice, SparkStoreCatalog.sparkAvatarTestPrice)
        XCTAssertEqual(SparkStoreCatalog.mistikAvatarItemID, "spark_avatar_mistik")
        XCTAssertEqual(SparkStoreCatalog.mistikAvatarPrice, 3)
        XCTAssertEqual(SparkStoreCatalog.requiredItemID(forAvatarPreset: "spark"), "spark_avatar")
        XCTAssertEqual(SparkStoreCatalog.requiredItemID(forAvatarPreset: "mistik"), "spark_avatar_mistik")
        XCTAssertNil(SparkStoreCatalog.requiredItemID(forAvatarPreset: "classic_1"))
        XCTAssertTrue(SparkStoreCatalog.isSparkPremiumPreset("mistik"))
        XCTAssertTrue(SparkStoreCatalog.isMistikPreset("mistik"))
        XCTAssertFalse(SparkStoreCatalog.isMistikPreset("spark"))
    }

    func testMistikStickerWireAndOwnershipEnforcement() {
        XCTAssertEqual(MistikSticker.current.count, 10)
        XCTAssertEqual(MistikSticker.legacy.count, 10)
        XCTAssertEqual(MistikSticker.all.count, 20)
        XCTAssertEqual(Set(MistikSticker.all.map(\.id)).count, 20)
        XCTAssertEqual(MistikSticker.find(id: "selam")?.assetName, "MistikPose_selam")
        XCTAssertEqual(MistikSticker.find(id: "hazir")?.caption, "Hazırım!")
        XCTAssertEqual(MistikSticker.legacy.map(\.assetName), [
            "MistikPose_selam", "MistikPose_naber", "MistikPose_kahve", "MistikPose_oley", "MistikPose_hahaha",
            "MistikPose_bayildim", "MistikPose_yokartik", "MistikPose_tamamdir", "MistikPose_geliyorum", "MistikPose_hazir",
        ])
        for sticker in MistikSticker.all {
            let encoded = KODEStickerWire.encode(sticker)
            XCTAssertEqual(KODEStickerWire.parse(encoded), sticker)
            XCTAssertEqual(KODEStickerWire.previewText(for: encoded), "Sparkle Mıstık · \(sticker.caption)")
        }
        XCTAssertNil(KODEStickerWire.parse("merhaba"))
        XCTAssertNil(KODEStickerWire.parse("[[kode:sticker:mistik:olmayan]]"))
        XCTAssertFalse(KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: []))
        XCTAssertFalse(KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: [SparkStoreCatalog.sparkAvatarItemID]))
        XCTAssertTrue(KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: [SparkStoreCatalog.mistikAvatarItemID]))
    }

    func testWorldStoryGroupingAndNavigation() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let slots = WorldStories.groupByAuthor([
            (id: "s2", authorID: "alice", createdAt: t0.addingTimeInterval(120)),
            (id: "s3", authorID: "bob", createdAt: t0.addingTimeInterval(60)),
            (id: "s1", authorID: "alice", createdAt: t0),
        ])
        XCTAssertEqual(slots, [
            WorldStories.AuthorSlot(authorID: "alice", storyIDs: ["s1", "s2"]),
            WorldStories.AuthorSlot(authorID: "bob", storyIDs: ["s3"]),
        ])

        let c0 = WorldStories.Cursor(authorIndex: 0, storyIndex: 0)
        XCTAssertEqual(WorldStories.stepNext(from: c0, in: slots), WorldStories.Cursor(authorIndex: 0, storyIndex: 1))
        XCTAssertEqual(WorldStories.stepNext(from: .init(authorIndex: 0, storyIndex: 1), in: slots), WorldStories.Cursor(authorIndex: 1, storyIndex: 0))
        XCTAssertNil(WorldStories.stepNext(from: .init(authorIndex: 1, storyIndex: 0), in: slots))

        XCTAssertEqual(WorldStories.stepPrevious(from: .init(authorIndex: 1, storyIndex: 0), in: slots), WorldStories.Cursor(authorIndex: 0, storyIndex: 1))
        XCTAssertEqual(WorldStories.stepPrevious(from: .init(authorIndex: 0, storyIndex: 1), in: slots), WorldStories.Cursor(authorIndex: 0, storyIndex: 0))
        XCTAssertEqual(WorldStories.stepPrevious(from: c0, in: slots), c0)

        XCTAssertEqual(WorldStories.relativeAgeTurkish(createdAt: t0, now: t0.addingTimeInterval(20)), "Az önce")
        XCTAssertEqual(WorldStories.relativeAgeTurkish(createdAt: t0, now: t0.addingTimeInterval(300)), "5 dk")
        XCTAssertEqual(WorldStories.relativeAgeTurkish(createdAt: t0, now: t0.addingTimeInterval(7200)), "2 sa")
    }

    func testWorldStoryModerationConstants() {
        XCTAssertEqual(WorldStories.dailyLimit, 10)
        XCTAssertEqual(WorldStories.hideAfterReports, 3)
        XCTAssertEqual(WorldStories.ttl, 12 * 60 * 60)
        XCTAssertEqual(WorldStories.reasons, ["uygunsuz", "taciz", "spam", "siddet", "diger"])
        XCTAssertEqual(WorldStories.turkishReason("siddet"), "Şiddet")
        XCTAssertEqual(FeedShareCopy.audienceWorld, "KODE World")
        XCTAssertEqual(FeedShareCopy.audienceFriends, "Kişilerim")
    }

    func testSpotifyPKCEAndPlaybackParsing() {
        let verifier = SpotifyPKCE.verifier()
        XCTAssertGreaterThanOrEqual(verifier.count, 32)
        XCTAssertEqual(SpotifyPKCE.challenge(for: "abc"), SpotifyPKCE.challenge(for: "abc"))
        XCTAssertNotEqual(SpotifyPKCE.challenge(for: "abc"), SpotifyPKCE.challenge(for: "abd"))
        XCTAssertTrue(KodeSpotifyConfig.isConfigured)
        XCTAssertEqual(KodeSpotifyConfig.clientID, "807311f222cc4ba99638ea3093dcd45d")
        XCTAssertEqual(SpotifyPlaybackParse.parse(status: 204, retryAfter: nil, json: nil), .idle)
        XCTAssertEqual(SpotifyPlaybackParse.parse(status: 401, retryAfter: nil, json: nil), .unauthorized)
        XCTAssertEqual(SpotifyPlaybackParse.parse(status: 429, retryAfter: "12", json: nil), .rateLimited(retryAfter: 12))
        XCTAssertEqual(SpotifyPlaybackParse.parse(status: 403, retryAfter: nil, json: ["error": ["message": "User not registered in the Developer Dashboard"]]), .notAllowlisted)
        let json: [String: Any] = [
            "is_playing": true,
            "item": [
                "name": "Karma Police",
                "artists": [["name": "Radiohead"]],
                "external_urls": ["spotify": "https://open.spotify.com/track/1"],
            ],
        ]
        XCTAssertEqual(
            SpotifyPlaybackParse.parse(status: 200, retryAfter: nil, json: json),
            .playing(title: "Karma Police", artist: "Radiohead", url: "https://open.spotify.com/track/1")
        )
    }

    func testCameraCapAndOccupancyChrome() {
        XCTAssertTrue(CallChrome.cameraEnabled(camerasOn: 3, localCameraOn: false))
        XCTAssertFalse(CallChrome.cameraEnabled(camerasOn: 4, localCameraOn: false))
        XCTAssertTrue(CallChrome.cameraEnabled(camerasOn: 4, localCameraOn: true))
        XCTAssertEqual(CallChrome.cameraHint(camerasOn: 4, localCameraOn: false), "Şu anda 4 kamera açık")
        XCTAssertNil(CallChrome.cameraHint(camerasOn: 2, localCameraOn: false))
        XCTAssertEqual(CallChrome.cameraColumns(count: 1), 1)
        XCTAssertEqual(CallChrome.cameraColumns(count: 3), 2)
        XCTAssertNil(CallChrome.occupancyLabel(count: 0))
        XCTAssertEqual(CallChrome.occupancyLabel(count: 2), "2 kişi içeride")
        XCTAssertTrue(CallChrome.isGroupCall(contactID: "g:abc"))
        XCTAssertFalse(CallChrome.isGroupCall(contactID: "KODE-AAAA-BBBB"))
        XCTAssertTrue(CallChrome.showsCompactCallCard(
            contactID: "KODE-AAAA-BBBB",
            localCameraOn: false,
            remoteCameraLive: false,
            remoteJPEG: false,
            localScreenOn: false,
            remoteScreenOn: false,
            screenSharingEnabled: false,
            userExpanded: false
        ))
        XCTAssertFalse(CallChrome.showsCompactCallCard(
            contactID: "KODE-AAAA-BBBB",
            localCameraOn: false,
            remoteCameraLive: true,
            remoteJPEG: false,
            localScreenOn: false,
            remoteScreenOn: false,
            screenSharingEnabled: false,
            userExpanded: false
        ))
        XCTAssertFalse(CallChrome.remoteVideoIsLive(
            trackPresent: true,
            trackEnabled: true,
            usingSFU: true,
            rosterConfirmsRemoteVideo: false
        ))
        XCTAssertTrue(CallChrome.remoteVideoIsLive(
            trackPresent: true,
            trackEnabled: true,
            usingSFU: true,
            rosterConfirmsRemoteVideo: true
        ))
        XCTAssertFalse(CallChrome.rosterConfirmsRemoteVideo(
            participants: [("aa", false, false), ("bb", false, false)],
            localIdentity: "aa",
            kodeID: "KODE"
        ))
        XCTAssertTrue(CallChrome.rosterConfirmsRemoteVideo(
            participants: [("aa", false, false), ("bb", true, false)],
            localIdentity: "aa",
            kodeID: "KODE"
        ))
        XCTAssertTrue(KODEChromePolicy.hidesTabBar(selectedTab: 0, conversationIDs: ["chat:1"], expandedMasa: false))
        XCTAssertFalse(KODEChromePolicy.hidesTabBar(selectedTab: 3, conversationIDs: ["chat:1"], expandedMasa: false))
        XCTAssertFalse(KODEChromePolicy.hidesTabBar(selectedTab: 3, conversationIDs: ["alan:a:1:room"], expandedMasa: false))
        XCTAssertFalse(KODEChromePolicy.hidesTabBar(selectedTab: 3, conversationIDs: ["alan-sahne"], expandedMasa: false))
        XCTAssertTrue(KODEChromePolicy.hidesTabBar(selectedTab: 3, conversationIDs: [], expandedMasa: true))
        XCTAssertFalse(KODEChromePolicy.hidesTabBar(selectedTab: 3, conversationIDs: [], expandedMasa: false))
        XCTAssertTrue(CallChrome.showsCompactCallCard(
            contactID: "g:room",
            localCameraOn: false,
            remoteCameraLive: false,
            remoteJPEG: false,
            localScreenOn: false,
            remoteScreenOn: false,
            screenSharingEnabled: false,
            userExpanded: false
        ) == false)
        XCTAssertEqual(CallChrome.groupID(from: "g:abc"), "abc")
        XCTAssertEqual(CallChrome.alanRoomContactID(alanID: "alan1", roomID: "room2"), "a:alan1:room2")
        XCTAssertEqual(CallChrome.alanRoomIDs(from: "a:alan1:room2")?.alanID, "alan1")
        XCTAssertEqual(CallChrome.alanRoomIDs(from: "a:alan1:room2")?.roomID, "room2")
        XCTAssertEqual(CallChrome.minimizedBarText(elapsed: 75), "Aramada · 01:15")
        let earlier = Date(timeIntervalSince1970: 10)
        let later = Date(timeIntervalSince1970: 20)
        XCTAssertEqual(CallChrome.unreadCount(incomingCreatedAt: [earlier, later], lastRead: earlier, now: later), 1)
        XCTAssertEqual(CallChrome.unreadCount(incomingCreatedAt: [earlier, later], lastRead: nil, now: later), 2)
        let alanKey = Data(repeating: 7, count: 32)
        XCTAssertEqual(GroupCrypto.alanRoomKey(alanKey: alanKey, roomID: "oda"), GroupCrypto.alanRoomKey(alanKey: alanKey, roomID: "oda"))
        XCTAssertNotEqual(GroupCrypto.alanRoomKey(alanKey: alanKey, roomID: "oda"), GroupCrypto.alanRoomKey(alanKey: alanKey, roomID: "diger"))
    }

    func testPresenceRetentionHistoryTypingAndChatExtras() throws {
        XCTAssertEqual(PresenceKind.migrate("available"), .online)
        XCTAssertEqual(PresenceKind.migrate("busy"), .dnd)
        XCTAssertEqual(PresenceRules.afterIdle(current: .online, idle: 10 * 60, manual: false, backgrounded: false), .away)
        XCTAssertEqual(PresenceRules.afterActivity(current: .away, manual: false), .online)
        XCTAssertEqual(PresenceRules.visibleToOthers(.invisible), .offline)
        XCTAssertFalse(PresenceRules.shouldRingIncomingCall(local: .dnd))
        XCTAssertEqual(PresenceRules.clampNote(String(repeating: "a", count: 50)).count, 40)

        let created = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(ConversationRetentionPolicy.expiry(createdAt: created, retention: .days7, sharedThread: true).timeIntervalSince(created), 7 * 24 * 3600)
        XCTAssertEqual(ConversationRetentionPolicy.expiry(createdAt: created, retention: .forever, sharedThread: false, directTTL: 48 * 3600).timeIntervalSince(created), 24 * 3600)
        XCTAssertTrue(ConversationRetentionPolicy.visibleToNewMember(messageAt: created, joinedAt: created.addingTimeInterval(10), shareHistory: false) == false)
        XCTAssertTrue(ConversationRetentionPolicy.needsHistorySync(lastLocalMessageAt: created, now: created.addingTimeInterval(25 * 3600)))

        let admin = Curve25519.Signing.PrivateKey()
        var config = SignedRoomConfig(threadID: "g:1", retention: .days30, shareHistory: true, epoch: 2, adminID: "admin", signature: Data())
        config.signature = try RoomHistoryAuth.sign(RoomHistoryAuth.configCanonical(config), privateKey: admin)
        XCTAssertTrue(RoomHistoryAuth.verifyConfig(config, adminPublicKey: admin.publicKey.rawRepresentation, adminID: "admin"))
        config.retention = .forever
        XCTAssertFalse(RoomHistoryAuth.verifyConfig(config, adminPublicKey: admin.publicKey.rawRepresentation, adminID: "admin"))

        let sender = Curve25519.Signing.PrivateKey()
        var item = SignedHistoryItem(messageID: "m1", senderID: "s", senderName: "Ece", text: "selam", createdAt: 10, signature: Data())
        item.signature = try RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item), privateKey: sender)
        XCTAssertTrue(HistorySync.accept(existingIDs: [], item: item, senderPublicKey: sender.publicKey.rawRepresentation))
        XCTAssertFalse(HistorySync.accept(existingIDs: ["m1"], item: item, senderPublicKey: sender.publicKey.rawRepresentation))
        item.text = "sahte"
        XCTAssertFalse(HistorySync.accept(existingIDs: [], item: item, senderPublicKey: sender.publicKey.rawRepresentation))
        XCTAssertTrue(RoomHistoryAuth.messageCanonical(item, targetID: "other") != RoomHistoryAuth.messageCanonical(item))
        XCTAssertGreaterThan(PollBackoff.failureDelay(attempt: 3, jitter: 0), PollBackoff.failureDelay(attempt: 0, jitter: 0))
        XCTAssertLessThanOrEqual(PollBackoff.failureDelay(attempt: 8, jitter: 0.4), 30)

        XCTAssertEqual(ActivitySignal.throttle, 3)
        XCTAssertEqual(ActivitySignal.expire, 5)
        XCTAssertFalse(ActivitySignal.shouldEmit(presence: "invisible", invisible: true))
        XCTAssertEqual(ActivitySignal.line(names: ["Ece", "Mert"]), "Ece ve Mert yazıyor…")
        XCTAssertEqual(ActivitySignal.line(names: ["A", "B", "C"]), "3 kişi yazıyor…")

        XCTAssertTrue(ChatScrollPolicy.shouldFollowIncoming(distanceFromBottom: 80))
        XCTAssertFalse(ChatScrollPolicy.shouldFollowIncoming(distanceFromBottom: 200))
        XCTAssertEqual(ChatScrollPolicy.pillLabel(count: 3), "↓ 3 yeni mesaj")
        XCTAssertEqual(ChatScrollPolicy.openingAnchor(firstUnreadID: "u1", lastID: "last"), "u1")
        XCTAssertTrue(ChatPinPolicy.canPin(currentCount: 2, alreadyPinned: false))
        XCTAssertFalse(ChatPinPolicy.canPin(currentCount: 3, alreadyPinned: false))
        XCTAssertEqual(MentionParse.query(in: "selam @Ec"), "Ec")
        XCTAssertTrue(MediaSendLimits.allows(bytes: 10, video: true))
        XCTAssertFalse(MediaSendLimits.allows(bytes: 101 * 1024 * 1024, video: true))
        XCTAssertTrue(DeliveryDedup.shouldStore(existingIDs: ["m1"], incomingID: "m2"))
        XCTAssertFalse(DeliveryDedup.shouldStore(existingIDs: ["m1"], incomingID: "m1"))

        let edit = MessageControl.Body(op: "edit", id: "m1", text: "yeni")
        let encoded = MessageControl.encode(edit)
        XCTAssertNotNil(encoded)
        XCTAssertEqual(MessageControl.decode(encoded!), edit)
        XCTAssertNil(MessageControl.decode(Data("merhaba".utf8)))
        XCTAssertTrue(PrivacyShare.canSeePeer(localEnabled: true))
        XCTAssertFalse(PrivacyShare.canSeePeer(localEnabled: false))
        XCTAssertEqual(RadioChrome.state(recording: true, listening: false, connecting: false), "Konuşuyor")
        XCTAssertEqual(RadioChrome.state(recording: false, listening: true, connecting: false), "Dinliyor")
        XCTAssertEqual(RadioChrome.state(recording: false, listening: false, connecting: true), "Bağlanıyor")
        XCTAssertEqual(RadioChrome.state(recording: false, listening: false, connecting: false), "Kapalı")
        let preview = LinkPreviewWire.Card(url: "https://example.com", title: "Örnek")
        let packed = LinkPreviewWire.pack(text: "bak https://example.com", preview: preview)
        XCTAssertEqual(LinkPreviewWire.unpack(packed!)?.preview.title, "Örnek")
        XCTAssertNil(MediaCard.parse("merhaba"))
    }

    func testFeedTTLLabels() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(FeedTTLLabel.text(kind: "post", expiresAt: now.addingTimeInterval(3 * 3600), now: now), "3 sa sonra silinir")
        XCTAssertEqual(FeedTTLLabel.text(kind: "story", expiresAt: now.addingTimeInterval(90), now: now), "1 dk sonra silinir")
        XCTAssertEqual(FeedTTLLabel.authorRemaining(expiresAt: now.addingTimeInterval(5 * 3600 + 120), now: now), "5 sa kaldı")
        XCTAssertEqual(FeedTTLLabel.authorRemaining(expiresAt: now.addingTimeInterval(90), now: now), "1 dk kaldı")
    }

    func testCallAudioRouteLogic() {
        XCTAssertEqual(CallAudioRouteLogic.label(for: .speaker), "Hoparlör")
        XCTAssertEqual(CallAudioRouteLogic.label(for: .receiver), "Ahize")
        XCTAssertEqual(CallAudioRouteLogic.label(for: .headset), "Kulaklık")
        XCTAssertTrue(CallAudioRouteLogic.wantsSpeakerOverride(requested: .speaker, headsetAvailable: false))
        XCTAssertFalse(CallAudioRouteLogic.wantsSpeakerOverride(requested: .speaker, headsetAvailable: true))
        XCTAssertEqual(CallAudioRouteLogic.resolvedOutput(requested: .speaker, headsetAvailable: true, currentIsSpeaker: false), .speaker)
        XCTAssertEqual(CallAudioRouteLogic.afterRouteChange(headsetAvailable: true, outputIsSpeaker: false, previous: .receiver), .headset)
        XCTAssertEqual(CallAudioRouteLogic.afterRouteChange(headsetAvailable: false, outputIsSpeaker: false, previous: .headset), .receiver)
        XCTAssertTrue(CallAudioRouteLogic.shouldReactivateAfterInterruption(ended: true, callActive: true))
        XCTAssertFalse(CallAudioRouteLogic.shouldReactivateAfterInterruption(ended: true, callActive: false))
        XCTAssertEqual(CallAudioRouteLogic.categoryOptions(video: false), ["allowBluetoothHFP", "allowBluetoothA2DP"])
        XCTAssertTrue(CallAudioRouteLogic.categoryOptions(video: true).contains("defaultToSpeaker"))
        XCTAssertEqual(CallAudioRouteLogic.initialOutput(video: false, headsetAvailable: false), .receiver)
        XCTAssertEqual(CallAudioRouteLogic.initialOutput(video: true, headsetAvailable: false), .speaker)
        XCTAssertEqual(CallAudioRouteLogic.initialOutput(video: true, headsetAvailable: true), .headset)
        XCTAssertEqual(CallAudioRouteLogic.initialOutput(video: false, headsetAvailable: false, pad: true), .speaker)
        XCTAssertFalse(CallAudioRouteLogic.hasEarpiece(pad: true))
        XCTAssertEqual(CallAudioRouteLogic.label(for: .receiver, pad: true), "Hoparlör")
        XCTAssertFalse(CallAudioRouteLogic.shouldEnableWebRTCAudio(callKitExpected: true, callKitActivated: false))
        XCTAssertTrue(CallAudioRouteLogic.shouldEnableWebRTCAudio(callKitExpected: true, callKitActivated: true))
        XCTAssertTrue(CallAudioRouteLogic.shouldEnableWebRTCAudio(callKitExpected: false, callKitActivated: false))
        XCTAssertFalse(CallAudioRouteLogic.shouldActivateSessionOurselves(callKitExpected: true, callKitActivated: false))
        XCTAssertTrue(CallAudioRouteLogic.shouldActivateSessionOurselves(callKitExpected: false, callKitActivated: false))
        XCTAssertTrue(CallAudioRouteLogic.shouldEnableWebRTCAudio(callKitExpected: false, callKitActivated: false), "group and Alan voice")
        // CallKit startup interruptions must not disable WebRTC audio; only non-CallKit calls disable on .began.
        XCTAssertFalse(CallAudioRouteLogic.shouldDisableAudioOnInterruptionBegan(callKitExpected: true, callKitActivated: false))
        XCTAssertFalse(CallAudioRouteLogic.shouldDisableAudioOnInterruptionBegan(callKitExpected: true, callKitActivated: true))
        XCTAssertFalse(CallAudioRouteLogic.shouldDisableAudioOnInterruptionBegan(callKitExpected: false, callKitActivated: true))
        XCTAssertTrue(CallAudioRouteLogic.shouldDisableAudioOnInterruptionBegan(callKitExpected: false, callKitActivated: false))
        // Routine restoreCallAudio() must not steal activation from CallKit while it is activating.
        XCTAssertFalse(CallAudioRouteLogic.shouldTakeOverFromCallKit(callKitExpected: true, callKitActivated: false, forceTakeover: false))
        XCTAssertTrue(CallAudioRouteLogic.shouldTakeOverFromCallKit(callKitExpected: true, callKitActivated: false, forceTakeover: true))
        XCTAssertFalse(CallAudioRouteLogic.shouldTakeOverFromCallKit(callKitExpected: true, callKitActivated: true, forceTakeover: true))
        // Self-activated sessions must deactivate on endCall() so RTCAudioSession.isActive resets.
        XCTAssertTrue(CallAudioRouteLogic.shouldDeactivateOnEnd(selfActivated: true, callKitActivated: false))
        XCTAssertFalse(CallAudioRouteLogic.shouldDeactivateOnEnd(selfActivated: true, callKitActivated: true))
        XCTAssertFalse(CallAudioRouteLogic.shouldDeactivateOnEnd(selfActivated: false, callKitActivated: false))
    }

    func testFeedShareCopyAndStoryOverlay() {
        XCTAssertEqual(FeedShareCopy.sheetTitle, "Paylaş")
        XCTAssertEqual(FeedShareCopy.postOption, "Gönderi · 24 saat sonra silinir")
        XCTAssertEqual(FeedShareCopy.storyOption, "Hikâye · 12 saat sonra silinir")
        XCTAssertEqual(FeedShareCopy.friendsOnly, "Yalnızca arkadaşların görür")
        XCTAssertEqual(FeedShareCopy.newPostTitle, "Yeni gönderi")
        XCTAssertEqual(FeedShareCopy.storyTTL, "12 saat sonra silinir")
        XCTAssertEqual(FeedShareCopy.postTTL, "24 saat sonra silinir")
        XCTAssertTrue(FeedShareCopy.storyOption.contains("Hikâye"))
        XCTAssertFalse(FeedShareCopy.storyOption.contains("Hikaye"))
        let layout = StoryOverlayLayout.frame(imageWidth: 1000, imageHeight: 1600, textWidth: 400, textHeight: 80)
        XCTAssertEqual(layout.width, 400)
        XCTAssertEqual(layout.x, 300)
        XCTAssertEqual(layout.y, 672)
    }

    func testFriendIntroOpensOnlyForRecipient() throws {
        let alice = LocalIdentity.generate()
        let bob = LocalIdentity.generate()
        let eve = LocalIdentity.generate()
        let card = HandshakeCard(
            kodeID: alice.kodeID,
            displayName: "Alice",
            avatarStyle: "anonim",
            agreementPub: alice.publicIdentity.agreement,
            signingPub: alice.publicIdentity.signing,
            inboxToken: String(repeating: "ab", count: 32)
        )
        let blob = try IntroEnvelope.seal(
            FriendIntro(card: card, username: "alice_1"),
            recipientAgreementPub: bob.publicIdentity.agreement
        )
        let opened = try IntroEnvelope.open(blob, recipientAgreementPrivate: bob.agreementPrivate.rawRepresentation)
        XCTAssertEqual(opened.username, "alice_1")
        XCTAssertEqual(opened.card.kodeID, alice.kodeID)
        XCTAssertThrowsError(try IntroEnvelope.open(blob, recipientAgreementPrivate: eve.agreementPrivate.rawRepresentation))
    }

    func testFeedScoreLevelsAndUniqueLikeAggregation() {
        XCTAssertEqual(FeedScore.sparkCount(from: -3), 0)
        XCTAssertEqual(FeedScore.sparkCount(from: 12), 12)
        XCTAssertTrue(FeedScore.awardsPoint(kind: "like"))
        XCTAssertTrue(FeedScore.awardsPoint(kind: "spark"))
        XCTAssertFalse(FeedScore.awardsPoint(kind: "view"))

        let events = [
            FeedReactionMath.Event(authorID: "a", authorName: "Ayşe", kind: "like"),
            FeedReactionMath.Event(authorID: "a", authorName: "Ayşe", kind: "like"),
            FeedReactionMath.Event(authorID: "b", authorName: "Can", kind: "like"),
            FeedReactionMath.Event(authorID: "b", authorName: "Can", kind: "unlike"),
            FeedReactionMath.Event(authorID: "c", authorName: "Ece", kind: "spark"),
            FeedReactionMath.Event(authorID: "c", authorName: "Ece", kind: "spark"),
            FeedReactionMath.Event(authorID: "d", authorName: "Deniz", kind: "view"),
            FeedReactionMath.Event(authorID: "d", authorName: "Deniz", kind: "view"),
            FeedReactionMath.Event(authorID: "me", authorName: "Ben", kind: "like"),
        ]
        let snap = FeedReactionMath.aggregate(events, selfID: "me")
        XCTAssertEqual(snap.likeCount, 4)
        XCTAssertEqual(snap.sparkCount, 4)
        XCTAssertTrue(snap.likedBySelf)
        XCTAssertTrue(snap.sparkedBySelf)
        XCTAssertEqual(snap.viewers, ["Deniz"])
        XCTAssertEqual(snap.likers, ["Ayşe", "Ben", "Can", "Ece"])
        XCTAssertEqual(SparkRules.decide(actor: "me", author: "me", kind: "spark", alreadySparked: false), .selfSpark)
        XCTAssertEqual(SparkRules.decide(actor: "a", author: "me", kind: "spark", alreadySparked: true), .duplicate)
        XCTAssertEqual(SparkRules.decide(actor: "a", author: "me", kind: "like", alreadySparked: false), .accepted)
        XCTAssertEqual(SparkRules.decide(actor: "a", author: "me", kind: "unlike", alreadySparked: true), .ignored)

        let quote = FeedQuoteWire(body: "bakar mısın", postID: "post-1", caption: "Akşam", story: false, thumbB64: "abc")
        XCTAssertEqual(FeedQuoteWire.unpack(quote.pack()!)?.caption, "Akşam")
        XCTAssertEqual(
            FeedAuthorName.shown(
                authorID: "KODE-DAF4-400B",
                storedName: "KODE-DAF4-400B",
                localID: "KODE-DAF4-400B",
                localDisplayName: "Noyan",
                localUsername: "noyan",
                contactName: nil
            ),
            "Noyan"
        )
        XCTAssertEqual(
            FeedAuthorName.shown(
                authorID: "peer",
                storedName: "KODE-1111-2222",
                localID: "me",
                localDisplayName: "Noyan",
                localUsername: "noyan",
                contactName: "Ayşe"
            ),
            "Ayşe"
        )
    }

    func testProfileNicknameNeverFallsBackToKodeAndNotesStayBounded() {
        XCTAssertTrue(ProfileNickname.needsFill(""))
        XCTAssertTrue(ProfileNickname.needsFill("KODE"))
        XCTAssertFalse(ProfileNickname.needsFill("Core"))
        XCTAssertEqual(ProfileNickname.generated(username: "core", salt: 0), "Core")
        XCTAssertEqual(ProfileNickname.generated(username: "core", salt: 1), "Coree")
        XCTAssertTrue(ProfileNickname.generated(username: "core", salt: 2).hasPrefix("core_"))
        XCTAssertEqual(ProfileNickname.shown("KODE", username: "core"), "Core")
        XCTAssertEqual(ProfileNickname.shown("Noyan", username: "core"), "Noyan")
        XCTAssertEqual(ProfileNotes.slogan, "Kayıt yok. Numara yok. İz yok.")
        let notes = ProfileNotes.sanitized([], bio: "Güvenlik için KODE")
        XCTAssertEqual(notes.count, 3)
        XCTAssertEqual(notes[0], ProfileNotes.slogan)
        XCTAssertEqual(ProfileNotes.shown(notes: ["Bir", "İki", "Üç"], selected: 1, bio: ""), "İki")
        XCTAssertEqual(ProfileNotes.clamp(String(repeating: "a", count: 80)).count, 48)
    }

    func testVaultBackupKeySeparationAndRoundTrip() throws {
        let username = "kaan_1"
        let identityHex = String(repeating: "a", count: 64)
        let authKeys = try AccountCrypto.derive(password: "secret1234", username: username, iterations: 1_000)
        let backupKey = try AccountCrypto.deriveBackupKey(password: "secret1234", username: username, iterations: 1_000)
        XCTAssertEqual(backupKey.count, 32)
        XCTAssertNotEqual(backupKey, authKeys.authKey)
        XCTAssertNotEqual(backupKey, authKeys.wrapKey)

        let plain = Data(#"{"contacts":["alice"],"groups":["g1"]}"#.utf8)
        let sealed1 = try VaultBackupCrypto.seal(plaintext: plain, mode: .password, rootKey: backupKey, username: username, identityHex: identityHex)
        let sealed2 = try VaultBackupCrypto.seal(plaintext: plain, mode: .password, rootKey: backupKey, username: username, identityHex: identityHex)
        XCTAssertNotEqual(sealed1, sealed2)
        XCTAssertEqual(try VaultBackupCrypto.peekMode(blob: sealed1), .password)

        let opened = try VaultBackupCrypto.openAuto(
            blob: sealed1,
            username: username,
            identityHex: identityHex,
            passwordKey: backupKey,
            identityKey: nil
        )
        XCTAssertEqual(opened.plaintext, plain)
        XCTAssertEqual(opened.mode, .password)

        // Wrong password key, wrong username, wrong identity, or tampered byte must fail
        let wrongKey = try AccountCrypto.deriveBackupKey(password: "wrong1234", username: username, iterations: 1_000)
        XCTAssertThrowsError(try VaultBackupCrypto.open(blob: sealed1, rootKey: wrongKey, username: username, identityHex: identityHex))
        XCTAssertThrowsError(try VaultBackupCrypto.open(blob: sealed1, rootKey: backupKey, username: "other_user", identityHex: identityHex))
        XCTAssertThrowsError(try VaultBackupCrypto.open(blob: sealed1, rootKey: backupKey, username: username, identityHex: String(repeating: "b", count: 64)))
        var tampered = sealed1
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertThrowsError(try VaultBackupCrypto.open(blob: tampered, rootKey: backupKey, username: username, identityHex: identityHex))
    }

    func testVaultBackupIdentityMigrationMode() throws {
        let username = "kaan_1"
        let identityHex = String(repeating: "c", count: 64)
        let agreement = Data((0..<32).map { UInt8($0) })
        let signing = Data((32..<64).map { UInt8($0) })
        let idKey = try AccountCrypto.deriveIdentityBackupKey(agreementPrivate: agreement, signingPrivate: signing, username: username)
        let pwKey = try AccountCrypto.deriveBackupKey(password: "secret1234", username: username, iterations: 1_000)
        XCTAssertNotEqual(idKey, pwKey)

        let plain = Data("migrated-vault".utf8)
        let sealed = try VaultBackupCrypto.seal(plaintext: plain, mode: .identity, rootKey: idKey, username: username, identityHex: identityHex)
        XCTAssertEqual(try VaultBackupCrypto.peekMode(blob: sealed), .identity)

        let opened = try VaultBackupCrypto.openAuto(
            blob: sealed,
            username: username,
            identityHex: identityHex,
            passwordKey: pwKey,
            identityKey: idKey
        )
        XCTAssertEqual(opened.plaintext, plain)
        XCTAssertEqual(opened.mode, .identity)
    }

    func testVaultBackupGuardAndMessageRetentionRules() {
        let emptyAfterRestore = VaultBackupGuard.StateSummary(
            contacts: 0, groups: 0, alanlar: 0, messages: 0, feedKeys: 1,
            onboarded: true, storeUnreadable: false, restoreCompleted: true
        )
        XCTAssertTrue(VaultBackupGuard.canAutoUpload(summary: emptyAfterRestore, knownServerRev: 0, isSignOut: false))
        XCTAssertFalse(VaultBackupGuard.canAutoUpload(summary: emptyAfterRestore, knownServerRev: 3, isSignOut: false))
        XCTAssertTrue(VaultBackupGuard.canAutoUpload(summary: emptyAfterRestore, knownServerRev: 3, isSignOut: true))

        let notRestored = VaultBackupGuard.StateSummary(
            contacts: 2, groups: 1, alanlar: 0, messages: 5, feedKeys: 2,
            onboarded: true, storeUnreadable: false, restoreCompleted: false
        )
        XCTAssertFalse(VaultBackupGuard.canAutoUpload(summary: notRestored, knownServerRev: 0, isSignOut: true))

        // Message retention & Ses İzi rules
        XCTAssertFalse(VaultBackupGuard.shouldPreserveMessage(isExpired: true, isKept: false, kindRaw: "text", listened: false, playbackEnded: false, viewOnceOpened: false, hasLocalAudioFile: false))
        XCTAssertTrue(VaultBackupGuard.shouldPreserveMessage(isExpired: true, isKept: true, kindRaw: "text", listened: false, playbackEnded: false, viewOnceOpened: false, hasLocalAudioFile: false))
        XCTAssertFalse(VaultBackupGuard.shouldPreserveMessage(isExpired: false, isKept: false, kindRaw: "destructedVoice", listened: true, playbackEnded: true, viewOnceOpened: false, hasLocalAudioFile: false))
        XCTAssertFalse(VaultBackupGuard.shouldPreserveMessage(isExpired: false, isKept: false, kindRaw: "voice", listened: true, playbackEnded: false, viewOnceOpened: false, hasLocalAudioFile: false))
        XCTAssertFalse(VaultBackupGuard.shouldPreserveMessage(isExpired: false, isKept: false, kindRaw: "voice", listened: false, playbackEnded: false, viewOnceOpened: false, hasLocalAudioFile: true))

        // Digest deduplication, password-change guard, safe sign-out when pending restore, and merge helpers
        let d1 = VaultBackupGuard.contentDigest(canonicalJSON: Data("{\"a\":1}".utf8))
        let d2 = VaultBackupGuard.contentDigest(canonicalJSON: Data("{\"a\":1}".utf8))
        let d3 = VaultBackupGuard.contentDigest(canonicalJSON: Data("{\"a\":2}".utf8))
        XCTAssertEqual(d1, d2)
        XCTAssertNotEqual(d1, d3)
        XCTAssertTrue(VaultBackupGuard.shouldSkipUpload(currentDigest: d1, lastUploadedDigest: d2, knownServerRev: 1, forceReupload: false))
        XCTAssertFalse(VaultBackupGuard.shouldSkipUpload(currentDigest: d1, lastUploadedDigest: d3, knownServerRev: 1, forceReupload: false))
        XCTAssertFalse(VaultBackupGuard.shouldSkipUpload(currentDigest: d1, lastUploadedDigest: d2, knownServerRev: 0, forceReupload: false))
        XCTAssertFalse(VaultBackupGuard.shouldSkipUpload(currentDigest: d1, lastUploadedDigest: d2, knownServerRev: 1, forceReupload: true))

        XCTAssertFalse(VaultBackupGuard.canChangePassword(summary: notRestored))
        XCTAssertTrue(VaultBackupGuard.shouldAllowSafeSignOutWithoutUpload(summary: notRestored))
        XCTAssertTrue(VaultBackupGuard.canChangePassword(summary: emptyAfterRestore))
        XCTAssertFalse(VaultBackupGuard.shouldAllowSafeSignOutWithoutUpload(summary: emptyAfterRestore))

        XCTAssertEqual(
            VaultBackupGuard.mergeOrderedIDs(local: ["b", "a"], server: ["a", "c", "b"]),
            ["b", "a", "c"]
        )
        XCTAssertEqual(
            VaultBackupGuard.mergeTimestamps(local: ["a": 100, "b": 200], server: ["a": 150, "c": 50]),
            ["a": 150, "b": 200, "c": 50]
        )
        XCTAssertFalse(VaultBackupGuard.shouldPreserveMessage(isExpired: false, isKept: false, kindRaw: "viewOncePhoto", listened: false, playbackEnded: false, viewOnceOpened: true, hasLocalAudioFile: false))
        XCTAssertTrue(VaultBackupGuard.shouldPreserveMessage(isExpired: false, isKept: false, kindRaw: "text", listened: false, playbackEnded: false, viewOnceOpened: false, hasLocalAudioFile: false))
    }
    func testAlanInviteCardDisplayAndLinkTextExtraction() throws {
        // Missing PendingInvite metadata infers "alan" from "X Alan daveti", never "Grup daveti"
        XCTAssertEqual(InviteCardDisplay.inferredKind(inviteKind: nil, messageText: "KODE Alanı Alan daveti"), "alan")
        XCTAssertEqual(InviteCardDisplay.inferredKind(inviteKind: nil, messageText: "Ekip grup daveti"), "group")
        XCTAssertEqual(InviteCardDisplay.cleanTitle(explicitTitle: nil, messageText: "KODE Alanı Alan daveti"), "KODE Alanı")
        XCTAssertEqual(InviteCardDisplay.detail(kind: "alan", memberCount: nil, maxMembers: 50), "Alan daveti")
        XCTAssertEqual(InviteCardDisplay.detail(kind: "alan", memberCount: 4, maxMembers: 50), "4/50 üye")

        // Outgoing invites never show "Zaten üyesin", and clearly show failure/superseded states
        XCTAssertEqual(
            InviteCardDisplay.statusText(outgoing: true, messageStatus: "failed", inviteStatus: "pending", alreadyMember: true),
            "Gönderilemedi"
        )
        XCTAssertEqual(
            InviteCardDisplay.statusText(outgoing: true, messageStatus: "sent", inviteStatus: "pending", alreadyMember: true),
            "Yanıt bekleniyor"
        )
        XCTAssertEqual(
            InviteCardDisplay.statusText(outgoing: true, messageStatus: "sent", inviteStatus: "superseded", alreadyMember: true),
            "Yenisi gönderildi"
        )
        XCTAssertEqual(
            InviteCardDisplay.statusText(outgoing: false, messageStatus: "delivered", inviteStatus: "pending", alreadyMember: true),
            "Zaten üyesin"
        )
        XCTAssertNil(
            InviteCardDisplay.statusText(outgoing: false, messageStatus: "delivered", inviteStatus: "pending", alreadyMember: false)
        )
        XCTAssertEqual(
            InviteCardDisplay.linkCardStatusText(outgoing: true, messageStatus: "sent", resolvedStatus: nil, alreadyMember: true),
            "Davet bağlantısı"
        )
        XCTAssertEqual(
            InviteCardDisplay.linkCardStatusText(outgoing: true, messageStatus: "failed", resolvedStatus: nil, alreadyMember: true),
            "Gönderilemedi"
        )

        // Shared Alan link text extraction preserves surrounding text and strips pure links
        XCTAssertEqual(ChatKodeLink.textWithoutAlanLink(in: "https://k.kode-relay.workers.dev/a/AB12CD34"), "")
        XCTAssertEqual(
            ChatKodeLink.textWithoutAlanLink(in: "Gel buraya https://k.kode-relay.workers.dev/a/AB12CD34 bekliyorum"),
            "Gel buraya bekliyorum"
        )
        XCTAssertEqual(
            ChatKodeLink.textWithoutAlanLink(in: "Normal link https://example.com/a/123"),
            "Normal link https://example.com/a/123"
        )

        // Sparkle Mıstık frame & invite card styles: owner-gated sending, recipient always displays
        XCTAssertEqual(MistikFrameStyle.resolved(nil), .prismatic)
        XCTAssertEqual(MistikFrameStyle.prismatic.rawValue, "mistik_orbit")
        XCTAssertEqual(MistikFrameStyle.resolved("mistik_aurora"), .aurora)
        XCTAssertEqual(
            MistikInviteCardStyle.effectiveForSender(selected: "mistik_stardust", ownsMistik: false, alanUsesMistikAvatar: true),
            .classic
        )
        XCTAssertEqual(
            MistikInviteCardStyle.effectiveForSender(selected: "mistik_stardust", ownsMistik: true, alanUsesMistikAvatar: false),
            .classic
        )
        XCTAssertEqual(
            MistikInviteCardStyle.resolvedForDisplay(cardStyle: "mistik_aurora", alanUsesMistikAvatar: false),
            .classic
        )
        XCTAssertEqual(
            MistikInviteCardStyle.resolvedForDisplay(cardStyle: nil, alanUsesMistikAvatar: true),
            .classic
        )

        // Normalized Alan icon (<= maxAlanIconBytes) seals cleanly through double-base64 SealedSender
        let alice = LocalIdentity.generate()
        let shared = SymmetricKey(data: Data(repeating: 0x42, count: 32))
        var sendState = SymmetricRatchet.initialize(root: shared, initiator: true)
        var recvState = SymmetricRatchet.initialize(root: shared, initiator: false)

        let safeIcon = Data(repeating: 0xAB, count: InviteCardDisplay.maxAlanIconBytes)
        let innerCardJSON = try JSONSerialization.data(withJSONObject: ["iconJPEG": safeIcon.base64EncodedString(), "name": "KODE"])
        let safePayload = InnerPayload(
            kind: .alan,
            senderKodeID: "KODE-ALICE",
            senderAgreementPub: alice.publicIdentity.agreement,
            senderSigningPub: alice.publicIdentity.signing,
            body: innerCardJSON
        )
        let packet = try SealedSender.seal(payload: safePayload, state: &sendState, mailboxHex: "00112233")
        let opened = try SealedSender.open(blob: packet.blob, state: &recvState)
        XCTAssertEqual(opened.body, innerCardJSON)

        // Oversized unresized photo (~1.5 MB) fails SealedSender.seal with payloadTooLarge
        let hugeIcon = Data(repeating: 0xCD, count: 1_500_000)
        let hugeJSON = try JSONSerialization.data(withJSONObject: ["iconJPEG": hugeIcon.base64EncodedString()])
        let hugePayload = InnerPayload(
            kind: .alan,
            senderKodeID: "KODE-ALICE",
            senderAgreementPub: alice.publicIdentity.agreement,
            senderSigningPub: alice.publicIdentity.signing,
            body: hugeJSON
        )
        XCTAssertThrowsError(try SealedSender.seal(payload: hugePayload, state: &sendState, mailboxHex: "00112233")) { err in
            XCTAssertEqual(err as? KODECryptoError, .payloadTooLarge)
        }
    }


    func testWorldSparksFillSparkPointsProportionallyAndAccumulate() {
        XCTAssertEqual(SparkPoints.earnedFifths(feedSparks: 0, worldSparks: 7), 7)
        XCTAssertEqual(SparkPoints.wholePoints(fifths: 7), 1)
        XCTAssertEqual(SparkPoints.remainderFifths(fifths: 7), 2)
        XCTAssertEqual(SparkPoints.progressFraction(fifths: 7), 0.4, accuracy: 0.0001)
        XCTAssertEqual(SparkPoints.displayText(fifths: 7), "1,4")

        // Remainders carry across stories: 3 + 2 = 5 World Sparks = exactly 1 point.
        let afterFirstStory = SparkPoints.earnedFifths(feedSparks: 0, worldSparks: 3)
        let afterSecondStory = afterFirstStory + 2
        XCTAssertEqual(SparkPoints.displayText(fifths: afterFirstStory), "0,6")
        XCTAssertEqual(SparkPoints.wholePoints(fifths: afterSecondStory), 1)
        XCTAssertEqual(SparkPoints.remainderFifths(fifths: afterSecondStory), 0)

        // Friends-feed Sparks stay full points and add on top.
        let mixed = SparkPoints.earnedFifths(feedSparks: 2, worldSparks: 7)
        XCTAssertEqual(SparkPoints.displayText(fifths: mixed), "3,4")
        XCTAssertEqual(SparkPoints.displayText(fifths: 10), "2")
        XCTAssertEqual(SparkPoints.displayText(fifths: 1), "0,2")
    }

    func testFractionalSparkBalanceOnlySpendsWholePoints() {
        // 7 World Sparks earned, 1 point spent: 0,4 left, nothing whole to spend.
        let left = SparkPoints.balanceFifths(earnedFifths: 7, spent: 1)
        XCTAssertEqual(left, 2)
        XCTAssertEqual(SparkPoints.wholePoints(fifths: left), 0)
        XCTAssertFalse(SparkPoints.canSpend(balanceFifths: left, price: 1))
        XCTAssertTrue(SparkPoints.canSpend(balanceFifths: 7, price: 1))
        XCTAssertFalse(SparkPoints.canSpend(balanceFifths: 4, price: 1))
        XCTAssertEqual(SparkPoints.balanceFifths(earnedFifths: 3, spent: 2), 0)
    }


    func testDumanAndPeraCatalogIndependentOwnershipAndAssets() {
        XCTAssertEqual(SparkStoreCatalog.dumanAvatarItemID, "spark_avatar_duman")
        XCTAssertEqual(SparkStoreCatalog.peraAvatarItemID, "spark_avatar_pera")
        XCTAssertEqual(SparkStoreCatalog.dumanAvatarPrice, 3)
        XCTAssertEqual(SparkStoreCatalog.peraAvatarPrice, 3)
        XCTAssertEqual(SparkStoreCatalog.dumanAvatarFinalPrice, 50)
        XCTAssertEqual(SparkStoreCatalog.peraAvatarFinalPrice, 50)

        XCTAssertEqual(SparkStoreCatalog.requiredItemID(forAvatarPreset: "duman"), "spark_avatar_duman")
        XCTAssertEqual(SparkStoreCatalog.requiredItemID(forAvatarPreset: "pera"), "spark_avatar_pera")
        XCTAssertTrue(SparkStoreCatalog.isSparkPremiumPreset("duman"))
        XCTAssertTrue(SparkStoreCatalog.isSparkPremiumPreset("pera"))
        XCTAssertTrue(SparkStoreCatalog.isSparkCharacterPreset("duman"))
        XCTAssertTrue(SparkStoreCatalog.isSparkCharacterPreset("pera"))
        XCTAssertFalse(SparkStoreCatalog.isSparkCharacterPreset("spark"))

        // 10 unique stickers per character + strict independent ownership
        for ch in SparkCharacterID.allCases {
            let pack = SparkSticker.all(for: ch)
            let expectedStickers = ch == .mistik ? 20 : 10
            XCTAssertEqual(pack.count, expectedStickers)
            XCTAssertEqual(Set(pack.map(\.stickerID)).count, expectedStickers)
            for s in pack {
                let wire = KODEStickerWire.encode(s)
                XCTAssertEqual(KODEStickerWire.parseAny(wire), s)
                XCTAssertEqual(KODEStickerWire.previewText(for: wire), "\(ch.displayName) · \(s.caption)")
            }
            // Owning only another character must NOT unlock this pack
            let others = Set(SparkCharacterID.allCases.filter { $0 != ch }.map(\.storeItemID))
            XCTAssertFalse(KODEStickerWire.canSend(pack: ch.rawValue, ownedItems: others))
            if SparkRelease.isEnabled(ch) {
                XCTAssertTrue(KODEStickerWire.canSend(pack: ch.rawValue, ownedItems: [ch.storeItemID]))
            } else {
                XCTAssertFalse(KODEStickerWire.canSend(pack: ch.rawValue, ownedItems: [ch.storeItemID]))
            }
        }

        for ch in SparkCharacterID.allCases {
            XCTAssertEqual(SparkFrameStyle.styles(for: ch).count, ch == .duman ? 2 : (ch == .minder ? 3 : 4))
            XCTAssertEqual(SparkInviteCardStyle.styles(for: ch), [.classic])
            XCTAssertEqual(SparkFrameStyle.resolved("invalid_frame", for: ch), ch.defaultFrameStyle)
            XCTAssertEqual(SparkFrameStyle.resolved("duman_inferno", for: .duman), .dumanEmber)
        }

        XCTAssertEqual(
            SparkInviteCardStyle.effectiveForSender(
                selected: "duman_ember",
                ownedItems: [SparkStoreCatalog.dumanAvatarItemID],
                alanCharacter: .duman
            ),
            .classic
        )
        XCTAssertEqual(
            SparkInviteCardStyle.resolvedForDisplay(cardStyle: "duman_ember", alanCharacter: .pera),
            .classic
        )
    }

    func testDeletedMessagesStayGoneAcrossBackupMerge() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let local = ["gone": now.timeIntervalSince1970 - 60]
        let lateServer: [String: Double] = [:]
        let merged = VaultBackupGuard.mergeMessageTombstones(local: local, server: lateServer, now: now)
        let surviving = VaultBackupGuard.messagesSurvivingTombstones(["gone", "kept"], id: { $0 }, tombstones: merged)
        XCTAssertEqual(surviving, ["kept"])

        let expired = VaultBackupGuard.mergeMessageTombstones(
            local: ["old": now.timeIntervalSince1970 - VaultBackupGuard.messageTombstoneTTL - 10],
            server: [:],
            now: now
        )
        XCTAssertTrue(expired.isEmpty)
    }

    func testWorldStoryOwnershipAndSelfSparkBlock() {
        let own = "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2"
        let other = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

        XCTAssertTrue(WorldStories.isOwnStory(authorID: own, ownIdentity: own))
        XCTAssertTrue(WorldStories.isOwnStory(authorID: "  \(own.uppercased())  ", ownIdentity: own))
        XCTAssertTrue(WorldStories.isOwnStory(authorID: other, ownIdentity: own, serverIsOwn: true))
        XCTAssertFalse(WorldStories.isOwnStory(authorID: other, ownIdentity: own))
        XCTAssertFalse(WorldStories.isOwnStory(authorID: "", ownIdentity: own))

        // Self-Spark is always blocked (World and friends stories).
        XCTAssertFalse(WorldStories.canSpark(authorID: own, ownIdentity: own, sparkedByMe: false))
        XCTAssertFalse(WorldStories.canSpark(authorID: own.uppercased(), ownIdentity: own, sparkedByMe: false))
        XCTAssertFalse(WorldStories.canSpark(authorID: other, ownIdentity: own, sparkedByMe: false, serverIsOwn: true))

        // Other users' stories can be Sparked once.
        XCTAssertTrue(WorldStories.canSpark(authorID: other, ownIdentity: own, sparkedByMe: false))
        XCTAssertFalse(WorldStories.canSpark(authorID: other, ownIdentity: own, sparkedByMe: true))
    }


    func testSparkProfileCoverRulesAndPeerResolution() throws {
        // A photo or non-Spark avatar can still wear an owned cover.
        XCTAssertEqual(
            SparkProfileCoverStyle.effectiveForOwner(
                selected: SparkProfileCoverStyle.mistikCosmos.rawValue,
                enabled: true,
                activeCharacter: nil,
                ownedItems: [SparkStoreCatalog.mistikAvatarItemID]
            ),
            .mistikCosmos
        )

        // Turning off cover disables it even for an active Spark character owner.
        XCTAssertNil(
            SparkProfileCoverStyle.effectiveForOwner(
                selected: SparkProfileCoverStyle.dumanCabaret.rawValue,
                enabled: false,
                activeCharacter: .duman,
                ownedItems: [SparkStoreCatalog.dumanAvatarItemID]
            )
        )

        // Active Spark owner with nil selection defaults to their character's cover.
        XCTAssertEqual(
            SparkProfileCoverStyle.effectiveForOwner(
                selected: nil,
                enabled: true,
                activeCharacter: .pera,
                ownedItems: [SparkStoreCatalog.peraAvatarItemID]
            ),
            .peraMirror
        )

        // Multi-bundle owner can equip another owned character's cover.
        XCTAssertEqual(
            SparkProfileCoverStyle.effectiveForOwner(
                selected: SparkProfileCoverStyle.dumanCabaret.rawValue,
                enabled: true,
                activeCharacter: .mistik,
                ownedItems: [SparkStoreCatalog.mistikAvatarItemID, SparkStoreCatalog.dumanAvatarItemID]
            ),
            .dumanCabaret
        )

        // Selecting an unowned character's cover falls back to the active owned character's cover.
        XCTAssertEqual(
            SparkProfileCoverStyle.effectiveForOwner(
                selected: SparkProfileCoverStyle.peraMirror.rawValue,
                enabled: true,
                activeCharacter: .mistik,
                ownedItems: [SparkStoreCatalog.mistikAvatarItemID]
            ),
            .mistikCosmos
        )

        // Peer resolution: nil for non-Spark peers, nil when explicitly disabled, default otherwise.
        XCTAssertEqual(SparkProfileCoverStyle.resolvedForPeer(selected: "mistik_cosmos", enabled: true, peerCharacter: nil), .mistikCosmos)
        XCTAssertNil(SparkProfileCoverStyle.resolvedForPeer(selected: "mistik_cosmos", enabled: false, peerCharacter: .mistik))
        XCTAssertEqual(SparkProfileCoverStyle.resolvedForPeer(selected: nil, enabled: nil, peerCharacter: .duman), .dumanCabaret)
        XCTAssertEqual(SparkProfileCoverStyle.resolvedForPeer(selected: "pera_mirror", enabled: true, peerCharacter: .mistik), .peraMirror)

        // SharedProfile backward-compatible decoding (older payloads without cover fields).
        let legacyJSON = #"{"displayName":"Nemo","avatarStyle":"mistik","avatarHidden":false,"aboutHidden":false}"#
        let decoded = try JSONDecoder().decode(SharedProfile.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.displayName, "Nemo")
        XCTAssertNil(decoded.profileCoverStyle)
        XCTAssertNil(decoded.profileCoverEnabled)
    }


    func testSparkPackCatalogIsSlimAndFallsBackSafely() {
        XCTAssertEqual(SparkFrameStyle.allCases.count, 31)
        XCTAssertEqual(SparkFrameStyle.styles(for: .kaptan).count, 4)
        for character in SparkCharacterID.allCases {
            let live = SparkFrameStyle.styles(for: character)
            XCTAssertFalse(live.contains(where: \.isRetired), character.rawValue)
            XCTAssertEqual(live.count, character == .duman ? 2 : (character == .minder ? 3 : 4), character.rawValue)
        }
        XCTAssertEqual(SparkCharacterID.kaptan.defaultFrameStyle, .kaptanPaperGoldYeni)
        XCTAssertFalse(SparkFrameStyle.kaptanPaperGold.usesPaintedFrame)
        XCTAssertTrue(SparkFrameStyle.kaptanPaperGoldYeni.usesPaintedFrame)
        XCTAssertEqual(SparkFrameStyle.resolved("kaptan_paper_gold", for: .kaptan), .kaptanPaperGoldYeni)
        let kept = SparkStoreCatalog.mergedOwnedItems(
            local: [SparkStoreCatalog.kaptanAvatarItemID, SparkStoreCatalog.dumanAvatarItemID],
            serverOwned: [SparkStoreCatalog.dumanAvatarItemID],
            catalogIDs: [SparkStoreCatalog.dumanAvatarItemID, SparkStoreCatalog.mistikAvatarItemID]
        )
        XCTAssertTrue(kept.contains(SparkStoreCatalog.kaptanAvatarItemID))
        XCTAssertTrue(kept.contains(SparkStoreCatalog.dumanAvatarItemID))
        let dropped = SparkStoreCatalog.mergedOwnedItems(
            local: [SparkStoreCatalog.kaptanAvatarItemID],
            serverOwned: [SparkStoreCatalog.dumanAvatarItemID],
            catalogIDs: [SparkStoreCatalog.kaptanAvatarItemID, SparkStoreCatalog.dumanAvatarItemID]
        )
        XCTAssertFalse(dropped.contains(SparkStoreCatalog.kaptanAvatarItemID))
        XCTAssertTrue(dropped.contains(SparkStoreCatalog.dumanAvatarItemID))
        XCTAssertTrue(SparkCharacterID.kaptan.bundleDetail.contains("4 çerçeve"))
        XCTAssertEqual(SparkCharacterID.allCases.count, 7)
        XCTAssertEqual(SparkCharacterID.rareCases, [.kaptan])
        XCTAssertTrue(SparkRelease.isRemovedItem("spark_avatar_yanki"))
        XCTAssertNil(SparkStoreCatalog.character(forPreset: "yanki"))
        XCTAssertFalse(SparkStoreCatalog.isLiveItem("spark_avatar_yanki"))
        XCTAssertEqual(SparkStoreCatalog.sanitizedOwnedItems(["spark_avatar_yanki", "spark_avatar_mistik", "nope"]), ["spark_avatar_mistik"])
        XCTAssertEqual(SparkCharacterID.standardCases, [.mistik, .duman, .pera])
        XCTAssertEqual(MistikFrameStyle.allCases.count, 3)
        XCTAssertEqual(SparkFrameStyle.mistikSolarFlare.asMistikStyle, .solarFlare)
        XCTAssertEqual(SparkFrameStyle.resolved("mistik_nebula", for: .mistik), .mistikPrismatic)

        for ch in SparkCharacterID.allCases {
            XCTAssertEqual(SparkSticker.all(for: ch).count, ch == .mistik ? 20 : 10)
            XCTAssertEqual(SparkFrameStyle.styles(for: ch).count, ch == .duman ? 2 : (ch == .minder ? 3 : 4))
            if ch == .kaptan {
                XCTAssertEqual(SparkProfileCoverStyle.covers(for: ch).count, 1)
                XCTAssertEqual(SparkProfilePose.all(for: ch).count, 2)
                XCTAssertFalse(SparkPackArt.posesAreTemporary(for: ch))
                XCTAssertFalse(SparkPackArt.coverIsTemporary(for: ch))
                XCTAssertEqual(SparkPackArt.missingCoverCount(for: ch), 0)
            } else if ch == .mistik || ch == .pera {
                XCTAssertEqual(SparkProfileCoverStyle.covers(for: ch).count, 2)
                XCTAssertEqual(SparkProfilePose.all(for: ch).count, 2)
                XCTAssertFalse(SparkPackArt.posesAreTemporary(for: ch))
                XCTAssertFalse(SparkPackArt.coverIsTemporary(for: ch))
                XCTAssertEqual(SparkPackArt.missingCoverCount(for: ch), 0)
                XCTAssertTrue(SparkProfilePose.all(for: ch).allSatisfy { $0.videoResource != nil })
            } else if ch == .duman {
                XCTAssertEqual(SparkProfileCoverStyle.covers(for: ch).count, 1)
                XCTAssertEqual(SparkProfilePose.all(for: ch).count, 1)
                XCTAssertEqual(SparkPackArt.missingCoverCount(for: ch), 1)
                XCTAssertEqual(SparkPackArt.missingPoseCount(for: ch), 1)
            } else {
                XCTAssertEqual(SparkProfileCoverStyle.covers(for: ch).count, 2)
                XCTAssertEqual(SparkProfilePose.all(for: ch).count, 2)
                XCTAssertFalse(SparkPackArt.posesAreTemporary(for: ch))
                XCTAssertFalse(SparkPackArt.coverIsTemporary(for: ch))
                XCTAssertEqual(SparkPackArt.missingCoverCount(for: ch), 0)
            }
        }
        XCTAssertEqual(SparkPackArt.missingPoseCount(for: .mistik), 0)
        XCTAssertEqual(SparkPackArt.missingPoseCount(for: .duman), 1)
        XCTAssertTrue(SparkFrameStyle.styles(for: .lop).contains(.dumanSmoke))
        XCTAssertEqual(SparkFrameStyle.dumanSmoke.title, "Mor Akıntı")
        XCTAssertFalse(SparkFrameStyle.styles(for: .lop).contains(.lopNight))
        XCTAssertFalse(SparkFrameStyle.styles(for: .minder).contains(.minderInk))
        XCTAssertFalse(SparkFrameStyle.styles(for: .duman).contains(.dumanNightClaw))
        XCTAssertFalse(SparkFrameStyle.styles(for: .duman).contains(.dumanSmoke))
        XCTAssertEqual(SparkSticker.all(for: .duman).map(\.caption), ["Selam!", "Hahaha!", "Alev alev!", "Dumanım çıktı!", "Yakacağım!", "Söndüm...", "Aynen!", "Uykum geldi", "Oley!", "Yandım!"])
        XCTAssertEqual(SparkSticker.all(for: .mistik).map(\.caption), ["Selam!", "Hahaha!", "Kalbim eridi!", "Hoop!", "Küstüm!", "Üzüldüm...", "Süper!", "İyi geceler", "Dans vakti!", "Kafam karıştı!", "Selam!", "Naber?", "Kahve?", "Oley!", "Hahaha!", "Bayıldım!", "Yok artık!", "Tamamdır!", "Geliyorum!", "Hazırım!"])
        XCTAssertEqual(KODEStickerWire.parseAny("[[kode:sticker:duman:selam]]")?.stickerID, "01-selam")
        XCTAssertEqual(KODEStickerWire.parse("[[kode:sticker:mistik:hahaha]]")?.id, "hahaha")
        XCTAssertEqual(KODEStickerWire.parse("[[kode:sticker:mistik:hahaha]]")?.assetName, "MistikPose_hahaha")
        XCTAssertFalse(SparkPackArt.framesAreTemporary(for: .duman))
        XCTAssertEqual(SparkProfilePose.all(for: .duman).map(\.title), ["İnsan"])
        XCTAssertEqual(SparkProfilePose.all(for: .pera).map(\.title), ["Salıncak", "Tersyüz"])
        XCTAssertNil(SparkProfileCoverStyle.resolved("yanki_mirror"))
        XCTAssertNil(KODEStickerWire.parseAny("[[kode:sticker:yanki:selam]]"))
    }

    func testSharedProfileIgnoresRemovedCallWallpaperOnDecode() throws {
        let outgoing = ProfilePrivacy.outgoing(
            displayName: "Kaan",
            bio: "Merhaba",
            presence: "online",
            avatarStyle: "duman",
            avatarFrame: "duman_inferno",
            avatarAnimated: true,
            profileCoverStyle: SparkProfileCoverStyle.dumanCabaret.rawValue,
            profileCoverEnabled: true,
            callWallpaperStyle: "pera_call_mirror",
            callWallpaperEnabled: true,
            photoJPEG: nil,
            shareAvatar: true,
            shareAbout: true
        )
        let data = try JSONEncoder().encode(outgoing)
        let decoded = try JSONDecoder().decode(SharedProfile.self, from: data)
        XCTAssertEqual(decoded.callWallpaperStyle, "pera_call_mirror")
        XCTAssertEqual(SparkProfileCoverStyle.resolved(decoded.profileCoverStyle), .dumanCabaret)
        XCTAssertEqual(SparkFrameStyle.resolved(decoded.avatarFrame, for: .duman), .dumanEmber)
    }

    func testFriendStoryGroupingStacksMultipleStoriesPerPerson() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let slots = WorldStories.groupByAuthor([
            (id: "nemo-2", authorID: "nemo", createdAt: t0.addingTimeInterval(300)),
            (id: "yoyo-1", authorID: "yoyo", createdAt: t0.addingTimeInterval(200)),
            (id: "nemo-1", authorID: "nemo", createdAt: t0.addingTimeInterval(100)),
        ])
        XCTAssertEqual(slots.count, 2)
        XCTAssertEqual(slots[0].authorID, "nemo")
        XCTAssertEqual(slots[0].storyIDs, ["nemo-1", "nemo-2"])
        XCTAssertEqual(slots[1].authorID, "yoyo")
        XCTAssertEqual(slots[1].storyIDs, ["yoyo-1"])
    }

    func testPushNotificationRulesMappingAndDeduplication() {
        XCTAssertEqual(PushNotificationRules.kind(for: .text), .dm)
        XCTAssertEqual(PushNotificationRules.kind(for: .voice), .voice)
        XCTAssertEqual(PushNotificationRules.kind(for: .nudge), .nudge)
        XCTAssertEqual(PushNotificationRules.kind(for: .friendRequest), .friendRequest)
        XCTAssertEqual(PushNotificationRules.kind(for: .friendAccept), .friendAccept)
        XCTAssertNil(PushNotificationRules.kind(for: .text, suppress: true))
        XCTAssertNil(PushNotificationRules.kind(for: .receipt))
        XCTAssertNil(PushNotificationRules.kind(for: .typing))
        XCTAssertNil(PushNotificationRules.kind(for: .callSignal))
        XCTAssertNil(PushNotificationRules.kind(for: .profile))
        XCTAssertNil(PushNotificationRules.kind(for: .feed))

        XCTAssertEqual(PushNotificationRules.threadKind(isGroup: true, messageKind: "text", text: "selam"), .group)
        XCTAssertEqual(PushNotificationRules.threadKind(isGroup: false, messageKind: "text", text: "selam"), .alan)
        XCTAssertEqual(PushNotificationRules.threadKind(isGroup: true, messageKind: "voice", text: ""), .voice)

        let members = [
            GroupMember(id: "me", role: .admin, displayName: "Kaan"),
            GroupMember(id: "u1", role: .member, displayName: "Ayse"),
            GroupMember(id: "u2", role: .member, displayName: "Mert"),
        ]
        let split = PushNotificationRules.partitionThreadRecipients(
            members: members,
            selfID: "me",
            text: "Selam @Ayse nasilsin"
        ) { member in "id-" + member.id }
        XCTAssertEqual(split.mentioned, ["id-u1"])
        XCTAssertEqual(split.regular, ["id-u2"])

        XCTAssertFalse(PushNotificationRules.shouldPresentSystemBanner(isAppActive: true))
        XCTAssertTrue(PushNotificationRules.shouldPresentSystemBanner(isAppActive: false))

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(PushNotificationRules.encodedMuteExpiryMs(until: .distantFuture, now: now), 0)
        XCTAssertNil(PushNotificationRules.encodedMuteExpiryMs(until: now.addingTimeInterval(-10), now: now))
        XCTAssertEqual(PushNotificationRules.encodedMuteExpiryMs(until: now.addingTimeInterval(60), now: now), 1_700_000_060_000)
    }

    func testPostPhotoCropMatchesSelectedRatio() {
        // Portrait 3:4
        let portraitSquare = PostPhotoCrop.rect(imageWidth: 900, imageHeight: 1200, ratio: .square)
        XCTAssertEqual(portraitSquare, PostPhotoCropRect(x: 0, y: 150, width: 900, height: 900))
        let portrait45 = PostPhotoCrop.rect(imageWidth: 900, imageHeight: 1200, ratio: .portrait)
        XCTAssertEqual(portrait45, PostPhotoCropRect(x: 0, y: 37.5, width: 900, height: 1125))

        // Landscape 4:3
        let landscapeSquare = PostPhotoCrop.rect(imageWidth: 1600, imageHeight: 1200, ratio: .square)
        XCTAssertEqual(landscapeSquare, PostPhotoCropRect(x: 200, y: 0, width: 1200, height: 1200))
        let landscape45 = PostPhotoCrop.rect(imageWidth: 1600, imageHeight: 1200, ratio: .portrait)
        XCTAssertEqual(landscape45.width / landscape45.height, 0.8, accuracy: 0.0001)
        XCTAssertEqual(landscape45.height, 1200)
        XCTAssertEqual(landscape45.x, 320)

        // Very long screenshot and very wide panorama
        for ratio in [PostPhotoRatio.square, .portrait] {
            let target = ratio.aspect!
            let tall = PostPhotoCrop.rect(imageWidth: 1179, imageHeight: 12000, ratio: ratio)
            XCTAssertEqual(tall.width / tall.height, target, accuracy: 0.0001)
            XCTAssertEqual(tall.width, 1179)
            XCTAssertEqual(tall.y, (12000 - tall.height) / 2, accuracy: 0.001)
            let wide = PostPhotoCrop.rect(imageWidth: 9000, imageHeight: 800, ratio: ratio)
            XCTAssertEqual(wide.width / wide.height, target, accuracy: 0.0001)
            XCTAssertEqual(wide.height, 800)
            XCTAssertEqual(wide.x, (9000 - wide.width) / 2, accuracy: 0.001)
        }

        // Orijinal never crops, even for extreme shapes
        XCTAssertEqual(PostPhotoCrop.rect(imageWidth: 1179, imageHeight: 12000, ratio: .original),
                       PostPhotoCropRect(x: 0, y: 0, width: 1179, height: 12000))
        // A photo already at the ratio is unchanged
        XCTAssertEqual(PostPhotoCrop.rect(imageWidth: 800, imageHeight: 1000, ratio: .portrait),
                       PostPhotoCropRect(x: 0, y: 0, width: 800, height: 1000))
        XCTAssertFalse(PostPhotoCrop.canReframe(imageWidth: 800, imageHeight: 1000, ratio: .portrait))
        XCTAssertTrue(PostPhotoCrop.canReframe(imageWidth: 1600, imageHeight: 1200, ratio: .portrait))
        XCTAssertFalse(PostPhotoCrop.canReframe(imageWidth: 1600, imageHeight: 1200, ratio: .original))

        // EXIF-rotated portrait: the upright size is what callers pass (UIImage.size),
        // so a stored 4032x3024 landscape buffer shown as 3024x4032 crops like a portrait.
        let rotated = PostPhotoCrop.rect(imageWidth: 3024, imageHeight: 4032, ratio: .square)
        XCTAssertEqual(rotated, PostPhotoCropRect(x: 0, y: 504, width: 3024, height: 3024))

        // Focus slides the crop and stays inside the image
        let top = PostPhotoCrop.rect(imageWidth: 1000, imageHeight: 3000, ratio: .square, focusY: 0)
        XCTAssertEqual(top.y, 0)
        let bottom = PostPhotoCrop.rect(imageWidth: 1000, imageHeight: 3000, ratio: .square, focusY: 1)
        XCTAssertEqual(bottom.y, 2000)
        let clamped = PostPhotoCrop.rect(imageWidth: 1000, imageHeight: 3000, ratio: .square, focusY: 4)
        XCTAssertEqual(clamped.y, 2000)

        // Dragging the photo up reveals lower content; scale converts view points to image points
        let moved = PostPhotoCrop.focus(
            afterDraggingFrom: (x: 0.5, y: 0.5),
            translation: (x: 0, y: -500),
            imageWidth: 1000, imageHeight: 3000, ratio: .square, previewScale: 0.5
        )
        XCTAssertEqual(moved.y, 1.0, accuracy: 0.0001)
        XCTAssertEqual(moved.x, 0.5, accuracy: 0.0001)
        // No horizontal overflow on a tall photo, so horizontal drags do nothing
        let sideways = PostPhotoCrop.focus(
            afterDraggingFrom: (x: 0.5, y: 0.5),
            translation: (x: 200, y: 0),
            imageWidth: 1000, imageHeight: 3000, ratio: .square, previewScale: 1
        )
        XCTAssertEqual(sideways.x, 0.5, accuracy: 0.0001)

        XCTAssertEqual(PostPhotoRatio.allCases.map(\.title), ["1:1", "4:5", "Orijinal"])
    }

    func testFeedReactionCaseInsensitiveMergeAndMessageAuthorRules() {
        // Case-insensitive deduplication and self-spark detection
        let events: [FeedReactionMath.Event] = [
            FeedReactionMath.Event(authorID: "  AA11  ", authorName: "Ayşe", kind: "spark"),
            FeedReactionMath.Event(authorID: "aa11", authorName: "Ayşe", kind: "like"),
            FeedReactionMath.Event(authorID: "BB22", authorName: "Can", kind: "spark"),
            FeedReactionMath.Event(authorID: "BB22", authorName: "Can", kind: "unlike"),
            FeedReactionMath.Event(authorID: "cc33", authorName: "Ece", kind: "view")
        ]
        let snap = FeedReactionMath.aggregate(events, selfID: "aa11")
        XCTAssertEqual(snap.sparkCount, 2)
        XCTAssertTrue(snap.sparkedBySelf)
        XCTAssertEqual(snap.viewers, ["Ece"])

        // Merging an empty snapshot (R2 list lag right after sparking) keeps liked=true and count>=1
        let emptySnap = FeedReactionMath.aggregate([], selfID: "aa11")
        let lagged = FeedReactionMath.mergeItemReactions(
            existingLiked: true,
            existingLikeCount: 1,
            existingViewCount: 2,
            snapshot: emptySnap
        )
        XCTAssertTrue(lagged.liked)
        XCTAssertEqual(lagged.likeCount, 1)
        XCTAssertEqual(lagged.viewCount, 2)

        // Merging a populated snapshot reflects the server count
        let synced = FeedReactionMath.mergeItemReactions(
            existingLiked: true,
            existingLikeCount: 1,
            existingViewCount: 1,
            snapshot: snap
        )
        XCTAssertTrue(synced.liked)
        XCTAssertEqual(synced.likeCount, 2)
        XCTAssertEqual(synced.viewCount, 1)

        // Re-fetching an encrypted feed item blob preserves local Spark state instead of wiping it
        let preserved = FeedReactionMath.preserveReactions(
            incomingLiked: false,
            incomingLikeCount: nil,
            incomingViewCount: 0,
            existingLiked: true,
            existingLikeCount: 3,
            existingViewCount: 5
        )
        XCTAssertTrue(preserved.liked)
        XCTAssertEqual(preserved.likeCount, 3)
        XCTAssertEqual(preserved.viewCount, 5)

        // Message author rules: no self, no blocked, no non-friends, allow friends and legacy empty friendship
        XCTAssertEqual(
            FeedReactionMath.canMessageAuthor(authorID: "ME-1", ownIdentity: "me-1", contactFriendship: "friends", contactBlocked: false),
            .selfPost
        )
        XCTAssertEqual(
            FeedReactionMath.canMessageAuthor(authorID: "friend-1", ownIdentity: "me-1", contactFriendship: "friends", contactBlocked: true),
            .blocked
        )
        XCTAssertEqual(
            FeedReactionMath.canMessageAuthor(authorID: "friend-1", ownIdentity: "me-1", contactFriendship: "pendingIn", contactBlocked: false),
            .notFriends
        )
        XCTAssertEqual(
            FeedReactionMath.canMessageAuthor(authorID: "friend-1", ownIdentity: "me-1", contactFriendship: nil, contactBlocked: false),
            .notFriends
        )
        XCTAssertEqual(
            FeedReactionMath.canMessageAuthor(authorID: "friend-1", ownIdentity: "me-1", contactFriendship: "friends", contactBlocked: false),
            .allowed
        )
        XCTAssertEqual(
            FeedReactionMath.canMessageAuthor(authorID: "friend-1", ownIdentity: "me-1", contactFriendship: "", contactBlocked: false),
            .allowed
        )
    }

    func testNotificationContentRulesRespectPrivacyMuteBlockAndQuickReply() {
        let day = Date(timeIntervalSince1970: 1_798_455_600) // 2026-12-28 14:00 Istanbul (UTC+3)
        let night = Date(timeIntervalSince1970: 1_798_493_400) // 2026-12-29 00:30 Istanbul (UTC+3)

        // Normal DM with previews shown enables quick reply and shows sender + decrypted message
        let dm = NotificationContentRules.buildContent(
            target: .dm,
            senderName: "Ece",
            messageBody: "Selam, akşam buluşalım mı?",
            threadIdentifier: "dm:ece",
            policy: .init(hidePreview: false, now: day)
        )
        XCTAssertEqual(dm?.title, "Ece")
        XCTAssertEqual(dm?.body, "Selam, akşam buluşalım mı?")
        XCTAssertEqual(dm?.categoryIdentifier, NotificationContentRules.quickReplyCategoryID)

        // Hide preview strips sender & content and disables quick reply
        let hidden = NotificationContentRules.buildContent(
            target: .dm,
            senderName: "Ece",
            messageBody: "Gizli mesaj",
            threadIdentifier: "dm:ece",
            policy: .init(hidePreview: true, now: day)
        )
        XCTAssertEqual(hidden?.title, "KODE")
        XCTAssertEqual(hidden?.body, "Yeni mesaj")
        XCTAssertEqual(hidden?.categoryIdentifier, NotificationContentRules.messageCategoryID)

        // Blocked, muted, quiet hours suppress notifications; @mention overrides mute when notifyMentions=true
        XCTAssertNil(NotificationContentRules.buildContent(
            target: .dm, senderName: "Ece", messageBody: "hi", threadIdentifier: "dm:ece",
            policy: .init(isBlocked: true, now: day)
        ))
        XCTAssertNil(NotificationContentRules.buildContent(
            target: .group, senderName: "Ece", threadTitle: "Ekip", messageBody: "hi", threadIdentifier: "g:1",
            policy: .init(isMuted: true, isMention: false, now: day)
        ))
        let mentioned = NotificationContentRules.buildContent(
            target: .group, senderName: "Ece", threadTitle: "Ekip", messageBody: "@Kaan bak", threadIdentifier: "g:1",
            policy: .init(hidePreview: false, isMuted: true, isMention: true, notifyMentions: true, now: day)
        )
        XCTAssertEqual(mentioned?.title, "Ekip")
        XCTAssertEqual(mentioned?.subtitle, "Ece")
        XCTAssertNil(NotificationContentRules.buildContent(
            target: .dm, senderName: "Ece", messageBody: "hi", threadIdentifier: "dm:ece",
            policy: .init(quietHoursEnabled: true, now: night)
        ))

        // Quick reply target parsing
        let target = NotificationContentRules.parseQuickReplyTarget(userInfo: [
            "kodeTargetType": "alan",
            "kodeAlanID": "a1",
            "kodeRoomID": "r1",
        ])
        XCTAssertEqual(target, .init(kind: .alan, alanID: "a1", roomID: "r1"))
    }

    func testPollsPinnedMessagesStoryEmojisAndCloseFriendsRules() {
        let poll = KodePollWire(
            id: "p1",
            question: "Akşam nereye?",
            options: [.init(id: "o1", text: "Kadıköy"), .init(id: "o2", text: "Beşiktaş")],
            allowsMultiple: false
        )
        XCTAssertTrue(poll.isValid)
        XCTAssertTrue(poll.fallbackText().contains("Kadıköy"))

        var state = KodePollState(poll: poll, threadID: "g:1", creatorID: "me", expiresAt: Date().addingTimeInterval(3600))
        state = state.applyingToggle(voterID: "me", optionID: "o1")
        state = state.applyingWireVote(KodePollVoteWire(pollID: "p1", optionIDs: ["o2"], voterID: "u2", voterName: "Ali"))
        XCTAssertEqual(state.totalVoters, 2)
        let tallies = state.tallies(selfID: "me")
        XCTAssertEqual(tallies.first(where: { $0.optionID == "o1" })?.votes, 1)
        XCTAssertEqual(tallies.first(where: { $0.optionID == "o1" })?.selectedByMe, true)
        XCTAssertEqual(tallies.first(where: { $0.optionID == "o2" })?.votes, 1)
        // Closing poll stops further votes
        state = state.applyingWireVote(KodePollVoteWire(pollID: "p1", optionIDs: [], voterID: "me", voterName: "Kaan", closePoll: true))
        XCTAssertTrue(state.poll.closed)
        XCTAssertEqual(state.applyingToggle(voterID: "u3", optionID: "o1").totalVoters, 2)

        // Pinned message pruning
        let pruned = PinnedMessageRules.prune(pins: ["c1": "m1", "g:1": "m2"], liveMessageIDs: ["m1"])
        XCTAssertEqual(pruned, ["c1": "m1"])

        // Story emoji reactions: latest per author wins
        let agg = StoryEmojiReactionRules.aggregate([
            .init(authorID: "u1", authorName: "Ali", emoji: "🔥"),
            .init(authorID: "u1", authorName: "Ali", emoji: "❤️"),
            .init(authorID: "me", authorName: "Kaan", emoji: "❤️"),
        ], selfID: "me")
        XCTAssertEqual(agg.latestPerAuthor.count, 2)
        XCTAssertEqual(agg.summaries.first?.emoji, "❤️")
        XCTAssertEqual(agg.summaries.first?.count, 2)
        XCTAssertEqual(agg.summaries.first?.reactedByMe, true)

        // Close-friends story recipient filtering & key resolution
        let peers = [
            FeedVisibility.Peer(id: "f1", friendship: "friends", blocked: false),
            FeedVisibility.Peer(id: "f2", friendship: "friends", blocked: true),
            FeedVisibility.Peer(id: "f3", friendship: "pendingIn", blocked: false),
        ]
        XCTAssertEqual(CloseFriendsStoryRules.eligibleRecipients(closeFriendIDs: ["f1", "f2", "f3"], peers: peers), ["f1"])
        let itemKey = Data(repeating: 0xAA, count: 32)
        let authorKey = Data(repeating: 0xBB, count: 32)
        XCTAssertEqual(
            CloseFriendsStoryRules.resolveKey(itemID: "s1", authorID: "f1", itemKeys: ["s1": itemKey], authorKey: authorKey),
            itemKey
        )
    }

    func testNotificationContentRulesSuppressesOldAndDuplicateMessages() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        // Fresh unseen message passes
        XCTAssertTrue(
            NotificationContentRules.shouldPostLocalNotification(
                messageID: "msg-1",
                createdAt: now.addingTimeInterval(-30),
                alreadyNotifiedIDs: [],
                now: now
            )
        )
        // Duplicate message ID is suppressed
        XCTAssertFalse(
            NotificationContentRules.shouldPostLocalNotification(
                messageID: "msg-1",
                createdAt: now.addingTimeInterval(-5),
                alreadyNotifiedIDs: ["msg-1"],
                now: now
            )
        )
        // Old message beyond 5-minute window is suppressed (prevents replay flood from mailbox drain)
        XCTAssertFalse(
            NotificationContentRules.shouldPostLocalNotification(
                messageID: "msg-old",
                createdAt: now.addingTimeInterval(-600),
                alreadyNotifiedIDs: [],
                now: now
            )
        )
        // Empty message ID is suppressed
        XCTAssertFalse(
            NotificationContentRules.shouldPostLocalNotification(
                messageID: "   ",
                createdAt: now,
                alreadyNotifiedIDs: [],
                now: now
            )
        )
    }

    func testCallDiagnosticLogCapsAndRedacts() {
        let log = CallDiagnosticLog()
        for index in 0..<230 {
            log.record("share-tapped", detail: "n=\(index)")
        }
        XCTAssertEqual(log.snapshot().count, CallDiagnosticLog.capacity)
        XCTAssertEqual(log.snapshot().first?.detail, "n=30")
        log.record("roster-failed", detail: "room=kizil-482-kurt identity=aabbccddeeff00112233445566778899")
        let text = log.copyText()
        XCTAssertFalse(text.contains("kizil-482-kurt"))
        XCTAssertFalse(text.contains("aabbccddeeff00112233445566778899"))
        XCTAssertTrue(text.contains("roster-failed"))
        XCTAssertTrue(text.contains("[redacted]"))
        log.record("call-end", detail: "reason=user-hangup path=endCall")
        XCTAssertTrue(log.copyText().contains("call-end"))
        XCTAssertFalse(log.copyText().contains("callKey"))
    }
}
