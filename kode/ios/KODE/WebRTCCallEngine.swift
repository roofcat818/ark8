import AVFoundation
import CoreMedia
import Foundation
import UIKit
import WebRTC
import KODECore

/// Peer-to-peer audio/video using STUN plus short-lived TURN. Relay media remains the fallback path.
final class WebRTCCallEngine: NSObject, RTCPeerConnectionDelegate {
    var onLocalSDP: ((RTCSessionDescription) -> Void)?
    var onIceCandidate: ((RTCIceCandidate) -> Void)?
    var onConnected: (() -> Void)?
    var onFailed: (() -> Void)?
    var onRemoteVideo: ((RTCVideoTrack?) -> Void)?
    var onLocalVideo: ((RTCVideoTrack?) -> Void)?
    var onRemoteDescriptionApplied: (() -> Void)?
    var onBroadcastStarted: (() -> Void)?

    private static let factory: RTCPeerConnectionFactory = {
        RTCInitializeSSL()
        return RTCPeerConnectionFactory(
            encoderFactory: RTCDefaultVideoEncoderFactory(),
            decoderFactory: RTCDefaultVideoDecoderFactory()
        )
    }()

    private var peer: RTCPeerConnection?
    private var audioTrack: RTCAudioTrack?
    private var videoTrack: RTCVideoTrack?
    private var videoSource: RTCVideoSource?
    private var capturer: RTCCameraVideoCapturer?
    private var makingOffer = false
    private var ignoreOffer = false
    private var polite = false
    private var pendingRemote: [RTCIceCandidate] = []
    private var pendingRemoteSDP: (RTCSessionDescription, String)?
    private var remoteReady = false
    private(set) var localFingerprint = ""
    private var levelTask: Task<Void, Never>?
    private var lastLocalSpeech = Date.distantPast
    private var lastRemoteSpeech = Date.distantPast

    var isLocalSpeaking: Bool {
        audioTrack?.isEnabled == true && Date().timeIntervalSince(lastLocalSpeech) < 0.55
    }

    var isRemoteSpeaking: Bool {
        Date().timeIntervalSince(lastRemoteSpeech) < 0.55
    }

    private func startLevelLoop() {
        levelTask?.cancel()
        levelTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.sampleLevels()
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }

    private func sampleLevels() async {
        guard let peer else { return }
        let report = await withCheckedContinuation { (continuation: CheckedContinuation<RTCStatisticsReport?, Never>) in
            peer.statistics { continuation.resume(returning: $0) }
        }
        guard let report else { return }
        let now = Date()
        for stat in report.statistics.values {
            let level = (stat.values["audioLevel"] as? NSNumber)?.doubleValue ?? 0
            guard level > 0.012 else { continue }
            let kind = (stat.values["kind"] as? String) ?? (stat.values["mediaType"] as? String) ?? ""
            if stat.type == "media-source", (kind.isEmpty || kind == "audio") {
                lastLocalSpeech = now
            } else if stat.type == "inbound-rtp", (kind.isEmpty || kind == "audio") {
                lastRemoteSpeech = now
            }
        }
    }
    private(set) var cameraEnabled = false
    var muted = false {
        didSet { audioTrack?.isEnabled = !muted }
    }

    func start(polite: Bool, preferSpeaker: Bool, iceServers: [IceServerConfig] = []) throws {
        let queuedSDP = pendingRemoteSDP
        let queuedICE = pendingRemote
        stop()
        pendingRemoteSDP = queuedSDP
        pendingRemote = queuedICE
        self.polite = polite
        // Session ownership stays with CallAudioController. Do not reconfigure AVAudioSession here.
        _ = preferSpeaker

        let config = RTCConfiguration()
        if iceServers.isEmpty {
            config.iceServers = CallSignaling.stunServers.map { RTCIceServer(urlStrings: [$0]) }
        } else {
            config.iceServers = iceServers.map { server in
                if let username = server.username, let credential = server.credential {
                    return RTCIceServer(urlStrings: server.urls, username: username, credential: credential)
                }
                return RTCIceServer(urlStrings: server.urls)
            }
        }
        config.sdpSemantics = .unifiedPlan
        config.continualGatheringPolicy = .gatherContinually
        config.bundlePolicy = .maxBundle
        config.rtcpMuxPolicy = .require
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: ["DtlsSrtpKeyAgreement": kRTCMediaConstraintsValueTrue])
        guard let peer = Self.factory.peerConnection(with: config, constraints: constraints, delegate: self) else {
            throw NSError(domain: "KODECall", code: 10, userInfo: [NSLocalizedDescriptionKey: "WebRTC kurulamadı"])
        }
        self.peer = peer

