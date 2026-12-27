import Foundation

/// Chooses durable storage when a sideloaded or re-signed build cannot use the
/// keychain access group or app-group container baked in at archive time.
public enum PersistenceFallback {
    /// A keychain access group must start with the 10-character team prefix.
    /// Unsigned archives expand `$(AppIdentifierPrefix)` to an empty string, which
    /// leaves only the bundle id and makes SecItemAdd fail.
    public static func usableAccessGroup(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains("$(") else { return nil }
        let prefix = value.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        guard prefix.count == 10, prefix.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }) else {
            return nil
        }
        return value
    }

    /// Try the configured group first, then the app's default access group.
    public static func accessGroupsToTry(configured: String?) -> [String?] {
        if let group = usableAccessGroup(configured) {
            return [group, nil]
        }
        return [nil]
    }

    public static func usableAppGroup(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.hasPrefix("group."), !value.contains("$(") else { return nil }
        return value
    }

    /// Prefer an existing Application Support vault so a later app-group container
    /// does not hide data written while the container was unavailable.
    public static func vaultDirectory(
        appGroupContainer: URL?,
        applicationSupport: URL,
        existingSupportStore: Bool
    ) -> URL {
        let support = applicationSupport.appendingPathComponent("KODEVault", isDirectory: true)
        guard let appGroupContainer else { return support }
        let grouped = appGroupContainer.appendingPathComponent("KODEVault", isDirectory: true)
        if existingSupportStore { return support }
        return grouped
    }
}
