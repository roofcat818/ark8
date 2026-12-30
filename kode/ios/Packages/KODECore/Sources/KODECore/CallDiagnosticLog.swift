import Foundation

/// On-device ring buffer for call and screen-share timing. Nothing here is uploaded.
public final class CallDiagnosticLog: @unchecked Sendable {
    public static let shared = CallDiagnosticLog()
    public static let capacity = 200

    public struct Entry: Equatable, Sendable {
        public var at: Date
        public var event: String
        public var detail: String

        public init(at: Date, event: String, detail: String) {
            self.at = at
            self.event = event
            self.detail = detail
        }
    }

    private let lock = NSLock()
    private var entries: [Entry] = []
    private let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    public init() {}

    public func record(_ event: String, detail: String = "", at: Date = Date()) {
        let cleanEvent = Self.sanitize(event)
        let cleanDetail = Self.sanitize(detail)
        guard !cleanEvent.isEmpty else { return }
        lock.lock()
        entries.append(Entry(at: at, event: cleanEvent, detail: cleanDetail))
        if entries.count > Self.capacity {
            entries.removeFirst(entries.count - Self.capacity)
        }
        lock.unlock()
    }

    public func snapshot() -> [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    public func copyText() -> String {
        snapshot().map { entry in
            let stamp = formatter.string(from: entry.at)
            if entry.detail.isEmpty {
                return "\(stamp) \(entry.event)"
            }
            return "\(stamp) \(entry.event) \(entry.detail)"
        }.joined(separator: "\n")
    }

    public func clear() {
        lock.lock()
        entries.removeAll(keepingCapacity: true)
        lock.unlock()
    }

    /// Drops names, keys, room tokens, and other identifiers before they can be copied.
    public static func sanitize(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        let patterns = [
            #"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"#,
            #"[0-9a-fA-F]{16,}"#,
            #"[A-Za-z0-9+/]{24,}={0,2}"#,
            #"\b(?:room|oda|callKey|mediaKey|identity|sessionId)[=:][^\s]+"#,
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(text.startIndex..<text.endIndex, in: text)
                text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "[redacted]")
            }
        }
        if text.count > 160 {
            text = String(text.prefix(160))
        }
        return text
    }
}
