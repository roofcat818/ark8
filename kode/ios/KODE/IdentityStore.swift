import Foundation
import CryptoKit
import KODECore

final class IdentityStore {
    private(set) var identity: LocalIdentity

    init() {
        if let loaded = Self.load() {
            identity = loaded
        } else {
            identity = LocalIdentity.generate()
            Self.persist(identity)
        }
    }

    var kodeID: String { identity.kodeID }
    var publicIdentity: IdentityPublic { identity.publicIdentity }

    func regenerateAfterWipe() {
        identity = LocalIdentity.generate()
        Self.persist(identity)
    }

    func replace(_ next: LocalIdentity) {
        identity = next
        Self.persist(next)
    }

    private static func persist(_ identity: LocalIdentity) {
        KeychainStore.set(identity.agreementPrivate.rawRepresentation, account: "id.agreement")
        KeychainStore.set(identity.signingPrivate.rawRepresentation, account: "id.signing")
    }

    private static func load() -> LocalIdentity? {
        guard
            let a = KeychainStore.get("id.agreement"),
            let s = KeychainStore.get("id.signing"),
            let agreement = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: a),
            let signing = try? Curve25519.Signing.PrivateKey(rawRepresentation: s)
        else { return nil }
        return LocalIdentity(agreementPrivate: agreement, signingPrivate: signing)
    }
}
