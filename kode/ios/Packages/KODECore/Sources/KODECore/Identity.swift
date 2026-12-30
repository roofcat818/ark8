import Foundation
import Crypto

public struct IdentityPublic: Codable, Equatable, Sendable {
    public var agreement: Data
    public var signing: Data

    public init(agreement: Data, signing: Data) {
        self.agreement = agreement
        self.signing = signing
    }

    public var fingerprintMaterial: Data {
        var blob = Data()
        blob.append(agreement)
        blob.append(signing)
        return blob
    }
}

public struct LocalIdentity {
    public var agreementPrivate: Curve25519.KeyAgreement.PrivateKey
    public var signingPrivate: Curve25519.Signing.PrivateKey

    public init(
        agreementPrivate: Curve25519.KeyAgreement.PrivateKey,
        signingPrivate: Curve25519.Signing.PrivateKey
    ) {
        self.agreementPrivate = agreementPrivate
        self.signingPrivate = signingPrivate
    }

    public static func generate() -> LocalIdentity {
        LocalIdentity(
            agreementPrivate: Curve25519.KeyAgreement.PrivateKey(),
            signingPrivate: Curve25519.Signing.PrivateKey()
        )
    }

    public var publicIdentity: IdentityPublic {
        IdentityPublic(
            agreement: agreementPrivate.publicKey.rawRepresentation,
            signing: signingPrivate.publicKey.rawRepresentation
        )
    }

    public var kodeID: String {
        IdentityCode.derive(from: publicIdentity)
    }
}

public enum IdentityCode {
    /// Short unique code such as `KODE-8F2A-91C4`.
    public static func derive(from identity: IdentityPublic) -> String {
        let digest = SHA256.hash(data: identity.fingerprintMaterial)
        let hex = Hex.encode(Data(digest)).uppercased()
        let a = hex.prefix(4)
        let b = hex.dropFirst(4).prefix(4)
        return "KODE-\(a)-\(b)"
    }

    public static func isWellFormed(_ code: String) -> Bool {
        let pattern = #"^KODE-[0-9A-F]{4}-[0-9A-F]{4}$"#
        return code.range(of: pattern, options: .regularExpression) != nil
    }
}

