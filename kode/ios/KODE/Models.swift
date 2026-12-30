import Foundation
import KODECore

enum DeliveryStatus: String, Codable {
    case sending, sent, delivered, read, failed
}

enum MessageKind: String, Codable {
    case text, voice, nudge, viewOncePhoto, viewOnceVideo, videoNote, feedVideo, system, destructedVoice, invite, notice
}

struct Contact: Identifiable, Codable, Equatable {
    var id: String
    var displayName: String
    var statusText: String
    var agreementPub: Data
    var signingPub: Data
    var verified: Bool
    var blockedUnknown: Bool
    var isDemo: Bool
    var localNickname: String = ""
    var archived: Bool = false
    var blocked: Bool = false
    var avatarPreset: String = "classic_1"
    var avatarFrame: String? = nil
    var avatarPose: Int? = nil
    var frontFace: String? = nil
    var avatarAnimated: Bool = true
    var profileCoverStyle: String? = nil
    var profileCoverEnabled: Bool = true
    var callWallpaperStyle: String? = nil
    var callWallpaperEnabled: Bool = true
    var mistikFrameStyle: String = MistikFrameStyle.prismatic.rawValue
    var mistikInviteCardStyle: String = MistikInviteCardStyle.prism.rawValue
    var isInitiator: Bool = true
    var inboxToken: String = ""
    var bio: String = ""
    var presence: PresenceStatus = .online
    var photoFile: String? = nil
    var avatarHidden: Bool = false
    var aboutHidden: Bool = false
    var nowPlaying: NowPlayingTrack? = nil
    var lastSeenAt: Date? = nil
    var presenceNote: String = ""
    var keyChanged: Bool = false
    var username: String = ""
    var hideUsername: Bool = false
    var chatHidden: Bool = false
    var friendship: String = "friends"

    var publicIdentity: IdentityPublic {
        IdentityPublic(agreement: agreementPub, signing: signingPub)
    }

    var shownName: String {
        ContactDisplayName.shown(nickname: localNickname, displayName: displayName, username: username, id: id)
    }

    enum CodingKeys: String, CodingKey {
        case id, displayName, statusText, agreementPub, signingPub, verified, blockedUnknown, isDemo
        case localNickname, archived, blocked, avatarPreset, avatarFrame, avatarAnimated, profileCoverStyle, profileCoverEnabled, callWallpaperStyle, callWallpaperEnabled, mistikFrameStyle, mistikInviteCardStyle, isInitiator, inboxToken
        case bio, presence, photoFile, avatarHidden, aboutHidden, nowPlaying, lastSeenAt, keyChanged
        case username, hideUsername, chatHidden, friendship
        case avatarPose
        case frontFace
    }

    init(
        id: String,
        displayName: String,
        statusText: String,
        agreementPub: Data,
        signingPub: Data,
        verified: Bool,
        blockedUnknown: Bool,
        isDemo: Bool,
        localNickname: String = "",
        archived: Bool = false,
        blocked: Bool = false,
        avatarPreset: String = "anonim",
        isInitiator: Bool = true,
        inboxToken: String = "",
        bio: String = "",
        presence: PresenceStatus = .online,
        photoFile: String? = nil,
        avatarHidden: Bool = false,
        aboutHidden: Bool = false,
        nowPlaying: NowPlayingTrack? = nil,
        lastSeenAt: Date? = nil,
        keyChanged: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.statusText = statusText
        self.agreementPub = agreementPub
        self.signingPub = signingPub
        self.verified = verified
        self.blockedUnknown = blockedUnknown
        self.isDemo = isDemo
        self.localNickname = localNickname
        self.archived = archived
        self.blocked = blocked
        self.avatarPreset = avatarPreset
        self.avatarFrame = AvatarPreset.parse(avatarPreset).frameID
        self.isInitiator = isInitiator
        self.inboxToken = inboxToken.isEmpty ? BlindMailbox.inboxTokenHex(agreementPublic: agreementPub) : inboxToken
        self.bio = bio
        self.presence = presence
        self.photoFile = photoFile
        self.avatarHidden = avatarHidden
        self.aboutHidden = aboutHidden
        self.nowPlaying = nowPlaying
        self.lastSeenAt = lastSeenAt
        self.keyChanged = keyChanged
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        displayName = try c.decode(String.self, forKey: .displayName)
        statusText = try c.decode(String.self, forKey: .statusText)
        agreementPub = try c.decode(Data.self, forKey: .agreementPub)
        signingPub = try c.decode(Data.self, forKey: .signingPub)
        verified = try c.decode(Bool.self, forKey: .verified)
        blockedUnknown = try c.decode(Bool.self, forKey: .blockedUnknown)
        isDemo = try c.decode(Bool.self, forKey: .isDemo)
        localNickname = try c.decodeIfPresent(String.self, forKey: .localNickname) ?? ""
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        blocked = try c.decodeIfPresent(Bool.self, forKey: .blocked) ?? false
        avatarPreset = try c.decodeIfPresent(String.self, forKey: .avatarPreset) ?? "classic_1"
        avatarFrame = try c.decodeIfPresent(String.self, forKey: .avatarFrame) ?? AvatarPreset.parse(avatarPreset).frameID
        avatarPose = try c.decodeIfPresent(Int.self, forKey: .avatarPose)
        frontFace = try c.decodeIfPresent(String.self, forKey: .frontFace)
        avatarAnimated = try c.decodeIfPresent(Bool.self, forKey: .avatarAnimated) ?? true
        profileCoverStyle = try c.decodeIfPresent(String.self, forKey: .profileCoverStyle)
        profileCoverEnabled = try c.decodeIfPresent(Bool.self, forKey: .profileCoverEnabled) ?? true
        callWallpaperStyle = try c.decodeIfPresent(String.self, forKey: .callWallpaperStyle)
        callWallpaperEnabled = try c.decodeIfPresent(Bool.self, forKey: .callWallpaperEnabled) ?? true
        mistikFrameStyle = try c.decodeIfPresent(String.self, forKey: .mistikFrameStyle) ?? MistikFrameStyle.prismatic.rawValue
        mistikInviteCardStyle = try c.decodeIfPresent(String.self, forKey: .mistikInviteCardStyle) ?? MistikInviteCardStyle.prism.rawValue
        isInitiator = try c.decodeIfPresent(Bool.self, forKey: .isInitiator) ?? true
        let storedInbox = try c.decodeIfPresent(String.self, forKey: .inboxToken) ?? ""
        inboxToken = storedInbox.isEmpty ? BlindMailbox.inboxTokenHex(agreementPublic: agreementPub) : storedInbox
        bio = try c.decodeIfPresent(String.self, forKey: .bio) ?? ""
        presence = try c.decodeIfPresent(PresenceStatus.self, forKey: .presence) ?? .online
        photoFile = try c.decodeIfPresent(String.self, forKey: .photoFile)
        avatarHidden = try c.decodeIfPresent(Bool.self, forKey: .avatarHidden) ?? false
        aboutHidden = try c.decodeIfPresent(Bool.self, forKey: .aboutHidden) ?? false
        nowPlaying = try c.decodeIfPresent(NowPlayingTrack.self, forKey: .nowPlaying)
        lastSeenAt = try c.decodeIfPresent(Date.self, forKey: .lastSeenAt)
        keyChanged = try c.decodeIfPresent(Bool.self, forKey: .keyChanged) ?? false
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
        hideUsername = try c.decodeIfPresent(Bool.self, forKey: .hideUsername) ?? false
        chatHidden = try c.decodeIfPresent(Bool.self, forKey: .chatHidden) ?? false
        friendship = try c.decodeIfPresent(String.self, forKey: .friendship) ?? "friends"
    }

