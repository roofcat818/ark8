import CoreMedia
import Foundation
import ReplayKit
import WebRTC

/// In-app ReplayKit capture. Counted as a camera slot. Broadcast Upload Extension is left for a later signed target.
final class CallScreenShare: NSObject {
    var onFrame: ((RTCVideoFrame) -> Void)?
    private(set) var running = false

    func start() {
        guard !running else { return }
        let recorder = RPScreenRecorder.shared()
        guard recorder.isAvailable else { return }
        recorder.isMicrophoneEnabled = false
        recorder.startCapture { [weak self] sample, type, error in
            guard error == nil, type == .video else { return }
            self?.emit(sample)
        } completionHandler: { [weak self] error in
            self?.running = error == nil
        }
    }

    func stop() {
        guard running || RPScreenRecorder.shared().isRecording else {
            running = false
            return
        }
        RPScreenRecorder.shared().stopCapture { [weak self] _ in
            self?.running = false
        }
        running = false
    }

    private func emit(_ sample: CMSampleBuffer) {
        guard let pixel = CMSampleBufferGetImageBuffer(sample) else { return }
        let buffer = RTCCVPixelBuffer(pixelBuffer: pixel)
        let timeStamp = Int64(CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)) * 1_000_000_000)
        let frame = RTCVideoFrame(buffer: buffer, rotation: ._0, timeStampNs: timeStamp)
        onFrame?(frame)
    }
}
