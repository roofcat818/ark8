import Foundation
import KODECore

enum AlanMasaPresentation: String, Equatable {
    case orta
    case kucuk
    case buyuk
}

enum AlanDefaults {
    static let mistikIconStyle = "mistik"
    static let welcomeDescription = "Bu Alan'a hoş geldiniz."
}

struct KodeGroup: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var key: Data
    var members: [GroupMember]
    var createdAt: Date
    var retention: ConversationRetention = .hours24
    var shareHistory: Bool = true
    var configEpoch: UInt64 = 0
    var inviteCode: String = ""
    var inviteExpiresAt: Date?
    var archived: Bool = false

    var mailbox: String { GroupCrypto.mailboxToken(groupKey: key) }
    var isAdmin: Bool { false }

    func role(of kodeID: String) -> GroupRole {
        members.first(where: { $0.id == kodeID })?.role ?? .member
    }

    enum CodingKeys: String, CodingKey {
        case id, name, key, members, createdAt, retention, shareHistory, configEpoch, inviteCode, inviteExpiresAt, archived
    }

    init(id: String, name: String, key: Data, members: [GroupMember], createdAt: Date, retention: ConversationRetention = .hours24, shareHistory: Bool = true, configEpoch: UInt64 = 0, inviteCode: String = "", inviteExpiresAt: Date? = nil) {
        self.id = id
        self.name = name
        self.key = key
        self.members = members
        self.createdAt = createdAt
        self.retention = retention
        self.shareHistory = shareHistory
        self.configEpoch = configEpoch
        self.inviteCode = inviteCode
        self.inviteExpiresAt = inviteExpiresAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        key = try c.decode(Data.self, forKey: .key)
        members = try c.decode([GroupMember].self, forKey: .members)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        retention = try c.decodeIfPresent(ConversationRetention.self, forKey: .retention) ?? .hours24
        shareHistory = try c.decodeIfPresent(Bool.self, forKey: .shareHistory) ?? true
        configEpoch = try c.decodeIfPresent(UInt64.self, forKey: .configEpoch) ?? 0
        inviteCode = try c.decodeIfPresent(String.self, forKey: .inviteCode) ?? ""
        inviteExpiresAt = try c.decodeIfPresent(Date.self, forKey: .inviteExpiresAt)
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(key, forKey: .key)
        try c.encode(members, forKey: .members)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(retention, forKey: .retention)
        try c.encode(shareHistory, forKey: .shareHistory)
        try c.encode(configEpoch, forKey: .configEpoch)
        try c.encode(inviteCode, forKey: .inviteCode)
        try c.encodeIfPresent(inviteExpiresAt, forKey: .inviteExpiresAt)
        try c.encode(archived, forKey: .archived)
    }
}

struct KodeAlanRoom: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var kind: String = "text"
    var retention: ConversationRetention = .hours24
    var shareHistory: Bool = true
    var configEpoch: UInt64 = 0
    var joinedAt: Date = Date()

    var isVoice: Bool { kind == "voice" }

    enum CodingKeys: String, CodingKey {
        case id, name, kind, retention, shareHistory, configEpoch, joinedAt
    }

    init(id: String, name: String, kind: String = "text", retention: ConversationRetention = .hours24, shareHistory: Bool = true, configEpoch: UInt64 = 0, joinedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.kind = kind
        self.retention = retention
        self.shareHistory = shareHistory
        self.configEpoch = configEpoch
        self.joinedAt = joinedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "text"
        retention = try c.decodeIfPresent(ConversationRetention.self, forKey: .retention) ?? .hours24
        shareHistory = try c.decodeIfPresent(Bool.self, forKey: .shareHistory) ?? true
        configEpoch = try c.decodeIfPresent(UInt64.self, forKey: .configEpoch) ?? 0
        joinedAt = try c.decodeIfPresent(Date.self, forKey: .joinedAt) ?? Date()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(kind, forKey: .kind)
        try c.encode(retention, forKey: .retention)
        try c.encode(shareHistory, forKey: .shareHistory)
        try c.encode(configEpoch, forKey: .configEpoch)
        try c.encode(joinedAt, forKey: .joinedAt)
    }
}

