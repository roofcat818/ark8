import Foundation

public enum IdentitySchema {
    public static let versionKey = "kode_identity_schema_version"
    public static let current = 2

    /// Reset when the stored schema is older than v2, or when the version is
    /// missing and legacy pre-Dead-Drop data is still present.
    public static func shouldReset(storedVersion: Int?, legacyDataPresent: Bool) -> Bool {
        if let storedVersion {
            return storedVersion < current
        }
        return legacyDataPresent
    }
}

public struct NowPlayingTrack: Codable, Equatable, Sendable {
    public var title: String
    public var artist: String
    public var source: String
    public var url: String
    public var updatedAt: Date

    public init(title: String, artist: String, source: String, url: String, updatedAt: Date = Date()) {
        self.title = title
        self.artist = artist
        self.source = source
        self.url = url
        self.updatedAt = updatedAt
    }

    public var isFresh: Bool {
        Date().timeIntervalSince(updatedAt) <= 10 * 60
    }

    public var line: String {
        artist.isEmpty ? "🎵 \(title)" : "🎵 \(artist) – \(title)"
    }
}

public struct FeedVideoCard: Codable, Equatable, Sendable, Identifiable {
    public var id: String { videoId }
    public var videoId: String
    public var source: String
    public var title: String
    public var author: String
    public var embedUrl: String
    public var videoUrl: String
    public var thumbnailUrl: String
    public var playerUrl: String

    public init(
        videoId: String,
        source: String,
        title: String,
        author: String,
        embedUrl: String,
        videoUrl: String,
        thumbnailUrl: String,
        playerUrl: String = ""
    ) {
        self.videoId = videoId
        self.source = source
        self.title = title
        self.author = author
        self.embedUrl = embedUrl
        self.videoUrl = videoUrl
        self.thumbnailUrl = thumbnailUrl
        self.playerUrl = playerUrl
    }

    enum CodingKeys: String, CodingKey {
        case videoId, source, title, author, embedUrl, videoUrl, thumbnailUrl, playerUrl
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        videoId = try c.decode(String.self, forKey: .videoId)
        source = try c.decode(String.self, forKey: .source)
        title = try c.decode(String.self, forKey: .title)
        author = try c.decode(String.self, forKey: .author)
        embedUrl = try c.decode(String.self, forKey: .embedUrl)
        videoUrl = try c.decode(String.self, forKey: .videoUrl)
        thumbnailUrl = try c.decode(String.self, forKey: .thumbnailUrl)
        playerUrl = try c.decodeIfPresent(String.self, forKey: .playerUrl) ?? ""
    }
}

public enum NowPlayingPrivacy {
    public static func visibleTrack(
        _ track: NowPlayingTrack?,
        presence: String,
        hideNowPlaying: Bool
    ) -> NowPlayingTrack? {
        guard !hideNowPlaying, presence != "invisible", let track, track.isFresh else { return nil }
        return track
    }
}