    var displayedPresence: PresenceStatus {
        PresenceLifecycle.displayed(reported: presence, lastSeen: lastSeenAt, now: Date())
    }

    var presenceLine: String {
        if aboutHidden { return "" }
        let status = displayedPresence == .offline ? "Çevrimdışı" : displayedPresence.turkishLabel
        let note = presenceNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { return "\(status) · \(note)" }
        if bio.isEmpty { return status }
        return "\(status) · \(bio)"
    }

    var resolvedInbox: String {
        inboxToken.isEmpty ? BlindMailbox.inboxTokenHex(agreementPublic: agreementPub) : inboxToken
    }

    var effectiveSparkCharacter: SparkCharacterID? {
        guard !avatarHidden else { return nil }
        return SparkStoreCatalog.character(forPreset: avatarPreset)
    }

    var effectiveProfileCover: SparkProfileCoverStyle? {
        SparkProfileCoverStyle.resolvedForPeer(
            selected: profileCoverStyle,
            enabled: profileCoverEnabled,
            peerCharacter: effectiveSparkCharacter
        )
    }

    var effectiveCallWallpaper: SparkCallWallpaperStyle? {
        SparkCallWallpaperStyle.resolvedForPeer(
            selected: callWallpaperStyle,
            enabled: callWallpaperEnabled,
            peerCharacter: effectiveSparkCharacter
        )
    }
}

struct ChatMessage: Identifiable, Codable, Equatable {
    var id: String
    var contactID: String
    var kind: MessageKind
    var text: String
    var audioFile: String?
    var mediaFile: String?
    var outgoing: Bool
    var createdAt: Date
    var expiresAt: Date
    var status: DeliveryStatus
    var replyTo: String?
    var reaction: String?
    var listened: Bool
    var collapsed: Bool
    var duration: TimeInterval = 0
    var waveform: [Float] = []
    var viewOnceOpened: Bool = false
    var payloadJSON: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, contactID, kind, text, audioFile, mediaFile, outgoing
        case createdAt, expiresAt, status, replyTo, reaction, listened, collapsed
        case duration, waveform, viewOnceOpened, payloadJSON
    }

    init(
        id: String,
        contactID: String,
        kind: MessageKind,
        text: String,
        audioFile: String?,
        mediaFile: String?,
        outgoing: Bool,
        createdAt: Date,
        expiresAt: Date,
        status: DeliveryStatus,
        replyTo: String?,
        reaction: String?,
        listened: Bool,
        collapsed: Bool,
        duration: TimeInterval = 0,
        waveform: [Float] = [],
        viewOnceOpened: Bool = false,
        payloadJSON: String? = nil
    ) {
        self.id = id
        self.contactID = contactID
        self.kind = kind
        self.text = text
        self.audioFile = audioFile
        self.mediaFile = mediaFile
        self.outgoing = outgoing
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.status = status
        self.replyTo = replyTo
        self.reaction = reaction
        self.listened = listened
        self.collapsed = collapsed
        self.duration = duration
        self.waveform = waveform
        self.viewOnceOpened = viewOnceOpened
        self.payloadJSON = payloadJSON
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        contactID = try c.decode(String.self, forKey: .contactID)
        kind = try c.decode(MessageKind.self, forKey: .kind)
        text = try c.decode(String.self, forKey: .text)
        audioFile = try c.decodeIfPresent(String.self, forKey: .audioFile)
        mediaFile = try c.decodeIfPresent(String.self, forKey: .mediaFile)
        outgoing = try c.decode(Bool.self, forKey: .outgoing)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        expiresAt = try c.decode(Date.self, forKey: .expiresAt)
        status = try c.decode(DeliveryStatus.self, forKey: .status)
        replyTo = try c.decodeIfPresent(String.self, forKey: .replyTo)
        reaction = try c.decodeIfPresent(String.self, forKey: .reaction)
        listened = try c.decode(Bool.self, forKey: .listened)
        collapsed = try c.decode(Bool.self, forKey: .collapsed)
        duration = try c.decodeIfPresent(TimeInterval.self, forKey: .duration) ?? 0
        waveform = try c.decodeIfPresent([Float].self, forKey: .waveform) ?? []
        viewOnceOpened = try c.decodeIfPresent(Bool.self, forKey: .viewOnceOpened) ?? false
        payloadJSON = try c.decodeIfPresent(String.self, forKey: .payloadJSON)
        expiresAt = MessageExpiry.clamped(
            createdAt: createdAt,
            expiresAt: expiresAt,
            sharedThread: ConversationRetentionPolicy.isSharedThread(contactID)
        )
    }

    func isExpired(now: Date = Date()) -> Bool {
        MessageExpiry.isExpired(
            createdAt: createdAt,
            expiresAt: expiresAt,
            now: now,
            sharedThread: ConversationRetentionPolicy.isSharedThread(contactID)
        )
    }
}

enum MessageExpiry {
    static func clamped(createdAt: Date, expiresAt: Date, sharedThread: Bool = false) -> Date {
        if sharedThread { return expiresAt }
        return min(expiresAt, createdAt.addingTimeInterval(ConversationRetentionPolicy.directCeiling))
    }

