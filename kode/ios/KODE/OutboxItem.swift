import Foundation

struct OutboxItem {
    var messageID: String?
    var mailbox: String
    var envelopeID: String
    var blob: Data
    var attempts: Int
}
