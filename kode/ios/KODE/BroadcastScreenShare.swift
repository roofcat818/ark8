import CoreMedia
import CoreVideo
import Darwin
import Foundation
import ReplayKit
import UIKit
import WebRTC
import KODECore

/// Receives system-wide broadcast frames from the upload extension and feeds WebRTC.
final class BroadcastScreenShareReceiver {
    var onFrame: ((RTCVideoFrame) -> Void)?
    var onStarted: (() -> Void)?
    var onStopped: (() -> Void)?
    private(set) var running = false
    private var mapped: UnsafeMutableRawPointer?
    private var mappedSize = 0
    private var fd: Int32 = -1
    private var lastSeq: UInt32 = 0
    private var poll: DispatchSourceTimer?
    private var observing = false
    private let frameQueue = DispatchQueue(label: "kode.screenshare.frames")
    private var stoppingNotified = false
    private var startedNotified = false

    func prepare() {
        frameQueue.sync {
            ScreenShareIPC.defaults()?.set(false, forKey: ScreenShareIPC.defaultsStopKey)
            ScreenShareIPC.defaults()?.set(false, forKey: ScreenShareIPC.defaultsActiveKey)
            ScreenShareIPC.beatHeartbeat()
            openMap()
            startObserving()
            startPoll()
            stoppingNotified = false
            startedNotified = false
            running = true
        }
    }

    func stop(requestExtensionStop: Bool) {
        if requestExtensionStop {
            ScreenShareIPC.defaults()?.set(true, forKey: ScreenShareIPC.defaultsStopKey)
            CFNotificationCenterPostNotification(
                CFNotificationCenterGetDarwinNotifyCenter(),
                CFNotificationName(ScreenShareIPC.darwinStop),
                nil,
                nil,
                true
            )
        }
        frameQueue.sync {
            running = false
            poll?.cancel()
            poll = nil
            stopObserving()
            closeMap()
        }
        ScreenShareIPC.defaults()?.set(false, forKey: ScreenShareIPC.defaultsActiveKey)
        ScreenShareIPC.clearHeartbeat()
    }

    private func startPoll() {
        poll?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: frameQueue)
        timer.schedule(deadline: .now(), repeating: 1.0 / Double(ScreenShareIPC.targetFPS))
        timer.setEventHandler { [weak self] in self?.pull() }
        timer.resume()
        poll = timer
    }

    private func pull() {
        guard running, let mapped else { return }
        let header = ScreenShareFrameHeader.read(from: mapped)
        guard header.magic == ScreenShareIPC.magic else { return }
        if header.flags & ScreenShareIPC.flagStopped != 0 {
            guard !stoppingNotified else { return }
            stoppingNotified = true
            CallDiagnosticLog.shared.record("broadcast-stopped", detail: "by=extension path=flagStopped")
            DispatchQueue.main.async { [weak self] in
                self?.onStopped?()
            }
            return
        }
        guard header.seq != lastSeq, header.seq % 2 == 0 else { return }
        guard header.format == ScreenShareIPC.pixelFormatNV12 else { return }
        let width = Int(header.width)
        let height = Int(header.height)
        guard width >= 2, height >= 2, width % 2 == 0, height % 2 == 0 else { return }
        guard width <= ScreenShareIPC.maxLongEdge, height <= ScreenShareIPC.maxLongEdge else { return }
        guard header.payloadLen > 0, header.payloadLen <= ScreenShareIPC.maxPayloadBytes else { return }
        let expected = width * height * 3 / 2
        guard Int(header.payloadLen) >= expected, expected <= ScreenShareIPC.maxPayloadBytes else { return }
        guard let pixel = Self.pixelBuffer(
            fromNV12: mapped.advanced(by: ScreenShareIPC.headerSize),
            width: width,
            height: height,
            length: Int(header.payloadLen)
        ) else { return }
        let verify = ScreenShareFrameHeader.read(from: mapped)
        guard verify.seq == header.seq, verify.seq % 2 == 0 else { return }
        lastSeq = header.seq
        let stamp = header.timestampNs > UInt64(Int64.max) ? Int64(Date().timeIntervalSince1970 * 1_000_000_000) : Int64(header.timestampNs)
        let buffer = RTCCVPixelBuffer(pixelBuffer: pixel)
        let frame = RTCVideoFrame(buffer: buffer, rotation: ._0, timeStampNs: stamp)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.running else { return }
            if !self.startedNotified {
                self.startedNotified = true
                CallDiagnosticLog.shared.record("broadcast-first-frame", detail: "path=receiver")
                self.onStarted?()
            }
            self.onFrame?(frame)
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
        if let mapped, mappedSize > 0 { munmap(mapped, mappedSize) }
        mapped = nil
        mappedSize = 0
        if fd >= 0 { close(fd) }
        fd = -1
        lastSeq = 0
    }

    private func startObserving() {
        guard !observing else { return }
        observing = true
        let callback: CFNotificationCallback = { _, observer, _, _, _ in
            guard let observer else { return }
            let receiver = Unmanaged<BroadcastScreenShareReceiver>.fromOpaque(observer).takeUnretainedValue()
            receiver.frameQueue.async { receiver.pull() }
        }
        let opaque = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), opaque, callback, ScreenShareIPC.darwinFrame, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), opaque, callback, ScreenShareIPC.darwinState, nil, .deliverImmediately)
    }

    private func stopObserving() {
        guard observing else { return }
        observing = false
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }

    private static func pixelBuffer(fromNV12 source: UnsafeRawPointer, width: Int, height: Int, length: Int) -> CVPixelBuffer? {
        let expected = width * height * 3 / 2
        guard length >= expected else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary,
            &buffer
        )
        guard let buffer else { return nil }
        guard CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard CVPixelBufferGetPlaneCount(buffer) >= 2,
              let yBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 0),
              let uvBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) else { return nil }
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        guard yStride >= width, uvStride >= width else { return nil }
        var offset = 0
        for row in 0..<height {
            memcpy(yBase.advanced(by: row * yStride), source.advanced(by: offset), width)
            offset += width
        }
        for row in 0..<(height / 2) {
            memcpy(uvBase.advanced(by: row * uvStride), source.advanced(by: offset), width)
            offset += width
        }
        return buffer
    }
}

enum BroadcastPicker {
    static func present(from view: UIView?) {
        let work = {
            let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
            picker.preferredExtension = ScreenShareIPC.broadcastExtensionID
            picker.showsMicrophoneButton = false
            picker.isHidden = true
            let host = view ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow)
            guard let host else { return }
            host.addSubview(picker)
            if let button = picker.subviews.compactMap({ $0 as? UIButton }).first {
                button.sendActions(for: .touchUpInside)
            }
            CallDiagnosticLog.shared.record("broadcast-picker-shown", detail: "path=picker")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                picker.removeFromSuperview()
            }
        }
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}

enum ScreenShareCallLogic {
    static func isOneToOne(_ contactID: String) -> Bool {
        !contactID.hasPrefix("g:") && !contactID.hasPrefix("a:")
    }

    static func showsViewer(localOn: Bool, remoteOn: Bool, contactID: String) -> Bool {
        _ = localOn
        return isOneToOne(contactID) && remoteOn
    }
}
