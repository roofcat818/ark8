import AVFoundation
import Foundation
import UIKit
import WebRTC
import KODECore

/// SFU call path. Media is frame-encrypted before it leaves the device; the SFU only forwards ciphertext.
final class SFUCallEngine: NSObject, RTCPeerConnectionDelegate {
    var onConnected: (() -> Void)?
    var onFailed: (() -> Void)?
    var onRemoteVideo: ((RTCVideoTrack?) -> Void)?
    var onRemoteVideos: (([RTCVideoTrack]) -> Void)?
    var onLocalVideo: ((RTCVideoTrack?) -> Void)?
    var onRoster: ((SFURosterSnapshot) -> Void)?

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
    private let screenShare = CallScreenShare()
    private let broadcastShare = BroadcastScreenShareReceiver()
    var onBroadcastStopped: (() -> Void)?
    private var keyProvider: RTCFrameCryptorKeyProvider?
    private var cryptors: [RTCFrameCryptor] = []
    private let cryptorLock = NSLock()
    private var currentKeyIndex: Int32 = 0
    private var room = ""
    private var sessionId = ""
    private var localIdentity = ""
    private var pulled = Set<String>()
    private var pullQueued = false
    private var latestRoster: SFURosterSnapshot?
    private(set) var pushedTrackCount = 0
    var pulledTrackCount: Int { pulled.count }
    var sessionReady: Bool { !sessionId.isEmpty && peer != nil }
    private var remoteVideoTracks: [RTCVideoTrack] = []
    private var rosterTask: Task<Void, Never>?
    private var mutating = false
    private(set) var cameraEnabled = false
    private(set) var screenEnabled = false
    private(set) var e2eeReady = false
    private var speaking = Set<String>()
    private var speakingAt: [String: Date] = [:]
    private var speakingLevelMap: [String: Double] = [:]
    private let speakingLock = NSLock()
    var speakingLevels: [String: Double] {
        speakingLock.lock()
        defer { speakingLock.unlock() }
        return speakingLevelMap
    }
    private var remoteIdentityByTrack: [String: String] = [:]
    private var remoteIdentityByMid: [String: String] = [:]
    private var levelTask: Task<Void, Never>?
    private let negotiationLock = NSLock()
    private var negotiationTail: Task<Void, Never>?
    private let screenCapturer = RTCVideoCapturer()
    private var screenPublishReady = false
    private var stopped = true

    func isSpeaking(_ identity: String) -> Bool {
        speakingLock.lock()
        defer { speakingLock.unlock() }
        return speaking.contains(identity)
    }
    var muted = false {
        didSet { audioTrack?.isEnabled = !muted }
    }

    func start(
        room: String,
        identity: String,
        mediaKey: Data,
        iceServers: [IceServerConfig]
    ) async throws {
        stop()
        stopped = false
        self.room = room
        self.localIdentity = identity
        // Session ownership stays with CallAudioController.

        let config = RTCConfiguration()
        config.iceServers = iceServers.map { server in
            if let username = server.username, let credential = server.credential {
                return RTCIceServer(urlStrings: server.urls, username: username, credential: credential)
            }
            return RTCIceServer(urlStrings: server.urls)
        }
        config.sdpSemantics = .unifiedPlan
        config.continualGatheringPolicy = .gatherContinually
        config.bundlePolicy = .maxBundle
        config.rtcpMuxPolicy = .require
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: ["DtlsSrtpKeyAgreement": kRTCMediaConstraintsValueTrue])
        guard let peer = Self.factory.peerConnection(with: config, constraints: constraints, delegate: self) else {
            throw NSError(domain: "KODECall", code: 20, userInfo: [NSLocalizedDescriptionKey: "SFU bağlantısı kurulamadı"])
        }
        self.peer = peer

        let provider = RTCFrameCryptorKeyProvider(
            ratchetSalt: CallMediaKey.ratchetSalt,
            ratchetWindowSize: 0,
            sharedKeyMode: true,
            uncryptedMagicBytes: nil,
            failureTolerance: -1,
            keyRingSize: 16,
            discardFrameWhenCryptorNotReady: true
        )
        // Build 16 clients always encrypt and store the media key at key-ring slot 0.
        // Keep slot 0 as the active index so mixed build 16 / build 17 calls stay decryptable.
        provider.setSharedKey(mediaKey, with: 0)
        keyProvider = provider
        currentKeyIndex = 0

