import Foundation

/// Visible name for a contact. A missing display name falls back to the KODE ADI, never a blank or raw id.
public enum ContactDisplayName {
    public static func shown(nickname: String, displayName: String, username: String, id: String) -> String {
        let local = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if !local.isEmpty { return local }
        let remote = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remote.isEmpty && remote != id { return remote }
        let handle = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if !handle.isEmpty { return handle }
        if !remote.isEmpty { return remote }
        return "Arkadaş"
    }
}
