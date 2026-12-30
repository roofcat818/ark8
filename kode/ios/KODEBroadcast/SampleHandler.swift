import CoreMedia
import CoreVideo
import Darwin
import Foundation
import ReplayKit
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
    private var scaled: CVPixelBuffer?
    private var scaledWidth = 0
    private var scaledHeight = 0
    private var watchdog: DispatchSourceTimer?
    private var broadcastStartedAt = Date()
    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        stopped = false
        stopRequested = false
        broadcastStartedAt = Date()
        ScreenShareIPC.defaults()?.set(false, forKey: ScreenShareIPC.defaultsStopKey)
        ScreenShareIPC.defaults()?.set(true, forKey: ScreenShareIPC.defaultsActiveKey)
        openMap()
        prepareTransferSession()
        writeFrame(ScreenShareIPC.flagRunning, pixel: nil, timestampNs: 0)
        post(ScreenShareIPC.darwinState)
        startWatchdog()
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
        watchdog?.cancel()
        watchdog = nil
        CFNotificationCenterRemoveEveryObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque()
        )
        writeFrame(ScreenShareIPC.flagStopped, pixel: nil, timestampNs: 0)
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
        if shouldEndBroadcast() {
            finishBroadcastWithError(NSError(domain: "KODEBroadcast", code: 1, userInfo: [NSLocalizedDescriptionKey: "stopped"]))
            return
        }
        let now = Date()
        guard now.timeIntervalSince(lastEmit) >= minInterval else { return }
        guard let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let srcW = CVPixelBufferGetWidth(pixel)
        let srcH = CVPixelBufferGetHeight(pixel)
        let (dstW, dstH) = ScreenShareIPC.scaledSize(width: srcW, height: srcH)
        guard let frame = scaledNV12(from: pixel, width: dstW, height: dstH) else { return }
        lastEmit = now
        let ts = Int64(CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer)) * 1_000_000_000)
        writeFrame(ScreenShareIPC.flagRunning, pixel: frame, timestampNs: UInt64(max(0, ts)))
        post(ScreenShareIPC.darwinFrame)
    }

    private func scaledNV12(from pixel: CVPixelBuffer, width: Int, height: Int) -> CVPixelBuffer? {
        if scaled == nil || scaledWidth != width || scaledHeight != height {
            var created: CVPixelBuffer?
            let attrs: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
            CVPixelBufferCreate(
                kCFAllocatorDefault,
                width,
                height,
                kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                attrs as CFDictionary,
                &created
            )
            scaled = created
            scaledWidth = width
            scaledHeight = height
        }
        guard let scaled else { return nil }
        if transferSession == nil { prepareTransferSession() }
        guard let session = transferSession else { return nil }
        let status = VTPixelTransferSessionTransferImage(session, from: pixel, to: scaled)
        return status == noErr ? scaled : nil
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

    private func writeFrame(_ flags: UInt32, pixel: CVPixelBuffer?, timestampNs: UInt64) {
        guard let mapped else { return }
        var width = 0
        var height = 0
        var payloadLen = 0
        if let pixel {
            width = CVPixelBufferGetWidth(pixel)
            height = CVPixelBufferGetHeight(pixel)
            CVPixelBufferLockBaseAddress(pixel, .readOnly)
            payloadLen = copyNV12(pixel, to: mapped.advanced(by: ScreenShareIPC.headerSize))
            CVPixelBufferUnlockBaseAddress(pixel, .readOnly)
            guard payloadLen > 0, payloadLen <= ScreenShareIPC.maxPayloadBytes else { return }
        }
        // Payload is already in the slot. Mark the sequence odd until the header is complete.
        let next = (seq &+ 2) & ~1
        ScreenShareFrameHeader.beginWrite(on: mapped, nextSeq: next)
        seq = next
        let header = ScreenShareFrameHeader(
            magic: ScreenShareIPC.magic,
            seq: seq,
            width: UInt32(width),
            height: UInt32(height),
            payloadLen: UInt32(payloadLen),
            flags: flags,
            timestampNs: timestampNs,
            format: ScreenShareIPC.pixelFormatNV12
        )
        header.write(to: mapped)
    }

    private func copyNV12(_ pixel: CVPixelBuffer, to dest: UnsafeMutableRawPointer) -> Int {
        guard CVPixelBufferGetPlaneCount(pixel) >= 2,
              let yBase = CVPixelBufferGetBaseAddressOfPlane(pixel, 0),
              let uvBase = CVPixelBufferGetBaseAddressOfPlane(pixel, 1) else { return 0 }
        let width = CVPixelBufferGetWidth(pixel)
        let height = CVPixelBufferGetHeight(pixel)
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(pixel, 0)
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(pixel, 1)
        var offset = 0
        for row in 0..<height {
            memcpy(dest.advanced(by: offset), yBase.advanced(by: row * yStride), width)
            offset += width
        }
        for row in 0..<(height / 2) {
            memcpy(dest.advanced(by: offset), uvBase.advanced(by: row * uvStride), width)
            offset += width
        }
        return offset
    }

    private func post(_ name: CFString) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name), nil, nil, true)
    }

    private func startWatchdog() {
        watchdog?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 2, repeating: 2)
        timer.setEventHandler { [weak self] in
            guard let self, !self.stopped else { return }
            if self.shouldEndBroadcast() {
                self.finishBroadcastWithError(NSError(domain: "KODEBroadcast", code: 2, userInfo: [NSLocalizedDescriptionKey: "host ended"]))
            }
        }
        timer.resume()
        watchdog = timer
    }

    /// Ends the broadcast when the host asked to stop, or when the host heartbeat died.
    /// A healthy share keeps beating while the app is backgrounded because the call holds the audio session.
    private func shouldEndBroadcast() -> Bool {
        if stopRequested { return true }
        if ScreenShareIPC.defaults()?.bool(forKey: ScreenShareIPC.defaultsStopKey) == true { return true }
        let age = ScreenShareIPC.heartbeatAge()
        if age == nil {
            return Date().timeIntervalSince(broadcastStartedAt) > ScreenShareIPC.heartbeatStartupGrace
        }
        return (age ?? 0) > ScreenShareIPC.heartbeatStaleAfter
    }
}