    static func isExpired(createdAt: Date, expiresAt: Date, now: Date = Date(), sharedThread: Bool = false) -> Bool {
        let deadline = clamped(createdAt: createdAt, expiresAt: expiresAt, sharedThread: sharedThread)
        return ConversationRetentionPolicy.isExpired(expiresAt: deadline, now: now)
    }
}

enum ChatTimeline {
    static let dividerGap: TimeInterval = 15 * 60

    static func showsDivider(in thread: [ChatMessage], at index: Int) -> Bool {
        guard thread.indices.contains(index) else { return false }
        if index == 0 { return true }
        return thread[index].createdAt.timeIntervalSince(thread[index - 1].createdAt) >= dividerGap
    }

    static func isGrouped(in thread: [ChatMessage], at index: Int) -> Bool {
        guard index > 0, thread.indices.contains(index) else { return false }
        let current = thread[index]
        let previous = thread[index - 1]
        return current.outgoing == previous.outgoing
            && current.kind == previous.kind
            && current.createdAt.timeIntervalSince(previous.createdAt) < 90
    }

    static func collapseScreenshotNotices(_ thread: [ChatMessage]) -> [ChatMessage] {
        var collapsed: [ChatMessage] = []
        var index = 0
        while index < thread.count {
            let message = thread[index]
            guard message.kind == .system, message.text.hasPrefix("Ekran görüntüsü alındı") else {
                collapsed.append(message)
                index += 1
                continue
            }
            var count = 1
            var cursor = index + 1
            while cursor < thread.count,
                  thread[cursor].kind == .system,
                  thread[cursor].text.hasPrefix("Ekran görüntüsü alındı"),
                  thread[cursor].contactID == message.contactID {
                count += 1
                cursor += 1
            }
            var row = message
            if count > 1 { row.text = "Ekran görüntüsü alındı ×\(count)" }
            collapsed.append(row)
            index = cursor
        }
        return collapsed
    }

    static func isLightning(_ message: ChatMessage) -> Bool {
        guard ChatRenderRules.isLegacyNudge(kind: message.kind.rawValue, text: message.text) else { return false }
        if message.kind == .nudge { return true }
        return message.payloadJSON.flatMap { FeedQuoteWire.unpack(Data($0.utf8)) } == nil
    }

    static func lightningCount(_ message: ChatMessage) -> Int {
        guard let range = message.text.range(of: " ×", options: .backwards) else { return 1 }
        return Int(message.text[range.upperBound...]) ?? 1
    }

    /// Art arda gelen aynı yönlü Lightning kayıtlarını tek satırda toplar.
    static func collapseLightning(_ thread: [ChatMessage]) -> [ChatMessage] {
        var collapsed: [ChatMessage] = []
        var index = 0
        while index < thread.count {
            let message = thread[index]
            guard isLightning(message), message.status != .failed else {
                collapsed.append(message)
                index += 1
                continue
            }
            var cursor = index + 1
            while cursor < thread.count {
                let next = thread[cursor]
                guard isLightning(next), next.outgoing == message.outgoing, next.status != .failed,
                      next.contactID == message.contactID,
                      next.createdAt.timeIntervalSince(thread[cursor - 1].createdAt) < dividerGap else { break }
                cursor += 1
            }
            let count = cursor - index
            if count > 1 {
                var row = thread[cursor - 1]
                row.kind = .nudge
                row.text = "\(row.outgoing ? "Lightning gönderdin" : "Lightning gönderdi") ×\(count)"
                collapsed.append(row)
            } else {
                collapsed.append(message)
            }
            index = cursor
        }
        return collapsed
    }

    static func showsDeliveryTicks(in thread: [ChatMessage], at index: Int) -> Bool {
        guard thread.indices.contains(index) else { return false }
        let message = thread[index]
        guard message.outgoing, message.kind != .system else { return false }
        if message.status == .failed { return true }
        var cursor = index + 1
        while cursor < thread.count {
            let next = thread[cursor]
            if next.kind == .system {
                cursor += 1
                continue
            }
            return !next.outgoing
        }
        return true
    }
}

enum VoiceNoteFormat {
    static func durationLabel(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    static func fallbackBars(seed: String, count: Int = 28) -> [Float] {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return (0..<count).map { index in
            hash = hash &* 1_103_515_245 &+ 12_345 &+ UInt64(index)
            let unit = Float(hash % 1000) / 1000
            return 0.22 + unit * 0.7
        }
    }

    static func normalizedBars(_ samples: [Float], count: Int = 28) -> [Float] {
        guard !samples.isEmpty else { return fallbackBars(seed: "kode", count: count) }
        if samples.count == count { return samples.map { min(1, max(0.12, $0)) } }
        return (0..<count).map { index in
            let source = Int(Double(index) / Double(count) * Double(samples.count))
            return min(1, max(0.12, samples[min(source, samples.count - 1)]))
        }
    }
}

struct CallRecord: Identifiable, Codable, Equatable {
    var id: String
    var contactID: String
    var contactName: String
    var outgoing: Bool
    var missed: Bool
    var startedAt: Date
    var duration: TimeInterval
    var relayed: Bool
    var expiresAt: Date
}

struct InviteTicket: Codable, Equatable {
    var code: String
    var createdAt: Date
    var expiresAt: Date
}

enum ComposerMode: String, Codable, CaseIterable {
    case keyboard
    case radio
}

enum BubbleStyle: String, Codable, CaseIterable {
    case rounded
    case compact
}

enum AppThemeKind: String, Codable, CaseIterable {
    case oled
    case graphite
    case slate
    case paper
    case surprise

    var turkishName: String {
        switch self {
        case .oled: return "Saf Siyah (OLED)"
        case .graphite: return "Köz"
        case .slate: return "Gece Taşı (Slate)"
        case .paper: return "Kağıt Açık"
        case .surprise: return "Sürpriz"
        }
    }

    var isLight: Bool { self == .paper }

    var iconName: String { "AppIcon" }
}

struct GIFItem: Identifiable, Equatable {
    var id: String
    var previewUrl: String
    var thumbUrl: String
    var title: String
    var creator: String = ""

    init(_ gif: KlipyGIF) {
        id = gif.slug
        previewUrl = gif.mediaURL(KlipyRef.defaultRendition) ?? ""
        thumbUrl = gif.thumbURL ?? ""
        title = gif.title
        creator = ""
    }

