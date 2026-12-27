import Foundation

struct OutboxItem: Codable {
    var messageID: String?
    var mailbox: String
    var envelopeID: String
    var blob: Data
    var attempts: Int
}
