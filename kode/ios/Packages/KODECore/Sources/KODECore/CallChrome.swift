import Foundation

public enum CallChrome {
    public static func isGroupCall(contactID: String) -> Bool {
        contactID.hasPrefix("g:") || contactID.hasPrefix("a:")
    }

    /// Compact 1:1 voice card. Fullscreen only after a confirmed camera/screen, JPEG relay frame, or an explicit expand.
    /// A stray WebRTC video track must not flip the card by itself: both peers receive the same SFU roster.
    public static func showsCompactCallCard(
        contactID: String,
        localCameraOn: Bool,
        remoteCameraLive: Bool,
        remoteJPEG: Bool,
        localScreenOn: Bool,
        remoteScreenOn: Bool,
        screenSharingEnabled: Bool,
        userExpanded: Bool
    ) -> Bool {
        if isGroupCall(contactID: contactID) { return false }
        if userExpanded { return false }
        if localCameraOn || remoteCameraLive || remoteJPEG { return false }
        if screenSharingEnabled && (localScreenOn || remoteScreenOn) { return false }
        return true
    }

    /// SFU audio calls can still surface a disabled video receiver. Treat remote video as live only when the roster agrees.
    public static func remoteVideoIsLive(
        trackPresent: Bool,
        trackEnabled: Bool,
        usingSFU: Bool,
        rosterConfirmsRemoteVideo: Bool
    ) -> Bool {
        guard trackPresent, trackEnabled else { return false }
        if usingSFU { return rosterConfirmsRemoteVideo }
        return true
    }

    public static func rosterConfirmsRemoteVideo(
        participants: [(identity: String, cameraOn: Bool, screenShare: Bool)],
        localIdentity: String,
        kodeID: String
    ) -> Bool {
        participants.contains { person in
            person.identity != localIdentity && person.identity != kodeID && (person.cameraOn || person.screenShare)
        }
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

public enum KODEChromePolicy {
    /// Tab bar visibility is derived from the visible tab and the conversations that actually hide chrome.
    /// A leftover conversation id from a background tab must not keep the bar hidden after join/leave/minimize.
    public static func hidesTabBar(
        selectedTab: Int,
        conversationIDs: Set<String>,
        expandedMasa: Bool
    ) -> Bool {
        if expandedMasa { return true }
        if selectedTab == 0 {
            return conversationIDs.contains { $0.hasPrefix("chat:") || $0.hasPrefix("thread:") || $0 == "bot" }
        }
        if selectedTab == 3 {
            // Direction A: a room chat hides the tab bar so the composer stays usable.
            // The Alan list keeps the bar. Back chevron returns to the list.
            return conversationIDs.contains("alan-sahne")
                || conversationIDs.contains { $0.hasPrefix("alan:") }
        }
        return false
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

    /// Author-facing remaining time on their own story, e.g. "5 sa kaldı".
    public static func authorRemaining(expiresAt: Date, now: Date = Date()) -> String {
        let remain = max(0, expiresAt.timeIntervalSince(now))
        let hours = Int(remain) / 3600
        let minutes = (Int(remain) % 3600) / 60
        if hours > 0 { return "\(hours) sa kaldı" }
        return "\(max(1, minutes)) dk kaldı"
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
