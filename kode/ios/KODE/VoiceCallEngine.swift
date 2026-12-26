import Foundation
import AVFoundation
import CryptoKit
import KODECore

/// In-app encrypted voice path for sideloaded builds that cannot use VoIP push.
final class VoiceCallEngine {
    private let engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()
    private var running = false
    var onCaptured: ((Data) -> Void)?
    var muted = false

    func start() throws {
        guard !running else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothA2DP, .defaultToSpeaker])
        try session.setActive(true)
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self, !self.muted else { return }
            guard let channel = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            var samples = [Int16](repeating: 0, count: count)
            for i in 0..<count {
                let clipped = max(-1, min(1, channel[i]))
                samples[i] = Int16(clipped * Float(Int16.max))
            }
            let data = samples.withUnsafeBufferPointer { Data(buffer: $0) }
            self.onCaptured?(data)
        }
        try engine.start()
        player.play()
        running = true
    }

    func play(_ data: Data) {
        guard running, !data.isEmpty else { return }
        let format = engine.inputNode.inputFormat(forBus: 0)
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
        player.scheduleBuffer(buffer, completionHandler: nil)
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        running = false
        onCaptured = nil
    }

    static func seal(_ pcm: Data, key: SymmetricKey) -> Data? {
        try? AESBox.seal(pcm, key: key)
    }

    static func open(_ blob: Data, key: SymmetricKey) -> Data? {
        try? AESBox.open(blob, key: key)
    }
}
