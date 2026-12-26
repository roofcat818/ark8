import Foundation
import AVFoundation
import CryptoKit
import KODECore

/// In-app encrypted voice path for sideloaded builds that cannot use VoIP push.
final class VoiceCallEngine {
    private let engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()
    private var running = false
    private var playbackFormat: AVAudioFormat?
    var onCaptured: ((Data) -> Void)?
    var muted = false

    func start() throws {
        guard !running else { return }
        try KODEAudioSession.activate(mode: .voiceChat, preferSpeaker: true)
        let input = engine.inputNode
        let hardware = input.inputFormat(forBus: 0)
        guard hardware.sampleRate > 0, hardware.channelCount > 0 else {
            throw NSError(domain: "KODECall", code: 1, userInfo: [NSLocalizedDescriptionKey: "Mikrofon formatı hazır değil"])
        }
        guard let mono = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: hardware.sampleRate,
            channels: 1,
            interleaved: false
        ) else {
            throw NSError(domain: "KODECall", code: 2, userInfo: [NSLocalizedDescriptionKey: "Ses formatı kurulamadı"])
        }
        playbackFormat = mono
        if player.engine == nil {
            engine.attach(player)
        }
        engine.connect(player, to: engine.mainMixerNode, format: mono)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: hardware) { [weak self] buffer, _ in
            guard let self, !self.muted else { return }
            guard let channel = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            guard count > 0 else { return }
            var samples = [Int16](repeating: 0, count: count)
            for i in 0..<count {
                let clipped = max(-1, min(1, channel[i]))
                samples[i] = Int16(clipped * Float(Int16.max))
            }
            let data = samples.withUnsafeBufferPointer { Data(buffer: $0) }
            self.onCaptured?(data)
        }
        engine.prepare()
        try engine.start()
        player.play()
        running = true
    }

    func play(_ data: Data) {
        guard running, !data.isEmpty, let format = playbackFormat else { return }
        let frames = data.count / MemoryLayout<Int16>.size
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        data.withUnsafeBytes { raw in
            let src = raw.bindMemory(to: Int16.self)
            guard let dst = buffer.floatChannelData?[0] else { return }
            for i in 0..<frames {
                dst[i] = Float(src[i]) / Float(Int16.max)
            }
        }
        if !player.isPlaying { player.play() }
        player.scheduleBuffer(buffer, completionHandler: nil)
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        running = false
        playbackFormat = nil
        onCaptured = nil
    }

    static func seal(_ pcm: Data, key: SymmetricKey) -> Data? {
        try? AESBox.seal(pcm, key: key)
    }

    static func open(_ blob: Data, key: SymmetricKey) -> Data? {
        try? AESBox.open(blob, key: key)
    }
}
