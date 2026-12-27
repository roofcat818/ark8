package app.kode.messenger.media

import android.content.Context
import android.media.AudioManager
import app.kode.crypto.CallSignaling
import org.webrtc.AudioSource
import org.webrtc.AudioTrack
import org.webrtc.Camera2Enumerator
import org.webrtc.CameraVideoCapturer
import org.webrtc.DataChannel
import org.webrtc.DefaultVideoDecoderFactory
import org.webrtc.DefaultVideoEncoderFactory
import org.webrtc.EglBase
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.RtpReceiver
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.SurfaceTextureHelper
import org.webrtc.SurfaceViewRenderer
import org.webrtc.VideoSource
import org.webrtc.VideoTrack
import org.webrtc.audio.JavaAudioDeviceModule

class WebRTCCallEngine(private val context: Context) {
    var onLocalSDP: ((SessionDescription) -> Unit)? = null
    var onIceCandidate: ((IceCandidate) -> Unit)? = null
    var onConnected: (() -> Unit)? = null
    var onFailed: (() -> Unit)? = null
    var onRemoteVideo: ((VideoTrack?) -> Unit)? = null
    var onLocalVideo: ((VideoTrack?) -> Unit)? = null

    val eglBase: EglBase = EglBase.create()
    private val audio = context.getSystemService(AudioManager::class.java)
    private var factory: PeerConnectionFactory? = null
    private var peer: PeerConnection? = null
    private var audioSource: AudioSource? = null
    private var audioTrack: AudioTrack? = null
    private var videoSource: VideoSource? = null
    private var videoTrack: VideoTrack? = null
    private var capturer: CameraVideoCapturer? = null
    private var textureHelper: SurfaceTextureHelper? = null
    private var makingOffer = false
    private var ignoreOffer = false
    private var polite = false
    private var remoteReady = false
    private val pendingRemote = mutableListOf<IceCandidate>()
    var localFingerprint: String = ""
        private set
    var cameraEnabled = false
        private set
    var muted = false
        set(value) {
            field = value
            audioTrack?.setEnabled(!value)
        }

    fun start(polite: Boolean) {
        stop()
        this.polite = polite
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        PeerConnectionFactory.initialize(
            PeerConnectionFactory.InitializationOptions.builder(context.applicationContext)
                .setEnableInternalTracer(false)
                .createInitializationOptions(),
        )
        val encoder = DefaultVideoEncoderFactory(eglBase.eglBaseContext, true, true)
        val decoder = DefaultVideoDecoderFactory(eglBase.eglBaseContext)
        val adm = JavaAudioDeviceModule.builder(context.applicationContext).createAudioDeviceModule()
        factory = PeerConnectionFactory.builder()
            .setAudioDeviceModule(adm)
            .setVideoEncoderFactory(encoder)
            .setVideoDecoderFactory(decoder)
            .createPeerConnectionFactory()
        val ice = CallSignaling.stunServers.map { PeerConnection.IceServer.builder(it).createIceServer() }
        val config = PeerConnection.RTCConfiguration(ice).apply {
            sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
            continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_CONTINUALLY
            bundlePolicy = PeerConnection.BundlePolicy.MAXBUNDLE
            rtcpMuxPolicy = PeerConnection.RtcpMuxPolicy.REQUIRE
        }
        peer = factory?.createPeerConnection(config, object : PeerConnection.Observer {
            override fun onSignalingChange(state: PeerConnection.SignalingState?) {}
            override fun onIceConnectionChange(state: PeerConnection.IceConnectionState?) {
                when (state) {
                    PeerConnection.IceConnectionState.CONNECTED,
                    PeerConnection.IceConnectionState.COMPLETED,
                    -> onConnected?.invoke()
                    PeerConnection.IceConnectionState.FAILED,
                    PeerConnection.IceConnectionState.CLOSED,
                    -> onFailed?.invoke()
                    else -> {}
                }
            }
            override fun onIceConnectionReceivingChange(receiving: Boolean) {}
            override fun onIceGatheringChange(state: PeerConnection.IceGatheringState?) {}
            override fun onIceCandidate(candidate: IceCandidate?) {
                candidate?.let { onIceCandidate?.invoke(it) }
            }
            override fun onIceCandidatesRemoved(candidates: Array<out IceCandidate>?) {}
            override fun onAddStream(stream: MediaStream?) {
                stream?.videoTracks?.firstOrNull()?.let { onRemoteVideo?.invoke(it) }
            }
            override fun onRemoveStream(stream: MediaStream?) {}
            override fun onDataChannel(channel: DataChannel?) {}
            override fun onRenegotiationNeeded() {}
            override fun onAddTrack(receiver: RtpReceiver?, streams: Array<out MediaStream>?) {
                (receiver?.track() as? VideoTrack)?.let { onRemoteVideo?.invoke(it) }
            }
        })
        audioSource = factory?.createAudioSource(MediaConstraints())
        audioTrack = factory?.createAudioTrack("kode-audio", audioSource)
        audioTrack?.setEnabled(!muted)
        peer?.addTrack(audioTrack, listOf("kode"))
    }

    fun createOffer() {
        val pc = peer ?: return
        makingOffer = true
        pc.createOffer(object : SimpleSdp() {
            override fun onCreateSuccess(desc: SessionDescription?) {
                if (desc == null) {
                    makingOffer = false
                    return
                }
                pc.setLocalDescription(object : SimpleSdp() {
                    override fun onSetSuccess() {
                        makingOffer = false
                        localFingerprint = CallSignaling.extractFingerprint(desc.description).orEmpty()
                        onLocalSDP?.invoke(desc)
                    }
                    override fun onSetFailure(error: String?) { makingOffer = false }
                }, desc)
            }
            override fun onCreateFailure(error: String?) { makingOffer = false }
        }, mediaConstraints())
    }

