import Foundation
import Crypto

public enum PacketBucket: Int, CaseIterable, Sendable {
    case kb4 = 4096
    case kb16 = 16384
    case kb64 = 65536
    case kb512 = 524288
    case mb1 = 1048576
    case mb2 = 2097152
    case mb4 = 4194304

    public static func fitting(_ payloadSize: Int) -> PacketBucket? {
        // 4 byte length prefix + payload must fit.
        let needed = payloadSize + 4
        return PacketBucket.allCases.first { $0.rawValue >= needed }
    }
}

public enum PacketPadding {
    /// Layout: UInt32 big-endian payload length || payload || CSPRNG pad, total = bucket size.
    public static func pad(_ payload: Data, bucket: PacketBucket? = nil) throws -> Data {
        guard let chosen = bucket ?? PacketBucket.fitting(payload.count) else {
            throw KODECryptoError.payloadTooLarge
        }
        guard payload.count + 4 <= chosen.rawValue else {
            throw KODECryptoError.payloadTooLarge
        }
        var out = Data(count: chosen.rawValue)
        var length = UInt32(payload.count).bigEndian
        withUnsafeBytes(of: &length) { raw in
            out.replaceSubrange(0..<4, with: raw)
        }
        if !payload.isEmpty {
            out.replaceSubrange(4..<(4 + payload.count), with: payload)
        }
        let padStart = 4 + payload.count
        if padStart < chosen.rawValue {
            var rng = SystemRandomNumberGenerator()
            for i in padStart..<chosen.rawValue {
                out[i] = UInt8.random(in: 0...255, using: &rng)
            }
        }
        return out
    }

    public static func unpad(_ padded: Data) throws -> Data {
        guard PacketBucket(rawValue: padded.count) != nil else {
            throw KODECryptoError.invalidBucket
        }
        guard padded.count >= 4 else { throw KODECryptoError.invalidPadding }
        let length = padded.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let n = Int(length)
        guard n >= 0, 4 + n <= padded.count else { throw KODECryptoError.invalidPadding }
        return padded.subdata(in: 4..<(4 + n))
    }
}

public enum KODECryptoError: Error, Equatable {
    case payloadTooLarge
    case invalidBucket
    case invalidPadding
    case decryptFailed
    case invalidKey
    case ratchetDesync
    case pqNotAvailable
}
