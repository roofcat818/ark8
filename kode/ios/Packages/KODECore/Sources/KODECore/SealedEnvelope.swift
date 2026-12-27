import Foundation
import Crypto

public enum PayloadKind: String, Codable, Sendable {
    case text
    case voice
    case nudge
    case viewOnce
    case receipt
    case typing
    case screenshotAlert
    case callSignal
    case profile
    case intro
    case voiceListened
    case dummy
    case destructNotice
    case accountDestroyed
    case videoNote
    case reaction
    case viewOnceOpened
    case feedVideo
    case group
    case feed
    case alan
    case friendRequest
    case friendAccept
}

public struct InnerPayload: Codable, Equatable, Sendable {
    public var kind: PayloadKind
    public var senderKodeID: String
    public var senderAgreementPub: Data
    public var senderSigningPub: Data
    public var body: Data
    public var sentAt: Date
    public var replyTo: String?
    public var reaction: String?
    public var messageID: String?

    public init(
        kind: PayloadKind,
        senderKodeID: String,
        senderAgreementPub: Data,
        senderSigningPub: Data,
        body: Data,
        sentAt: Date = Date(),
        replyTo: String? = nil,
        reaction: String? = nil,
        messageID: String? = nil
    ) {
        self.kind = kind
        self.senderKodeID = senderKodeID
        self.senderAgreementPub = senderAgreementPub
        self.senderSigningPub = senderSigningPub
        self.body = body
        self.sentAt = sentAt
        self.replyTo = replyTo
        self.reaction = reaction
        self.messageID = messageID
    }
}

public struct SealedPacket: Sendable {
    public var mailboxHex: String
    public var envelopeID: String
    public var blob: Data

    public init(mailboxHex: String, envelopeID: String, blob: Data) {
        self.mailboxHex = mailboxHex
        self.envelopeID = envelopeID
        self.blob = blob
    }
}

/// Sealed sender: identity lives only inside the padded AES-GCM payload.
/// The relay sees mailbox token + fixed-size opaque blob.
public enum SealedSender {
    public static func seal(
        payload: InnerPayload,
        state: inout RatchetState,
        mailboxHex: String
    ) throws -> SealedPacket {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let inner = try encoder.encode(payload)
        let padded = try PacketPadding.pad(inner)
        let step = SymmetricRatchet.nextSend(&state)
        var headerBytes = Data()
        var n = step.header.n.bigEndian
        var pn = step.header.pn.bigEndian
        withUnsafeBytes(of: &n) { headerBytes.append(contentsOf: $0) }
        withUnsafeBytes(of: &pn) { headerBytes.append(contentsOf: $0) }
        let ciphertext = try AESBox.seal(padded, key: step.key, aad: headerBytes)
        var blobPlain = headerBytes
        blobPlain.append(ciphertext)
        // Outer blob must itself land on a bucket. Header+GCM overhead is small;
        // pad the framed ciphertext to the next bucket so the relay always sees fixed sizes.
        let framed = try PacketPadding.pad(blobPlain)
        let id = Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        return SealedPacket(mailboxHex: mailboxHex, envelopeID: id, blob: framed)
    }

    public static func open(
        blob: Data,
        state: inout RatchetState
    ) throws -> InnerPayload {
        let framed = try PacketPadding.unpad(blob)
        guard framed.count > 8 else { throw KODECryptoError.decryptFailed }
        let headerBytes = framed.prefix(8)
        let n = headerBytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let pn = headerBytes.suffix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let header = MessageHeader(n: n, pn: pn)
        let key = try SymmetricRatchet.nextRecv(&state, header: header)
        let padded = try AESBox.open(Data(framed.dropFirst(8)), key: key, aad: Data(headerBytes))
        let inner = try PacketPadding.unpad(padded)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(InnerPayload.self, from: inner)
    }

    public static func dummyBlob() throws -> Data {
        var rng = SystemRandomNumberGenerator()
        var payload = Data(count: 32)
        for i in 0..<payload.count {
            payload[i] = UInt8.random(in: 0...255, using: &rng)
        }
        // Match the typical sealed text bucket so dummy and real traffic share a size.
        return try PacketPadding.pad(payload, bucket: .kb16)
    }
}

public enum SafetyNumber {
    public static func hex(local: IdentityPublic, remote: IdentityPublic) -> String {
        let ordered = [local.fingerprintMaterial, remote.fingerprintMaterial]
            .sorted { Hex.encode($0) < Hex.encode($1) }
        var blob = Data("kode-safety-v1".utf8)
        blob.append(ordered[0])
        blob.append(ordered[1])
        let digest = SHA256.hash(data: blob)
        let hex = Hex.encode(Data(digest)).uppercased()
        return stride(from: 0, to: 32, by: 4).map { i in
            let start = hex.index(hex.startIndex, offsetBy: i)
            let end = hex.index(start, offsetBy: 4)
            return String(hex[start..<end])
        }.joined(separator: " ")
    }
}
