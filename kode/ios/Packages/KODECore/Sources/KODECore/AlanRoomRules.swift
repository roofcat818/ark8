import Foundation

/// Alan odası silme ve silinen odaların geri gelmemesi için kurallar.
public enum AlanRoomRules {
    public static let tombstoneLimit = 64

    /// İlk sohbet odası (Genel) silinemez; son oda da her zaman kalır.
    public static func canDelete(roomID: String, chatRoomIDs: [String], allRoomIDs: [String], isAdmin: Bool) -> Bool {
        guard isAdmin, allRoomIDs.count > 1, allRoomIDs.contains(roomID) else { return false }
        if let first = chatRoomIDs.first, first == roomID { return false }
        return true
    }

    public static func mergeTombstones(_ a: [String], _ b: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for id in a + b where !id.isEmpty && seen.insert(id).inserted { out.append(id) }
        return Array(out.suffix(tombstoneLimit))
    }

    /// Silinmiş odaları listeden çıkarır; liste tamamen boşalacaksa dokunmaz.
    public static func surviving(_ roomIDs: [String], deleted: [String]) -> [String] {
        guard !deleted.isEmpty else { return roomIDs }
        let gone = Set(deleted)
        let kept = roomIDs.filter { !gone.contains($0) }
        return kept.isEmpty ? roomIDs : kept
    }
}