    fun applyRemote(sdp: SessionDescription, expectedFingerprint: String) {
        val pc = peer ?: return
        val remotePrint = CallSignaling.extractFingerprint(sdp.description).orEmpty()
        val expected = CallSignaling.normalizeFingerprint(expectedFingerprint)
        if (remotePrint.isEmpty() || remotePrint != expected) {
            onFailed?.invoke()
            return
        }
        val readyForOffer = !makingOffer &&
            (pc.signalingState() == PeerConnection.SignalingState.STABLE ||
                pc.signalingState() == PeerConnection.SignalingState.HAVE_LOCAL_OFFER)
        val collision = sdp.type == SessionDescription.Type.OFFER && !readyForOffer
        ignoreOffer = !polite && collision
        if (ignoreOffer) return
        val apply = {
            pc.setRemoteDescription(object : SimpleSdp() {
                override fun onSetSuccess() {
                    remoteReady = true
                    flushCandidates()
                    if (sdp.type == SessionDescription.Type.OFFER) createAnswer()
                }
                override fun onSetFailure(error: String?) { onFailed?.invoke() }
            }, sdp)
        }
        if (collision && polite) {
            pc.setLocalDescription(object : SimpleSdp() {
                override fun onSetSuccess() { apply() }
            }, SessionDescription(SessionDescription.Type.ROLLBACK, ""))
        } else {
            apply()
        }
    }

    fun addIce(candidate: IceCandidate) {
        if (remoteReady) peer?.addIceCandidate(candidate) else pendingRemote.add(candidate)
    }

    fun setCameraEnabled(enabled: Boolean) {
        cameraEnabled = enabled
        if (enabled) startCamera() else {
            runCatching { capturer?.stopCapture() }
            videoTrack?.setEnabled(false)
            onLocalVideo?.invoke(null)
        }
        if (peer?.signalingState() == PeerConnection.SignalingState.STABLE) createOffer()
    }

    fun attachRemote(renderer: SurfaceViewRenderer, track: VideoTrack?) {
        renderer.init(eglBase.eglBaseContext, null)
        renderer.setMirror(false)
        track?.addSink(renderer)
    }

    fun applyRoute(speaker: Boolean, bluetooth: Boolean) {
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        audio.isSpeakerphoneOn = speaker && !bluetooth
    }

    fun stop() {
        runCatching { capturer?.stopCapture() }
        capturer?.dispose()
        capturer = null
        textureHelper?.dispose()
        textureHelper = null
        videoTrack = null
        videoSource?.dispose()
        videoSource = null
        audioTrack = null
        audioSource?.dispose()
        audioSource = null
        pendingRemote.clear()
        remoteReady = false
        cameraEnabled = false
        localFingerprint = ""
        onRemoteVideo?.invoke(null)
        peer?.close()
        peer?.dispose()
        peer = null
        factory?.dispose()
        factory = null
        audio.isSpeakerphoneOn = false
        audio.mode = AudioManager.MODE_NORMAL
    }

    private fun createAnswer() {
        val pc = peer ?: return
        pc.createAnswer(object : SimpleSdp() {
            override fun onCreateSuccess(desc: SessionDescription?) {
                if (desc == null) return
                pc.setLocalDescription(object : SimpleSdp() {
                    override fun onSetSuccess() {
                        localFingerprint = CallSignaling.extractFingerprint(desc.description).orEmpty()
                        onLocalSDP?.invoke(desc)
                    }
                }, desc)
            }
        }, mediaConstraints())
    }

    private fun startCamera() {
        val pc = peer ?: return
        val createdFactory = factory ?: return
        if (videoTrack == null) {
            val enumerator = Camera2Enumerator(context)
            val device = enumerator.deviceNames.firstOrNull { enumerator.isFrontFacing(it) }
                ?: enumerator.deviceNames.firstOrNull()
                ?: return
            val capturer = enumerator.createCapturer(device, null) ?: return
            val helper = SurfaceTextureHelper.create("kode-webrtc-camera", eglBase.eglBaseContext)
            val source = createdFactory.createVideoSource(false)
            capturer.initialize(helper, context, source.capturerObserver)
            capturer.startCapture(640, 480, 24)
            val track = createdFactory.createVideoTrack("kode-video", source)
            pc.addTrack(track, listOf("kode"))
            this.capturer = capturer
            textureHelper = helper
            videoSource = source
            videoTrack = track
            onLocalVideo?.invoke(track)
        }
        videoTrack?.setEnabled(true)
    }

    private fun flushCandidates() {
        val queued = pendingRemote.toList()
        pendingRemote.clear()
        queued.forEach { peer?.addIceCandidate(it) }
    }

    private fun mediaConstraints() = MediaConstraints().apply {
        mandatory.add(MediaConstraints.KeyValuePair("OfferToReceiveAudio", "true"))
        mandatory.add(MediaConstraints.KeyValuePair("OfferToReceiveVideo", "true"))
    }

    private open class SimpleSdp : SdpObserver {
        override fun onCreateSuccess(desc: SessionDescription?) {}
        override fun onSetSuccess() {}
        override fun onCreateFailure(error: String?) {}
        override fun onSetFailure(error: String?) {}
    }
}
