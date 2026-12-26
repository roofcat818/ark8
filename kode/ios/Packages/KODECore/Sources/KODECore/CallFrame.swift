import Foundation
import Crypto

/// Per-call binary frame: 4-byte big-endian sequence + AES-GCM sealed 16 kHz PCM.
public enum CallFrame {
    public static func deriveKey(secret: Data, room: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: secret),
            salt: Data(room.utf8),
            info: Data("kode-call-ws".utf8),
            outputByteCount: 32
        )
    }

    public static func sharedKey(_ callKey: Data) -> SymmetricKey {
        SymmetricKey(data: callKey)
    }

    public static func roomID(callID: String) -> String {
        SHA256.hash(data: Data(callID.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public static func freshCallKey() -> Data {
        var rng = SystemRandomNumberGenerator()
        return Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &rng) })
    }

    public static func seal(pcm: Data, sequence: UInt32, key: SymmetricKey) -> Data? {
        var header = Data(count: 4)
        header[0] = UInt8((sequence >> 24) & 0xff)
        header[1] = UInt8((sequence >> 16) & 0xff)
        header[2] = UInt8((sequence >> 8) & 0xff)
        header[3] = UInt8(sequence & 0xff)
        guard let box = try? AES.GCM.seal(pcm, using: key, authenticating: header),
              let combined = box.combined else { return nil }
        return header + combined
    }

    public static func open(_ frame: Data, key: SymmetricKey) -> (sequence: UInt32, pcm: Data)? {
        guard frame.count > 4 else { return nil }
        let header = Data(frame.prefix(4))
        let sequence = header.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let combined = Data(frame.dropFirst(4))
        guard let box = try? AES.GCM.SealedBox(combined: combined),
              let pcm = try? AES.GCM.open(box, using: key, authenticating: header) else { return nil }
        return (sequence, pcm)
    }

    public static func roomToken() -> String {
        var rng = SystemRandomNumberGenerator()
        let bytes = (0..<24).map { _ in UInt8.random(in: .min ... .max, using: &rng) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