struct KodeAlan: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var detail: String = ""
    var iconJPEG: Data? = nil
    /// Optional Alan cover photo, synced with the Alan card like the avatar photo.
    /// This stays a small preview so old clients and invite packets remain compatible.
    var coverJPEG: Data? = nil
    /// Encrypted high-quality 2:1 cover object. Lives as long as the Alan.
    var coverObjectID: String? = nil
    /// "mistik" when the Alan uses the animated Sparkle Mıstık Alan avatar.
    var iconStyle: String? = nil
    /// Optional Sparkle Mıstık circular frame style ID for the Alan avatar.
    var iconFrameStyle: String? = nil
    /// Optional Sparkle Mıstık invitation card style ID for direct & link invites.
    var inviteCardStyle: String? = nil
    var key: Data
    var inviteCode: String
    var members: [GroupMember]
    var rooms: [KodeAlanRoom]
    var chatRooms: [KodeAlanRoom] { rooms.filter { !$0.isVoice } }
    mutating func dropDeletedRooms() {
        guard !deletedRoomIDs.isEmpty else { return }
        let kept = Set(AlanRoomRules.surviving(rooms.map(\.id), deleted: deletedRoomIDs))
        rooms.removeAll { !kept.contains($0.id) }
    }
    var createdAt: Date
    var profileUpdatedAt: Date? = nil
    /// Silinen odaların kimlikleri; eski kartlardan geri gelmelerini önler.
    var deletedRoomIDs: [String] = []

    /// Spark packs no longer style Alan avatars. Historic icon styles are ignored.
    var sparkAvatarCharacter: SparkCharacterID? { nil }
    var usesMistikAvatar: Bool { false }
    var usesSparkCharacterAvatar: Bool { false }

    func role(of kodeID: String) -> GroupRole {
        members.first(where: { $0.id == kodeID })?.role ?? .member
    }

    func canAdminister(_ kodeID: String) -> Bool { role(of: kodeID).canAdministerAlan }
    func canModerate(_ kodeID: String) -> Bool { role(of: kodeID).canModerateAlan }

    enum CodingKeys: String, CodingKey {
        case id, name, detail, iconJPEG, coverJPEG, coverObjectID, iconStyle, iconFrameStyle, inviteCardStyle, key, inviteCode, members, rooms, createdAt, profileUpdatedAt, deletedRoomIDs
    }

    init(id: String, name: String, detail: String = "", iconJPEG: Data? = nil, key: Data, inviteCode: String, members: [GroupMember], rooms: [KodeAlanRoom], createdAt: Date) {
        self.id = id
        self.name = name
        self.detail = detail
        self.iconJPEG = iconJPEG
        self.key = key
        self.inviteCode = inviteCode
        self.members = members
        self.rooms = rooms
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        detail = try c.decodeIfPresent(String.self, forKey: .detail) ?? ""
        iconJPEG = try c.decodeIfPresent(Data.self, forKey: .iconJPEG)
        coverJPEG = try c.decodeIfPresent(Data.self, forKey: .coverJPEG)
        coverObjectID = try c.decodeIfPresent(String.self, forKey: .coverObjectID)
        iconStyle = try c.decodeIfPresent(String.self, forKey: .iconStyle)
        iconFrameStyle = try c.decodeIfPresent(String.self, forKey: .iconFrameStyle)
        inviteCardStyle = try c.decodeIfPresent(String.self, forKey: .inviteCardStyle)
        key = try c.decode(Data.self, forKey: .key)
        inviteCode = try c.decode(String.self, forKey: .inviteCode)
        members = try c.decode([GroupMember].self, forKey: .members)
        rooms = try c.decode([KodeAlanRoom].self, forKey: .rooms)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        profileUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .profileUpdatedAt)
        deletedRoomIDs = try c.decodeIfPresent([String].self, forKey: .deletedRoomIDs) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(detail, forKey: .detail)
        try c.encodeIfPresent(iconJPEG, forKey: .iconJPEG)
        try c.encodeIfPresent(coverJPEG, forKey: .coverJPEG)
        try c.encodeIfPresent(coverObjectID, forKey: .coverObjectID)
        try c.encodeIfPresent(iconStyle, forKey: .iconStyle)
        try c.encodeIfPresent(iconFrameStyle, forKey: .iconFrameStyle)
        try c.encodeIfPresent(inviteCardStyle, forKey: .inviteCardStyle)
        try c.encode(key, forKey: .key)
        try c.encode(inviteCode, forKey: .inviteCode)
        try c.encode(members, forKey: .members)
        try c.encode(rooms, forKey: .rooms)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(profileUpdatedAt, forKey: .profileUpdatedAt)
        if !deletedRoomIDs.isEmpty { try c.encode(deletedRoomIDs, forKey: .deletedRoomIDs) }
    }
}

/// Kept so saved vault state and old World rows still decode after the story viewer was removed.
struct WorldStory: Identifiable, Equatable {
    var id: String
    var authorID: String
    var authorName: String
    var caption: String
    var imageJPEG: Data?
    var createdAt: Date
    var expiresAt: Date
    var sparkCount: Int = 0
    var sparkedByMe: Bool = false
    var isOwn: Bool? = nil
}

