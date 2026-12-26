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

    func start(preferSpeaker: Bool = false) throws {
        guard !running else { return }
        try KODEAudioSession.activate(mode: .voiceChat, preferSpeaker: preferSpeaker)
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
        let sourceRate = hardware.sampleRate
        let converter = AVAudioConverter(from: hardware, to: mono)
        input.installTap(onBus: 0, bufferSize: 1024, format: hardware) { [weak self] buffer, _ in
            guard let self, !self.muted else { return }
            let samples: [Float]
            if let converter, hardware.sampleRate != mono.sampleRate || hardware.channelCount != 1 {
                let ratio = mono.sampleRate / hardware.sampleRate
                let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
                guard let converted = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: capacity) else { return }
                var error: NSError?
                var consumed = false
                converter.convert(to: converted, error: &error) { _, status in
                    if consumed {
                        status.pointee = .noDataNow
                        return nil
                    }
                    consumed = true
                    status.pointee = .haveData
                    return buffer
                }
                guard error == nil, let channel = converted.floatChannelData?[0] else { return }
                samples = Array(UnsafeBufferPointer(start: channel, count: Int(converted.frameLength)))
                let data = CallPCM.encode16k(samples: samples, sourceRate: mono.sampleRate)
                if !data.isEmpty { self.onCaptured?(data) }
                return
            }
            guard let channel = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            guard count > 0 else { return }
            samples = Array(UnsafeBufferPointer(start: channel, count: count))
            let data = CallPCM.encode16k(samples: samples, sourceRate: sourceRate)
            if !data.isEmpty { self.onCaptured?(data) }
        }
        engine.prepare()
        try engine.start()
        player.play()
        running = true
    }

    func play(_ data: Data) {
        guard running, !data.isEmpty, let format = playbackFormat else { return }
        let floats = CallPCM.decode16k(data, targetRate: CallPCM.sampleRate)
        let frames = floats.count
        guard frames > 0,
              let sourceFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: CallPCM.sampleRate, channels: 1, interleaved: false),
              let source = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: AVAudioFrameCount(frames)) else { return }
        source.frameLength = AVAudioFrameCount(frames)
        floats.withUnsafeBufferPointer { src in
            guard let dst = source.floatChannelData?[0], let base = src.baseAddress else { return }
            dst.update(from: base, count: frames)
        }
        let rendered: AVAudioPCMBuffer
        if abs(format.sampleRate - CallPCM.sampleRate) < 0.5 {
            rendered = source
        } else if let converter = AVAudioConverter(from: sourceFormat, to: format) {
            let ratio = format.sampleRate / CallPCM.sampleRate
            let capacity = AVAudioFrameCount(Double(frames) * ratio) + 32
            guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
            var error: NSError?
            var consumed = false
            converter.convert(to: converted, error: &error) { _, status in
                if consumed {
                    status.pointee = .noDataNow
                    return nil
                }
                consumed = true
                status.pointee = .haveData
                return source
            }
            guard error == nil else { return }
            rendered = converted
        } else {
            return
        }
        if !player.isPlaying { player.play() }
        player.scheduleBuffer(rendered, completionHandler: nil)
    }

    func applyRoute(speaker: Bool, bluetooth: Bool) {
        try? KODEAudioSession.activate(mode: .voiceChat, preferSpeaker: speaker && !bluetooth)
        if bluetooth {
            try? AVAudioSession.sharedInstance().overrideOutputAudioPort(.none)
        }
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