        let audioConstraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        let source = Self.factory.audioSource(with: audioConstraints)
        let track = Self.factory.audioTrack(with: source, trackId: "kode-audio")
        track.isEnabled = !muted
        audioTrack = track
        let audioInit = RTCRtpTransceiverInit()
        // Cloudflare Calls SFU local publications must use sendOnly transceivers;
        // remote tracks are added on separate recvOnly m-lines during pull.
        audioInit.direction = .sendOnly
        guard peer.addTransceiver(with: track, init: audioInit) != nil else {
            throw NSError(domain: "KODECall", code: 21, userInfo: [NSLocalizedDescriptionKey: "Ses kanalı açılamadı"])
        }

        // Attach sender frame encryption BEFORE SDP publication so no unencrypted
        // frames can leak while media starts up.
        attachSenderCryptors()
        guard e2eeReady else {
            throw NSError(domain: "KODECall", code: 23, userInfo: [NSLocalizedDescriptionKey: "Kare şifreleme kurulamadı"])
        }

        guard let joined = await SFUClient.join(room: room) else {
            throw NSError(domain: "KODECall", code: 22, userInfo: [NSLocalizedDescriptionKey: "SFU odasına girilemedi"])
        }
        sessionId = joined.sessionId
        onRoster?(joined.roster)

