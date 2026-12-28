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
    private var selfActivated = false
    private var notifiedManualActivation = false
    private var deafened = false
    private var userPickedOutput = false
    var userChoseOutput: Bool { userPickedOutput }
    private var observers: [NSObjectProtocol] = []

    init() {
        RTCAudioSession.sharedInstance().useManualAudio = true
    }

    func setDeafened(_ deafened: Bool) {
        self.deafened = deafened
        RTCAudioSession.sharedInstance().isAudioEnabled = !deafened
    }

    /// Updates video/shared routing state during an active call without clobbering CallKit ownership.
    func updateVideo(_ video: Bool, shared: Bool = false) {
        guard callActive else { return }
        self.video = video
        configureSession(activate: CallAudioRouteLogic.shouldActivateSessionOurselves(callKitExpected: self.callKitExpected, callKitActivated: callKitActive))
        if !userPickedOutput {
            output = CallAudioRouteLogic.initialOutput(video: video, headsetAvailable: headsetAvailable, pad: UIDevice.current.userInterfaceIdiom == .pad, shared: shared)
        }
        applyOverride()
        if CallAudioRouteLogic.shouldEnableWebRTCAudio(callKitExpected: self.callKitExpected, callKitActivated: callKitActive) {
            enableAudio()
        }
        onRouteChange?(output, headsetAvailable)
    }

    func beginCall(video: Bool, shared: Bool = false, callKitExpected: Bool = false) {
        self.video = video
        if callActive {
            self.callKitExpected = self.callKitExpected || callKitExpected || callKitActive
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
        if !callKitExpected {
            callKitActive = false
        }
        self.callKitExpected = callKitExpected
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
        let rtc = RTCAudioSession.sharedInstance()
        guard callActive || callKitExpected else {
            callKitActive = false
            rtc.isAudioEnabled = false
            return
        }
        callKitActive = true
        rtc.audioSessionDidActivate(session)
        configureSession(activate: false)
        enableAudio()
        applyOverride()
        refreshRoute(followSystem: true)
        onAudioRestored?()
    }

    func resetFromProviderReset() {
        endCall()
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

    func ensureAlive(forceTakeover: Bool = false) {
        guard callActive else { return }
        if CallAudioRouteLogic.shouldTakeOverFromCallKit(
            callKitExpected: callKitExpected,
            callKitActivated: callKitActive,
            forceTakeover: forceTakeover
        ) {
            // CallKit fallback timer expired without activation; take ownership rather than stay silent.
            callKitExpected = false
        }
        if callKitExpected && !callKitActive {
            // CallKit is still activating the session; configure category/mode only and wait for didActivate.
            configureSession(activate: false)
            applyOverride()
            return
        }
        configureSession(activate: CallAudioRouteLogic.shouldActivateSessionOurselves(callKitExpected: callKitExpected, callKitActivated: callKitActive))
        enableAudio()
        applyOverride()
    }

    func endCall() {
        let shouldDeactivate = CallAudioRouteLogic.shouldDeactivateOnEnd(
            selfActivated: selfActivated,
            callKitActivated: callKitActive
        )
        let hadManualNotice = notifiedManualActivation
        callActive = false
        Self.sessionHeld = false
        callKitActive = false
        callKitExpected = false
        selfActivated = false
        notifiedManualActivation = false
        deafened = false
        userPickedOutput = false
        let rtc = RTCAudioSession.sharedInstance()
        rtc.isAudioEnabled = false
        if shouldDeactivate {
            rtc.lockForConfiguration()
            if hadManualNotice {
                rtc.audioSessionDidDeactivate(AVAudioSession.sharedInstance())
            }
            try? rtc.setActive(false)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            rtc.unlockForConfiguration()
        }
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
            if !selfActivated {
                try? rtc.setActive(true)
                selfActivated = true
            } else {
                // Re-assert AVAudioSession activity without double-incrementing RTCAudioSession activationCount.
                try? AVAudioSession.sharedInstance().setActive(true)
            }
            if !notifiedManualActivation {
                // The app activated the session itself (no CallKit activation).
                // Notify WebRTC once so a missed interruption-end cannot leave the audio unit stopped.
                rtc.audioSessionDidActivate(AVAudioSession.sharedInstance())
                notifiedManualActivation = true
            }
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
        rtc.isAudioEnabled = !deafened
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
            if CallAudioRouteLogic.shouldDisableAudioOnInterruptionBegan(
                callKitExpected: callKitExpected,
                callKitActivated: callKitActive
            ) {
                RTCAudioSession.sharedInstance().isAudioEnabled = false
            }
            return
        }
        let ended = type == .ended
        guard CallAudioRouteLogic.shouldReactivateAfterInterruption(ended: ended, callActive: callActive) else { return }
        if !callKitActive {
            notifiedManualActivation = false
        }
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
