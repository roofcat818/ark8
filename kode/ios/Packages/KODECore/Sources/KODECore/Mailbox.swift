import Foundation
import Crypto

public enum MailboxDirection: String, Sendable {
    case initiatorToResponder = "i2r"
    case responderToInitiator = "r2i"
}

public enum BlindMailbox {
    /// Epoch length: 1 hour. Clients subscribe to current and previous epoch.
    public static let epochSeconds: TimeInterval = 3600

    public static func epoch(at date: Date = Date()) -> UInt64 {
        UInt64(date.timeIntervalSince1970 / epochSeconds)
    }

    /// Rotating blind mailbox token. Relay only ever sees this opaque 32-byte value.
    public static func token(
        sharedSecret: Data,
        epoch: UInt64,
        direction: MailboxDirection
    ) -> Data {
        let info = Data("kode-mailbox-v1|\(epoch)|\(direction.rawValue)".utf8)
        let key = SymmetricKey(data: sharedSecret)
        let mac = HMAC<SHA256>.authenticationCode(for: info, using: key)
        return Data(mac)
    }

    public static func tokenHex(
        sharedSecret: Data,
        epoch: UInt64,
        direction: MailboxDirection
    ) -> String {
        Hex.encode(token(sharedSecret: sharedSecret, epoch: epoch, direction: direction))
    }

    /// Personal intro mailbox so a scanner can deliver the first sealed envelope
    /// before the recipient knows the sender's public key.
    public static func introToken(agreementPublic: Data) -> Data {
        let digest = SHA256.hash(data: Data("kode-intro-v1".utf8) + agreementPublic)
        return Data(digest)
    }

    public static func introTokenHex(agreementPublic: Data) -> String {
        Hex.encode(introToken(agreementPublic: agreementPublic))
    }

    public static func directions(isInitiator: Bool) -> (send: MailboxDirection, receive: MailboxDirection) {
        if isInitiator {
            return (.initiatorToResponder, .responderToInitiator)
        }
        return (.responderToInitiator, .initiatorToResponder)
    }

    public static func subscriptionTokens(
        sharedSecret: Data,
        sendDirection: MailboxDirection,
        receiveDirection: MailboxDirection,
        at date: Date = Date()
    ) -> (send: String, receive: [String]) {
        let current = epoch(at: date)
        let previous = current == 0 ? 0 : current - 1
        let send = tokenHex(sharedSecret: sharedSecret, epoch: current, direction: sendDirection)
        let receive = [
            tokenHex(sharedSecret: sharedSecret, epoch: current, direction: receiveDirection),
            tokenHex(sharedSecret: sharedSecret, epoch: previous, direction: receiveDirection),
        ]
        return (send, receive)
    }
}
