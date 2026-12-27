import Foundation

/// Undecryptable mail must be acknowledged and remembered, or the relay
/// returns the same envelope on every poll and the failure banner repeats.
public enum FailedEnvelope {
    public static let notice = "Arkadaşlık yenilenmeli"
    public static let storageKey = "kode.failedEnvelopeIDs"
    public static let storedLimit = 400

    public static func normalized(_ id: String) -> String {
        id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func shouldSkip(id: String, failedIDs: Set<String>) -> Bool {
        let key = normalized(id)
        return !key.isEmpty && failedIDs.contains(key)
    }

    /// A decrypt failure is finished locally. The caller acknowledges it so
    /// the next poll does not fetch the same envelope again.
    public static func shouldAcknowledge(decryptFailed: Bool) -> Bool {
        decryptFailed
    }

    public static func senderKey(contactID: String?, mailbox: String) -> String {
        if let contactID {
            let trimmed = contactID.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return "mailbox:\(mailbox.lowercased())"
    }

    public static func shouldShowBanner(
        senderKey: String,
        shownThisSession: Set<String>,
        alreadyFailed: Bool
    ) -> Bool {
        guard !alreadyFailed else { return false }
        guard !senderKey.isEmpty else { return false }
        return !shownThisSession.contains(senderKey)
    }

    public static func remember(_ id: String, in failedIDs: inout Set<String>, order: inout [String]) {
        let key = normalized(id)
        guard !key.isEmpty, !failedIDs.contains(key) else { return }
        failedIDs.insert(key)
        order.append(key)
        if order.count > storedLimit {
            let drop = order.count - storedLimit
            for old in order.prefix(drop) { failedIDs.remove(old) }
            order.removeFirst(drop)
        }
    }
}
