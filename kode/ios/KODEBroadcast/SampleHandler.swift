import CoreMedia
import CoreVideo
import Darwin
import Foundation
import ImageIO
import ReplayKit
import UniformTypeIdentifiers
import VideoToolbox

final class SampleHandler: RPBroadcastSampleHandler {
    private var mapped: UnsafeMutableRawPointer?
    private var mappedSize = 0
    private var fd: Int32 = -1
    private var seq: UInt32 = 0
    private var lastEmit = Date.distantPast
    private let minInterval = 1.0 / Double(ScreenShareIPC.targetFPS)
    private var stopped = false
    private var stopRequested = false
    private var transferSession: VTPixelTransferSession?

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        stopped = false
        stopRequested = false
        ScreenShareIPC.defaults()?.set(false, forKey: ScreenShareIPC.defaultsStopKey)
        ScreenShareIPC.defaults()?.set(true, forKey: ScreenShareIPC.defaultsActiveKey)
        openMap()
        prepareTransferSession()
        writeFlags(ScreenShareIPC.flagRunning, jpeg: nil, width: 0, height: 0, timestampNs: 0)
        post(ScreenShareIPC.darwinState)
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            observer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                Unmanaged<SampleHandler>.fromOpaque(observer).takeUnretainedValue().stopRequested = true
            },
            ScreenShareIPC.darwinStop,
            nil,
            .deliverImmediately
        )
    }

    override func broadcastPaused() {}

    override func broadcastResumed() {}

    override func broadcastFinished() {
        stopped = true
        CFNotificationCenterRemoveEveryObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque()
        )
        writeFlags(ScreenShareIPC.flagStopped, jpeg: nil, width: 0, height: 0, timestampNs: 0)
        ScreenShareIPC.defaults()?.set(false, forKey: ScreenShareIPC.defaultsActiveKey)
        post(ScreenShareIPC.darwinState)
        if let transferSession {
            VTPixelTransferSessionInvalidate(transferSession)
            self.transferSession = nil
        }
        closeMap()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard !stopped, sampleBufferType == .video else { return }
        if ScreenShareIPC.defaults()?.bool(forKey: ScreenShareIPC.defaultsStopKey) == true || stopRequested {
            finishBroadcastWithError(NSError(domain: "KODEBroadcast", code: 1, userInfo: [NSLocalizedDescriptionKey: "stopped"]))
            return
        }
        let now = Date()
        guard now.timeIntervalSince(lastEmit) >= minInterval else { return }
        guard let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let srcW = CVPixelBufferGetWidth(pixel)
        let srcH = CVPixelBufferGetHeight(pixel)
        let (dstW, dstH) = ScreenShareIPC.scaledSize(width: srcW, height: srcH)
        guard let jpeg = jpegData(from: pixel, width: dstW, height: dstH) else { return }
        lastEmit = now
        let ts = Int64(CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer)) * 1_000_000_000)
        writeFlags(ScreenShareIPC.flagRunning, jpeg: jpeg, width: dstW, height: dstH, timestampNs: UInt64(max(0, ts)))
        post(ScreenShareIPC.darwinFrame)
    }

    private func prepareTransferSession() {
        if let transferSession {
            VTPixelTransferSessionInvalidate(transferSession)
            self.transferSession = nil
        }
        var session: VTPixelTransferSession?
        if VTPixelTransferSessionCreate(allocator: kCFAllocatorDefault, pixelTransferSessionOut: &session) == noErr,
           let session {
            VTSessionSetProperty(session, key: kVTPixelTransferPropertyKey_RealTime, value: kCFBooleanTrue)
            transferSession = session
        }
    }

    private func openMap() {
        closeMap()
        guard let url = ScreenShareIPC.frameFileURL() else { return }
        let path = url.path
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: Data(count: ScreenShareIPC.fileSize))
        }
        fd = open(path, O_RDWR)
        guard fd >= 0 else { return }
        guard ftruncate(fd, off_t(ScreenShareIPC.fileSize)) == 0 else {
            close(fd)
            fd = -1
            return
        }
        mappedSize = ScreenShareIPC.fileSize
        let ptr = mmap(nil, mappedSize, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0)
        mapped = (ptr == MAP_FAILED) ? nil : ptr
    }

    private func closeMap() {
        if let mapped, mappedSize > 0 {
            munmap(mapped, mappedSize)
        }
        mapped = nil
        mappedSize = 0
        if fd >= 0 { close(fd) }
        fd = -1
    }

    private func writeFlags(_ flags: UInt32, jpeg: Data?, width: Int, height: Int, timestampNs: UInt64) {
        guard let mapped else { return }
        seq &+= 1
        let payload = jpeg ?? Data()
        let len = min(payload.count, ScreenShareIPC.maxJPEGBytes)
        if len > 0 {
            payload.copyBytes(to: mapped.advanced(by: ScreenShareIPC.headerSize).assumingMemoryBound(to: UInt8.self), count: len)
        }
        let header = ScreenShareFrameHeader(
            magic: ScreenShareIPC.magic,
            seq: seq,
            width: UInt32(width),
            height: UInt32(height),
            jpegLen: UInt32(len),
            flags: flags,
            timestampNs: timestampNs
        )
        header.write(to: mapped)
    }

    private func jpegData(from pixel: CVPixelBuffer, width: Int, height: Int) -> Data? {
        var scaled: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &scaled)
        guard let scaled else { return nil }
        if transferSession == nil {
            prepareTransferSession()
        }
        if let session = transferSession {
            VTPixelTransferSessionTransferImage(session, from: pixel, to: scaled)
        }
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(scaled, options: nil, imageOut: &image)
        guard let image else { return nil }
        if let primary = encodeJPEG(image, quality: ScreenShareIPC.jpegQuality),
           primary.count <= ScreenShareIPC.maxJPEGBytes {
            return primary
        }
        if let fallback = encodeJPEG(image, quality: ScreenShareIPC.jpegFallbackQuality),
           fallback.count <= ScreenShareIPC.maxJPEGBytes {
            return fallback
        }
        return nil
    }

    private func encodeJPEG(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    private func post(_ name: CFString) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name), nil, nil, true)
    }
}
