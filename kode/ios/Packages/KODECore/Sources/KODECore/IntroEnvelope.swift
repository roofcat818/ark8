import Foundation
import Crypto

/// First-contact friend request. The recipient opens this with their own
/// agreement key, so the sender does not need to already be a contact.
public struct FriendIntro: Codable, Equatable, Sendable {
    public var card: HandshakeCard
    public var username: String

    public init(card: HandshakeCard, username: String) {
        self.card = card
        self.username = username
    }
}

public enum IntroEnvelope {
    private static let magic = Data("KI1".utf8)
    private static let info = Data("kode-intro-v1".utf8)

    public static func seal(_ intro: FriendIntro, recipientAgreementPub: Data) throws -> Data {
        let plain = try JSONEncoder().encode(intro)
        let kem = X25519KEM()
        let encapsulated = try kem.encapsulate(to: recipientAgreementPub)
        let key = deriveKey(secret: encapsulated.sharedSecret)
        let box = try AES.GCM.seal(plain, using: key)
        guard let combined = box.combined else { throw KODECryptoError.decryptFailed }
        var framed = magic
        framed.append(encapsulated.ciphertext)
        framed.append(combined)
        return try PacketPadding.pad(framed)
    }

    public static func open(_ blob: Data, recipientAgreementPrivate: Data) throws -> FriendIntro {
        let framed = try PacketPadding.unpad(blob)
        guard framed.count > magic.count + 32 + 28 else { throw KODECryptoError.decryptFailed }
        guard framed.prefix(magic.count) == magic else { throw KODECryptoError.decryptFailed }
        let ephemeral = framed.subdata(in: magic.count..<(magic.count + 32))
        let combined = framed.subdata(in: (magic.count + 32)..<framed.count)
        let kem = X25519KEM()
        let secret = try kem.decapsulate(ciphertext: ephemeral, privateKey: recipientAgreementPrivate)
        let key = deriveKey(secret: secret)
        let box = try AES.GCM.SealedBox(combined: combined)
        let plain = try AES.GCM.open(box, using: key)
        return try JSONDecoder().decode(FriendIntro.self, from: plain)
    }

    private static func deriveKey(secret: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: secret),
            salt: Data("kode-intro-salt-v1".utf8),
            info: info,
            outputByteCount: 32
        )
    }
}
