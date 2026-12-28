import Foundation

public enum CallChrome {
    public static func isGroupCall(contactID: String) -> Bool {
        contactID.hasPrefix("g:") || contactID.hasPrefix("a:")
    }

    public static func cameraEnabled(camerasOn: Int, localCameraOn: Bool) -> Bool {
        localCameraOn || camerasOn < KodeLimits.simultaneousCamerasMax
    }

    public static func cameraHint(camerasOn: Int, localCameraOn: Bool) -> String? {
        if cameraEnabled(camerasOn: camerasOn, localCameraOn: localCameraOn) { return nil }
        return "Şu anda 4 kamera açık"
    }

    public static func cameraColumns(count: Int) -> Int {
        count <= 1 ? 1 : 2
    }

    public static func occupancyLabel(count: Int) -> String? {
        guard count > 0 else { return nil }
        return "\(count) kişi içeride"
    }

    public static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    public static func minimizedBarText(elapsed: TimeInterval) -> String {
        "Aramada · \(clock(elapsed))"
    }

    /// Outgoing 1:1 stays on Aranıyor until the callee answers, then Çalıyor until media connects.
    public static func callStatusLabel(phase: String, outgoing: Bool) -> String {
        switch phase {
        case "ringing":
            return outgoing ? "Aranıyor…" : "Çalıyor…"
        case "connecting":
            return "Çalıyor…"
        case "active":
            return "Canlı"
        case "failed":
            return "Bağlanamadı"
        default:
            return outgoing ? "Aranıyor…" : "Çalıyor…"
        }
    }

    public static func minimizedBarText(phase: String, connectedElapsed: TimeInterval?) -> String {
        if phase == "active", let connectedElapsed {
            return minimizedBarText(elapsed: connectedElapsed)
        }
        return callStatusLabel(phase: phase, outgoing: true)
    }

    public static func groupID(from contactID: String) -> String? {
        guard contactID.hasPrefix("g:") else { return nil }
        let id = String(contactID.dropFirst(2))
        return id.isEmpty ? nil : id
    }

    public static func alanRoomIDs(from contactID: String) -> (alanID: String, roomID: String)? {
        guard contactID.hasPrefix("a:") else { return nil }
        let parts = contactID.dropFirst(2).split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        return (parts[0], parts[1])
    }

    public static func alanRoomContactID(alanID: String, roomID: String) -> String {
        "a:\(alanID):\(roomID)"
    }

    public static func unreadCount(
        incomingCreatedAt: [Date],
        lastRead: Date?,
        now: Date = Date()
    ) -> Int {
        incomingCreatedAt.filter { created in
            created <= now && (lastRead == nil || created > lastRead!)
        }.count
    }
}

public enum FeedTTLLabel {
    public static func text(kind: String, expiresAt: Date, now: Date = Date()) -> String {
        let remain = expiresAt.timeIntervalSince(now)
        if remain <= 0 { return kind == "story" ? "12 saat sonra silinir" : "24 saat sonra silinir" }
        let hours = Int(remain) / 3600
        let minutes = (Int(remain) % 3600) / 60
        if hours > 0 { return "\(hours) sa sonra silinir" }
        return "\(max(1, minutes)) dk sonra silinir"
    }
}

public struct RosterSummary: Equatable, Sendable {
    public var room: String
    public var count: Int
    public var cameras: Int
    public var identities: [String]

    public init(room: String, count: Int, cameras: Int, identities: [String]) {
        self.room = room
        self.count = count
        self.cameras = cameras
        self.identities = identities
    }
}
