import CoreMedia
import CoreVideo
import Foundation
import ReplayKit
import SwiftUI
import UIKit
import WebRTC

/// System-wide ReplayKit broadcast frames, with in-app capture as the simulator fallback.
final class CallScreenShare: NSObject {
    var onFrame: ((RTCVideoFrame) -> Void)?
    var onStarted: (() -> Void)?
    private(set) var running = false
    private var poll: Timer?
    private var lastSequence = ""
    private var lastBroadcastAt = Date.distantPast

    func start() {
        guard !running else { return }
        running = true
        #if targetEnvironment(simulator)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self, self.running, Date().timeIntervalSince(self.lastBroadcastAt) > 1.4 else { return }
            self.startInAppCapture()
        }
        #endif
    }

    func stop() {
        poll?.invalidate()
        poll = nil
        if RPScreenRecorder.shared().isRecording {
            RPScreenRecorder.shared().stopCapture { _ in }
        }
        running = false
    }

    private func startInAppCapture() {
        let recorder = RPScreenRecorder.shared()
        guard recorder.isAvailable, !recorder.isRecording else { return }
        recorder.isMicrophoneEnabled = false
        recorder.startCapture { [weak self] sample, type, error in
            guard error == nil, type == .video else { return }
            self?.emit(sample)
        } completionHandler: { [weak self] error in
            guard error == nil else { return }
            DispatchQueue.main.async { self?.onStarted?() }
        }
    }

    private func startBroadcastPoll() {
        poll?.invalidate()
        poll = Timer.scheduledTimer(withTimeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            self?.readBroadcastFrame()
        }
    }

    private func readBroadcastFrame() {
        guard let dir = ScreenShareIPC.containerURL() else { return }
        let active = (try? String(contentsOf: dir.appendingPathComponent("kode-screen.active"), encoding: .utf8)) == "1"
        guard active else { return }
        let seq = (try? String(contentsOf: dir.appendingPathComponent("kode-screen.seq"), encoding: .utf8)) ?? ""
        guard !seq.isEmpty, seq != lastSequence else { return }
        lastSequence = seq
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("kode-screen.jpg")),
              let image = UIImage(data: data),
              let pixel = Self.pixelBuffer(from: image) else { return }
        lastBroadcastAt = Date()
        let buffer = RTCCVPixelBuffer(pixelBuffer: pixel)
        let frame = RTCVideoFrame(buffer: buffer, rotation: ._0, timeStampNs: Int64(Date().timeIntervalSince1970 * 1_000_000_000))
        onFrame?(frame)
    }

    private func emit(_ sample: CMSampleBuffer) {
        guard Date().timeIntervalSince(lastBroadcastAt) > 1.2 else { return }
        guard let pixel = CMSampleBufferGetImageBuffer(sample) else { return }
        let buffer = RTCCVPixelBuffer(pixelBuffer: pixel)
        let timeStamp = Int64(CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)) * 1_000_000_000)
        let frame = RTCVideoFrame(buffer: buffer, rotation: ._0, timeStampNs: timeStamp)
        onFrame?(frame)
    }

    private static func pixelBuffer(from image: UIImage) -> CVPixelBuffer? {
        guard let cg = image.cgImage else { return nil }
        let width = cg.width
        let height = cg.height
        var buffer: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}

struct BroadcastPickerButton: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        picker.preferredExtension = KODEIdentifiers.broadcastBundleID
        picker.showsMicrophoneButton = false
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
