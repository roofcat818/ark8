import Foundation
import Crypto

public struct SignedRoomConfig: Codable, Equatable, Sendable {
    public var threadID: String
    public var retention: ConversationRetention
    public var shareHistory: Bool
    public var epoch: UInt64
    public var adminID: String
    public var signature: Data

    public init(
        threadID: String,
        retention: ConversationRetention,
        shareHistory: Bool,
        epoch: UInt64,
        adminID: String,
        signature: Data
    ) {
        self.threadID = threadID
        self.retention = retention
        self.shareHistory = shareHistory
        self.epoch = epoch
        self.adminID = adminID
        self.signature = signature
    }
}

public struct SignedHistoryItem: Codable, Equatable, Sendable {
    public var messageID: String
    public var senderID: String
    public var senderName: String
    public var text: String
    public var createdAt: Double
    public var replyTo: String?
    public var kind: String
    public var signature: Data

    public init(
        messageID: String,
        senderID: String,
        senderName: String,
        text: String,
        createdAt: Double,
        replyTo: String? = nil,
        kind: String = "text",
        signature: Data
    ) {
        self.messageID = messageID
        self.senderID = senderID
        self.senderName = senderName
        self.text = text
        self.createdAt = createdAt
        self.replyTo = replyTo
        self.kind = kind
        self.signature = signature
    }
}

public enum RoomHistoryAuth {
    public static func configCanonical(_ config: SignedRoomConfig) -> Data {
        Data("\(config.threadID)|\(config.retention.rawValue)|\(config.shareHistory)|\(config.epoch)|\(config.adminID)".utf8)
    }

    public static func messageCanonical(_ item: SignedHistoryItem) -> Data {
        messageCanonical(item, targetID: nil)
    }

    /// Control events bind the target message. Ordinary text signs an empty target.
    public static func messageCanonical(_ item: SignedHistoryItem, targetID: String?) -> Data {
        Data("\(item.messageID)|\(item.senderID)|\(item.senderName)|\(item.text)|\(item.createdAt)|\(item.replyTo ?? "")|\(item.kind)|\(targetID ?? "")".utf8)
    }

    public static func bindsTarget(_ kind: String?) -> Bool {
        switch kind {
        case "edit", "pin", "unpin", "reaction": return true
        default: return false
        }
    }

    public static func sign(_ data: Data, privateKey: Curve25519.Signing.PrivateKey) throws -> Data {
        try privateKey.signature(for: data)
    }

    public static func verify(_ data: Data, signature: Data, publicKey: Data) -> Bool {
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey) else { return false }
        return key.isValidSignature(signature, for: data)
    }

    public static func verifyConfig(_ config: SignedRoomConfig, adminPublicKey: Data, adminID: String) -> Bool {
        guard config.adminID == adminID else { return false }
        return verify(configCanonical(config), signature: config.signature, publicKey: adminPublicKey)
    }

    public static func verifyMessage(_ item: SignedHistoryItem, senderPublicKey: Data) -> Bool {
        verifyMessage(item, senderPublicKey: senderPublicKey, targetID: nil)
    }

    public static func verifyMessage(_ item: SignedHistoryItem, senderPublicKey: Data, targetID: String?) -> Bool {
        verify(messageCanonical(item, targetID: targetID), signature: item.signature, publicKey: senderPublicKey)
    }
}

public enum HistorySync {
    public static let chunkSize = 20
    public static let minRequestInterval: TimeInterval = 30

    public static func accept(
        existingIDs: Set<String>,
        item: SignedHistoryItem,
        senderPublicKey: Data?
    ) -> Bool {
        guard !existingIDs.contains(item.messageID) else { return false }
        guard let senderPublicKey else { return false }
        return RoomHistoryAuth.verifyMessage(item, senderPublicKey: senderPublicKey)
    }

    public static func shouldRequest(lastRequestAt: Date?, now: Date = Date()) -> Bool {
        guard let lastRequestAt else { return true }
        return now.timeIntervalSince(lastRequestAt) >= minRequestInterval
    }

    public static func chunks<T>(_ items: [T], size: Int = chunkSize) -> [[T]] {
        guard size > 0 else { return [items] }
        return stride(from: 0, to: items.count, by: size).map { start in
            Array(items[start..<min(start + size, items.count)])
        }
    }
}