    /// Stored in the message: only the KLIPY slug and rendition name.
    var sendURL: String {
        previewUrl.isEmpty ? "" : KlipyRef(slug: id).messageText
    }

    var thumbURL: String { thumbUrl.isEmpty ? previewUrl : thumbUrl }
}

struct IncomingBanner: Equatable {
    var contactID: String
    var name: String
    var preview: String
    var isNudge: Bool = false
}

struct NudgeBurstState: Equatable {
    var contactID: String
    var name: String
    var trigger: Int
    var spark: Bool = false
    var mistik: Bool = false
    var sparkCharacter: SparkCharacterID? = nil
    /// Yalnızca gelen Lightning telefon flaşını yakar.
    var received: Bool = false

    var effectiveCharacter: SparkCharacterID? {
        sparkCharacter ?? (mistik ? .mistik : nil)
    }
}

enum LockTimeout: String, Codable, CaseIterable {
    case immediately
    case oneMinute
    case fiveMinutes

    var seconds: TimeInterval {
        switch self {
        case .immediately: return 0
        case .oneMinute: return 60
        case .fiveMinutes: return 300
        }
    }

    var turkishName: String {
        switch self {
        case .immediately: return "Hemen"
        case .oneMinute: return "1 dakika"
        case .fiveMinutes: return "5 dakika"
        }
    }
}

enum PresenceStatus: String, Codable, CaseIterable {
    case online
    case away
    case dnd
    case invisible
    case offline

    static var switcherCases: [PresenceStatus] { [.online, .away, .dnd, .invisible] }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = PresenceStatus(rawValue: PresenceKind.migrate(raw).rawValue) ?? .offline
    }

    var kind: PresenceKind { PresenceKind(rawValue: rawValue) ?? .offline }

    var turkishLabel: String { kind.turkishLabel }
    var pillLabel: String { turkishLabel }
    var explanation: String { kind.explanation }

    var englishLabel: String {
        switch self {
        case .online: return "Online"
        case .away: return "Away"
        case .dnd: return "Do not disturb"
        case .invisible: return "Invisible"
        case .offline: return "Offline"
        }
    }

    var pillSymbol: String { kind.symbol }
    var semanticHex: String { kind.semanticHex }
}

enum PresenceLifecycle {
    static let idleAway: TimeInterval = PresenceRules.idleAway
    static let staleOffline: TimeInterval = 2 * 60 * 60

    static func afterActivity(current: PresenceStatus, manual: Bool) -> PresenceStatus {
        PresenceStatus(rawValue: PresenceRules.afterActivity(current: current.kind, manual: manual).rawValue) ?? current
    }

    static func afterIdle(current: PresenceStatus, idle: TimeInterval, manual: Bool, backgrounded: Bool) -> PresenceStatus {
        PresenceStatus(rawValue: PresenceRules.afterIdle(current: current.kind, idle: idle, manual: manual, backgrounded: backgrounded).rawValue) ?? current
    }

    static func displayed(reported: PresenceStatus, lastSeen: Date?, now: Date) -> PresenceStatus {
        let visible = PresenceStatus(rawValue: PresenceRules.visibleToOthers(reported.kind).rawValue) ?? reported
        guard let lastSeen else { return visible }
        // A reported online/away state stays visible. Stale last-seen only forces offline
        // when the peer already reported offline, or when we have no fresher signal.
        if visible != .offline, now.timeIntervalSince(lastSeen) < staleOffline { return visible }
        if now.timeIntervalSince(lastSeen) >= staleOffline { return .offline }
        return visible
    }
}

enum JumboEmoji {
    static func isJumbo(_ text: String) -> Bool {
        KODEEmojiIndex.jumboClusters(text) != nil
    }
}

enum AvatarPreset: String, Codable, CaseIterable, Identifiable {
    case classicOne = "classic_1"
    case classicTwo = "classic_2"
    case spark = "spark"
    case mistik = "mistik"
    case duman = "duman"
    case pera = "pera"
    case kaptan = "kaptan"
    case yanki = "yanki"
    case lop = "lop"
    case minder = "minder"
    case sakal = "sakal"

    static let standart = AvatarPreset.classicOne

    var id: String { rawValue }
    var sparkCharacter: SparkCharacterID? {
        switch self {
        case .mistik: return .mistik
        case .duman: return .duman
        case .pera: return .pera
        case .kaptan: return .kaptan
        case .yanki: return SparkRelease.isEnabled(.yanki) ? .yanki : nil
        case .lop: return .lop
        case .minder: return .minder
        case .sakal: return .sakal
        default: return nil
        }
    }
    var isFree: Bool { self == .classicOne }
    var isSparkPremium: Bool { !isFree }
    var requiredStoreItemID: String? {
        switch self {
        case .spark: return SparkStoreCatalog.sparkAvatarItemID
        case .mistik: return SparkStoreCatalog.mistikAvatarItemID
        case .duman: return SparkStoreCatalog.dumanAvatarItemID
        case .pera: return SparkStoreCatalog.peraAvatarItemID
        case .kaptan: return SparkStoreCatalog.kaptanAvatarItemID
        case .yanki: return SparkStoreCatalog.yankiAvatarItemID
        case .lop: return SparkStoreCatalog.lopAvatarItemID
        case .minder: return SparkStoreCatalog.minderAvatarItemID
        case .sakal: return SparkStoreCatalog.sakalAvatarItemID
        default: return nil
        }
    }
    var turkishLabel: String {
        switch self {
        case .classicOne: return "Klasik"
        case .classicTwo: return "Gece"
        case .spark: return "Spark"
        case .mistik: return SparkStoreCatalog.mistikCharacterName
        case .duman: return SparkStoreCatalog.dumanCharacterName
        case .pera: return SparkStoreCatalog.peraCharacterName
        case .kaptan: return SparkStoreCatalog.kaptanCharacterName
        case .yanki: return SparkStoreCatalog.yankiCharacterName
        case .lop: return SparkStoreCatalog.lopCharacterName
        case .minder: return SparkStoreCatalog.minderCharacterName
        case .sakal: return SparkStoreCatalog.sakalCharacterName
        }
    }
    var symbol: String {
        switch self {
        case .classicOne: return "person.crop.circle"
        case .classicTwo: return "moon.circle"
        case .spark: return "sparkle"
        case .mistik: return "sparkles"
        case .duman: return "flame.fill"
        case .pera: return "eyes"
        case .kaptan: return "pianokeys"
        case .yanki: return "drop.fill"
        case .lop: return "bubbles.and.sparkles.fill"
        case .minder: return "heart.circle.fill"
        case .sakal: return "cup.and.saucer.fill"
        }
    }
    var frameID: String? {
        switch self {
        case .spark: return "spark"
        case .mistik: return "mistik"
        case .duman: return SparkFrameStyle.dumanEmber.rawValue
        case .pera: return SparkFrameStyle.peraRibbon.rawValue
        case .kaptan: return SparkFrameStyle.kaptanPaperGold.rawValue
        case .yanki: return SparkFrameStyle.yankiWaterMirror.rawValue
        case .lop: return SparkFrameStyle.lopTentacle.rawValue
        case .minder: return SparkFrameStyle.minderLips.rawValue
        case .sakal: return SparkFrameStyle.sakalMandarin.rawValue
        default: return nil
        }
    }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = AvatarPreset.parse(raw)
    }

    static func parse(_ raw: String) -> AvatarPreset {
        switch raw {
        case AvatarPreset.mistik.rawValue, "mistik": return .mistik
        case AvatarPreset.duman.rawValue, "duman": return .duman
        case AvatarPreset.pera.rawValue, "pera": return .pera
        case AvatarPreset.kaptan.rawValue, "kaptan": return .kaptan
        case AvatarPreset.yanki.rawValue, "yanki": return .yanki
        case AvatarPreset.lop.rawValue: return .lop
        case AvatarPreset.minder.rawValue: return .minder
        case AvatarPreset.sakal.rawValue: return .sakal
        case AvatarPreset.spark.rawValue, "spark": return .spark
        case AvatarPreset.classicTwo.rawValue, "gece": return .classicOne
        default: return .classicOne
        }
    }
}

