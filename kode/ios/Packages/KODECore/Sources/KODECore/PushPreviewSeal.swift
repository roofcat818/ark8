import Foundation
import Crypto

/// Sealed notification preview. APNs carries only this ciphertext.
public struct PushPreviewPlain: Codable, Equatable, Sendable {
    public var senderName: String
    public var text: String
    public var threadTitle: String?
    public var target: String
    public var contactID: String?
    public var groupID: String?
    public var alanID: String?
    public var roomID: String?

    public init(
        senderName: String,
        text: String,
        threadTitle: String? = nil,
        target: String,
        contactID: String? = nil,
        groupID: String? = nil,
        alanID: String? = nil,
        roomID: String? = nil
    ) {
        self.senderName = senderName
        self.text = text
        self.threadTitle = threadTitle
        self.target = target
        self.contactID = contactID
        self.groupID = groupID
        self.alanID = alanID
        self.roomID = roomID
    }
}

public enum PushPreviewSeal {
    public static let maxCipherBytes = 2_400

    public static func seal(_ preview: PushPreviewPlain, key: Data) throws -> Data {
        let data = try JSONEncoder().encode(preview)
        let sealed = try ChatHistoryCrypto.seal(data, key: key)
        guard sealed.count <= maxCipherBytes else { throw KODECryptoError.decryptFailed }
        return sealed
    }

    public static func open(_ blob: Data, key: Data) throws -> PushPreviewPlain {
        let plain = try ChatHistoryCrypto.open(blob, key: key)
        return try JSONDecoder().decode(PushPreviewPlain.self, from: plain)
    }

    /// Builds the banner the extension shows after a successful open.
    public static func banner(
        preview: PushPreviewPlain,
        hidePreview: Bool
    ) -> (title: String, subtitle: String?, body: String) {
        if hidePreview {
            return ("KODE", nil, "Yeni mesaj")
        }
        let sender = preview.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = sender.isEmpty ? "KODE" : sender
        let body = NotificationContentRules.sanitizePreview(preview.text)
        if preview.target == "dm" {
            return (name, nil, body)
        }
        let thread = (preview.threadTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if thread.isEmpty {
            return (name, nil, body)
        }
        return (thread, name, body)
    }

    public static let genericTitle = "KODE"
    public static let genericBody = "Yeni mesajın var"
}
