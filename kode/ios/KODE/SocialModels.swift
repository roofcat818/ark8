import Foundation
import KODECore

struct KodeGroup: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var key: Data
    var members: [GroupMember]
    var createdAt: Date

    var mailbox: String { GroupCrypto.mailboxToken(groupKey: key) }
    var isAdmin: Bool { false }

    func role(of kodeID: String) -> GroupRole {
        members.first(where: { $0.id == kodeID })?.role ?? .member
    }
}

struct KodeAlanRoom: Identifiable, Codable, Equatable {
    var id: String
    var name: String
}

struct KodeAlan: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var key: Data
    var inviteCode: String
    var members: [GroupMember]
    var rooms: [KodeAlanRoom]
    var createdAt: Date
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

    var isExpired: Bool { Date() >= expiresAt }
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
}

struct AlanInviteCard: Codable {
    var alan: KodeAlan
}

struct GroupWireMessage: Codable {
    var groupID: String
    var messageID: String
    var text: String
    var senderName: String
}

struct AlanRoomWireMessage: Codable {
    var alanID: String
    var roomID: String
    var messageID: String
    var text: String
    var senderName: String
}

struct FeedNotice: Codable {
    var postID: String
    var authorID: String
    var kind: String
}