struct ProfileCard: Codable, Equatable {
    var nickname: String
    var presence: PresenceStatus
    var note: String
    var avatarPreset: String
}

struct ProfileState: Codable, Equatable {
    var displayName: String = ""
    var statusText: String = "Çevrimiçi"
    var presenceNote: String = ""
    var presenceManual: Bool = false
    var presenceExpiresAt: Date? = nil
    var bio: String = ProfileNotes.slogan
    var notes: [String] = [ProfileNotes.slogan, "", ""]
    var selectedNoteIndex: Int = 0
    var avatarSymbol: String = "person.crop.circle"
    var photoFile: String? = nil
    var presence: PresenceStatus = .online
    var avatarPreset: AvatarPreset = .classicOne
    var avatarAnimated: Bool = true
    var profileCoverEnabled: Bool = true
    var profileCoverStyle: String? = nil
    var callWallpaperEnabled: Bool = true
    var callWallpaperStyle: String? = nil
    var mistikFrameStyle: String = MistikFrameStyle.prismatic.rawValue
    var mistikInviteCardStyle: String = MistikInviteCardStyle.prism.rawValue
    var dumanFrameStyle: String = SparkFrameStyle.dumanEmber.rawValue
    var dumanInviteCardStyle: String = SparkInviteCardStyle.dumanEmber.rawValue
    var peraFrameStyle: String = SparkFrameStyle.peraRibbon.rawValue
    var peraInviteCardStyle: String = SparkInviteCardStyle.peraRibbon.rawValue
    var kaptanFrameStyle: String = SparkFrameStyle.kaptanPaperGold.rawValue
    var kaptanInviteCardStyle: String = SparkInviteCardStyle.kaptanOrigami.rawValue
    var yankiFrameStyle: String = SparkFrameStyle.yankiWaterMirror.rawValue
    var yankiInviteCardStyle: String = SparkInviteCardStyle.yankiMirror.rawValue
    /// Kaptan Tuş büyük profil avatarı: false = kayık sahnesi, true = piyano sahnesi (dokununca değişir ve kaydedilir).
    var kaptanPianoScene: Bool = false
    /// ÖZEL karakter başına seçili poz indeksi (anahtar: SparkCharacterID.rawValue).
    var ozelPoses: [String: Int] = [:]
    /// ÖZEL karakter başına seçili çerçeve.
    var ozelFrameStyles: [String: String] = [:]
    /// ÖZEL karakter başına seçili davet kartı.
    var ozelInviteCardStyles: [String: String] = [:]
    var setupComplete: Bool = false
    /// Öne çıkan yüz: "avatar" ya da "photo".
    var frontFace: String? = nil

    func frameStyle(for character: SparkCharacterID) -> SparkFrameStyle {
        switch character {
        case .mistik: return SparkFrameStyle.resolved(mistikFrameStyle, for: .mistik)
        case .duman: return SparkFrameStyle.resolved(dumanFrameStyle, for: .duman)
        case .pera: return SparkFrameStyle.resolved(peraFrameStyle, for: .pera)
        case .kaptan: return SparkFrameStyle.resolved(kaptanFrameStyle, for: .kaptan)
        case .yanki: return SparkFrameStyle.resolved(yankiFrameStyle, for: .yanki)
        case .lop, .minder, .sakal: return SparkFrameStyle.resolved(ozelFrameStyles[character.rawValue], for: character)
        }
    }

    func inviteCardStyle(for character: SparkCharacterID) -> SparkInviteCardStyle {
        switch character {
        case .mistik: return SparkInviteCardStyle.resolved(mistikInviteCardStyle)
        case .duman: return SparkInviteCardStyle.resolved(dumanInviteCardStyle)
        case .pera: return SparkInviteCardStyle.resolved(peraInviteCardStyle)
        case .kaptan: return SparkInviteCardStyle.resolved(kaptanInviteCardStyle)
        case .yanki: return SparkInviteCardStyle.resolved(yankiInviteCardStyle)
        case .lop, .minder, .sakal:
            return SparkInviteCardStyle.resolved(ozelInviteCardStyles[character.rawValue] ?? character.defaultInviteCardStyle.rawValue)
        }
    }

    func ozelPose(for character: SparkCharacterID) -> Int {
        OzelSparkPose.resolved(ozelPoses[character.rawValue], for: character)?.index ?? 0
    }

    var effectiveAvatarPose: Int? {
        guard let ch = avatarPreset.sparkCharacter, ch.isOzel else { return nil }
        return ozelPose(for: ch)
    }

