import AVFoundation

/// Shared play-and-record routing for voice notes and in-app calls.
/// AirPods need HFP for microphone capture; A2DP alone is output-only.
enum KODEAudioSession {
    static let bluetoothOptions: AVAudioSession.CategoryOptions = [
        .allowBluetoothHFP,
        .allowBluetoothA2DP,
    ]

    static let externalPorts: Set<AVAudioSession.Port> = [
        .bluetoothA2DP,
        .bluetoothHFP,
        .bluetoothLE,
        .headphones,
        .headsetMic,
        .usbAudio,
        .carAudio,
        .airPlay,
    ]

    static func options(preferSpeaker: Bool, externalRouteActive: Bool) -> AVAudioSession.CategoryOptions {
        var options = bluetoothOptions
        if preferSpeaker && !externalRouteActive {
            options.insert(.defaultToSpeaker)
        }
        return options
    }

    static func externalRouteActive(_ session: AVAudioSession = .sharedInstance()) -> Bool {
        if session.currentRoute.outputs.contains(where: { externalPorts.contains($0.portType) }) {
            return true
        }
        if session.currentRoute.inputs.contains(where: { externalPorts.contains($0.portType) }) {
            return true
        }
        if session.availableInputs?.contains(where: { externalPorts.contains($0.portType) }) == true {
            return true
        }
        return false
    }

    static func activate(mode: AVAudioSession.Mode, preferSpeaker: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        // Enable HFP/A2DP first so a connected AirPods route is visible before speaker defaults apply.
        try session.setCategory(.playAndRecord, mode: mode, options: bluetoothOptions)
        try session.setActive(true)
        let external = externalRouteActive(session)
        try session.setCategory(
            .playAndRecord,
            mode: mode,
            options: options(preferSpeaker: preferSpeaker, externalRouteActive: external)
        )
        if preferSpeaker && !external {
            try session.overrideOutputAudioPort(.speaker)
        } else {
            try session.overrideOutputAudioPort(.none)
        }
    }
}
