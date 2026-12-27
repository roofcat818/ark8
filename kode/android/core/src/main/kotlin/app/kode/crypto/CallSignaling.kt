package app.kode.crypto

import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.bouncycastle.crypto.params.Ed25519PrivateKeyParameters
import org.bouncycastle.crypto.params.Ed25519PublicKeyParameters
import org.bouncycastle.crypto.signers.Ed25519Signer

@Serializable
data class CallSignalMessage(
    val v: Int = 1,
    val callId: String,
    val type: String,
    val sdp: String? = null,
    val sdpType: String? = null,
    val candidate: String? = null,
    val sdpMid: String? = null,
    val sdpMLineIndex: Int? = null,
    val fingerprint: String? = null,
    val cameraOn: Boolean? = null,
    val seq: Int,
    val sig: String? = null,
)

object CallSignaling {
    val stunServers = listOf(
        "stun:stun.l.google.com:19302",
        "stun:stun1.l.google.com:19302",
        "stun:stun.cloudflare.com:3478",
    )
    const val iceTimeoutMs = 7_000
    private val allowedTypes = setOf(
        "offer", "answer", "ice", "renegotiate", "renegotiate-answer", "camera", "fallback", "hangup",
    )
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        explicitNulls = false
    }

    fun extractFingerprint(sdp: String): String? {
        for (raw in sdp.lineSequence()) {
            val line = raw.trim()
            if (!line.lowercase().startsWith("a=fingerprint:")) continue
            val rest = line.substringAfter(":").trim()
            val parts = rest.split(Regex("\\s+"), limit = 2)
            if (parts.size != 2) continue
            val algo = parts[0].lowercase()
            if (algo != "sha-256" && algo != "sha256") continue
            val normalized = normalizeFingerprint(parts[1])
            if (normalized.length == 64) return normalized
        }
        return null
    }

    fun normalizeFingerprint(raw: String): String =
        raw.lowercase().filter { it.isDigit() || it in 'a'..'f' }

    fun fingerprintMatchesSDP(message: CallSignalMessage): Boolean {
        val sdp = message.sdp
        if (sdp.isNullOrEmpty()) return true
        val expected = message.fingerprint?.let(::normalizeFingerprint) ?: return false
        if (expected.length != 64) return false
        return extractFingerprint(sdp) == expected
    }

    fun signingBytes(message: CallSignalMessage): ByteArray {
        val fingerprint = message.fingerprint?.let(::normalizeFingerprint) ?: "-"
        val camera = when (message.cameraOn) {
            true -> "1"
            false -> "0"
            null -> "-"
        }
        val canonical = listOf(
            "kode-webrtc-v1",
            message.callId,
            message.type,
            message.seq.toString(),
            fingerprint,
            message.sdpType ?: "-",
            message.sdp ?: "-",
            message.candidate ?: "-",
            message.sdpMid ?: "-",
            message.sdpMLineIndex?.toString() ?: "-",
            camera,
        ).joinToString("\n")
        return canonical.toByteArray()
    }

    fun sign(message: CallSignalMessage, signingPrivate: ByteArray): CallSignalMessage {
        val unsigned = message.copy(sig = null)
        val signer = Ed25519Signer()
        signer.init(true, Ed25519PrivateKeyParameters(signingPrivate, 0))
        val bytes = signingBytes(unsigned)
        signer.update(bytes, 0, bytes.size)
        return unsigned.copy(sig = Bytes.b64(signer.generateSignature()))
    }

    fun verify(message: CallSignalMessage, signingPublic: ByteArray): Boolean {
        if (message.v != 1 || message.callId.isEmpty() || message.type !in allowedTypes) return false
        if (!fingerprintMatchesSDP(message)) return false
        val signature = message.sig?.let { runCatching { Bytes.unb64(it) }.getOrNull() } ?: return false
        val verifier = Ed25519Signer()
        verifier.init(false, Ed25519PublicKeyParameters(signingPublic, 0))
        val bytes = signingBytes(message.copy(sig = null))
        verifier.update(bytes, 0, bytes.size)
        return verifier.verifySignature(signature)
    }

    fun encode(message: CallSignalMessage): ByteArray = json.encodeToString(message).toByteArray()

    fun decode(data: ByteArray): CallSignalMessage = json.decodeFromString(data.decodeToString())

    fun seal(message: CallSignalMessage, key: ByteArray, sequence: Int): ByteArray =
        CallFrame.seal(encode(message), sequence, key)

    fun open(blob: ByteArray, key: ByteArray): CallSignalMessage? {
        val opened = CallFrame.open(blob, key) ?: return null
        return runCatching { decode(opened.second) }.getOrNull()
    }
}

enum class CallTransportPhase { idle, connecting, p2p, fallback, ended }

class CallFallbackMachine(
    var phase: CallTransportPhase = CallTransportPhase.idle,
    var iceTimeoutMs: Int = CallSignaling.iceTimeoutMs,
    var startedAtMs: Long? = null,
) {
    fun start(nowMs: Long) {
        phase = CallTransportPhase.connecting
        startedAtMs = nowMs
    }

    fun iceConnected() {
        if (phase == CallTransportPhase.connecting || phase == CallTransportPhase.p2p) {
            phase = CallTransportPhase.p2p
        }
    }

    fun iceFailed() {
        if (phase == CallTransportPhase.connecting || phase == CallTransportPhase.p2p) {
            phase = CallTransportPhase.fallback
        }
    }

    fun peerRequestedFallback() {
        iceFailed()
    }

    fun tick(nowMs: Long): Boolean {
        val started = startedAtMs ?: return false
        if (phase == CallTransportPhase.connecting && nowMs - started >= iceTimeoutMs) {
            phase = CallTransportPhase.fallback
            return true
        }
        return false
    }

    fun hangup() {
        phase = CallTransportPhase.ended
        startedAtMs = null
    }

    val usesRelayMedia: Boolean get() = phase == CallTransportPhase.fallback
    val usesPeerMedia: Boolean get() = phase == CallTransportPhase.p2p || phase == CallTransportPhase.connecting

    val statusTR: String
        get() = when (phase) {
            CallTransportPhase.idle, CallTransportPhase.ended -> ""
            CallTransportPhase.connecting -> "Doğrudan bağlantı kuruluyor"
            CallTransportPhase.p2p -> "Doğrudan bağlantı"
            CallTransportPhase.fallback -> "Relay üzerinden"
        }
}