    var effectiveAvatarFrame: String? {
        if let ch = avatarPreset.sparkCharacter {
            return frameStyle(for: ch).rawValue
        }
        return avatarPreset.frameID
    }

    func effectiveProfileCover(ownedItems: Set<String>) -> SparkProfileCoverStyle? {
        guard let ch = avatarPreset.sparkCharacter else { return nil }
        return SparkProfileCoverStyle.effectiveForOwner(
            selected: profileCoverStyle,
            enabled: profileCoverEnabled,
            activeCharacter: ch,
            ownedItems: ownedItems
        )
    }

    func effectiveCallWallpaper(ownedItems: Set<String>) -> SparkCallWallpaperStyle? {
        SparkCallWallpaperStyle.effectiveForOwner(
            selected: callWallpaperStyle,
            enabled: callWallpaperEnabled,
            activeCharacter: avatarPreset.sparkCharacter,
            ownedItems: ownedItems
        )
    }
    var nowPlaying: NowPlayingTrack? = nil
    var lastSeenAt: Date? = nil

    enum CodingKeys: String, CodingKey {
        case displayName, statusText, bio, avatarSymbol, photoFile, presence, avatarPreset, avatarAnimated, setupComplete, nowPlaying, lastSeenAt
        case presenceNote, presenceManual, presenceExpiresAt, notes, selectedNoteIndex
        case mistikFrameStyle, mistikInviteCardStyle, dumanFrameStyle, dumanInviteCardStyle, peraFrameStyle, peraInviteCardStyle, kaptanFrameStyle, kaptanInviteCardStyle, yankiFrameStyle, yankiInviteCardStyle
        case profileCoverEnabled, profileCoverStyle, callWallpaperEnabled, callWallpaperStyle
        case kaptanPianoScene
        case ozelPoses, ozelFrameStyles, ozelInviteCardStyles
        case frontFace
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        statusText = try c.decodeIfPresent(String.self, forKey: .statusText) ?? "Çevrimiçi"
        presenceNote = try c.decodeIfPresent(String.self, forKey: .presenceNote) ?? ""
        presenceManual = try c.decodeIfPresent(Bool.self, forKey: .presenceManual) ?? false
        presenceExpiresAt = try c.decodeIfPresent(Date.self, forKey: .presenceExpiresAt)
        let storedBio = try c.decodeIfPresent(String.self, forKey: .bio) ?? ""
        notes = ProfileNotes.sanitized(try c.decodeIfPresent([String].self, forKey: .notes) ?? [], bio: storedBio)
        selectedNoteIndex = try c.decodeIfPresent(Int.self, forKey: .selectedNoteIndex) ?? 0
        bio = ProfileNotes.shown(notes: notes, selected: selectedNoteIndex, bio: storedBio)
        avatarSymbol = try c.decodeIfPresent(String.self, forKey: .avatarSymbol) ?? "person.crop.circle"
        photoFile = try c.decodeIfPresent(String.self, forKey: .photoFile)
        presence = try c.decodeIfPresent(PresenceStatus.self, forKey: .presence) ?? .online
        avatarPreset = try c.decodeIfPresent(AvatarPreset.self, forKey: .avatarPreset) ?? .classicOne
        avatarAnimated = try c.decodeIfPresent(Bool.self, forKey: .avatarAnimated) ?? true
        profileCoverEnabled = try c.decodeIfPresent(Bool.self, forKey: .profileCoverEnabled) ?? true
        profileCoverStyle = try c.decodeIfPresent(String.self, forKey: .profileCoverStyle)
        callWallpaperEnabled = try c.decodeIfPresent(Bool.self, forKey: .callWallpaperEnabled) ?? true
        callWallpaperStyle = try c.decodeIfPresent(String.self, forKey: .callWallpaperStyle)
        mistikFrameStyle = try c.decodeIfPresent(String.self, forKey: .mistikFrameStyle) ?? MistikFrameStyle.prismatic.rawValue
        mistikInviteCardStyle = try c.decodeIfPresent(String.self, forKey: .mistikInviteCardStyle) ?? MistikInviteCardStyle.prism.rawValue
        dumanFrameStyle = try c.decodeIfPresent(String.self, forKey: .dumanFrameStyle) ?? SparkFrameStyle.dumanEmber.rawValue
        dumanInviteCardStyle = try c.decodeIfPresent(String.self, forKey: .dumanInviteCardStyle) ?? SparkInviteCardStyle.dumanEmber.rawValue
        peraFrameStyle = try c.decodeIfPresent(String.self, forKey: .peraFrameStyle) ?? SparkFrameStyle.peraRibbon.rawValue
        peraInviteCardStyle = try c.decodeIfPresent(String.self, forKey: .peraInviteCardStyle) ?? SparkInviteCardStyle.peraRibbon.rawValue
        kaptanFrameStyle = try c.decodeIfPresent(String.self, forKey: .kaptanFrameStyle) ?? SparkFrameStyle.kaptanPaperGold.rawValue
        kaptanInviteCardStyle = try c.decodeIfPresent(String.self, forKey: .kaptanInviteCardStyle) ?? SparkInviteCardStyle.kaptanOrigami.rawValue
        yankiFrameStyle = try c.decodeIfPresent(String.self, forKey: .yankiFrameStyle) ?? SparkFrameStyle.yankiWaterMirror.rawValue
        yankiInviteCardStyle = try c.decodeIfPresent(String.self, forKey: .yankiInviteCardStyle) ?? SparkInviteCardStyle.yankiMirror.rawValue
        kaptanPianoScene = try c.decodeIfPresent(Bool.self, forKey: .kaptanPianoScene) ?? false
        ozelPoses = try c.decodeIfPresent([String: Int].self, forKey: .ozelPoses) ?? [:]
        ozelFrameStyles = try c.decodeIfPresent([String: String].self, forKey: .ozelFrameStyles) ?? [:]
        ozelInviteCardStyles = try c.decodeIfPresent([String: String].self, forKey: .ozelInviteCardStyles) ?? [:]
        setupComplete = try c.decodeIfPresent(Bool.self, forKey: .setupComplete) ?? false
        frontFace = try c.decodeIfPresent(String.self, forKey: .frontFace)
        nowPlaying = try c.decodeIfPresent(NowPlayingTrack.self, forKey: .nowPlaying)
        lastSeenAt = try c.decodeIfPresent(Date.self, forKey: .lastSeenAt)
    }

