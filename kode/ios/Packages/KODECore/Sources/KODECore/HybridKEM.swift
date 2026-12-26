import Foundation
import Crypto

/// Hybrid post-quantum ready key agreement.
/// Phase 1 ships X25519. A PQ KEM slot (e.g. ML-KEM-768) can be mixed in later
/// without changing mailbox, padding, or sealed-sender framing.
public protocol KeyEncapsulation: Sendable {
    var algorithmID: String { get }
    func encapsulate(to publicKey: Data) throws -> (ciphertext: Data, sharedSecret: Data)
    func decapsulate(ciphertext: Data, privateKey: Data) throws -> Data
}

public struct X25519KEM: KeyEncapsulation {
    public let algorithmID = "x25519-v1"
    public init() {}

    public func encapsulate(to publicKey: Data) throws -> (ciphertext: Data, sharedSecret: Data) {
        let ephemeral = Curve25519.KeyAgreement.PrivateKey()
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: publicKey)
        let secret = try ephemeral.sharedSecretFromKeyAgreement(with: peer)
        let ss = secret.withUnsafeBytes { Data($0) }
        return (ephemeral.publicKey.rawRepresentation, ss)
    }

    public func decapsulate(ciphertext: Data, privateKey: Data) throws -> Data {
        let priv = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateKey)
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: ciphertext)
        let secret = try priv.sharedSecretFromKeyAgreement(with: peer)
        return secret.withUnsafeBytes { Data($0) }
    }
}

/// Placeholder PQ KEM. Real ML-KEM is not wired in Phase 1; the slot exists so
/// session derivation already concatenates classical || pq material.
public struct PQKEMSlot: KeyEncapsulation {
    public let algorithmID = "pq-slot-v0"
    public var enabled: Bool
    public init(enabled: Bool = false) { self.enabled = enabled }

    public func encapsulate(to publicKey: Data) throws -> (ciphertext: Data, sharedSecret: Data) {
        guard enabled else { throw KODECryptoError.pqNotAvailable }
        _ = publicKey
        throw KODECryptoError.pqNotAvailable
    }

    public func decapsulate(ciphertext: Data, privateKey: Data) throws -> Data {
        guard enabled else { throw KODECryptoError.pqNotAvailable }
        _ = ciphertext
        _ = privateKey
        throw KODECryptoError.pqNotAvailable
    }
}

public struct HybridSharedSecret: Sendable {
    public var classical: Data
    public var postQuantum: Data?

    public init(classical: Data, postQuantum: Data? = nil) {
        self.classical = classical
        self.postQuantum = postQuantum
    }

    /// HKDF-SHA256 over X25519 secret, optionally concatenated with a PQ secret.
    public func deriveRoot(salt: Data, info: Data) -> SymmetricKey {
        var ikm = classical
        if let postQuantum {
            ikm.append(postQuantum)
        }
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: ikm),
            salt: salt,
            info: info,
            outputByteCount: 32
        )
        MemoryZeroize.wipe(&ikm)
        return derived
    }
}

public enum PairwiseSession {
    public static func sharedSecret(
        myAgreementPrivate: Curve25519.KeyAgreement.PrivateKey,
        theirAgreementPublic: Data
    ) throws -> Data {
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: theirAgreementPublic)
        let secret = try myAgreementPrivate.sharedSecretFromKeyAgreement(with: peer)
        return secret.withUnsafeBytes { Data($0) }
    }

    public static func rootKey(sharedSecret: Data, initiatorID: String, responderID: String) -> SymmetricKey {
        let ordered = [initiatorID, responderID].sorted().joined(separator: "|")
        let hybrid = HybridSharedSecret(classical: sharedSecret, postQuantum: nil)
        return hybrid.deriveRoot(
            salt: Data("kode-root-salt-v1".utf8),
            info: Data("kode-pairwise-root|\(ordered)".utf8)
        )
    }
}
