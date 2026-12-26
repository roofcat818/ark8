import Foundation
import AVFoundation
import CoreHaptics
import AudioToolbox
import UIKit
import KODECore

final class HapticsAudio: NSObject, AVAudioPlayerDelegate {
    private var engine: CHHapticEngine?
    private var player: AVAudioPlayer?
    private var recorder: AVAudioRecorder?
    private var recordURL: URL?

    override init() {
        super.init()
        prepareHaptics()
    }

    func prepareHaptics() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        try? engine?.start()
    }

    func softTick() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    func radioClick() {
        playTransient(intensity: 0.9, sharpness: 0.85)
    }

    func nudgeBurst() {
        guard let engine else {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            return
        }
        var events: [CHHapticEvent] = []
        for i in 0..<6 {
            let t = TimeInterval(i) * 0.09
            events.append(
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: i % 2 == 0 ? 1 : 0.55),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.7),
                    ],
                    relativeTime: t
                )
            )
        }
        if let pattern = try? CHHapticPattern(events: events, parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? player.start(atTime: 0)
        }
    }

    func chirp() {
        AudioServicesPlaySystemSound(1104)
    }

    func startRecording() throws -> URL {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try session.setActive(true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kode-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 22050,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]
        recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder?.isMeteringEnabled = true
        recorder?.record()
        recordURL = url
        return url
    }

    func currentPower() -> Float {
        recorder?.updateMeters()
        return recorder?.averagePower(forChannel: 0) ?? -60
    }

    func stopRecording() -> Data? {
        recorder?.stop()
        recorder = nil
        guard let url = recordURL, var data = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        recordURL = nil
        let copy = data
        MemoryZeroize.wipe(&data)
        return copy
    }

    func cancelRecording() {
        recorder?.stop()
        recorder = nil
        if let url = recordURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordURL = nil
    }

    func play(data: Data, earpiece: Bool) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: earpiece ? .voiceChat : .spokenAudio, options: earpiece ? [] : [.defaultToSpeaker])
        try? session.setActive(true)
        if earpiece {
            try? session.overrideOutputAudioPort(.none)
            UIDevice.current.isProximityMonitoringEnabled = true
        } else {
            try? session.overrideOutputAudioPort(.speaker)
        }
        player = try? AVAudioPlayer(data: data)
        player?.delegate = self
        player?.play()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        UIDevice.current.isProximityMonitoringEnabled = false
    }

    private func playTransient(intensity: Float, sharpness: Float) {
        guard let engine else {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            return
        }
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: 0
        )
        if let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? player.start(atTime: 0)
        }
    }
}

