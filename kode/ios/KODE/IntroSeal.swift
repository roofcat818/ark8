import Foundation
import CryptoKit
import KODECore

enum IntroSeal {
    static func seal(payload: InnerPayload, recipientAgreementPub: Data) throws -> Data {
        let ephemeral = Curve25519.KeyAgreement.PrivateKey()
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: recipientAgreementPub)
        let secret = try ephemeral.sharedSecretFromKeyAgreement(with: peer)
        let key = secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data("kode-intro-salt".utf8),
            sharedInfo: Data("kode-intro-v1".utf8),
            outputByteCount: 32
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let plain = try encoder.encode(payload)
        let sealed = try AES.GCM.seal(plain, using: key)
        guard let combined = sealed.combined else { throw KODECryptoError.decryptFailed }
        var framed = ephemeral.publicKey.rawRepresentation
        framed.append(combined)
        return try PacketPadding.pad(framed)
    }

    static func open(blob: Data, recipientPrivate: Curve25519.KeyAgreement.PrivateKey) throws -> InnerPayload {
        let framed = try PacketPadding.unpad(blob)
        guard framed.count > 32 else { throw KODECryptoError.decryptFailed }
        let eph = framed.prefix(32)
        let combined = framed.dropFirst(32)
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: eph)
        let secret = try recipientPrivate.sharedSecretFromKeyAgreement(with: peer)
        let key = secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data("kode-intro-salt".utf8),
            sharedInfo: Data("kode-intro-v1".utf8),
            outputByteCount: 32
        )
        let box = try AES.GCM.SealedBox(combined: combined)
        let plain = try AES.GCM.open(box, using: key)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(InnerPayload.self, from: plain)
    }
}
