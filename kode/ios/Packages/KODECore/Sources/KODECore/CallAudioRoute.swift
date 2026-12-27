import Foundation

public enum CallAudioOutput: String, Equatable, Sendable {
    case speaker
    case receiver
    case headset
}

public enum CallAudioRouteLogic {
    public static func label(for output: CallAudioOutput) -> String {
        switch output {
        case .speaker: return "Hoparlör"
        case .receiver: return "iPhone"
        case .headset: return "Kulaklık"
        }
    }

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

    public static func categoryOptions(video: Bool) -> [String] {
        var options = ["allowBluetoothHFP", "allowBluetoothA2DP"]
        if video { options.append("defaultToSpeaker") }
        return options
    }

    /// First route for a new call. Video prefers the loudspeaker unless a headset is already connected.
    public static func initialOutput(video: Bool, headsetAvailable: Bool) -> CallAudioOutput {
        if headsetAvailable { return .headset }
        return video ? .speaker : .receiver
    }
}
