import Foundation

public enum CallSessionRole: String, Equatable, Sendable {
    case caller
    case callee
}

public enum CallSessionPhase: String, Equatable, Sendable {
    case idle
    case ringing
    case connecting
    case connected
    case ended
}

public enum CallSignalDecision: Equatable, Sendable {
    case drop
    case buffered
    case apply(CallSignalMessage)
}

/// Coordinates offer/answer/ICE ordering, duplicate delivery, and P2P vs relay fallback.
public struct CallSessionMachine: Equatable, Sendable {
    public var role: CallSessionRole
    public var callId: String
    public var phase: CallSessionPhase
    public var transport: CallFallbackMachine
    public var localReady: Bool
    public var remoteDescriptionSet: Bool
    public var seenSeq: Set<UInt32>
    public var pending: [CallSignalMessage]
    public var lastLocalSDP: CallSignalMessage?
    public init(
        role: CallSessionRole = .caller,
        callId: String = "",
        phase: CallSessionPhase = .idle,
        transport: CallFallbackMachine = CallFallbackMachine(),
        localReady: Bool = false,
        remoteDescriptionSet: Bool = false,
        seenSeq: Set<UInt32> = [],
        pending: [CallSignalMessage] = [],
        lastLocalSDP: CallSignalMessage? = nil
    ) {
        self.role = role
        self.callId = callId
        self.phase = phase
        self.transport = transport
        self.localReady = localReady
        self.remoteDescriptionSet = remoteDescriptionSet
        self.seenSeq = seenSeq
        self.pending = pending
        self.lastLocalSDP = lastLocalSDP
    }

    public mutating func begin(role: CallSessionRole, callId: String, nowMs: Int64) {
        self.role = role
        self.callId = callId
        phase = role == .caller ? .ringing : .connecting
        transport = CallFallbackMachine()
        transport.start(nowMs: nowMs)
        localReady = false
        remoteDescriptionSet = false
        seenSeq = []
        pending = []
        lastLocalSDP = nil
    }

    public mutating func markAnsweredByCaller() {
        guard role == .caller, phase == .ringing else { return }
        phase = .connecting
    }

    public mutating func markLocalReady() -> [CallSignalMessage] {
        localReady = true
        return flushReady()
    }

    public mutating func markRemoteDescriptionSet() -> [CallSignalMessage] {
        remoteDescriptionSet = true
        return flushReady()
    }

    public mutating func rememberLocalSDP(_ message: CallSignalMessage) {
        lastLocalSDP = message
    }

    public var shouldRetransmitSDP: Bool {
        guard phase == .connecting || phase == .ringing else { return false }
        guard transport.phase == .connecting else { return false }
        return lastLocalSDP != nil
    }

    public mutating func ingest(_ message: CallSignalMessage) -> CallSignalDecision {
        guard phase != .ended, phase != .idle else { return .drop }
        guard message.callId == callId else { return .drop }
        if seenSeq.contains(message.seq) { return .drop }
        if pending.contains(where: { $0.seq == message.seq && $0.type == message.type }) { return .buffered }

        switch message.type {
        case "offer", "renegotiate", "answer", "renegotiate-answer":
            if !localReady {
                pending.append(message)
                return .buffered
            }
            seenSeq.insert(message.seq)
            return .apply(message)
        case "ice":
            if !localReady || !remoteDescriptionSet {
                pending.append(message)
                return .buffered
            }
            seenSeq.insert(message.seq)
            return .apply(message)
        case "camera", "screen", "fallback", "hangup":
            if !localReady && message.type != "hangup" {
                pending.append(message)
                return .buffered
            }
            seenSeq.insert(message.seq)
            return .apply(message)
        default:
            return .drop
        }
    }

    public mutating func iceConnected() {
        transport.iceConnected()
        if transport.phase == .p2p {
            phase = .connected
        }
    }

    public mutating func iceFailed() {
        transport.iceFailed()
        if transport.phase == .fallback {
            phase = .connected
        }
    }

    public mutating func peerRequestedFallback() {
        transport.peerRequestedFallback()
        if transport.phase == .fallback {
            phase = .connected
        }
    }

    @discardableResult
    public mutating func tick(nowMs: Int64) -> Bool {
        let fellBack = transport.tick(nowMs: nowMs)
        if fellBack {
            phase = .connected
        }
        return fellBack
    }

    public mutating func hangup() {
        phase = .ended
        transport.hangup()
        pending.removeAll()
        lastLocalSDP = nil
        localReady = false
        remoteDescriptionSet = false
    }

    public var usesRelayMedia: Bool { transport.usesRelayMedia }

    public var statusTR: String {
        transport.statusTR
    }

    public var callerDidConnect: Bool {
        role == .caller && phase == .connected
    }

    private mutating func flushReady() -> [CallSignalMessage] {
        guard localReady else { return [] }
        var ready: [CallSignalMessage] = []
        var held: [CallSignalMessage] = []
        let snapshot = pending
        pending.removeAll()
        for message in snapshot {
            if seenSeq.contains(message.seq) { continue }
            switch message.type {
            case "offer", "renegotiate", "answer", "renegotiate-answer", "camera", "fallback", "hangup":
                seenSeq.insert(message.seq)
                ready.append(message)
            case "ice":
                if remoteDescriptionSet {
                    seenSeq.insert(message.seq)
                    ready.append(message)
                } else {
                    held.append(message)
                }
            default:
                break
            }
        }
        pending = held
        return ready
    }
}

public enum CallSignalDelivery {
    /// HTTP POST queues the blob even when the peer WebSocket is down; WS is only a fast path.
    public static let alwaysQueueOverHTTPS = true
    public static let pollEvenWhenSocketLive = true
    public static let retransmitIntervalMs = 800
    public static let mailboxRetryDelaysMs = [400, 1_200, 2_400]
}
