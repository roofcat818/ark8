import AVFoundation
import CoreHaptics
import UIKit
import KODECore

/// On-device Spark Dokunsal & Sesli İmza. Plays even while Güç Modu is on.
final class SparkSignatureEngine {
    static let shared = SparkSignatureEngine()

    private var hapticEngine: CHHapticEngine?
    private var audioEngine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private let sampleRate: Double = 22_050

    private init() {
        prepareHaptics()
    }

    func playSparkla(character: SparkCharacterID?) {
        let enabled = UserDefaults.standard.object(forKey: "kode.sparkSignatureEnabled") as? Bool ?? true
        guard enabled else {
            playHapticSendTick()
            return
        }
        playSignature(character: character, sendTick: false)
    }

    func playSendTick() {
        playHapticSendTick()
    }

    private func playSignature(character: SparkCharacterID?, sendTick: Bool) {
        if sendTick {
            playHapticSendTick()
            return
        }
        switch character {
        case .mistik:
            playHaptics(pulses: [(0.00, 0.42, 0.72), (0.11, 0.38, 0.80)])
            playChime(notes: [(1318.5, 0.00, 0.09), (1760.0, 0.10, 0.12)], gain: 0.16)
        case .kaptan:
            playHaptics(pulses: [(0.00, 0.70, 0.28)])
            playChime(notes: [(392.0, 0.00, 0.16)], gain: 0.18)
        case .yanki:
            playHaptics(pulses: [(0.00, 0.34, 0.18), (0.16, 0.22, 0.14)])
            playChime(notes: [(523.25, 0.00, 0.22)], gain: 0.12, sonar: true)
        case .duman, .pera:
            playHaptics(pulses: [(0.00, 0.55, 0.88)])
            playChime(notes: [(1568.0, 0.00, 0.11)], gain: 0.15)
        case .none:
            playHaptics(pulses: [(0.00, 0.62, 0.94), (0.07, 0.34, 0.70), (0.16, 0.22, 0.48)])
            playThunderCrackle()
        }
    }

    private func playHapticSendTick() {
        guard KODEHaptics.enabled else { return }
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            playHaptics(pulses: [(0.00, 0.28, 0.46)])
        } else {
            KODEHaptics.light()
        }
    }

    private func prepareHaptics() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        hapticEngine = try? CHHapticEngine()
        hapticEngine?.playsHapticsOnly = true
        hapticEngine?.isAutoShutdownEnabled = true
        try? hapticEngine?.start()
    }

    private func playHaptics(pulses: [(TimeInterval, Float, Float)]) {
        guard KODEHaptics.enabled else { return }
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            for pulse in pulses {
                DispatchQueue.main.asyncAfter(deadline: .now() + pulse.0) {
                    let tap = UIImpactFeedbackGenerator(style: pulse.2 > 0.6 ? .medium : .soft)
                    tap.impactOccurred(intensity: CGFloat(pulse.1))
                }
            }
            return
        }
        if hapticEngine == nil { prepareHaptics() }
        try? hapticEngine?.start()
        let events = pulses.map { pulse in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: pulse.1),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: pulse.2)
                ],
                relativeTime: pulse.0
            )
        }
        guard let pattern = try? CHHapticPattern(events: events, parameters: []),
              let player = try? hapticEngine?.makePlayer(with: pattern) else { return }
        try? player.start(atTime: 0)
    }

    private func playChime(notes: [(Double, Double, Double)], gain: Float, sonar: Bool = false) {
        guard !CallAudioController.sessionHeld else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true, options: [])

        let duration = (notes.map { $0.1 + $0.2 }.max() ?? 0.12) + 0.04
        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = frameCount
        for i in 0..<Int(frameCount) { samples[i] = 0 }

        for note in notes {
            let start = Int(note.1 * sampleRate)
            let length = max(1, Int(note.2 * sampleRate))
            for n in 0..<length {
                let idx = start + n
                guard idx < Int(frameCount) else { break }
                let t = Double(n) / sampleRate
                let env = Float(sin(Double.pi * Double(n) / Double(length)))
                let freq = sonar ? note.0 * (1.0 - 0.18 * (t / note.2)) : note.0
                samples[idx] += gain * env * Float(sin(2 * Double.pi * freq * t))
            }
        }

        let engine = audioEngine ?? AVAudioEngine()
        let node = player ?? AVAudioPlayerNode()
        if audioEngine == nil {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            audioEngine = engine
            player = node
        }
        if !engine.isRunning {
            try? engine.start()
        }
        node.stop()
        node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        node.play()
    }

    /// Locally synthesized Klasik Spark Sesli İmza: short thunder crackle, no bundled audio asset.
    private func playThunderCrackle() {
        guard !CallAudioController.sessionHeld else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true, options: [])

        let duration = 0.42
        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = frameCount

        var rng: UInt64 = 0xC1A51C5A
        func nextNoise() -> Float {
            rng = rng &* 6364136223846793005 &+ 1
            let bits = Float((rng >> 33) & 0xFFFF) / 65535.0
            return bits * 2 - 1
        }

        var brown: Float = 0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let white = nextNoise()
            brown = brown * 0.92 + white * 0.08
            let crackleGate = abs(white) > 0.72 ? white : white * 0.18
            let env: Float
            if t < 0.04 {
                env = Float(t / 0.04)
            } else {
                env = Float(exp(-(t - 0.04) * 7.4))
            }
            let rumble = Float(sin(2 * Double.pi * (78 - 36 * t) * t)) * 0.22
            samples[i] = env * (brown * 0.55 + crackleGate * 0.38 + rumble)
        }

        let engine = audioEngine ?? AVAudioEngine()
        let node = player ?? AVAudioPlayerNode()
        if audioEngine == nil {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            audioEngine = engine
            player = node
        }
        if !engine.isRunning {
            try? engine.start()
        }
        node.stop()
        node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        node.play()
    }
}
