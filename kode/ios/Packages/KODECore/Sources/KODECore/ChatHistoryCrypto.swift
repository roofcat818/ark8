import Foundation
import Crypto

/// Conversation ids and history keys. The relay stores only the sealed blob.
public enum ChatHistoryID {
    public static func direct(_ a: String, _ b: String) -> String? {
        let left = a.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let right = b.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isIdentity(left), isIdentity(right), left != right else { return nil }
        return left < right ? "d:\(left)_\(right)" : "d:\(right)_\(left)"
    }

    public static func group(_ groupID: String) -> String? {
        let id = groupID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isCircle(id) else { return nil }
        return "g:\(id)"
    }

    public static func alan(alanID: String, roomID: String) -> String? {
        let alan = alanID.trimmingCharacters(in: .whitespacesAndNewlines)
        let room = roomID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isCircle(alan), isCircle(room) else { return nil }
        return "a:\(alan):\(room)"
    }

    public static func isIdentity(_ value: String) -> Bool {
        value.count == 64 && value.unicodeScalars.allSatisfy { scalar in
            (scalar >= "0" && scalar <= "9") || (scalar >= "a" && scalar <= "f")
        }
    }

    public static func isCircle(_ value: String) -> Bool {
        guard value.count >= 4, value.count <= 80 else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "_" || scalar == "-"
        }
    }

    public static func directPeers(_ conversation: String) -> (String, String)? {
        guard conversation.hasPrefix("d:") else { return nil }
        let parts = conversation.dropFirst(2).split(separator: "_", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, isIdentity(parts[0]), isIdentity(parts[1]), parts[0] < parts[1] else { return nil }
        return (parts[0], parts[1])
    }
}

public enum ChatHistoryCrypto {
    public static let maxPlainBytes = 48_000

    public static func directKey(
        myAgreementPrivate: Curve25519.KeyAgreement.PrivateKey,
        theirAgreementPublic: Data,
        conversation: String
    ) throws -> Data {
        let secret = try PairwiseSession.sharedSecret(
            myAgreementPrivate: myAgreementPrivate,
            theirAgreementPublic: theirAgreementPublic
        )
        return derive(secret: secret, conversation: conversation)
    }

    public static func sharedKey(groupKey: Data, conversation: String) -> Data {
        derive(secret: groupKey, conversation: conversation)
    }

    public static func seal(_ plain: Data, key: Data) throws -> Data {
        guard plain.count <= maxPlainBytes else { throw KODECryptoError.decryptFailed }
        let box = try AES.GCM.seal(plain, using: SymmetricKey(data: key))
        guard let combined = box.combined else { throw KODECryptoError.decryptFailed }
        return combined
    }

    public static func open(_ blob: Data, key: Data) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: blob)
        return try AES.GCM.open(box, using: SymmetricKey(data: key))
    }

    private static func derive(secret: Data, conversation: String) -> Data {
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: secret),
            salt: Data("kode-history-salt-v1".utf8),
            info: Data("kode-chat-history|\(conversation)".utf8),
            outputByteCount: 32
        )
        return derived.withUnsafeBytes { Data($0) }
    }
}

/// Plain payload sealed into a history record or a notification preview.
public struct ChatHistoryPlain: Codable, Equatable, Sendable {
    public var v: Int
    public var id: String
    public var kind: String
    public var text: String
    public var senderID: String
    public var senderName: String
    public var createdAt: Double
    public var replyTo: String?
    public var targetID: String?
    public var reaction: String?
    public var payloadJSON: String?

    public init(
        id: String,
        kind: String,
        text: String,
        senderID: String,
        senderName: String,
        createdAt: Double,
        replyTo: String? = nil,
        targetID: String? = nil,
        reaction: String? = nil,
        payloadJSON: String? = nil
    ) {
        self.v = 1
        self.id = id
        self.kind = kind
        self.text = text
        self.senderID = senderID
        self.senderName = senderName
        self.createdAt = createdAt
        self.replyTo = replyTo
        self.targetID = targetID
        self.reaction = reaction
        self.payloadJSON = payloadJSON
    }
}

public enum ChatHistoryRecordKind {
    public static let message = "message"
    public static let edit = "edit"
    public static let delete = "delete"
    public static let reaction = "reaction"
    public static let pin = "pin"
    public static let unpin = "unpin"
}

public struct ChatHistoryCursor: Equatable, Sendable {
    public var oldestSeq: Int
    public var newestSeq: Int
    public var hasMoreBefore: Bool

    public init(oldestSeq: Int = 0, newestSeq: Int = 0, hasMoreBefore: Bool = false) {
        self.oldestSeq = oldestSeq
        self.newestSeq = newestSeq
        self.hasMoreBefore = hasMoreBefore
    }
}

public enum ChatHistorySyncPlan {
    public static let pageSize = 50

    /// Applies catch-up pages until the server reports no newer sequence.
    public static func nextCatchupAfter(newestSeq: Int) -> Int {
        max(0, newestSeq)
    }

    public static func shouldLoadOlder(oldestSeq: Int, hasMoreBefore: Bool) -> Bool {
        hasMoreBefore && oldestSeq > 1
    }
}
