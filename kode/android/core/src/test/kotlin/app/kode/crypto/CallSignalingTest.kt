package app.kode.crypto

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CallSignalingTest {
    private val sampleSDP = """
        v=0
        o=- 1 1 IN IP4 127.0.0.1
        s=-
        t=0 0
        a=fingerprint:sha-256 11:22:33:44:55:66:77:88:99:00:AA:BB:CC:DD:EE:FF:11:22:33:44:55:66:77:88:99:00:AA:BB:CC:DD:EE:FF
        m=audio 9 UDP/TLS/RTP/SAVPF 111
    """.trimIndent()

    @Test
    fun signalingRoundTripBindsFingerprintAndRejectsTamper() {
        val alice = LocalIdentity.generate()
        val bob = LocalIdentity.generate()
        val fingerprint = CallSignaling.extractFingerprint(sampleSDP)
        assertNotNull(fingerprint)
        assertEquals(64, fingerprint!!.length)
        var offer = CallSignalMessage(
            callId = "call-1",
            type = "offer",
            sdp = sampleSDP,
            sdpType = "offer",
            fingerprint = fingerprint,
            seq = 1,
        )
        offer = CallSignaling.sign(offer, alice.signingPrivate)
        assertTrue(CallSignaling.verify(offer, alice.publicIdentity.signing))
        assertFalse(CallSignaling.verify(offer, bob.publicIdentity.signing))

        val decoded = CallSignaling.decode(CallSignaling.encode(offer))
        assertEquals("offer", decoded.type)
        assertEquals(fingerprint, decoded.fingerprint)
        assertTrue(CallSignaling.fingerprintMatchesSDP(decoded))

        val key = CallFrame.freshCallKey()
        val opened = CallSignaling.open(CallSignaling.seal(offer, key, 9), key)
        assertNotNull(opened)
        assertEquals(sampleSDP, opened!!.sdp)
        assertTrue(CallSignaling.verify(opened, alice.publicIdentity.signing))

        val tampered = opened.copy(sdp = sampleSDP.replace("11:22:33:44", "FF:EE:DD:CC"))
        assertFalse(CallSignaling.fingerprintMatchesSDP(tampered))
        assertFalse(CallSignaling.verify(tampered, alice.publicIdentity.signing))

        val ice = CallSignaling.sign(
            CallSignalMessage(
                callId = "call-1",
                type = "ice",
                candidate = "candidate:1 1 UDP 1 1.1.1.1 9 typ host",
                sdpMid = "0",
                sdpMLineIndex = 0,
                fingerprint = fingerprint,
                seq = 2,
            ),
            alice.signingPrivate,
        )
        assertTrue(CallSignaling.verify(ice, alice.publicIdentity.signing))
        assertEquals(3, CallSignaling.stunServers.size)
        assertTrue(CallSignaling.stunServers.none { it.contains("turn:") })
    }

    @Test
    fun fallbackMachineTimesOutThenRelay() {
        val machine = CallFallbackMachine()
        machine.start(1_000)
        assertEquals(CallTransportPhase.connecting, machine.phase)
        assertEquals("Doğrudan bağlantı kuruluyor", machine.statusTR)
        assertFalse(machine.tick(1_000 + 6_999))
        assertTrue(machine.tick(1_000 + 7_000))
        assertEquals(CallTransportPhase.fallback, machine.phase)
        assertTrue(machine.usesRelayMedia)
        assertEquals("Relay üzerinden", machine.statusTR)
        machine.hangup()
        assertEquals(CallTransportPhase.ended, machine.phase)

        val connected = CallFallbackMachine()
        connected.start(50)
        connected.iceConnected()
        assertEquals(CallTransportPhase.p2p, connected.phase)
        assertEquals("Doğrudan bağlantı", connected.statusTR)
        assertFalse(connected.tick(50_000))
        connected.iceFailed()
        assertEquals(CallTransportPhase.fallback, connected.phase)
        connected.peerRequestedFallback()
        assertEquals(CallTransportPhase.fallback, connected.phase)
    }
}
