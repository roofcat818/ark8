import Foundation

/// App-group contract between KODE and the Broadcast Upload Extension.
/// Frames stay on-device; the main app injects them into the existing WebRTC call.
enum ScreenShareIPC {
    static let appGroup = "group.app.kode.messenger.R2LHCCP78B"
    static let broadcastExtensionID = "app.kode.messenger.R2LHCCP78B.broadcast"
    static let frameFileName = "screenshare.frame"
    static let magic: UInt32 = 0x4B4F_4445
    static let headerSize = 64
    /// NV12 at the portrait cap: 900 × 1600 × 3/2.
    static let maxPayloadBytes = 900 * 1600 * 3 / 2
    static let fileSize = headerSize + maxPayloadBytes
    static let maxLongEdge = 1600
    static let maxShortEdge = 900
    static let maxWidth = maxLongEdge
    static let maxHeight = maxShortEdge
    static let targetFPS = 24
    static let screenShareMinBitrateBps = 400_000
    static let screenShareMaxBitrateBps = 3_500_000
    static let pixelFormatNV12: UInt32 = 1
    static let flagRunning: UInt32 = 1
    static let flagStopped: UInt32 = 2
    static let darwinFrame = "app.kode.messenger.screenshare.frame" as CFString
    static let darwinState = "app.kode.messenger.screenshare.state" as CFString
    static let darwinStop = "app.kode.messenger.screenshare.stop" as CFString
    static let defaultsActiveKey = "kode.screenshare.active"
    static let defaultsStopKey = "kode.screenshare.stop"
    /// Host app writes this while a share is alive, including in the background during a call.
    static let defaultsHeartbeatKey = "kode.screenshare.heartbeat"
    /// Broadcast may start before the host writes the first heartbeat.
    static let heartbeatStartupGrace: TimeInterval = 25
    /// Longer than a brief stall. A backgrounded call keeps the host alive via the audio mode, so heartbeats continue.
    static let heartbeatStaleAfter: TimeInterval = 20

    static func beatHeartbeat() {
        defaults()?.set(Date().timeIntervalSince1970, forKey: defaultsHeartbeatKey)
    }

    static func clearHeartbeat() {
        defaults()?.removeObject(forKey: defaultsHeartbeatKey)
    }

    static func heartbeatAge() -> TimeInterval? {
        guard let stamp = defaults()?.object(forKey: defaultsHeartbeatKey) as? Double, stamp > 0 else { return nil }
        return Date().timeIntervalSince1970 - stamp
    }

    static func containerURL() -> URL? {
        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            return group
        }
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let fallback = root.appendingPathComponent("kode-screenshare-fallback", isDirectory: true)
        try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
        return fallback
    }

    static func frameFileURL() -> URL? {
        containerURL()?.appendingPathComponent(frameFileName)
    }

    static func defaults() -> UserDefaults? {
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil,
           let suite = UserDefaults(suiteName: appGroup) {
            return suite
        }
        return UserDefaults.standard
    }

    /// Orientation-aware scaling so portrait iPhone screens keep crisp readable text
    /// instead of being crushed to a landscape 720px height cap.
    static func scaledSize(width: Int, height: Int) -> (Int, Int) {
        guard width > 0, height > 0 else { return (2, 2) }
        let portrait = height >= width
        let boundW = portrait ? maxShortEdge : maxLongEdge
        let boundH = portrait ? maxLongEdge : maxShortEdge
        let scale = min(1.0, min(Double(boundW) / Double(width), Double(boundH) / Double(height)))
        var w = max(2, Int((Double(width) * scale).rounded()))
        var h = max(2, Int((Double(height) * scale).rounded()))
        if w % 2 != 0 { w -= 1 }
        if h % 2 != 0 { h -= 1 }
        return (w, h)
    }
}

struct ScreenShareFrameHeader {
    var magic: UInt32
    var seq: UInt32
    var width: UInt32
    var height: UInt32
    var payloadLen: UInt32
    var flags: UInt32
    var timestampNs: UInt64
    var format: UInt32

    static func read(from ptr: UnsafeRawPointer) -> ScreenShareFrameHeader {
        ScreenShareFrameHeader(
            magic: ptr.load(fromByteOffset: 0, as: UInt32.self),
            seq: ptr.load(fromByteOffset: 4, as: UInt32.self),
            width: ptr.load(fromByteOffset: 8, as: UInt32.self),
            height: ptr.load(fromByteOffset: 12, as: UInt32.self),
            payloadLen: ptr.load(fromByteOffset: 16, as: UInt32.self),
            flags: ptr.load(fromByteOffset: 20, as: UInt32.self),
            timestampNs: ptr.load(fromByteOffset: 24, as: UInt64.self),
            format: ptr.load(fromByteOffset: 32, as: UInt32.self)
        )
    }

    func write(to ptr: UnsafeMutableRawPointer) {
        ptr.storeBytes(of: magic, toByteOffset: 0, as: UInt32.self)
        ptr.storeBytes(of: width, toByteOffset: 8, as: UInt32.self)
        ptr.storeBytes(of: height, toByteOffset: 12, as: UInt32.self)
        ptr.storeBytes(of: payloadLen, toByteOffset: 16, as: UInt32.self)
        ptr.storeBytes(of: flags, toByteOffset: 20, as: UInt32.self)
        ptr.storeBytes(of: timestampNs, toByteOffset: 24, as: UInt64.self)
        ptr.storeBytes(of: format, toByteOffset: 32, as: UInt32.self)
        OSMemoryBarrier()
        ptr.storeBytes(of: seq, toByteOffset: 4, as: UInt32.self)
    }

    /// Marks the slot as being written so a reader can drop a torn frame.
    static func beginWrite(on ptr: UnsafeMutableRawPointer, nextSeq: UInt32) {
        ptr.storeBytes(of: nextSeq | 1, toByteOffset: 4, as: UInt32.self)
        OSMemoryBarrier()
    }
}
