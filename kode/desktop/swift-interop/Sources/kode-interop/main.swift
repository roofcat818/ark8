import Foundation
import KODECore
import Crypto

struct Vector: Codable {
    var aliceAgreementPriv: String
    var aliceSigningPriv: String
    var bobAgreementPriv: String
    var bobSigningPriv: String
    var sender: String
    var kind: String
    var body: String
    var blob: String
    var mailbox: String
}

func hex(_ data: Data) -> String { Hex.encode(data) }

func data(hex: String) -> Data {
    guard let value = Hex.decode(hex) else { fatalError("bad hex") }
    return value
}

func identity(agreement: String, signing: String) throws -> LocalIdentity {
    LocalIdentity(
        agreementPrivate: try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data(hex: agreement)),
        signingPrivate: try Curve25519.Signing.PrivateKey(rawRepresentation: data(hex: signing))
    )
}

func session(local: LocalIdentity, remote: LocalIdentity) throws -> (RatchetState, String) {
    let secret = try PairwiseSession.sharedSecret(
        myAgreementPrivate: local.agreementPrivate,
        theirAgreementPublic: remote.publicIdentity.agreement
    )
    let initiator = PairwiseRole.isInitiator(localID: local.kodeID, remoteID: remote.kodeID)
    let root = PairwiseSession.rootKey(
        sharedSecret: secret,
        initiatorID: initiator ? local.kodeID : remote.kodeID,
        responderID: initiator ? remote.kodeID : local.kodeID
    )
    let state = SymmetricRatchet.initialize(root: root, initiator: initiator)
    let mailbox = BlindMailbox.inboxTokenHex(agreementPublic: remote.publicIdentity.agreement)
    return (state, mailbox)
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("usage: kode-interop seal|open <path>\n", stderr)
    exit(2)
}

let path = args[2]
if args[1] == "seal" {
    let alice = LocalIdentity.generate()
    let bob = LocalIdentity.generate()
    var (state, mailbox) = try session(local: alice, remote: bob)
    let body = Data("swift-interop".utf8)
    let payload = InnerPayload(
        kind: .text,
        senderKodeID: alice.kodeID,
        senderAgreementPub: alice.publicIdentity.agreement,
        senderSigningPub: alice.publicIdentity.signing,
        body: body,
        sentAt: Date(timeIntervalSince1970: 1_700_000_000),
        messageID: "swift-1"
    )
    let packet = try SealedSender.seal(payload: payload, state: &state, mailboxHex: mailbox)
    let vector = Vector(
        aliceAgreementPriv: hex(alice.agreementPrivate.rawRepresentation),
        aliceSigningPriv: hex(alice.signingPrivate.rawRepresentation),
        bobAgreementPriv: hex(bob.agreementPrivate.rawRepresentation),
        bobSigningPriv: hex(bob.signingPrivate.rawRepresentation),
        sender: "alice",
        kind: "text",
        body: body.base64EncodedString(),
        blob: packet.blob.base64EncodedString(),
        mailbox: mailbox
    )
    let encoded = try JSONEncoder().encode(vector)
    try encoded.write(to: URL(fileURLWithPath: path))
    print("sealed \(path)")
} else if args[1] == "open" {
    let raw = try Data(contentsOf: URL(fileURLWithPath: path))
    let vector = try JSONDecoder().decode(Vector.self, from: raw)
    let alice = try identity(agreement: vector.aliceAgreementPriv, signing: vector.aliceSigningPriv)
    let bob = try identity(agreement: vector.bobAgreementPriv, signing: vector.bobSigningPriv)
    let sender = vector.sender == "alice" ? alice : bob
    let receiver = vector.sender == "alice" ? bob : alice
    var (state, _) = try session(local: receiver, remote: sender)
    guard let blob = Data(base64Encoded: vector.blob) else { fatalError("bad blob") }
    let opened = try SealedSender.open(blob: blob, state: &state)
    guard opened.kind.rawValue == vector.kind else { fatalError("kind mismatch") }
    guard opened.body.base64EncodedString() == vector.body else { fatalError("body mismatch") }
    guard opened.senderKodeID == sender.kodeID else { fatalError("sender mismatch") }
    print("opened \(opened.kind.rawValue)")
} else {
    fatalError("unknown command")
}
