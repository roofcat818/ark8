import Foundation
import Crypto

public enum BlindMailbox {
    /// Permanent blind inbox token. The relay only ever sees this opaque 32-byte value.
    public static func inboxToken(agreementPublic: Data) -> Data {
        let digest = SHA256.hash(data: Data("kode-inbox-v2:".utf8) + agreementPublic)
        return Data(digest)
    }

    public static func inboxTokenHex(agreementPublic: Data) -> String {
        Hex.encode(inboxToken(agreementPublic: agreementPublic))
    }
}