struct KodeFeedItem: Identifiable, Codable, Equatable {
    var id: String
    var authorID: String
    var authorName: String
    var kind: String
    var caption: String
    var imageJPEG: Data?
    var createdAt: Date
    var expiresAt: Date
    var liked: Bool
    var comments: [KodeFeedComment]
    var viewCount: Int
    var likeCount: Int? = nil
    var audience: String? = nil
    var alanInviteCode: String? = nil
    var alanInviteName: String? = nil

    var isExpired: Bool { Date() >= expiresAt }
    var isCloseFriendsStory: Bool { CloseFriendsStoryRules.isCloseFriendsAudience(audience) }
}

struct KodeFeedComment: Identifiable, Codable, Equatable {
    var id: String
    var authorID: String
    var authorName: String
    var text: String
    var createdAt: Date
}

struct FeedKeyCard: Codable {
    var authorID: String
    var feedKey: Data
}

struct GroupInviteCard: Codable {
    var group: KodeGroup
    var inviteID: String? = nil
    var expiresAt: Date? = nil
}

struct AlanInviteCard: Codable {
    var alan: KodeAlan
    var inviteID: String? = nil
    var expiresAt: Date? = nil
}

struct PendingInvite: Identifiable, Codable, Equatable {
    var id: String
    var kind: String
    var title: String
    var peerID: String
    var peerName: String
    var outgoing: Bool
    var createdAt: Date
    var expiresAt: Date
    var group: KodeGroup?
    var alan: KodeAlan?
    var status: String

    var isExpired: Bool { Date() >= expiresAt }
}

struct FeedActivityNotice: Codable, Equatable {
    var postID: String
    var kind: String
    var text: String
}

struct FeedActivityItem: Identifiable, Codable, Equatable {
    var id: String
    var postID: String
    var kind: String
    var actorID: String
    var actorName: String
    var text: String
    var createdAt: Date
    var read: Bool
}

struct MemberAvatarWire: Codable {
    var id: String
    var preset: String
    var frame: String?
    var photoB64: String?
    var pose: Int? = nil
    var face: String? = nil
}

struct FeedReactWire: Codable {
    var kind: String
    var authorID: String
    var authorName: String
    var text: String?
    var createdAt: Date? = nil
}

struct StorySparkPerson: Equatable, Identifiable {
    var id: String
    var name: String
    var createdAt: Date?
}

struct StoryViewerPerson: Equatable, Identifiable {
    var id: String
    var name: String
}

struct StoryEmojiPerson: Equatable, Identifiable {
    var id: String
    var name: String
    var emoji: String
    var createdAt: Date?
}

struct StoryAudience: Equatable {
    var viewers: [String]
    var likers: [String]
    var sparkers: [StorySparkPerson] = []
    var viewerPeople: [StoryViewerPerson] = []
    var emojiReactions: [StoryEmojiPerson] = []
    var emojiSummaries: [StoryEmojiSummary] = []
}

struct GroupWireMessage: Codable {
    var groupID: String
    var messageID: String
    var text: String
    var senderName: String
    var senderID: String? = nil
    var kind: String? = nil
    var replyTo: String? = nil
    var targetID: String? = nil
    var createdAt: Double? = nil
    var signature: Data? = nil
    var poll: KodePollWire? = nil
    var pollVote: KodePollVoteWire? = nil
}

struct AlanRoomWireMessage: Codable {
    var alanID: String
    var roomID: String
    var messageID: String
    var text: String
    var senderName: String
    var senderID: String? = nil
    var kind: String? = nil
    var replyTo: String? = nil
    var targetID: String? = nil
    var createdAt: Double? = nil
    var signature: Data? = nil
    var poll: KodePollWire? = nil
    var pollVote: KodePollVoteWire? = nil
    var alanKodi: Bool? = nil
    /// Seated relay identities. Covered by `lightningSig`, not by the legacy room signature.
    var lightningTo: [String]? = nil
    var lightningSig: Data? = nil
}

struct HistoryRequestWire: Codable {
    var threadID: String
    var requesterID: String
    var since: Double
}

struct HistoryChunkWire: Codable {
    var threadID: String
    var items: [SignedHistoryItem]
}

struct ThreadTypingWire: Codable {
    var threadID: String
    var senderID: String
    var senderName: String
    var state: String
}

struct GroupSenderMeta: Codable {
    var senderID: String
    var senderName: String
    var alanKodi: Bool? = nil
    var kodiScope: String? = nil
    var alanLightning: Bool? = nil
    var edited: Bool? = nil
}

struct FeedNotice: Codable {
    var postID: String
    var authorID: String
    var kind: String
    var itemKey: Data? = nil
}
