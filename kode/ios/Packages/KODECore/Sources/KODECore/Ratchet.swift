import Foundation
import Crypto

public struct RatchetState: Codable, Equatable, Sendable {
    public var rootKey: Data
    public var sendChain: Data
    public var recvChain: Data
    public var sendCount: UInt32
    public var recvCount: UInt32
    public var previousSendCount: UInt32

    public init(
        rootKey: Data,
        sendChain: Data,
        recvChain: Data,
        sendCount: UInt32 = 0,
        recvCount: UInt32 = 0,
        previousSendCount: UInt32 = 0
    ) {
        self.rootKey = rootKey
        self.sendChain = sendChain
        self.recvChain = recvChain
        self.sendCount = sendCount
        self.recvCount = recvCount
        self.previousSendCount = previousSendCount
    }
}

public struct MessageHeader: Codable, Equatable, Sendable {
    public var n: UInt32
    public var pn: UInt32

    public init(n: UInt32, pn: UInt32) {
        self.n = n
        self.pn = pn
    }
}

/// Pairwise isolated symmetric ratchet: every message gets a unique AES-GCM key.
/// Chain keys advance with HMAC so compromise of a later key cannot recover earlier ones.
public enum SymmetricRatchet {
    public static func initialize(
        root: SymmetricKey,
        initiator: Bool
    ) -> RatchetState {
        let rootData = root.withUnsafeBytes { Data($0) }
        // Initiator send chain must equal responder receive chain, and vice versa.
        let sendInfo = initiator ? "kode-chain-a2b" : "kode-chain-b2a"
        let recvInfo = initiator ? "kode-chain-b2a" : "kode-chain-a2b"
        let send = kdf(rootData, info: sendInfo)
        let recv = kdf(rootData, info: recvInfo)
        return RatchetState(rootKey: rootData, sendChain: send, recvChain: recv)
    }

    public static func nextSend(_ state: inout RatchetState) -> (header: MessageHeader, key: SymmetricKey) {
        let messageKey = kdf(state.sendChain, info: "kode-msg-key")
        state.sendChain = kdf(state.sendChain, info: "kode-chain-step")
        let header = MessageHeader(n: state.sendCount, pn: state.previousSendCount)
        state.sendCount += 1
        return (header, SymmetricKey(data: messageKey))
    }

    public static func nextRecv(_ state: inout RatchetState, header: MessageHeader) throws -> SymmetricKey {
        guard header.n >= state.recvCount else { throw KODECryptoError.ratchetDesync }
        // Skip missed keys (bounded) so out-of-order delivery still decrypts.
        var skipped = 0
        while state.recvCount < header.n {
            state.recvChain = kdf(state.recvChain, info: "kode-chain-step")
            state.recvCount += 1
            skipped += 1
            if skipped > 64 { throw KODECryptoError.ratchetDesync }
        }
        let messageKey = kdf(state.recvChain, info: "kode-msg-key")
        state.recvChain = kdf(state.recvChain, info: "kode-chain-step")
        state.recvCount += 1
        return SymmetricKey(data: messageKey)
    }

    /// Mix a fresh DH secret into the root (post-compromise security step).
    public static func mixRoot(_ state: inout RatchetState, dhSecret: Data, initiatorSending: Bool) {
        let mixed = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: dhSecret),
            salt: state.rootKey,
            info: Data("kode-root-ratchet".utf8),
            outputByteCount: 64
        )
        let bytes = mixed.withUnsafeBytes { Data($0) }
        state.rootKey = bytes.prefix(32)
        let newChain = bytes.suffix(32)
        if initiatorSending {
            state.previousSendCount = state.sendCount
            state.sendCount = 0
            state.sendChain = Data(newChain)
        } else {
            state.recvCount = 0
            state.recvChain = Data(newChain)
        }
    }

    private static func kdf(_ key: Data, info: String) -> Data {
        let mac = HMAC<SHA256>.authenticationCode(
            for: Data(info.utf8),
            using: SymmetricKey(data: key)
        )
        return Data(mac)
    }
}

public enum AESBox {
    public static func seal(_ plaintext: Data, key: SymmetricKey, aad: Data = Data()) throws -> Data {
        let sealed = try AES.GCM.seal(plaintext, using: key, authenticating: aad)
        guard let combined = sealed.combined else { throw KODECryptoError.decryptFailed }
        return combined
    }

    public static func open(_ combined: Data, key: SymmetricKey, aad: Data = Data()) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: combined)
        do {
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw KODECryptoError.decryptFailed
        }
    }
}