        try await publishLocalTracks()
        await pullMissing(joined.roster)
        startRosterLoop()
        startLevelLoop()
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
        speakingLock.lock()
        defer { speakingLock.unlock() }
        for stat in report.statistics.values {
            let level = (stat.values["audioLevel"] as? NSNumber)?.doubleValue ?? 0
            if stat.type == "media-source" || (stat.type == "track" && ((stat.values["kind"] as? String) ?? "") == "audio" && stat.id.contains("local")) {
                speakingLevelMap[localIdentity] = level
            } else if stat.type == "inbound-rtp" {
                let mid = stat.values["mid"] as? String
                let trackID = stat.values["trackIdentifier"] as? String
                if let mid, let mapped = remoteIdentityByMid[mid] {
                    speakingLevelMap[mapped] = level
                } else if let trackID, let mapped = remoteIdentityByTrack[trackID] {
                    speakingLevelMap[mapped] = level
                }
            }
            guard level > 0.012 else { continue }
            let kind = (stat.values["kind"] as? String) ?? (stat.values["mediaType"] as? String) ?? "audio"
            if stat.type == "media-source" || (stat.type == "track" && kind == "audio" && stat.id.contains("local")) {
                speakingAt[localIdentity] = now
            } else if stat.type == "inbound-rtp", kind == "audio" {
                let mid = stat.values["mid"] as? String
                let trackID = stat.values["trackIdentifier"] as? String
                if let mid, let mapped = remoteIdentityByMid[mid] {
                    speakingAt[mapped] = now
                } else if let trackID, let mapped = remoteIdentityByTrack[trackID] {
                    speakingAt[mapped] = now
                } else {
                    speakingAt["remote"] = now
                }
            }
        }
        speaking = Set(speakingAt.compactMap { now.timeIntervalSince($0.value) < 0.55 ? $0.key : nil })
    }

    func rotateMediaKey(_ mediaKey: Data, epoch: UInt32 = 1) {
        // Keep the active cryptor index at 0 for build 16 compatibility.
        // Also place the rotated key in the epoch slot so in-flight frames that
        // still name that slot can be decrypted by build 17 peers.
        let idx = CallMediaKey.keyIndex(for: epoch)
        keyProvider?.setSharedKey(mediaKey, with: 0)
        if idx != 0 {
            keyProvider?.setSharedKey(mediaKey, with: idx)
        }
        cryptorLock.lock()
        currentKeyIndex = 0
        let snapshot = cryptors
        cryptorLock.unlock()
        snapshot.forEach { $0.keyIndex = 0 }
    }

    func setCameraEnabled(_ enabled: Bool) async -> Bool {
        if enabled {
            if screenEnabled { await setScreenShareEnabled(false) }
            guard await SFUClient.setCamera(room: room, on: true, screenShare: false) else { return false }
            startCamera()
            cameraEnabled = true
            try? await publishLocalTracks()
            attachSenderCryptors()
            return e2eeReady
        }
        await capturer?.stopCapture()
        videoTrack?.isEnabled = false
        cameraEnabled = false
        onLocalVideo?(nil)
        _ = await SFUClient.setCamera(room: room, on: false, screenShare: screenEnabled)
        return true
    }

    func setScreenShareEnabled(_ enabled: Bool) async -> Bool {
        if enabled {
            if cameraEnabled { _ = await setCameraEnabled(false) }
            // Claim the single screen slot before publishing. A second sharer is
            // refused here, before any renegotiation, so two devices cannot share at once.
            guard await SFUClient.setCamera(room: room, on: false, screenShare: true) else {
                return false
            }
            screenPublishReady = false
            startScreenTrack()
            screenEnabled = true
            do {
                try await publishLocalTracks()
            } catch {
                stopScreenCapture()
                screenEnabled = false
                screenPublishReady = false
                videoTrack?.isEnabled = false
                _ = await SFUClient.setCamera(room: room, on: false, screenShare: false)
                return false
            }
            attachSenderCryptors()
            guard e2eeReady else {
                screenEnabled = false
                _ = await SFUClient.setCamera(room: room, on: false, screenShare: false)
                return false
            }
            screenPublishReady = true
            startScreenCapture()
            audioTrack?.isEnabled = !muted
            return true
        }
        screenPublishReady = false
        stopScreenCapture()
        screenEnabled = false
        if !cameraEnabled {
            videoTrack?.isEnabled = false
            onLocalVideo?(nil)
        }
        _ = await SFUClient.setCamera(room: room, on: cameraEnabled, screenShare: false)
        return true
    }

    func applyRoute(speaker: Bool, bluetooth: Bool) {
        _ = speaker
        _ = bluetooth
    }

    func stop() {
        stopped = true
        rosterTask?.cancel()
        rosterTask = nil
        levelTask?.cancel()
        levelTask = nil
        speakingLock.lock()
        speaking.removeAll()
        speakingAt.removeAll()
        speakingLevelMap.removeAll()
        speakingLock.unlock()
        speakingLock.lock()
        remoteIdentityByTrack.removeAll()
        remoteIdentityByMid.removeAll()
        speakingLock.unlock()
        capturer?.stopCapture()
        capturer = nil
        stopScreenCapture()
        screenShare.onFrame = nil
        broadcastShare.onFrame = nil
        cryptorLock.lock()
        let oldCryptors = cryptors
        cryptors.removeAll()
        currentKeyIndex = 0
        cryptorLock.unlock()
        oldCryptors.forEach { $0.enabled = false }
        keyProvider = nil
        videoTrack = nil
        videoSource = nil
        audioTrack = nil
        cameraEnabled = false
        screenEnabled = false
        screenPublishReady = false
        e2eeReady = false
        pulled.removeAll()
        pushedTrackCount = 0
        remoteVideoTracks.removeAll()
        onRemoteVideo?(nil)
        onRemoteVideos?([])
        onLocalVideo?(nil)
        let closingRoom = room
        let closingSession = sessionId
        peer?.close()
        peer = nil
        room = ""
        sessionId = ""
        if !closingRoom.isEmpty {
            Task { await SFUClient.leave(room: closingRoom, sessionId: closingSession) }
        }
    }

    private func withNegotiation(_ work: @escaping () async -> Void) async {
        negotiationLock.lock()
        let previous = negotiationTail
        let task = Task {
            await previous?.value
            await work()
        }
        negotiationTail = task
        negotiationLock.unlock()
        await task.value
    }

    private func publishLocalTracks() async throws {
        var thrown: Error?
        await withNegotiation {
            do { try await self.publishLocalTracksLocked() }
            catch { thrown = error }
        }
        if let thrown { throw thrown }
    }

    private func publishLocalTracksLocked() async throws {
        guard let peer else { return }
        let offer = try await createOffer(peer)
        try await setLocal(peer, offer)
        await waitForIceGathering(peer)
        guard let local = peer.localDescription else {
            throw NSError(domain: "KODECall", code: 24, userInfo: [NSLocalizedDescriptionKey: "Yerel SDP yok"])
        }
        var tracks: [[String: String]] = []
        for transceiver in peer.transceivers {
            let mid = transceiver.mid
            guard !mid.isEmpty, let senderTrack = transceiver.sender.track else { continue }
            let kind: String
            if senderTrack.kind == kRTCMediaStreamTrackKindVideo {
                kind = screenEnabled && !cameraEnabled ? "screen" : "video"
            } else {
                kind = "audio"
            }
            tracks.append(["mid": mid, "trackName": senderTrack.trackId, "kind": kind])
        }
        guard let response = await SFUClient.push(
            room: room,
            sessionId: sessionId,
            sdp: local.sdp,
            type: "offer",
            tracks: tracks
        ), let desc = response["sessionDescription"] as? [String: Any],
           let sdp = desc["sdp"] as? String
        else {
            if screenEnabled {
                CallDiagnosticLog.shared.record("screen-track-publish", detail: "result=failed")
                CallDiagnosticLog.shared.record("renegotiation", detail: "result=failed path=publish")
            }
            throw NSError(domain: "KODECall", code: 25, userInfo: [NSLocalizedDescriptionKey: "SFU yayın yanıtı alınamadı"])
        }
        try await setRemote(peer, RTCSessionDescription(type: .answer, sdp: sdp))
        pushedTrackCount = tracks.count
        if screenEnabled {
            CallDiagnosticLog.shared.record("screen-track-publish", detail: "result=ok")
            CallDiagnosticLog.shared.record("renegotiation", detail: "result=ok path=publish")
        }
    }

    private func startRosterLoop() {
        rosterTask?.cancel()
        rosterTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                if let snapshot = await SFUClient.roster(room: self.room) {
                    await MainActor.run { self.onRoster?(snapshot) }
                    await self.pullMissing(snapshot)
                }
                let sharing = self.screenEnabled || (self.latestRoster?.participants.contains(where: \.screenShare) ?? false)
                if RelayRegionGate.blocked { break }
                try? await Task.sleep(nanoseconds: sharing ? 1_000_000_000 : 4_000_000_000)
            }
        }
    }

    private func pullMissing(_ snapshot: SFURosterSnapshot) async {
        await withNegotiation {
            await self.pullMissingLocked(snapshot)
        }
    }

    private func pullMissingLocked(_ snapshot: SFURosterSnapshot) async {
        latestRoster = snapshot
        guard let peer, !sessionId.isEmpty else { return }
        if mutating {
            pullQueued = true
            return
        }
        mutating = true
        defer {
            mutating = false
            if pullQueued, let queued = latestRoster {
                pullQueued = false
                Task { await self.pullMissing(queued) }
            }
        }
        let departed = SFUPullPlan.tracksToClose(snapshot: snapshot, localIdentity: localIdentity, alreadyPulled: pulled)
        if !departed.isEmpty {
            _ = await SFUClient.closeTracks(
                room: room,
                sessionId: sessionId,
                tracks: departed.map { ["sessionId": $0.sessionId, "trackName": $0.trackName] }
            )
            departed.forEach { pulled.remove($0.key) }
        }
        let wanted = SFUPullPlan.tracksToPull(snapshot: snapshot, localIdentity: localIdentity, alreadyPulled: pulled)
        guard !wanted.isEmpty else { return }
        let tracks = wanted.map { ["sessionId": $0.sessionId, "trackName": $0.trackName] }
        guard let response = await SFUClient.pull(room: room, sessionId: sessionId, tracks: tracks),
              let desc = response["sessionDescription"] as? [String: Any],
              let sdp = desc["sdp"] as? String
        else { return }
        var failedKeys = Set<String>()
        var sessionOwner: [String: String] = [:]
        speakingLock.lock()
        for person in snapshot.participants {
            for tr in person.tracks {
                sessionOwner["\(person.sessionId)|\(tr.trackName)"] = person.identity
                remoteIdentityByTrack[tr.trackName] = person.identity
            }
        }
        speakingLock.unlock()
        if let returnedTracks = response["tracks"] as? [[String: Any]] {
            for item in returnedTracks {
                let sid = item["sessionId"] as? String
                let name = item["trackName"] as? String
                if item["errorCode"] != nil, let sid, let name {
                    failedKeys.insert("\(sid)|\(name)")
                } else if let sid, let name, let mid = item["mid"] as? String,
                          let owner = sessionOwner["\(sid)|\(name)"] {
                    speakingLock.lock()
                    remoteIdentityByMid[mid] = owner
                    speakingLock.unlock()
                }
            }
        }
        do {
            try await setRemote(peer, RTCSessionDescription(type: .offer, sdp: sdp))
            let answer = try await createAnswer(peer)
            try await setLocal(peer, answer)
            await waitForIceGathering(peer)
            guard let local = peer.localDescription else { return }
            guard let negotiated = await SFUClient.renegotiate(room: room, sessionId: sessionId, sdp: local.sdp),
                  negotiated["ok"] as? Bool != false else {
                CallDiagnosticLog.shared.record("renegotiation", detail: "result=failed path=pull")
                return
            }
            CallDiagnosticLog.shared.record("renegotiation", detail: "result=ok path=pull")
            for ref in wanted where !failedKeys.contains(ref.key) {
                pulled.insert(ref.key)
            }
            attachReceiverCryptors()
        } catch {
            await MainActor.run { self.onFailed?() }
        }
    }

    private func attachSenderCryptors() {
        guard let peer, let keyProvider else {
            e2eeReady = false
            return
        }
        cryptorLock.lock()
        defer { cryptorLock.unlock() }
        var attached = 0
        for sender in peer.senders where sender.track != nil {
            let pid = "local-\(sender.senderId)"
            if cryptors.contains(where: { $0.participantId == pid }) {
                attached += 1
                continue
            }
            guard let cryptor = RTCFrameCryptor(
                factory: Self.factory,
                rtpSender: sender,
                participantId: pid,
                algorithm: .aesGcm,
                keyProvider: keyProvider
            ) else { continue }
            cryptor.keyIndex = currentKeyIndex
            cryptor.enabled = true
            cryptors.append(cryptor)
            attached += 1
        }
        e2eeReady = attached > 0
        if screenEnabled {
            CallDiagnosticLog.shared.record(e2eeReady ? "frame-encrypt-ready" : "frame-encrypt-failed", detail: "side=sender")
        }
    }

    private func attachReceiverCryptors() {
        guard let peer, let keyProvider else { return }
        cryptorLock.lock()
        defer { cryptorLock.unlock() }
        for receiver in peer.receivers {
            if let audio = receiver.track as? RTCAudioTrack {
                audio.isEnabled = true
            }
            let pid = "remote-\(receiver.receiverId)"
            if cryptors.contains(where: { $0.participantId == pid }) { continue }
            guard let cryptor = RTCFrameCryptor(
                factory: Self.factory,
                rtpReceiver: receiver,
                participantId: pid,
                algorithm: .aesGcm,
                keyProvider: keyProvider
            ) else {
                if receiver.track is RTCVideoTrack {
                    CallDiagnosticLog.shared.record("decrypt-failed", detail: "side=receiver")
                }
                continue
            }
            cryptor.keyIndex = currentKeyIndex
            cryptor.enabled = true
            cryptors.append(cryptor)
            if receiver.track is RTCVideoTrack {
                CallDiagnosticLog.shared.record("decrypt-ready", detail: "side=receiver")
            }
        }
    }

    private func startCamera() {
        guard let peer else { return }
        if videoTrack == nil {
            let source = Self.factory.videoSource()
            let capturer = RTCCameraVideoCapturer(delegate: source)
            let track = Self.factory.videoTrack(with: source, trackId: "kode-video")
            let videoInit = RTCRtpTransceiverInit()
            videoInit.direction = .sendOnly
            _ = peer.addTransceiver(with: track, init: videoInit)
            videoSource = source
            videoTrack = track
            self.capturer = capturer
        }
        if let trackId = videoTrack?.trackId {
            applyLowBandwidth(trackId: trackId)
        }
        videoTrack?.isEnabled = true
        onLocalVideo?(videoTrack)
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

    private func startScreenTrack() {
        guard let peer else { return }
        if videoTrack == nil || videoTrack?.trackId != "kode-screen" {
            let source = videoSource ?? Self.factory.videoSource()
            let track = Self.factory.videoTrack(with: source, trackId: "kode-screen")
            if let existing = peer.transceivers.first(where: { $0.mediaType == .video }) {
                existing.sender.track = track
            } else {
                let videoInit = RTCRtpTransceiverInit()
                videoInit.direction = .sendOnly
                _ = peer.addTransceiver(with: track, init: videoInit)
            }
            videoSource = source
            videoTrack = track
        }
        if let trackId = videoTrack?.trackId {
            applyScreenShareEncoding(trackId: trackId)
        }
        videoTrack?.isEnabled = true
        onLocalVideo?(nil)
        let emit: (RTCVideoFrame) -> Void = { [weak self] frame in
            guard let self, self.screenPublishReady, let source = self.videoSource else { return }
            guard frame.width >= 2, frame.height >= 2 else { return }
            source.capturer(self.screenCapturer, didCapture: frame)
        }
        screenShare.onFrame = emit
        broadcastShare.onFrame = emit
        broadcastShare.onStopped = { [weak self] in
            CallDiagnosticLog.shared.record("broadcast-stopped", detail: "by=extension path=flagStopped")
            self?.onBroadcastStopped?()
        }
    }

    private func startScreenCapture() {
        #if targetEnvironment(simulator)
        screenShare.start()
        #else
        broadcastShare.prepare()
        BroadcastPicker.present(from: nil)
        CallDiagnosticLog.shared.record("broadcast-picker-shown", detail: "path=sfu")
        #endif
    }

    private func stopScreenCapture() {
        screenShare.stop()
        broadcastShare.stop(requestExtensionStop: true)
    }

    private func applyLowBandwidth(trackId: String) {
        guard let sender = peer?.senders.first(where: { $0.track?.trackId == trackId }) else { return }
        let params = sender.parameters
        params.degradationPreference = NSNumber(value: RTCDegradationPreference.balanced.rawValue)
        if params.encodings.isEmpty {
            let encoding = RTCRtpEncodingParameters()
            encoding.isActive = true
            encoding.maxFramerate = NSNumber(value: KodeLimits.cameraFps)
            encoding.maxBitrateBps = NSNumber(value: 180_000)
            params.encodings = [encoding]
        } else {
            for encoding in params.encodings {
                encoding.maxFramerate = NSNumber(value: KodeLimits.cameraFps)
                encoding.maxBitrateBps = NSNumber(value: 180_000)
            }
        }
        sender.parameters = params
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

    private func createOffer(_ peer: RTCPeerConnection) async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { continuation in
            let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
            peer.offer(for: constraints) { sdp, error in
                if let sdp { continuation.resume(returning: sdp) }
                else { continuation.resume(throwing: error ?? NSError(domain: "KODECall", code: 26)) }
            }
        }
    }

    private func createAnswer(_ peer: RTCPeerConnection) async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { continuation in
            let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
            peer.answer(for: constraints) { sdp, error in
                if let sdp { continuation.resume(returning: sdp) }
                else { continuation.resume(throwing: error ?? NSError(domain: "KODECall", code: 27)) }
            }
        }
    }

    private func setLocal(_ peer: RTCPeerConnection, _ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            peer.setLocalDescription(sdp) { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    private func setRemote(_ peer: RTCPeerConnection, _ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            peer.setRemoteDescription(sdp) { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    private func waitForIceGathering(_ peer: RTCPeerConnection) async {
        for _ in 0..<20 {
            if peer.iceGatheringState == .complete { return }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
        DispatchQueue.main.async {
            guard !self.stopped else { return }
            CallDiagnosticLog.shared.record("ice-state", detail: Self.iceName(newState))
            switch newState {
            case .connected, .completed:
                self.onConnected?()
            case .failed:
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
    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd rtpReceiver: RTCRtpReceiver, streams: [RTCMediaStream]) {
        attachReceiverCryptors()
        if let track = rtpReceiver.track as? RTCVideoTrack {
            DispatchQueue.main.async {
                if !self.remoteVideoTracks.contains(where: { $0.trackId == track.trackId }) {
                    self.remoteVideoTracks.append(track)
                }
                if track.trackId.contains("screen") || self.latestRoster?.participants.contains(where: \.screenShare) == true {
                    CallDiagnosticLog.shared.record("remote-screen-track", detail: "path=sfu-receiver")
                }
                self.onRemoteVideo?(track)
                self.onRemoteVideos?(self.remoteVideoTracks)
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