    func sharedProfile(
        photoJPEG: Data?,
        shareAvatar: Bool,
        shareAbout: Bool,
        hideNowPlaying: Bool = false,
        hideLastSeen: Bool = false,
        ownedSparkItems: Set<String> = []
    ) -> SharedProfile {
        let activeCover = effectiveProfileCover(ownedItems: ownedSparkItems)
        let activeCallTheme = effectiveCallWallpaper(ownedItems: ownedSparkItems)
        let isSparkChar = avatarPreset.sparkCharacter != nil
        var shared = ProfilePrivacy.outgoing(
            displayName: displayName,
            bio: ProfileNotes.shown(notes: notes, selected: selectedNoteIndex, bio: bio),
            presence: PresenceRules.visibleToOthers(presence.kind).rawValue,
            avatarStyle: avatarPreset.rawValue,
            avatarFrame: effectiveAvatarFrame,
            avatarAnimated: avatarAnimated,
            profileCoverStyle: activeCover?.rawValue,
            profileCoverEnabled: isSparkChar ? (activeCover != nil) : false,
            callWallpaperStyle: activeCallTheme?.rawValue,
            callWallpaperEnabled: activeCallTheme != nil,
            photoJPEG: photoJPEG,
            shareAvatar: shareAvatar,
            shareAbout: shareAbout,
            nowPlaying: nowPlaying,
            hideNowPlaying: hideNowPlaying,
            lastSeen: hideLastSeen ? nil : (lastSeenAt ?? Date()).timeIntervalSince1970
        )
        if shareAvatar {
            shared.avatarPose = effectiveAvatarPose
            shared.frontFace = ProfileFace.resolved(preset: avatarPreset.rawValue, choice: frontFace).rawValue
        }
        return shared
    }
}

struct KODESettings: Codable, Equatable {
    var theme: AppThemeKind = .graphite
    var accentHex: String = "2DD4BF"
    var language: String = "system"
    var biometricLock: Bool = false
    var pinLock: Bool = false
    var lockTimeout: LockTimeout = .immediately
    var hideAppSwitcher: Bool = true
    var screenshotAlerts: Bool = true
    var readReceipts: Bool = true
    var hideLastSeen: Bool = false
    var hideUsername: Bool = false
    var linkPreviews: Bool = true
    var mediaAutoDownload: Bool = true
    var radioAutoPlay: Bool = true
    var notifyLikes: Bool = true
    var notifyMentions: Bool = true
    var cameraDefaultOn: Bool = false
    var preferSpeaker: Bool = false
    var typingIndicator: Bool = true
    var shareAvatar: Bool = true
    var shareAbout: Bool = true
    var hideNowPlaying: Bool = false
    /// Lets friends refresh this account's Spotify status with a short-lived access token.
    var spotifyFriendRefresh: Bool = false
    var nowPlayingSource: String = "off"
    var lastFmUsername: String = ""
    var spotifyClientID: String = ""
    var feedChannels: [String] = []
    var blockUnknownInvites: Bool = false
    var defaultDestruct: DestructInterval = .twentyFourHours
    var voiceRule: VoiceDestructRule = .afterListenThenReply
    var callLogRule: CallLogDestructRule = .twentyFourHours
    var forceTURN: Bool = true
    var lowData: Bool = false
    var relayURL: String = RelayConfig.baseURL
    var demoMode: Bool = false
    var coverTraffic: Bool = false
    var nudgeEnabled: Bool = true
    var nudgeSpamGuard: Bool = true
    var shakeAnimation: Bool = true
    var hapticPattern: Bool = true
    var radioClickHaptic: Bool = true
    var radioChirp: Bool = false
    var defaultComposer: ComposerMode = .keyboard
    var liveRadio: Bool = true
    var proximityEarpiece: Bool = true
    var bubbleStyle: BubbleStyle = .rounded
    var fontSize: Double = 16
    var enterToSend: Bool = false
    var viewOnceDefault: Bool = true
    var stripEXIF: Bool = true
    var hideNotificationPreview: Bool = true
    var quietHours: Bool = false
    var callNotifications: Bool = true
    var disablePredictiveKeyboard: Bool = true
    var boldText: Bool = false
    var chatBackground: String = "aurora"
    var bubbleDensity: String = "comfortable"
    var groupMessages: Bool = true
    var reduceMotion: Bool = false
    /// Güç tasarrufu. Eski `reduceMotion` tercihi buraya taşınır.
    var powerSaving: Bool = false
    var kodeEmoji: Bool = true