        // Add the local audio track BEFORE applying any queued remote offer so the
        // generated SDP answer negotiates sendrecv audio instead of recvonly.
        let audioConstraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        let source = Self.factory.audioSource(with: audioConstraints)
        let track = Self.factory.audioTrack(with: source, trackId: "kode-audio")
        track.isEnabled = !muted
        peer.add(track, streamIds: ["kode"])
        audioTrack = track
        startLevelLoop()

        if let pending = pendingRemoteSDP {
            pendingRemoteSDP = nil
            applyRemote(sdp: pending.0, expectedFingerprint: pending.1)
        }
    }

    func createOffer() {
        guard let peer else { return }
        makingOffer = true
        let constraints = RTCMediaConstraints(
            mandatoryConstraints: [
                kRTCMediaConstraintsOfferToReceiveAudio: kRTCMediaConstraintsValueTrue,
                kRTCMediaConstraintsOfferToReceiveVideo: kRTCMediaConstraintsValueTrue,
            ],
            optionalConstraints: nil
        )
        peer.offer(for: constraints) { [weak self] sdp, _ in
            guard let self, let sdp else {
                self?.makingOffer = false
                return
            }
            peer.setLocalDescription(sdp, completionHandler: { [weak self] _ in
                guard let self else { return }
                self.makingOffer = false
                self.localFingerprint = CallSignaling.extractFingerprint(from: sdp.sdp) ?? ""
                self.onLocalSDP?(sdp)
            })
        }
    }

    func applyRemote(sdp: RTCSessionDescription, expectedFingerprint: String) {
        guard let peer else {
            pendingRemoteSDP = (sdp, expectedFingerprint)
            return
        }
        let remotePrint = CallSignaling.extractFingerprint(from: sdp.sdp) ?? ""
        let expected = CallSignaling.normalizeFingerprint(expectedFingerprint)
        guard !remotePrint.isEmpty, remotePrint == expected else {
            onFailed?()
            return
        }
        let readyForOffer = !makingOffer && (peer.signalingState == .stable || peer.signalingState == .haveLocalOffer)
        let collision = sdp.type == .offer && !readyForOffer
        ignoreOffer = !polite && collision
        if ignoreOffer { return }
        let apply = { [weak self] in
            peer.setRemoteDescription(sdp, completionHandler: { [weak self] error in
                guard let self else { return }
                if error != nil {
                    self.onFailed?()
                    return
                }
                self.remoteReady = true
                self.flushCandidates()
                self.onRemoteDescriptionApplied?()
                if sdp.type == .offer {
                    self.createAnswer()
                }
            })
        }
        if collision && polite {
            peer.setLocalDescription(RTCSessionDescription(type: .rollback, sdp: ""), completionHandler: { _ in apply() })
        } else {
            apply()
        }
    }

    func addIce(_ candidate: RTCIceCandidate) {
        if remoteReady {
            peer?.add(candidate, completionHandler: { _ in })
        } else {
            pendingRemote.append(candidate)
        }
    }

    private let screenShare = CallScreenShare()
    private let broadcastShare = BroadcastScreenShareReceiver()
    private let screenCapturer = RTCVideoCapturer()
    private var screenPublishReady = false
    var onBroadcastStopped: (() -> Void)?

    func setScreenShareEnabled(_ enabled: Bool) {
        if !enabled {
            screenShare.stop()
            screenShare.onFrame = nil
            broadcastShare.onFrame = nil
            broadcastShare.onStarted = nil
            broadcastShare.onStopped = nil
            screenShare.onStarted = nil
            onBroadcastStarted = nil
            broadcastShare.stop(requestExtensionStop: true)
            screenPublishReady = false
            videoTrack?.isEnabled = false
            onLocalVideo?(nil)
            return
        }
        setCameraEnabled(false)
        guard let peer else { return }
        screenPublishReady = false
        if videoTrack == nil || videoTrack?.trackId != "kode-screen" {
            let source = videoSource ?? Self.factory.videoSource()
            let track = Self.factory.videoTrack(with: source, trackId: "kode-screen")
            if let sender = peer.senders.first(where: { $0.track?.kind == kRTCMediaStreamTrackKindVideo }) {
                sender.track = track
            } else {
                peer.add(track, streamIds: ["kode"])
            }
            videoSource = source
            videoTrack = track
        }
        if let trackId = videoTrack?.trackId {
            applyScreenShareEncoding(trackId: trackId)
        }
        videoTrack?.isEnabled = true
        let emit: (RTCVideoFrame) -> Void = { [weak self] frame in
            guard let self, self.screenPublishReady, frame.width >= 2, frame.height >= 2 else { return }
            self.videoSource?.capturer(self.screenCapturer, didCapture: frame)
        }
        onLocalVideo?(nil)
        if peer.signalingState == .stable {
            createOffer()
            CallDiagnosticLog.shared.record("renegotiation", detail: "result=started path=p2p-share")
        }
        CallDiagnosticLog.shared.record("screen-track-publish", detail: "path=p2p")
        // Give the offer a moment to leave the stable state before frames arrive.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.videoTrack?.trackId == "kode-screen" else { return }
            self.screenPublishReady = true
            #if targetEnvironment(simulator)
            self.screenShare.onFrame = emit
            self.screenShare.onStarted = { [weak self] in
                self?.onBroadcastStarted?()
            }
            self.screenShare.start()
            #else
            self.broadcastShare.onFrame = emit
            self.broadcastShare.onStarted = { [weak self] in
                self?.onBroadcastStarted?()
            }
            self.broadcastShare.onStopped = { [weak self] in
                self?.onBroadcastStopped?()
            }
            self.broadcastShare.prepare()
            BroadcastPicker.present(from: nil)
            CallDiagnosticLog.shared.record("broadcast-picker-shown", detail: "path=p2p")
            #endif
        }
    }

    func setCameraEnabled(_ enabled: Bool) {
        cameraEnabled = enabled
        if enabled {
            startCamera()
        } else {
            capturer?.stopCapture()
            videoTrack?.isEnabled = false
            onLocalVideo?(nil)
        }
        if peer?.signalingState == .stable {
            createOffer()
        }
    }

    func applyRoute(speaker: Bool, bluetooth: Bool) {
        _ = speaker
        _ = bluetooth
    }

    func stop() {
        levelTask?.cancel()
        levelTask = nil
        lastLocalSpeech = .distantPast
        lastRemoteSpeech = .distantPast
        screenShare.stop()
        screenShare.onFrame = nil
        broadcastShare.stop(requestExtensionStop: true)
        broadcastShare.onFrame = nil
        screenPublishReady = false
        capturer?.stopCapture()
        capturer = nil
        videoTrack = nil
        videoSource = nil
        audioTrack = nil
        pendingRemote.removeAll()
        pendingRemoteSDP = nil
        remoteReady = false
        cameraEnabled = false
        localFingerprint = ""
        onRemoteVideo?(nil)
        peer?.close()
        peer = nil
    }

    private func createAnswer() {
        guard let peer else { return }
        let constraints = RTCMediaConstraints(
            mandatoryConstraints: [
                kRTCMediaConstraintsOfferToReceiveAudio: kRTCMediaConstraintsValueTrue,
                kRTCMediaConstraintsOfferToReceiveVideo: kRTCMediaConstraintsValueTrue,
            ],
            optionalConstraints: nil
        )
        peer.answer(for: constraints) { [weak self] sdp, _ in
            guard let self, let sdp else { return }
            peer.setLocalDescription(sdp, completionHandler: { [weak self] _ in
                guard let self else { return }
                self.localFingerprint = CallSignaling.extractFingerprint(from: sdp.sdp) ?? ""
                self.onLocalSDP?(sdp)
            })
        }
    }

    private func startCamera() {
        guard let peer else { return }
        if videoTrack == nil {
            let source = Self.factory.videoSource()
            let capturer = RTCCameraVideoCapturer(delegate: source)
            let track = Self.factory.videoTrack(with: source, trackId: "kode-video")
            peer.add(track, streamIds: ["kode"])
            videoSource = source
            videoTrack = track
            self.capturer = capturer
            onLocalVideo?(track)
        }
        if let trackId = videoTrack?.trackId {
            applyCameraEncoding(trackId: trackId)
        }
        videoTrack?.isEnabled = true
        guard let device = RTCCameraVideoCapturer.captureDevices().first(where: { $0.position == .front })
                ?? RTCCameraVideoCapturer.captureDevices().first else { return }
        let formats = RTCCameraVideoCapturer.supportedFormats(for: device)
        let format = formats.min(by: { lhs, rhs in
            let lw = abs(Int(CMVideoFormatDescriptionGetDimensions(lhs.formatDescription).width) - KodeLimits.cameraWidthPx)
            let rw = abs(Int(CMVideoFormatDescriptionGetDimensions(rhs.formatDescription).width) - KodeLimits.cameraWidthPx)
            return lw < rw
        }) ?? formats.last
        guard let format else { return }
        capturer?.startCapture(with: device, format: format, fps: KodeLimits.cameraFps)
    }

    private func applyScreenShareEncoding(trackId: String) {
        guard let sender = peer?.senders.first(where: { $0.track?.trackId == trackId }) else { return }
        let params = sender.parameters
        params.degradationPreference = NSNumber(value: RTCDegradationPreference.balanced.rawValue)
        if params.encodings.isEmpty {
            let encoding = RTCRtpEncodingParameters()
            encoding.isActive = true
            encoding.maxFramerate = NSNumber(value: ScreenShareIPC.targetFPS)
            encoding.minBitrateBps = NSNumber(value: ScreenShareIPC.screenShareMinBitrateBps)
            encoding.maxBitrateBps = NSNumber(value: ScreenShareIPC.screenShareMaxBitrateBps)
            encoding.scaleResolutionDownBy = NSNumber(value: 1.0)
            params.encodings = [encoding]
        } else {
            for encoding in params.encodings {
                encoding.isActive = true
                encoding.maxFramerate = NSNumber(value: ScreenShareIPC.targetFPS)
                encoding.minBitrateBps = NSNumber(value: ScreenShareIPC.screenShareMinBitrateBps)
                encoding.maxBitrateBps = NSNumber(value: ScreenShareIPC.screenShareMaxBitrateBps)
                encoding.scaleResolutionDownBy = NSNumber(value: 1.0)
            }
        }
        sender.parameters = params
    }

    private func applyCameraEncoding(trackId: String) {
        guard let sender = peer?.senders.first(where: { $0.track?.trackId == trackId }) else { return }
        let params = sender.parameters
        params.degradationPreference = NSNumber(value: RTCDegradationPreference.balanced.rawValue)
        for encoding in params.encodings {
            encoding.maxFramerate = NSNumber(value: KodeLimits.cameraFps)
        }
        sender.parameters = params
    }

    private func flushCandidates() {
        let queued = pendingRemote
        pendingRemote.removeAll()
        queued.forEach { peer?.add($0, completionHandler: { _ in }) }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {
        if let track = stream.videoTracks.first {
            DispatchQueue.main.async { self.onRemoteVideo?(track) }
        }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}

    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
        DispatchQueue.main.async {
            CallDiagnosticLog.shared.record("ice-state", detail: Self.iceName(newState))
            switch newState {
            case .connected, .completed:
                self.onConnected?()
            case .failed, .closed:
                self.onFailed?()
            default:
                break
            }
        }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
        DispatchQueue.main.async {
            CallDiagnosticLog.shared.record("peer-state", detail: Self.peerName(newState))
        }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        DispatchQueue.main.async { self.onIceCandidate?(candidate) }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd rtpReceiver: RTCRtpReceiver, streams: [RTCMediaStream]) {
        if let audio = rtpReceiver.track as? RTCAudioTrack {
            audio.isEnabled = true
        }
        if let track = rtpReceiver.track as? RTCVideoTrack {
            DispatchQueue.main.async {
                CallDiagnosticLog.shared.record("remote-screen-track", detail: "path=p2p-receiver")
                self.onRemoteVideo?(track)
            }
        }
    }

    private static func iceName(_ state: RTCIceConnectionState) -> String {
        switch state {
        case .new: return "new"
        case .checking: return "checking"
        case .connected: return "connected"
        case .completed: return "completed"
        case .failed: return "failed"
        case .disconnected: return "disconnected"
        case .closed: return "closed"
        case .count: return "count"
        @unknown default: return "unknown"
        }
    }

    private static func peerName(_ state: RTCPeerConnectionState) -> String {
        switch state {
        case .new: return "new"
        case .connecting: return "connecting"
        case .connected: return "connected"
        case .disconnected: return "disconnected"
        case .failed: return "failed"
        case .closed: return "closed"
        @unknown default: return "unknown"
        }
    }
}

