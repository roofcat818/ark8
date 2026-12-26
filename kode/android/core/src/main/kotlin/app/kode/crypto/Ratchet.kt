package app.kode.crypto

data class RatchetState(
    var rootKey: ByteArray,
    var sendChain: ByteArray,
    var recvChain: ByteArray,
    var sendCount: Int = 0,
    var recvCount: Int = 0,
    var previousSendCount: Int = 0,
)

data class SendStep(val n: Int, val pn: Int, val key: ByteArray)

object SymmetricRatchet {
    fun initialize(root: ByteArray, initiator: Boolean): RatchetState {
        val sendInfo = if (initiator) "kode-chain-a2b" else "kode-chain-b2a"
        val recvInfo = if (initiator) "kode-chain-b2a" else "kode-chain-a2b"
        return RatchetState(
            rootKey = root,
            sendChain = kdf(root, sendInfo),
            recvChain = kdf(root, recvInfo),
        )
    }

    fun nextSend(state: RatchetState): SendStep {
        val key = kdf(state.sendChain, "kode-msg-key")
        state.sendChain = kdf(state.sendChain, "kode-chain-step")
        val step = SendStep(state.sendCount, state.previousSendCount, key)
        state.sendCount += 1
        return step
    }

    fun nextRecv(state: RatchetState, n: Int): ByteArray {
        if (n < state.recvCount) error("ratchetDesync")
        var skipped = 0
        while (state.recvCount < n) {
            state.recvChain = kdf(state.recvChain, "kode-chain-step")
            state.recvCount += 1
            skipped += 1
            if (skipped > 64) error("ratchetDesync")
        }
        val key = kdf(state.recvChain, "kode-msg-key")
        state.recvChain = kdf(state.recvChain, "kode-chain-step")
        state.recvCount += 1
        return key
    }

    private fun kdf(key: ByteArray, info: String): ByteArray = Bytes.hmacSha256(key, info.toByteArray())
}
