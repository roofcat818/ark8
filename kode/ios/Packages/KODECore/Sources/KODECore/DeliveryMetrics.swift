import Foundation

/// Optional timing instrumentation for relay send/receive. Off unless the debug flag is set.
public enum KODEDebug {
    public static var deliveryTiming = false
}

public struct DeliverySample: Equatable, Sendable {
    public var name: String
    public var milliseconds: Double
    public var detail: String

    public init(name: String, milliseconds: Double, detail: String = "") {
        self.name = name
        self.milliseconds = milliseconds
        self.detail = detail
    }
}

public enum DeliveryMetrics {
    private static let lock = NSLock()
    private static var samples: [DeliverySample] = []
    private static let limit = 200

    public static func mark(_ name: String, startedAt: Date, detail: String = "") {
        guard KODEDebug.deliveryTiming else { return }
        let ms = Date().timeIntervalSince(startedAt) * 1000
        record(DeliverySample(name: name, milliseconds: ms, detail: detail))
        NSLog("KODE delivery %@ %.1fms %@", name, ms, detail)
    }

    public static func event(_ name: String, detail: String = "") {
        guard KODEDebug.deliveryTiming else { return }
        record(DeliverySample(name: name, milliseconds: 0, detail: detail))
        NSLog("KODE delivery %@ %@", name, detail)
    }

    public static func snapshot() -> [DeliverySample] {
        lock.lock()
        defer { lock.unlock() }
        return samples
    }

    public static func reset() {
        lock.lock()
        samples.removeAll()
        lock.unlock()
    }

    private static func record(_ sample: DeliverySample) {
        lock.lock()
        samples.append(sample)
        if samples.count > limit {
            samples.removeFirst(samples.count - limit)
        }
        lock.unlock()
    }
}
