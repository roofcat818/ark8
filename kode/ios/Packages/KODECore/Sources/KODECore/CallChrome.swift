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