    enum CodingKeys: String, CodingKey {
        case theme, accentHex, language, biometricLock, pinLock, lockTimeout
        case hideAppSwitcher, screenshotAlerts, readReceipts, hideLastSeen, typingIndicator
        case linkPreviews, mediaAutoDownload, radioAutoPlay, notifyLikes, notifyMentions, cameraDefaultOn, preferSpeaker
        case shareAvatar, shareAbout, hideNowPlaying, spotifyFriendRefresh, nowPlayingSource, lastFmUsername, spotifyClientID, feedChannels
        case blockUnknownInvites, defaultDestruct, voiceRule
        case callLogRule, forceTURN, lowData, relayURL, demoMode, coverTraffic
        case nudgeEnabled, nudgeSpamGuard, shakeAnimation, hapticPattern
        case radioClickHaptic, radioChirp, defaultComposer, liveRadio, proximityEarpiece
        case bubbleStyle, fontSize, enterToSend, viewOnceDefault, stripEXIF
        case hideNotificationPreview, quietHours, callNotifications
        case disablePredictiveKeyboard, hideUsername
        case boldText, chatBackground, bubbleDensity, groupMessages, reduceMotion, powerSaving, kodeEmoji
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(AppThemeKind.self, forKey: .theme) ?? .graphite
        accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "2DD4BF"
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? "system"
        biometricLock = try c.decodeIfPresent(Bool.self, forKey: .biometricLock) ?? false
        pinLock = try c.decodeIfPresent(Bool.self, forKey: .pinLock) ?? false
        lockTimeout = try c.decodeIfPresent(LockTimeout.self, forKey: .lockTimeout) ?? .immediately
        hideAppSwitcher = try c.decodeIfPresent(Bool.self, forKey: .hideAppSwitcher) ?? true
        screenshotAlerts = try c.decodeIfPresent(Bool.self, forKey: .screenshotAlerts) ?? true
        readReceipts = try c.decodeIfPresent(Bool.self, forKey: .readReceipts) ?? true
        hideLastSeen = try c.decodeIfPresent(Bool.self, forKey: .hideLastSeen) ?? false
        linkPreviews = try c.decodeIfPresent(Bool.self, forKey: .linkPreviews) ?? true
        mediaAutoDownload = try c.decodeIfPresent(Bool.self, forKey: .mediaAutoDownload) ?? true
        radioAutoPlay = try c.decodeIfPresent(Bool.self, forKey: .radioAutoPlay) ?? true
        notifyLikes = try c.decodeIfPresent(Bool.self, forKey: .notifyLikes) ?? true
        notifyMentions = try c.decodeIfPresent(Bool.self, forKey: .notifyMentions) ?? true
        cameraDefaultOn = try c.decodeIfPresent(Bool.self, forKey: .cameraDefaultOn) ?? false
        preferSpeaker = try c.decodeIfPresent(Bool.self, forKey: .preferSpeaker) ?? false
        typingIndicator = try c.decodeIfPresent(Bool.self, forKey: .typingIndicator) ?? true
        shareAvatar = try c.decodeIfPresent(Bool.self, forKey: .shareAvatar) ?? true
        shareAbout = try c.decodeIfPresent(Bool.self, forKey: .shareAbout) ?? true
        hideNowPlaying = try c.decodeIfPresent(Bool.self, forKey: .hideNowPlaying) ?? false
        spotifyFriendRefresh = try c.decodeIfPresent(Bool.self, forKey: .spotifyFriendRefresh) ?? false
        nowPlayingSource = try c.decodeIfPresent(String.self, forKey: .nowPlayingSource) ?? "off"
        lastFmUsername = try c.decodeIfPresent(String.self, forKey: .lastFmUsername) ?? ""
        spotifyClientID = try c.decodeIfPresent(String.self, forKey: .spotifyClientID) ?? ""
        feedChannels = try c.decodeIfPresent([String].self, forKey: .feedChannels) ?? []
        blockUnknownInvites = try c.decodeIfPresent(Bool.self, forKey: .blockUnknownInvites) ?? false
        defaultDestruct = try c.decodeIfPresent(DestructInterval.self, forKey: .defaultDestruct) ?? .twentyFourHours
        voiceRule = try c.decodeIfPresent(VoiceDestructRule.self, forKey: .voiceRule) ?? .afterListenThenReply
        callLogRule = try c.decodeIfPresent(CallLogDestructRule.self, forKey: .callLogRule) ?? .twentyFourHours
        forceTURN = try c.decodeIfPresent(Bool.self, forKey: .forceTURN) ?? true
        lowData = try c.decodeIfPresent(Bool.self, forKey: .lowData) ?? false
        relayURL = try c.decodeIfPresent(String.self, forKey: .relayURL) ?? RelayConfig.baseURL
        demoMode = try c.decodeIfPresent(Bool.self, forKey: .demoMode) ?? false
        coverTraffic = try c.decodeIfPresent(Bool.self, forKey: .coverTraffic) ?? false
        nudgeEnabled = try c.decodeIfPresent(Bool.self, forKey: .nudgeEnabled) ?? true
        nudgeSpamGuard = try c.decodeIfPresent(Bool.self, forKey: .nudgeSpamGuard) ?? true
        shakeAnimation = try c.decodeIfPresent(Bool.self, forKey: .shakeAnimation) ?? true
        hapticPattern = try c.decodeIfPresent(Bool.self, forKey: .hapticPattern) ?? true
        radioClickHaptic = try c.decodeIfPresent(Bool.self, forKey: .radioClickHaptic) ?? true
        radioChirp = try c.decodeIfPresent(Bool.self, forKey: .radioChirp) ?? false
        defaultComposer = try c.decodeIfPresent(ComposerMode.self, forKey: .defaultComposer) ?? .keyboard
        liveRadio = try c.decodeIfPresent(Bool.self, forKey: .liveRadio) ?? true
        proximityEarpiece = try c.decodeIfPresent(Bool.self, forKey: .proximityEarpiece) ?? true
        bubbleStyle = try c.decodeIfPresent(BubbleStyle.self, forKey: .bubbleStyle) ?? .rounded
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 16
        enterToSend = try c.decodeIfPresent(Bool.self, forKey: .enterToSend) ?? false
        viewOnceDefault = try c.decodeIfPresent(Bool.self, forKey: .viewOnceDefault) ?? true
        stripEXIF = try c.decodeIfPresent(Bool.self, forKey: .stripEXIF) ?? true
        hideNotificationPreview = try c.decodeIfPresent(Bool.self, forKey: .hideNotificationPreview) ?? true
        quietHours = try c.decodeIfPresent(Bool.self, forKey: .quietHours) ?? false
        callNotifications = try c.decodeIfPresent(Bool.self, forKey: .callNotifications) ?? true
        disablePredictiveKeyboard = try c.decodeIfPresent(Bool.self, forKey: .disablePredictiveKeyboard) ?? true
        hideUsername = try c.decodeIfPresent(Bool.self, forKey: .hideUsername) ?? false
        boldText = try c.decodeIfPresent(Bool.self, forKey: .boldText) ?? false
        chatBackground = try c.decodeIfPresent(String.self, forKey: .chatBackground) ?? "aurora"
        bubbleDensity = try c.decodeIfPresent(String.self, forKey: .bubbleDensity) ?? "comfortable"
        groupMessages = try c.decodeIfPresent(Bool.self, forKey: .groupMessages) ?? true
        reduceMotion = try c.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? false
        powerSaving = try c.decodeIfPresent(Bool.self, forKey: .powerSaving) ?? reduceMotion
        reduceMotion = powerSaving
        kodeEmoji = try c.decodeIfPresent(Bool.self, forKey: .kodeEmoji) ?? true
    }
}

enum SASEmoji {
    static let table = ["Kalkan", "Kuzgun", "Çınar", "Lale", "Pusula", "Kule", "Nehir", "Yıldız"]

    static func pair(from safetyHex: String) -> [String] {
        let cleaned = safetyHex.replacingOccurrences(of: " ", with: "")
        guard cleaned.count >= 4 else { return ["Kalkan", "Yıldız"] }
        let a = Int(cleaned.prefix(2), radix: 16) ?? 0
        let b = Int(cleaned.dropFirst(2).prefix(2), radix: 16) ?? 1
        return [table[a % table.count], table[b % table.count]]
    }
}
