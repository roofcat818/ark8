import Foundation

struct OutboxItem: Codable {
    var messageID: String?
    var mailbox: String
    var envelopeID: String
    var blob: Data
    var attempts: Int
    var soft: Bool = false

    enum CodingKeys: String, CodingKey {
        case messageID, mailbox, envelopeID, blob, attempts, soft
    }

    init(messageID: String?, mailbox: String, envelopeID: String, blob: Data, attempts: Int, soft: Bool = false) {
        self.messageID = messageID
        self.mailbox = mailbox
        self.envelopeID = envelopeID
        self.blob = blob
        self.attempts = attempts
        self.soft = soft
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        messageID = try c.decodeIfPresent(String.self, forKey: .messageID)
        mailbox = try c.decode(String.self, forKey: .mailbox)
        envelopeID = try c.decode(String.self, forKey: .envelopeID)
        blob = try c.decode(Data.self, forKey: .blob)
        attempts = try c.decode(Int.self, forKey: .attempts)
        soft = try c.decodeIfPresent(Bool.self, forKey: .soft) ?? false
    }
}
