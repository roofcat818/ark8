package app.kode.crypto

import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

@Serializable
data class InnerPayload(
    val kind: String,
    val senderKodeID: String,
    val senderAgreementPub: String,
    val senderSigningPub: String,
    val body: String,
    val sentAt: Double,
    val replyTo: String? = null,
    val reaction: String? = null,
    val messageID: String? = null,
) {
    fun bodyBytes(): ByteArray = Bytes.unb64(body)
    fun agreementPub(): ByteArray = Bytes.unb64(senderAgreementPub)
    fun signingPub(): ByteArray = Bytes.unb64(senderSigningPub)
}

data class SealedPacket(
    val mailboxHex: String,
    val envelopeID: String,
    val blob: ByteArray,
)

object SealedSender {
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = false
        explicitNulls = false
    }

    fun payload(
        kind: String,
        identity: LocalIdentity,
        body: ByteArray,
        replyTo: String? = null,
        reaction: String? = null,
        messageID: String? = null,
        sentAt: Double = System.currentTimeMillis().toDouble(),
    ): InnerPayload = InnerPayload(
        kind = kind,
        senderKodeID = identity.kodeID,
        senderAgreementPub = Bytes.b64(identity.publicIdentity.agreement),
        senderSigningPub = Bytes.b64(identity.publicIdentity.signing),
        body = Bytes.b64(body),
        sentAt = sentAt,
        replyTo = replyTo,
        reaction = reaction,
        messageID = messageID,
    )

    fun seal(payload: InnerPayload, state: RatchetState, mailboxHex: String): SealedPacket {
        val inner = json.encodeToString(payload).toByteArray()
        val padded = PacketPadding.pad(inner)
        val step = SymmetricRatchet.nextSend(state)
        val header = Bytes.concat(Bytes.u32be(step.n), Bytes.u32be(step.pn))
        val ciphertext = sealAes(padded, step.key, header)
        val framed = PacketPadding.pad(Bytes.concat(header, ciphertext))
        return SealedPacket(mailboxHex, Bytes.hex(Bytes.random(16)), framed)
    }

    fun open(blob: ByteArray, state: RatchetState): InnerPayload {
        val framed = PacketPadding.unpad(blob)
        require(framed.size > 8) { "decryptFailed" }
        val header = framed.copyOfRange(0, 8)
        val n = Bytes.readU32be(header, 0)
        val key = SymmetricRatchet.nextRecv(state, n)
        val padded = openAes(framed.copyOfRange(8, framed.size), key, header)
        val inner = PacketPadding.unpad(padded)
        return json.decodeFromString(inner.decodeToString())
    }

    fun sealAes(plaintext: ByteArray, key: ByteArray, aad: ByteArray = ByteArray(0)): ByteArray {
        val nonce = Bytes.random(12)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
        if (aad.isNotEmpty()) cipher.updateAAD(aad)
        return Bytes.concat(nonce, cipher.doFinal(plaintext))
    }

    fun openAes(combined: ByteArray, key: ByteArray, aad: ByteArray = ByteArray(0)): ByteArray {
        require(combined.size >= 28) { "decryptFailed" }
        val nonce = combined.copyOfRange(0, 12)
        val sealed = combined.copyOfRange(12, combined.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
        if (aad.isNotEmpty()) cipher.updateAAD(aad)
        return cipher.doFinal(sealed)
    }
}

object PayloadKinds {
    val all = listOf(
        "text", "voice", "nudge", "viewOnce", "receipt", "typing", "screenshotAlert",
        "callSignal", "profile", "intro", "voiceListened", "dummy", "destructNotice",
        "accountDestroyed", "videoNote", "reaction", "viewOnceOpened", "feedVideo",
    )
}
