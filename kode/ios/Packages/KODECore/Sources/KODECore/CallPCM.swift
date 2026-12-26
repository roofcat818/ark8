import Foundation

public enum CallPCM {
    public static let sampleRate: Double = 16_000

    /// Resample mono float samples to 16 kHz little-endian Int16 PCM.
    public static func encode16k(samples: [Float], sourceRate: Double) -> Data {
        guard sourceRate > 0, !samples.isEmpty else { return Data() }
        let ratio = sourceRate / sampleRate
        let outCount = max(1, Int((Double(samples.count) / ratio).rounded(.down)))
        var pcm = [Int16](repeating: 0, count: outCount)
        for i in 0..<outCount {
            let src = min(samples.count - 1, Int((Double(i) * ratio).rounded(.down)))
            let clipped = max(-1, min(1, samples[src]))
            pcm[i] = Int16(clipped * Float(Int16.max)).littleEndian
        }
        return pcm.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    /// Expand 16 kHz Int16 PCM to float samples at the playback sample rate.
    public static func decode16k(_ data: Data, targetRate: Double) -> [Float] {
        let frames = data.count / MemoryLayout<Int16>.size
        guard frames > 0, targetRate > 0 else { return [] }
        var input = [Float](repeating: 0, count: frames)
        data.withUnsafeBytes { raw in
            let src = raw.bindMemory(to: Int16.self)
            for i in 0..<frames {
                input[i] = Float(Int16(littleEndian: src[i])) / Float(Int16.max)
            }
        }
        if abs(targetRate - sampleRate) < 0.5 { return input }
        let ratio = sampleRate / targetRate
        let outCount = max(1, Int((Double(frames) / ratio).rounded(.down)))
        return (0..<outCount).map { i in
            let src = min(frames - 1, Int((Double(i) * ratio).rounded(.down)))
            return input[src]
        }
    }
}
