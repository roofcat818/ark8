import Foundation

public struct SharedProfile: Codable, Equatable, Sendable {
    public var displayName: String
    public var bio: String?
    public var presence: String?
    public var avatarStyle: String?
    public var avatarFrame: String?
    public var avatarAnimated: Bool?
    public var profileCoverStyle: String?
    public var profileCoverEnabled: Bool?
    public var callWallpaperStyle: String?
    public var callWallpaperEnabled: Bool?
    public var photoJPEG: Data?
    public var avatarHidden: Bool
    public var aboutHidden: Bool
    public var nowPlaying: NowPlayingTrack?
    public var lastSeen: Double?
    /// Short-lived Spotify access token. Never a refresh token.
    public var spotifyAccess: String? = nil
    public var spotifyAccessExpiry: Double? = nil
    /// ÖZEL Spark karakterinin seçili profil pozu.
    public var avatarPose: Int? = nil
    /// Öne çıkan yüz: "avatar" ya da "photo".
    public var frontFace: String? = nil

    public init(
        displayName: String,
        bio: String? = nil,
        presence: String? = nil,
        avatarStyle: String? = nil,
        avatarFrame: String? = nil,
        avatarAnimated: Bool? = nil,
        profileCoverStyle: String? = nil,
        profileCoverEnabled: Bool? = nil,
        callWallpaperStyle: String? = nil,
        callWallpaperEnabled: Bool? = nil,
        photoJPEG: Data? = nil,
        avatarHidden: Bool = false,
        aboutHidden: Bool = false,
        nowPlaying: NowPlayingTrack? = nil,
        lastSeen: Double? = nil
    ) {
        self.displayName = displayName
        self.bio = bio
        self.presence = presence
        self.avatarStyle = avatarStyle
        self.avatarFrame = avatarFrame
        self.avatarAnimated = avatarAnimated
        self.profileCoverStyle = profileCoverStyle
        self.profileCoverEnabled = profileCoverEnabled
        self.callWallpaperStyle = callWallpaperStyle
        self.callWallpaperEnabled = callWallpaperEnabled
        self.photoJPEG = photoJPEG
        self.avatarHidden = avatarHidden
        self.aboutHidden = aboutHidden
        self.nowPlaying = nowPlaying
        self.lastSeen = lastSeen
    }
}

public enum ProfilePrivacy {
    public static func outgoing(
        displayName: String,
        bio: String,
        presence: String,
        avatarStyle: String,
        avatarFrame: String? = nil,
        avatarAnimated: Bool? = nil,
        profileCoverStyle: String? = nil,
        profileCoverEnabled: Bool? = nil,
        callWallpaperStyle: String? = nil,
        callWallpaperEnabled: Bool? = nil,
        photoJPEG: Data?,
        shareAvatar: Bool,
        shareAbout: Bool,
        nowPlaying: NowPlayingTrack? = nil,
        hideNowPlaying: Bool = false,
        lastSeen: Double? = nil
    ) -> SharedProfile {
        let visible = NowPlayingPrivacy.visibleTrack(nowPlaying, presence: presence, hideNowPlaying: hideNowPlaying)
        return SharedProfile(
            displayName: displayName,
            bio: shareAbout ? bio : nil,
            presence: shareAbout ? presence : nil,
            avatarStyle: shareAvatar ? avatarStyle : nil,
            avatarFrame: shareAvatar ? avatarFrame : nil,
            avatarAnimated: shareAvatar ? avatarAnimated : nil,
            profileCoverStyle: shareAvatar ? profileCoverStyle : nil,
            profileCoverEnabled: shareAvatar ? profileCoverEnabled : nil,
            callWallpaperStyle: shareAvatar ? callWallpaperStyle : nil,
            callWallpaperEnabled: shareAvatar ? callWallpaperEnabled : nil,
            photoJPEG: shareAvatar ? photoJPEG : nil,
            avatarHidden: !shareAvatar,
            aboutHidden: !shareAbout,
            nowPlaying: shareAbout ? visible : nil,
            lastSeen: shareAbout ? lastSeen : nil
        )
    }
}

public enum TypingState: String, Codable, Sendable {
    case idle
    case typing
    case recordingAudio
    case recordingVideo

    public var turkishLabel: String {
        switch self {
        case .idle: return ""
        case .typing: return "yazıyor…"
        case .recordingAudio: return "ses kaydediyor…"
        case .recordingVideo: return "video kaydediyor…"
        }
    }
}

public enum ActivitySignal {
    public static let throttle: TimeInterval = 3
    public static let expire: TimeInterval = 5

    public static func shouldSend(lastSent: Date?, now: Date = Date()) -> Bool {
        guard let lastSent else { return true }
        return now.timeIntervalSince(lastSent) >= throttle
    }

    public static func shouldEmit(presence: String, invisible: Bool) -> Bool {
        !invisible && presence != "invisible"
    }

    public static func line(names: [String]) -> String? {
        let clean = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        switch clean.count {
        case 0: return nil
        case 1: return "\(clean[0]) yazıyor…"
        case 2: return "\(clean[0]) ve \(clean[1]) yazıyor…"
        default: return "\(clean.count) kişi yazıyor…"
        }
    }
}

public struct ReactionSignal: Codable, Equatable, Sendable {
    public var messageID: String
    public var emoji: String

    public init(messageID: String, emoji: String) {
        self.messageID = messageID
        self.emoji = emoji
    }
}

public struct VideoNoteWire: Equatable, Sendable {
    public var viewOnce: Bool
    public var duration: TimeInterval
    public var mp4: Data

    public init(viewOnce: Bool, duration: TimeInterval, mp4: Data) {
        self.viewOnce = viewOnce
        self.duration = duration
        self.mp4 = mp4
    }

    public func encode() -> Data {
        var out = Data()
        out.append(viewOnce ? 1 : 0)
        var millis = UInt32(max(0, duration) * 1000).bigEndian
        withUnsafeBytes(of: &millis) { out.append(contentsOf: $0) }
        out.append(mp4)
        return out
    }

    public static func decode(_ data: Data) -> VideoNoteWire? {
        guard data.count >= 5 else { return nil }
        let viewOnce = data[data.startIndex] == 1
        let millis = data.dropFirst().prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let mp4 = Data(data.dropFirst(5))
        guard !mp4.isEmpty else { return nil }
        return VideoNoteWire(viewOnce: viewOnce, duration: TimeInterval(millis) / 1000, mp4: mp4)
    }
}
