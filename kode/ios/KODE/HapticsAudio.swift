import Foundation
import AVFoundation
import CoreHaptics
import AudioToolbox
import UIKit
import KODECore

enum KODEHaptics {
    static var enabled = true

    static func soft() {
        guard enabled else { return }
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.prepare()
        generator.impactOccurred(intensity: 0.45)
    }

    static func light() {
        guard enabled else { return }
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred(intensity: 0.42)
    }

    static func selection() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func tap() {
        light()
    }
}

final class HapticsAudio: NSObject, AVAudioPlayerDelegate {
    private var engine: CHHapticEngine?
    private var player: AVAudioPlayer?
    private var recorder: AVAudioRecorder?
    private var recordURL: URL?
    private var recordStartedAt: Date?
    private var recordSamples: [Float] = []
    private var meterTimer: Timer?
    private var progressTimer: Timer?
    private var playbackRate: Float = 1
    private(set) var lastToneDuration: TimeInterval = 1.6
    var onPlaybackProgress: ((TimeInterval, TimeInterval, Bool) -> Void)?
    var onPlaybackFinished: (() -> Void)?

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
        KODEHaptics.soft()
    }

    func radioClick() {
        guard KODEHaptics.enabled else { return }
        playTransient(intensity: 0.42, sharpness: 0.28)
    }

    private var tonePlayer: AVAudioPlayer?
    private var toneLoop = false

    func nudgeBurst() {
        guard KODEHaptics.enabled else { return }
        playSustainedRumble()
        let heavy = UIImpactFeedbackGenerator(style: .heavy)
        heavy.prepare()
        heavy.impactOccurred(intensity: 1)
        for pulse in 0..<4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(pulse) * 0.18) {
                let tap = UIImpactFeedbackGenerator(style: .heavy)
                tap.impactOccurred(intensity: 0.92)
            }
        }
    }

    func playNudgeSound() {
        playEffectSound("fx-nudge")
    }

    /// Gök gürültüsü ayrı oynatıcıda çalar; karakterin kendi Lightning sesini kesmez.
    private var thunderPlayer: AVAudioPlayer?

    func playThunder(underlay: Bool = false) {
        guard !CallAudioController.sessionHeld else { return }
        guard let url = Bundle.main.url(forResource: "fx-thunder", withExtension: "wav") else { return }
        prepareMixableToneSession()
        thunderPlayer = try? AVAudioPlayer(contentsOf: url)
        // Karakterin kendi Lightning sesi önde kalır; gök gürültüsü altta karışır.
        thunderPlayer?.volume = underlay ? 0.34 : 0.72
        if underlay {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
                self?.thunderPlayer?.play()
            }
        } else {
            thunderPlayer?.play()
        }
    }

    /// Her çakmada ağır darbe, ardından kısa gümbürtü.
    func thunderStrikes() {
        guard KODEHaptics.enabled else { return }
        for (index, delay) in [0.12, 0.82, 1.52].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                let hit = UIImpactFeedbackGenerator(style: .heavy)
                hit.impactOccurred(intensity: 1)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    let rumble = UIImpactFeedbackGenerator(style: .rigid)
                    rumble.impactOccurred(intensity: index == 2 ? 0.7 : 0.9)
                }
            }
        }
    }

    func playMistikEffectSound() {
        playEffectSound("fx-mistik")
    }

    func playMistikNudgeBurst(playSound: Bool = true) {
        nudgeBurst()
        if playSound && !CallAudioController.sessionHeld {
            playEffectSound("fx-mistik-nudge")
        }
    }

    func playCallTone(_ name: String, loop: Bool) {
        stopCallTone()
        let url = Bundle.main.url(forResource: name, withExtension: "caf")
            ?? Bundle.main.url(forResource: name, withExtension: "wav")
        guard let url else { return }
        prepareMixableToneSession()
        tonePlayer = try? AVAudioPlayer(contentsOf: url)
        tonePlayer?.numberOfLoops = loop ? -1 : 0
        toneLoop = loop
        tonePlayer?.play()
    }

    func stopCallTone() {
        tonePlayer?.stop()
        tonePlayer = nil
        toneLoop = false
    }

    func playEffectSound(_ name: String) {
        guard !CallAudioController.sessionHeld else { return }
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return }
        prepareMixableToneSession()
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }

    /// Nudge and ringtone playback must not take the call session or deactivate it.
    private func prepareMixableToneSession() {
        guard !CallAudioController.sessionHeld else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private func playSustainedRumble() {
        guard let engine else {
            KODEHaptics.soft()
            return
        }
        var events: [CHHapticEvent] = [
            CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.95),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.55),
                ],
                relativeTime: 0,
                duration: 0.95
            )
        ]
        for index in 0..<5 {
            events.append(
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.7),
                    ],
                    relativeTime: Double(index) * 0.18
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
        if !CallAudioController.sessionHeld {
            try KODEAudioSession.activate(mode: .spokenAudio, preferSpeaker: true)
        }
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
        recordStartedAt = Date()
        recordSamples = []
        startMetering()
        return url
    }

    func currentPower() -> Float {
        recorder?.updateMeters()
        return recorder?.averagePower(forChannel: 0) ?? -60
    }

    func recordingSnapshot() -> (duration: TimeInterval, samples: [Float]) {
        let duration = recordStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        return (duration, recordSamples)
    }

    func stopRecording() -> (data: Data, duration: TimeInterval, samples: [Float])? {
        let snapshot = recordingSnapshot()
        stopMetering()
        recorder?.stop()
        recorder = nil
        guard let url = recordURL, var data = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        recordURL = nil
        recordStartedAt = nil
        let copy = data
        MemoryZeroize.wipe(&data)
        let bars = VoiceNoteFormat.normalizedBars(snapshot.samples)
        recordSamples = []
        return (copy, max(snapshot.duration, 0.4), bars)
    }

    func cancelRecording() {
        stopMetering()
        recorder?.stop()
        recorder = nil
        if let url = recordURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordURL = nil
        recordStartedAt = nil
        recordSamples = []
    }

    func play(data: Data, earpiece: Bool, rate: Float = 1) {
        if !CallAudioController.sessionHeld {
            try? KODEAudioSession.activate(mode: earpiece ? .voiceChat : .spokenAudio, preferSpeaker: !earpiece)
        }
        if earpiece {
            UIDevice.current.isProximityMonitoringEnabled = true
        }
        stopProgressTimer()
        player = try? AVAudioPlayer(data: data)
        player?.delegate = self
        playbackRate = rate
        player?.enableRate = true
        player?.rate = rate
        player?.play()
        startProgressTimer()
    }

    func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        player?.enableRate = true
        player?.rate = rate
    }

    func seekPlayback(progress: Double) {
        guard let player else { return }
        let clamped = min(1, max(0, progress))
        player.currentTime = player.duration * clamped
        publishProgress(playing: player.isPlaying)
    }

    func pausePlayback() {
        player?.pause()
        stopProgressTimer()
        publishProgress(playing: false)
    }

    func resumePlayback() {
        player?.enableRate = true
        player?.rate = playbackRate
        player?.play()
        startProgressTimer()
    }

    func stopPlayback() {
        player?.stop()
        player = nil
        stopProgressTimer()
        UIDevice.current.isProximityMonitoringEnabled = false
    }

    var isPlaying: Bool { player?.isPlaying == true }

    static func duration(of data: Data) -> TimeInterval {
        if let player = try? AVAudioPlayer(data: data) {
            player.prepareToPlay()
            if player.duration > 0 { return player.duration }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kode-dur-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try data.write(to: url)
            let seconds = CMTimeGetSeconds(AVURLAsset(url: url).duration)
            if seconds.isFinite, seconds > 0 { return seconds }
        } catch {}
        return 0
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        stopProgressTimer()
        UIDevice.current.isProximityMonitoringEnabled = false
        onPlaybackProgress?(player.duration, player.duration, false)
        onPlaybackFinished?()
    }

    private func startMetering() {
        stopMetering()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            guard let self else { return }
            let power = self.currentPower()
            let normalized = max(0.12, min(1, (power + 50) / 50))
            self.recordSamples.append(normalized)
            if self.recordSamples.count > 240 {
                self.recordSamples.removeFirst(self.recordSamples.count - 240)
            }
        }
    }

    private func stopMetering() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    private func startProgressTimer() {
        stopProgressTimer()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.publishProgress(playing: self?.player?.isPlaying == true)
        }
    }

    private func stopProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    private func publishProgress(playing: Bool) {
        guard let player else { return }
        onPlaybackProgress?(player.currentTime, player.duration, playing)
    }

    private func playTransient(intensity: Float, sharpness: Float) {
        guard let engine else {
            KODEHaptics.soft()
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

    func playSparkCharacterEffectSound(_ character: SparkCharacterID) {
        if character == .mistik {
            playMistikEffectSound()
            return
        }
        playBundledSound(named: character.effectSoundResource, ext: "wav", volume: 0.78)
    }

    func playSparkCharacterNudgeSound(_ character: SparkCharacterID) {
        if character == .mistik {
            playMistikNudgeBurst()
            return
        }
        playBundledSound(named: character.nudgeSoundResource, ext: "wav", volume: 0.85)
    }

    func playSparkCharacterRingtonePreview(_ character: SparkCharacterID) {
        let baseName = character.ringtoneFilename.replacingOccurrences(of: ".caf", with: "")
        playBundledSound(named: baseName, ext: "caf", volume: 0.78)
    }

    func sparkCharacterNudgeBurst(_ character: SparkCharacterID) {
        switch character {
        case .mistik:
            nudgeBurst()
        case .duman:
            // Distinct double match-strike crisp tap + warm flame rumble
            guard KODEHaptics.enabled else { return }
            let rigid = UIImpactFeedbackGenerator(style: .rigid)
            let heavy = UIImpactFeedbackGenerator(style: .heavy)
            rigid.prepare()
            heavy.prepare()
            rigid.impactOccurred(intensity: 0.95)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
                rigid.impactOccurred(intensity: 1.0)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                heavy.impactOccurred(intensity: 0.85)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
                heavy.impactOccurred(intensity: 0.65)
            }
        case .pera:
            // Distinct whimsical 3-beat music-box waltz tap pattern
            guard KODEHaptics.enabled else { return }
            let light = UIImpactFeedbackGenerator(style: .light)
            let med = UIImpactFeedbackGenerator(style: .medium)
            light.prepare()
            med.prepare()
            med.impactOccurred(intensity: 0.85)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                light.impactOccurred(intensity: 0.7)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                light.impactOccurred(intensity: 0.7)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.50) {
                med.impactOccurred(intensity: 0.95)
            }
        case .kaptan:
            // Rare multi-stage haptic: double hand-slap piano chords -> splash flurry -> tongue sweep
            guard KODEHaptics.enabled else { return }
            let heavy = UIImpactFeedbackGenerator(style: .heavy)
            let rigid = UIImpactFeedbackGenerator(style: .rigid)
            let med = UIImpactFeedbackGenerator(style: .medium)
            heavy.prepare(); rigid.prepare(); med.prepare()
            heavy.impactOccurred(intensity: 1.0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) { heavy.impactOccurred(intensity: 0.95) }
            for (idx, delay) in [0.44, 0.54, 0.64, 0.74].enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    rigid.impactOccurred(intensity: idx % 2 == 0 ? 0.85 : 0.65)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.02) { med.impactOccurred(intensity: 1.0) }
        case .yanki:
            // Rare multi-stage haptic: brush glide -> water drop ripples -> resonant petal wave
            guard KODEHaptics.enabled else { return }
            let soft = UIImpactFeedbackGenerator(style: .soft)
            let light = UIImpactFeedbackGenerator(style: .light)
            let med = UIImpactFeedbackGenerator(style: .medium)
            soft.prepare(); light.prepare(); med.prepare()
            soft.impactOccurred(intensity: 0.75)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { light.impactOccurred(intensity: 0.9) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.44) { light.impactOccurred(intensity: 0.75) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.70) { med.impactOccurred(intensity: 0.85) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.00) { soft.impactOccurred(intensity: 0.65) }
        case .lop, .minder, .sakal:
            guard KODEHaptics.enabled else { return }
            let light = UIImpactFeedbackGenerator(style: .light)
            let med = UIImpactFeedbackGenerator(style: .medium)
            light.prepare(); med.prepare()
            let beats: [Double] = character == .lop ? [0.0, 0.1, 0.2, 0.3, 0.5] : (character == .minder ? [0.0, 0.22, 0.44] : [0.0, 0.18, 0.3, 0.6])
            for (idx, delay) in beats.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    if idx == beats.count - 1 { med.impactOccurred(intensity: 0.95) } else { light.impactOccurred(intensity: 0.8) }
                }
            }
        }
    }

    private func playBundledSound(named name: String, ext: String, volume: Float) {
        guard !CallAudioController.sessionHeld else { return }
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        prepareMixableToneSession()
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.volume = volume
            p.prepareToPlay()
            p.delegate = self
            lastToneDuration = p.duration
            p.play()
            player = p
        } catch {}
    }

}
