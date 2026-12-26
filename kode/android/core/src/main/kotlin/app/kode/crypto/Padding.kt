package app.kode.crypto

object PacketPadding {
    val buckets = intArrayOf(4096, 16384, 65536, 524288, 1048576, 2097152, 4194304)

    fun fitting(payloadSize: Int): Int? {
        val needed = payloadSize + 4
        return buckets.firstOrNull { it >= needed }
    }

    fun pad(payload: ByteArray, bucket: Int? = null): ByteArray {
        val chosen = bucket ?: fitting(payload.size) ?: error("payloadTooLarge")
        require(payload.size + 4 <= chosen) { "payloadTooLarge" }
        val out = Bytes.random(chosen)
        Bytes.u32be(payload.size).copyInto(out, 0)
        payload.copyInto(out, 4)
        return out
    }

    fun unpad(padded: ByteArray): ByteArray {
        require(buckets.contains(padded.size)) { "invalidBucket" }
        val length = Bytes.readU32be(padded)
        require(length >= 0 && 4 + length <= padded.size) { "invalidPadding" }
        return padded.copyOfRange(4, 4 + length)
    }
}
