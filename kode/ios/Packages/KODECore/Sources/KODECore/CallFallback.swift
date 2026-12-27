import Foundation

public enum CallTransportPhase: String, Equatable, Sendable {
    case idle
    case connecting
    case p2p
    case fallback
    case ended
}

/// ICE timeout / failure falls back to the existing relay audio+JPEG path.
public struct CallFallbackMachine: Equatable, Sendable {
    public var phase: CallTransportPhase
    public var iceTimeoutMs: Int
    public var startedAtMs: Int64?

    public init(phase: CallTransportPhase = .idle, iceTimeoutMs: Int = CallSignaling.iceTimeoutMs, startedAtMs: Int64? = nil) {
        self.phase = phase
        self.iceTimeoutMs = iceTimeoutMs
        self.startedAtMs = startedAtMs
    }

    public mutating func start(nowMs: Int64) {
        phase = .connecting
        startedAtMs = nowMs
    }

    public mutating func iceConnected() {
        guard phase == .connecting || phase == .p2p else { return }
        phase = .p2p
    }

    public mutating func iceFailed() {
        guard phase == .connecting || phase == .p2p else { return }
        phase = .fallback
    }

    public mutating func peerRequestedFallback() {
        guard phase == .connecting || phase == .p2p else { return }
        phase = .fallback
    }

    @discardableResult
    public mutating func tick(nowMs: Int64) -> Bool {
        guard phase == .connecting, let startedAtMs else { return false }
        if nowMs - startedAtMs >= Int64(iceTimeoutMs) {
            phase = .fallback
            return true
        }
        return false
    }

    public mutating func hangup() {
        phase = .ended
        startedAtMs = nil
    }

    public var usesRelayMedia: Bool { phase == .fallback }

    public var usesPeerMedia: Bool { phase == .p2p || phase == .connecting }

    public var statusTR: String {
        switch phase {
        case .idle, .ended:
            return ""
        case .connecting:
            return "Doğrudan bağlantı kuruluyor"
        case .p2p:
            return "Doğrudan bağlantı"
        case .fallback:
            return "Relay üzerinden"
        }
    }
}
