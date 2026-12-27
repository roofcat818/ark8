import Foundation
import Crypto

/// End-to-end encrypted WebRTC signaling. The relay only ever sees sealed blobs.
public struct CallSignalMessage: Codable, Equatable, Sendable {
    public var v: Int
    public var callId: String
    public var type: String
    public var sdp: String?
    public var sdpType: String?
    public var candidate: String?
    public var sdpMid: String?
    public var sdpMLineIndex: Int32?
    public var fingerprint: String?
    public var cameraOn: Bool?
    public var seq: UInt32
    public var sig: String?

    public init(
        v: Int = 1,
        callId: String,
        type: String,
        sdp: String? = nil,
        sdpType: String? = nil,
        candidate: String? = nil,
        sdpMid: String? = nil,
        sdpMLineIndex: Int32? = nil,
        fingerprint: String? = nil,
        cameraOn: Bool? = nil,
        seq: UInt32,
        sig: String? = nil
    ) {
        self.v = v
        self.callId = callId
        self.type = type
        self.sdp = sdp
        self.sdpType = sdpType
        self.candidate = candidate
        self.sdpMid = sdpMid
        self.sdpMLineIndex = sdpMLineIndex
        self.fingerprint = fingerprint
        self.cameraOn = cameraOn
        self.seq = seq
        self.sig = sig
    }
}

public enum CallSignaling {
    public static let stunServers = [
        "stun:stun.l.google.com:19302",
        "stun:stun1.l.google.com:19302",
        "stun:stun.cloudflare.com:3478",
    ]
    public static let iceTimeoutMs = 7_000
    public static let allowedTypes: Set<String> = [
        "offer", "answer", "ice", "renegotiate", "renegotiate-answer", "camera", "screen", "fallback", "hangup",
    ]

    public static func extractFingerprint(from sdp: String) -> String? {
        for rawLine in sdp.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.lowercased().hasPrefix("a=fingerprint:") else { continue }
            let rest = line.dropFirst("a=fingerprint:".count).trimmingCharacters(in: .whitespaces)
            let parts = rest.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2 else { continue }
            let algo = parts[0].lowercased()
            guard algo == "sha-256" || algo == "sha256" else { continue }
            let normalized = normalizeFingerprint(String(parts[1]))
            if normalized.count == 64 { return normalized }
        }
        return nil
    }

    public static func normalizeFingerprint(_ raw: String) -> String {
        raw.lowercased().filter(\.isHexDigit)
    }

    public static func fingerprintMatchesSDP(_ message: CallSignalMessage) -> Bool {
        guard let sdp = message.sdp, !sdp.isEmpty else { return true }
        guard let expected = message.fingerprint.map(normalizeFingerprint), expected.count == 64 else { return false }
        return extractFingerprint(from: sdp) == expected
    }

    public static func signingBytes(for message: CallSignalMessage) -> Data {
        let fingerprint = message.fingerprint.map(normalizeFingerprint) ?? "-"
        let sdp = message.sdp ?? "-"
        let candidate = message.candidate ?? "-"
        let mid = message.sdpMid ?? "-"
        let mline = message.sdpMLineIndex.map(String.init) ?? "-"
        let camera: String
        if let on = message.cameraOn {
            camera = on ? "1" : "0"
        } else {
            camera = "-"
        }
        let canonical = [
            "kode-webrtc-v1",
            message.callId,
            message.type,
            String(message.seq),
            fingerprint,
            message.sdpType ?? "-",
            sdp,
            candidate,
            mid,
            mline,
            camera,
        ].joined(separator: "\n")
        return Data(canonical.utf8)
    }

    public static func sign(_ message: CallSignalMessage, privateKey: Curve25519.Signing.PrivateKey) throws -> CallSignalMessage {
        var signed = message
        signed.sig = nil
        let signature = try privateKey.signature(for: signingBytes(for: signed))
        signed.sig = signature.base64EncodedString()
        return signed
    }

    public static func verify(_ message: CallSignalMessage, publicKey: Data) -> Bool {
        guard allowedTypes.contains(message.type), message.v == 1, !message.callId.isEmpty else { return false }
        guard fingerprintMatchesSDP(message) else { return false }
        guard let sigB64 = message.sig, let signature = Data(base64Encoded: sigB64) else { return false }
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey) else { return false }
        var unsigned = message
        unsigned.sig = nil
        return key.isValidSignature(signature, for: signingBytes(for: unsigned))
    }

    public static func encode(_ message: CallSignalMessage) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(message)
    }

    public static func decode(_ data: Data) throws -> CallSignalMessage {
        try JSONDecoder().decode(CallSignalMessage.self, from: data)
    }

    public static func seal(_ message: CallSignalMessage, key: SymmetricKey, sequence: UInt32) throws -> Data {
        let payload = try encode(message)
        guard let frame = CallFrame.seal(pcm: payload, sequence: sequence, key: key) else {
            throw CallSignalingError.sealFailed
        }
        return frame
    }

    public static func open(_ blob: Data, key: SymmetricKey) -> CallSignalMessage? {
        guard let opened = CallFrame.open(blob, key: key) else { return nil }
        return try? decode(opened.pcm)
    }
}

public enum CallSignalingError: Error {
    case sealFailed
}