final class WebRTCVideoRenderer: UIView, RTCVideoViewDelegate {
    private let videoView = RTCMTLVideoView(frame: .zero)
    private weak var track: RTCVideoTrack?
    var logsScreenShareDraw = false
    private var loggedFirstFrame = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        videoView.videoContentMode = .scaleAspectFill
        videoView.translatesAutoresizingMaskIntoConstraints = false
        videoView.delegate = self
        addSubview(videoView)
        NSLayoutConstraint.activate([
            videoView.leadingAnchor.constraint(equalTo: leadingAnchor),
            videoView.trailingAnchor.constraint(equalTo: trailingAnchor),
            videoView.topAnchor.constraint(equalTo: topAnchor),
            videoView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func attach(_ track: RTCVideoTrack?) {
        let apply = { [weak self] in
            guard let self else { return }
            if self.track === track { return }
            if let current = self.track { current.remove(self.videoView) }
            self.track = track
            self.loggedFirstFrame = false
            guard let track, track.isEnabled else { return }
            track.add(self.videoView)
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    func setFill(_ fill: Bool) {
        videoView.videoContentMode = fill ? .scaleAspectFill : .scaleAspectFit
    }

    func videoView(_ videoView: RTCVideoRenderer, didChangeVideoSize size: CGSize) {
        guard logsScreenShareDraw, !loggedFirstFrame, size.width >= 2, size.height >= 2 else { return }
        loggedFirstFrame = true
        CallDiagnosticLog.shared.record("screen-first-frame-drawn", detail: "side=watcher")
    }
}
