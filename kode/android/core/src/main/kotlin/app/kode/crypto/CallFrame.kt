package app.kode.crypto

import java.util.Base64

/** Per-call binary frame: 4-byte big-endian sequence + AES-GCM sealed 16 kHz PCM. */
object CallFrame {
    fun deriveKey(secret: ByteArray, room: String): ByteArray =
        Bytes.hkdfSha256(secret, room.toByteArray(), "kode-call-ws".toByteArray(), 32)

    fun sharedKey(callKey: ByteArray): ByteArray = callKey.copyOf()

    fun roomID(callID: String): String = Bytes.sha256(callID.toByteArray()).joinToString("") { "%02x".format(it.toInt() and 0xff) }

    fun freshCallKey(): ByteArray = Bytes.random(32)

    fun seal(pcm: ByteArray, sequence: Int, key: ByteArray): ByteArray {
        val header = byteArrayOf(
            ((sequence ushr 24) and 0xff).toByte(),
            ((sequence ushr 16) and 0xff).toByte(),
            ((sequence ushr 8) and 0xff).toByte(),
            (sequence and 0xff).toByte(),
        )
        return header + SealedSender.sealAes(pcm, key, header)
    }

    fun open(frame: ByteArray, key: ByteArray): Pair<Int, ByteArray>? {
        if (frame.size <= 4) return null
        val header = frame.copyOfRange(0, 4)
        val sequence = ((header[0].toInt() and 0xff) shl 24) or
            ((header[1].toInt() and 0xff) shl 16) or
            ((header[2].toInt() and 0xff) shl 8) or
            (header[3].toInt() and 0xff)
        val pcm = runCatching { SealedSender.openAes(frame.copyOfRange(4, frame.size), key, header) }.getOrNull()
            ?: return null
        return sequence to pcm
    }

    fun roomToken(): String {
        val encoded = Base64.getUrlEncoder().withoutPadding().encodeToString(Bytes.random(24))
        return encoded
    }
}
