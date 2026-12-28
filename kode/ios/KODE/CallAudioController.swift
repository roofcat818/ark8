import AVFoundation
import Foundation
import UIKit
import WebRTC
import KODECore

/// Single owner of the in-call audio session. Engines must not reconfigure AVAudioSession themselves.
@MainActor
final class CallAudioController {
    static let shared = CallAudioController()
    /// Readable from audio helpers that are not MainActor-isolated.
    nonisolated(unsafe) static var sessionHeld = false

    var onRouteChange: ((CallAudioOutput, Bool) -> Void)?
    var onAudioRestored: (() -> Void)?
    private(set) var output: CallAudioOutput = .receiver
    private(set) var headsetAvailable = false
    private(set) var callActive = false
    private var video = false
    private var callKitActive = false
    private var callKitExpected = false
    private var userPickedOutput = false
    var userChoseOutput: Bool { userPickedOutput }
    private var observers: [NSObjectProtocol] = []

    init() {
        RTCAudioSession.sharedInstance().useManualAudio = true
    }

    func setDeafened(_ deafened: Bool) {
        RTCAudioSession.sharedInstance().isAudioEnabled = !deafened
    }

    func beginCall(video: Bool, shared: Bool = false, callKitExpected: Bool = false) {
        self.video = video
        self.callKitExpected = callKitExpected || callKitActive
        if callActive {
            configureSession(activate: CallAudioRouteLogic.shouldActivateSessionOurselves(callKitExpected: self.callKitExpected, callKitActivated: callKitActive))
            if !userPickedOutput {
                output = CallAudioRouteLogic.initialOutput(video: video, headsetAvailable: headsetAvailable, pad: UIDevice.current.userInterfaceIdiom == .pad, shared: shared)
            }
            applyOverride()
            if CallAudioRouteLogic.shouldEnableWebRTCAudio(callKitExpected: self.callKitExpected, callKitActivated: callKitActive) {
                enableAudio()
            }
            return
        }
        callActive = true
        Self.sessionHeld = true
        userPickedOutput = false
        observe()
        let rtc = RTCAudioSession.sharedInstance()
        rtc.useManualAudio = true
        refreshRoute(followSystem: false)
        output = CallAudioRouteLogic.initialOutput(video: video, headsetAvailable: headsetAvailable, pad: UIDevice.current.userInterfaceIdiom == .pad, shared: shared)
        if callKitActive {
            configureSession(activate: false)
            applyOverride()
            enableAudio()
        } else if self.callKitExpected {
            rtc.isAudioEnabled = false
            configureSession(activate: false)
            applyOverride()
        } else {
            // 1:1 fallback, group calls, and Alan voice never wait for CallKit.
            rtc.isAudioEnabled = false
            configureSession(activate: true)
            applyOverride()
            enableAudio()
        }
        onRouteChange?(output, headsetAvailable)
    }

    func callKitDidActivate(_ session: AVAudioSession) {
        callKitActive = true
        let rtc = RTCAudioSession.sharedInstance()
        rtc.audioSessionDidActivate(session)
        configureSession(activate: false)
        enableAudio()
        applyOverride()
        refreshRoute(followSystem: true)
        onAudioRestored?()
    }

    func callKitDidDeactivate(_ session: AVAudioSession) {
        let rtc = RTCAudioSession.sharedInstance()
        rtc.isAudioEnabled = false
        rtc.audioSessionDidDeactivate(session)
        callKitActive = false
        if callActive {
            // CallKit can drop the session during Siri, a phone call, or an alarm.
            // Keep the call marked active so interruption-end can bring audio back.
            return
        }
    }

    func select(_ requested: CallAudioOutput) {
        userPickedOutput = true
        output = CallAudioRouteLogic.resolvedOutput(
            requested: requested,
            headsetAvailable: headsetAvailable,
            currentIsSpeaker: output == .speaker
        )
        applyOverride()
        onRouteChange?(output, headsetAvailable)
    }

    func ensureAlive() {
        guard callActive else { return }
        if callKitExpected && !callKitActive {
            // CallKit never activated, so take the session back rather than stay silent.
            callKitExpected = false
        }
        configureSession(activate: CallAudioRouteLogic.shouldActivateSessionOurselves(callKitExpected: callKitExpected, callKitActivated: callKitActive) || !callKitActive)
        enableAudio()
        applyOverride()
    }

    func endCall() {
        callActive = false
        Self.sessionHeld = false
        callKitActive = false
        callKitExpected = false
        userPickedOutput = false
        let rtc = RTCAudioSession.sharedInstance()
        rtc.isAudioEnabled = false
        rtc.useManualAudio = true
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        output = .receiver
        headsetAvailable = false
    }

    private func configureSession(activate: Bool) {
        let rtc = RTCAudioSession.sharedInstance()
        rtc.lockForConfiguration()
        defer { rtc.unlockForConfiguration() }
        var options: AVAudioSession.CategoryOptions = [.allowBluetoothHFP, .allowBluetoothA2DP]
        if video { options.insert(.defaultToSpeaker) }
        try? rtc.setCategory(.playAndRecord, with: options)
        try? rtc.setMode(video ? .videoChat : .voiceChat)
        if activate {
            try? rtc.setActive(true)
            // The app activated the session itself (no CallKit activation).
            // Tell WebRTC the session is active so a missed interruption-end cannot
            // leave the voice audio unit stopped. CallKit activations notify separately.
            rtc.audioSessionDidActivate(AVAudioSession.sharedInstance())
        }
    }

    private func applyOverride() {
        let rtc = RTCAudioSession.sharedInstance()
        rtc.lockForConfiguration()
        defer { rtc.unlockForConfiguration() }
        let speaker = CallAudioRouteLogic.wantsSpeakerOverride(requested: output, headsetAvailable: headsetAvailable)
        try? rtc.overrideOutputAudioPort(speaker ? .speaker : .none)
    }

    private func enableAudio() {
        let rtc = RTCAudioSession.sharedInstance()
        rtc.isAudioEnabled = true
    }

    private func observe() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshRoute(followSystem: true) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            Task { @MainActor in self?.handleInterruption(note) }
        })
    }

    private func handleInterruption(_ note: Notification) {
        let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        let type = raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
        if type == .began {
            RTCAudioSession.sharedInstance().isAudioEnabled = false
            return
        }
        let ended = type == .ended
        guard CallAudioRouteLogic.shouldReactivateAfterInterruption(ended: ended, callActive: callActive) else { return }
        ensureAlive()
        refreshRoute(followSystem: true)
        onAudioRestored?()
    }

    private func refreshRoute(followSystem: Bool) {
        let session = AVAudioSession.sharedInstance()
        headsetAvailable = KODEAudioSession.externalRouteActive(session)
        let speakerNow = session.currentRoute.outputs.contains { $0.portType == .builtInSpeaker }
        if followSystem {
            output = CallAudioRouteLogic.afterRouteChange(
                headsetAvailable: headsetAvailable,
                outputIsSpeaker: speakerNow,
                previous: output
            )
        }
        if callActive { applyOverride() }
        onRouteChange?(output, headsetAvailable)
    }
}
