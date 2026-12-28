import Foundation

public enum CallAudioOutput: String, Equatable, Sendable {
    case speaker
    case receiver
    case headset
}

public enum CallAudioRouteLogic {
    public static func label(for output: CallAudioOutput, pad: Bool = false) -> String {
        switch output {
        case .speaker: return "Hoparlör"
        case .receiver: return pad ? "Hoparlör" : "iPhone"
        case .headset: return "Kulaklık"
        }
    }

    public static func hasEarpiece(pad: Bool) -> Bool { !pad }

    /// Speaker override is used only when the user asks for the loudspeaker and no headset owns the route.
    public static func wantsSpeakerOverride(requested: CallAudioOutput, headsetAvailable: Bool) -> Bool {
        requested == .speaker && !headsetAvailable
    }

    public static func resolvedOutput(
        requested: CallAudioOutput,
        headsetAvailable: Bool,
        currentIsSpeaker: Bool
    ) -> CallAudioOutput {
        if headsetAvailable && requested != .speaker { return .headset }
        if requested == .speaker { return .speaker }
        if currentIsSpeaker && requested != .receiver { return .speaker }
        return requested == .headset && !headsetAvailable ? .receiver : requested
    }

    public static func afterRouteChange(
        headsetAvailable: Bool,
        outputIsSpeaker: Bool,
        previous: CallAudioOutput
    ) -> CallAudioOutput {
        if headsetAvailable { return .headset }
        if outputIsSpeaker { return .speaker }
        if previous == .headset { return .receiver }
        return previous == .speaker ? .speaker : .receiver
    }

    public static func shouldReactivateAfterInterruption(ended: Bool, callActive: Bool) -> Bool {
        ended && callActive
    }

    /// CallKit owns activation. Enable WebRTC audio only after CallKit activates,
    /// unless this call is not using CallKit at all.
    public static func shouldEnableWebRTCAudio(callKitExpected: Bool, callKitActivated: Bool) -> Bool {
        !callKitExpected || callKitActivated
    }

    public static func shouldActivateSessionOurselves(callKitExpected: Bool, callKitActivated: Bool) -> Bool {
        !callKitExpected && !callKitActivated
    }

    /// CallKit startup often delivers an AVAudioSession interruption(.began) with no
    /// matching .ended notification. When CallKit owns the call, let CallKit's own
    /// didDeactivate callback stop WebRTC audio instead of disabling it on .began.
    public static func shouldDisableAudioOnInterruptionBegan(callKitExpected: Bool, callKitActivated: Bool) -> Bool {
        !callKitExpected && !callKitActivated
    }

    /// Only steal activation from CallKit when the fallback timer explicitly forces
    /// takeover, not during routine restoreCallAudio() calls while CallKit is activating.
    public static func shouldTakeOverFromCallKit(callKitExpected: Bool, callKitActivated: Bool, forceTakeover: Bool) -> Bool {
        callKitExpected && !callKitActivated && forceTakeover
    }

    /// Deactivate the session on call end when the app activated it itself, so
    /// RTCAudioSession.isActive does not remain stuck true for subsequent calls.
    public static func shouldDeactivateOnEnd(selfActivated: Bool, callKitActivated: Bool) -> Bool {
        selfActivated && !callKitActivated
    }

    public static func categoryOptions(video: Bool) -> [String] {
        var options = ["allowBluetoothHFP", "allowBluetoothA2DP"]
        if video { options.append("defaultToSpeaker") }
        return options
    }

    /// First route for a new call. Video prefers the loudspeaker unless a headset is already connected.
    public static func initialOutput(video: Bool, headsetAvailable: Bool) -> CallAudioOutput {
        initialOutput(video: video, headsetAvailable: headsetAvailable, shared: false)
    }

    public static func initialOutput(video: Bool, headsetAvailable: Bool, pad: Bool) -> CallAudioOutput {
        initialOutput(video: video, headsetAvailable: headsetAvailable, pad: pad, shared: false)
    }

    /// Group calls and Alan voice start on the speaker. 1:1 voice stays on the earpiece.
    public static func initialOutput(video: Bool, headsetAvailable: Bool, pad: Bool = false, shared: Bool) -> CallAudioOutput {
        if headsetAvailable { return .headset }
        if pad || video || shared { return .speaker }
        return .receiver
    }
}
