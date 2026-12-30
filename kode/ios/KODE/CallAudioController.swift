import AVFoundation
import Foundation
import UIKit
import WebRTC
import KODECore

struct CallAudioRouteChoice: Identifiable, Equatable {
    var id: String
    var title: String
    var subtitle: String
    var icon: String
    var output: CallAudioOutput
    var inputUID: String?

    static func kindLabel(_ port: AVAudioSession.Port) -> String {
        switch port {
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE: return "Bluetooth"
        case .headphones, .headsetMic: return "Kulaklık"
        case .carAudio: return "Araç"
        case .airPlay: return "AirPlay"
        case .usbAudio: return "USB"
        default: return "Harici çıkış"
        }
    }

    static func icon(_ port: AVAudioSession.Port) -> String {
        switch port {
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE: return "airpodspro"
        case .headphones, .headsetMic: return "headphones"
        case .carAudio: return "car.fill"
        case .airPlay: return "airplayaudio"
        case .usbAudio: return "cable.connector"
        default: return "hifispeaker.fill"
        }
    }
}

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
    /// One serial queue for every blocking AVAudioSession / RTCAudioSession call.
    nonisolated static let sessionQueue = DispatchQueue(label: "kode.call.audio.session")
    private var appliedVideo: Bool?
    private var appliedSpeakerOverride: Bool?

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
        let nextOutput = userPickedOutput
            ? output
            : CallAudioRouteLogic.initialOutput(video: video, headsetAvailable: headsetAvailable, pad: UIDevice.current.userInterfaceIdiom == .pad, shared: shared)
        if appliedVideo == video, nextOutput == output { return }
        self.video = video
        appliedVideo = video
        configureSession(activate: CallAudioRouteLogic.shouldActivateSessionOurselves(callKitExpected: self.callKitExpected, callKitActivated: callKitActive))
        if !userPickedOutput {
            output = nextOutput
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

    func selectPreferredInput(uid: String) {
        let session = AVAudioSession.sharedInstance()
        guard let input = session.availableInputs?.first(where: { $0.uid == uid }) else {
            select(.headset)
            return
        }
        Self.sessionQueue.async {
            try? AVAudioSession.sharedInstance().setPreferredInput(input)
        }
        refreshRoute(followSystem: false)
        headsetAvailable = true
        select(.headset)
    }

    func routeChoices() -> [CallAudioRouteChoice] {
        let session = AVAudioSession.sharedInstance()
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        var choices: [CallAudioRouteChoice] = []
        if !pad {
            choices.append(CallAudioRouteChoice(
                id: "receiver",
                title: "Ahize",
                subtitle: "Telefon ahizesi",
                icon: "iphone",
                output: .receiver,
                inputUID: nil
            ))
        }
        choices.append(CallAudioRouteChoice(
            id: "speaker",
            title: "Hoparlör",
            subtitle: "Telefon hoparlörü",
            icon: "speaker.wave.2.fill",
            output: .speaker,
            inputUID: nil
        ))
        var seen = Set<String>()
        let ports = (session.availableInputs ?? []) + session.currentRoute.outputs + session.currentRoute.inputs
        for port in ports where KODEAudioSession.externalPorts.contains(port.portType) {
            let uid = port.uid
            guard seen.insert(uid).inserted else { continue }
            choices.append(CallAudioRouteChoice(
                id: uid,
                title: port.portName,
                subtitle: CallAudioRouteChoice.kindLabel(port.portType),
                icon: CallAudioRouteChoice.icon(port.portType),
                output: .headset,
                inputUID: port.portType == .bluetoothA2DP || port.portType == .airPlay ? nil : uid
            ))
        }
        return choices
    }

    func isRouteActive(_ choice: CallAudioRouteChoice) -> Bool {
        let session = AVAudioSession.sharedInstance()
        if choice.output == .speaker { return output == .speaker }
        if choice.output == .receiver { return output == .receiver && !headsetAvailable }
        if let uid = choice.inputUID {
            return session.currentRoute.outputs.contains(where: { $0.uid == uid })
                || session.currentRoute.inputs.contains(where: { $0.uid == uid })
                || session.preferredInput?.uid == uid
        }
        return output == .headset && headsetAvailable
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
        appliedVideo = nil
        appliedSpeakerOverride = nil
        if shouldDeactivate {
            Self.sessionQueue.async {
                let rtc = RTCAudioSession.sharedInstance()
                rtc.lockForConfiguration()
                if hadManualNotice {
                    rtc.audioSessionDidDeactivate(AVAudioSession.sharedInstance())
                }
                try? rtc.setActive(false)
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                rtc.unlockForConfiguration()
            }
        }
        rtc.useManualAudio = true
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        output = .receiver
        headsetAvailable = false
    }

    private func configureSession(activate: Bool) {
        var options: AVAudioSession.CategoryOptions = [.allowBluetoothHFP, .allowBluetoothA2DP]
        if video { options.insert(.defaultToSpeaker) }
        let mode: AVAudioSession.Mode = video ? .videoChat : .voiceChat
        let session = AVAudioSession.sharedInstance()
        let alreadyConfigured = session.category == .playAndRecord && session.mode == mode && session.categoryOptions == options
        let needsActivate = activate && !selfActivated
        let needsManualNotice = activate && !notifiedManualActivation
        if alreadyConfigured && !needsActivate && !needsManualNotice {
            return
        }
        if activate { selfActivated = true }
        if needsManualNotice { notifiedManualActivation = true }
        Self.sessionQueue.async {
            let rtc = RTCAudioSession.sharedInstance()
            rtc.lockForConfiguration()
            defer { rtc.unlockForConfiguration() }
            if !alreadyConfigured {
                try? rtc.setCategory(.playAndRecord, with: options)
                try? rtc.setMode(mode)
            }
            if needsActivate {
                try? rtc.setActive(true)
            }
            if needsManualNotice {
                rtc.audioSessionDidActivate(AVAudioSession.sharedInstance())
            }
        }
    }

    private func applyOverride() {
        let speaker = CallAudioRouteLogic.wantsSpeakerOverride(requested: output, headsetAvailable: headsetAvailable)
        if appliedSpeakerOverride == speaker { return }
        appliedSpeakerOverride = speaker
        Self.sessionQueue.async {
            let rtc = RTCAudioSession.sharedInstance()
            rtc.lockForConfiguration()
            defer { rtc.unlockForConfiguration() }
            try? rtc.overrideOutputAudioPort(speaker ? .speaker : .none)
        }
    }

    private func enableAudio() {
        let rtc = RTCAudioSession.sharedInstance()
        rtc.isAudioEnabled = !deafened
    }

    private func observe() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            CallDiagnosticLog.shared.record("audio-route", detail: "reason=\(raw)")
            Task { @MainActor in self?.refreshRoute(followSystem: true) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ?? 0
            CallDiagnosticLog.shared.record("audio-interruption", detail: "type=\(raw)")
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
