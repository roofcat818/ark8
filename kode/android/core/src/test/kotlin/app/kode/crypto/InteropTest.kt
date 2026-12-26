package app.kode.crypto

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class InteropTest {
    private val json = Json { ignoreUnknownKeys = true }

    @Serializable
    data class Vector(
        val aliceAgreementPriv: String,
        val aliceSigningPriv: String,
        val bobAgreementPriv: String,
        val bobSigningPriv: String,
        val sender: String,
        val kind: String,
        val body: String,
        val blob: String,
        val mailbox: String,
    )

    @Test
    fun opensSwiftSealedFixture() {
        val vector = json.decodeFromString<Vector>(fixture().readText())
        val opened = openVector(vector)
        assertEquals(vector.kind, opened.kind)
        assertEquals(vector.body, opened.body)
    }

    @Test
    fun androidSealOpensWithSameKeysAndMatchesInbox() {
        val vector = json.decodeFromString<Vector>(fixture().readText())
        val alice = LocalIdentity.fromPrivate(Bytes.unhex(vector.aliceAgreementPriv), Bytes.unhex(vector.aliceSigningPriv))
        val bob = LocalIdentity.fromPrivate(Bytes.unhex(vector.bobAgreementPriv), Bytes.unhex(vector.bobSigningPriv))
        val secretA = sharedSecret(alice.agreementPrivate, bob.publicIdentity.agreement)
        val secretB = sharedSecret(bob.agreementPrivate, alice.publicIdentity.agreement)
        assertArrayEquals(secretA, secretB)
        val aliceInitiator = isInitiator(alice.kodeID, bob.kodeID)
        val root = pairwiseRoot(
            secretA,
            if (aliceInitiator) alice.kodeID else bob.kodeID,
            if (aliceInitiator) bob.kodeID else alice.kodeID,
        )
        val aliceState = SymmetricRatchet.initialize(root, aliceInitiator)
        val bobState = SymmetricRatchet.initialize(root, !aliceInitiator)
        val mailbox = inboxTokenHex(bob.publicIdentity.agreement)
        val payload = SealedSender.payload("text", alice, "android-interop".toByteArray(), messageID = "and-1")
        val packet = SealedSender.seal(payload, aliceState, mailbox)
        assertEquals(mailbox, packet.mailboxHex)
        assertTrue(PacketPadding.buckets.contains(packet.blob.size))
        val opened = SealedSender.open(packet.blob, bobState)
        assertEquals("text", opened.kind)
        assertEquals("android-interop", opened.bodyBytes().decodeToString())
        assertEquals("and-1", opened.messageID)
        assertEquals(alice.kodeID, opened.senderKodeID)

        val out = File("build/android-sealed.json")
        out.parentFile.mkdirs()
        out.writeText(
            """
            {
              "aliceAgreementPriv":"${vector.aliceAgreementPriv}",
              "aliceSigningPriv":"${vector.aliceSigningPriv}",
              "bobAgreementPriv":"${vector.bobAgreementPriv}",
              "bobSigningPriv":"${vector.bobSigningPriv}",
              "sender":"alice",
              "kind":"text",
              "body":"${Bytes.b64("android-interop".toByteArray())}",
              "blob":"${Bytes.b64(packet.blob)}",
              "mailbox":"$mailbox"
            }
            """.trimIndent(),
        )
    }

    @Test
    fun meetHandshakePaddingAndPrivacyMatchWireRules() {
        assertTrue(MeetCode.isWellFormed("kode://meet/KIZIL-482-KURT"))
        assertEquals("KIZIL-482-KURT", MeetCode.normalize("kode://meet/kizil-482-kurt"))
        assertEquals(64, MeetCode.slotToken("KIZIL-482-KURT").length)
        val alice = LocalIdentity.generate()
        val card = HandshakeCard(
            kodeID = alice.kodeID,
            displayName = "Ayşe",
            avatarStyle = "woman",
            agreementPub = Bytes.b64(alice.publicIdentity.agreement),
            signingPub = Bytes.b64(alice.publicIdentity.signing),
            inboxToken = inboxTokenHex(alice.publicIdentity.agreement),
            bio = "Güvenlik için KODE",
            presence = "available",
        )
        val opened = Handshake.open(Handshake.seal(card))
        assertEquals(card.kodeID, opened.kodeID)
        assertEquals(card.inboxToken, opened.inboxToken)
        assertEquals("🙂", MsnShortcuts.convert(":)"))
        assertEquals("😃", MsnShortcuts.convert(":D"))
        assertEquals("❤️", MsnShortcuts.convert("<3"))
        assertEquals("❤️", MsnShortcuts.convert("(L)"))
        assertEquals("😛", MsnShortcuts.convert(":p"))

        val track = NowPlayingTrack("Karma Police", "Radiohead", "lastfm", "https://example.invalid")
        assertNotNull(ProfilePrivacy.visibleTrack(track, "available", false))
        assertNull(ProfilePrivacy.visibleTrack(track, "invisible", false))
        assertNull(ProfilePrivacy.visibleTrack(track, "available", true))
        val hidden = ProfilePrivacy.outgoing("Ayşe", "Güvenlik için KODE", "invisible", "woman", null, true, true, track, false)
        assertNull(hidden.nowPlaying)
        assertEquals(PayloadKinds.all.size, 18)
        assertTrue(PayloadKinds.all.contains("feedVideo"))
        assertTrue(PayloadKinds.all.contains("viewOnceOpened"))
    }

    private fun openVector(vector: Vector): InnerPayload {
        val alice = LocalIdentity.fromPrivate(Bytes.unhex(vector.aliceAgreementPriv), Bytes.unhex(vector.aliceSigningPriv))
        val bob = LocalIdentity.fromPrivate(Bytes.unhex(vector.bobAgreementPriv), Bytes.unhex(vector.bobSigningPriv))
        val sender = if (vector.sender == "alice") alice else bob
        val receiver = if (vector.sender == "alice") bob else alice
        val secret = sharedSecret(receiver.agreementPrivate, sender.publicIdentity.agreement)
        val receiverInitiator = isInitiator(receiver.kodeID, sender.kodeID)
        val root = pairwiseRoot(
            secret,
            if (receiverInitiator) receiver.kodeID else sender.kodeID,
            if (receiverInitiator) sender.kodeID else receiver.kodeID,
        )
        val state = SymmetricRatchet.initialize(root, receiverInitiator)
        val opened = SealedSender.open(Bytes.unb64(vector.blob), state)
        assertEquals(sender.kodeID, opened.senderKodeID)
        assertEquals(inboxTokenHex(receiver.publicIdentity.agreement), vector.mailbox)
        return opened
    }

    @Test
    fun callFrameRoundTripMatchesSequenceAndRoomKey() {
        val key = CallFrame.deriveKey(ByteArray(32) { 9 }, "room-token-abcdefgh")
        val pcm = byteArrayOf(1, 2, 3, 4, 5, 6)
        val sealed = CallFrame.seal(pcm, 7, key)
        val opened = CallFrame.open(sealed, key)
        assertNotNull(opened)
        assertEquals(7, opened!!.first)
        assertArrayEquals(pcm, opened.second)
        assertNull(CallFrame.open(byteArrayOf(0, 1), key))
        assertTrue(CallFrame.roomToken().length >= 16)
    }

    private fun fixture(): File {
        val candidates = listOf(
            File("src/test/resources/swift-sealed.json"),
            File("core/src/test/resources/swift-sealed.json"),
            File("../desktop/test/fixtures/swift-sealed.json"),
            File("../../desktop/test/fixtures/swift-sealed.json"),
        )
        return candidates.first { it.exists() }
    }
}
