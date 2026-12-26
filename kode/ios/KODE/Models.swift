import Foundation
import KODECore

enum DeliveryStatus: String, Codable {
    case sending, sent, delivered, read, failed
}

enum MessageKind: String, Codable {
    case text, voice, nudge, viewOncePhoto, viewOnceVideo, system, destructedVoice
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
    var avatarPreset: String = "anonim"
    var isInitiator: Bool = true
    var inboxToken: String = ""

    var publicIdentity: IdentityPublic {
        IdentityPublic(agreement: agreementPub, signing: signingPub)
    }

    var shownName: String {
        let local = localNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if !local.isEmpty { return local }
        let remote = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remote.isEmpty && remote != id { return remote }
        return id
    }

    enum CodingKeys: String, CodingKey {
        case id, displayName, statusText, agreementPub, signingPub, verified, blockedUnknown, isDemo
        case localNickname, archived, blocked, avatarPreset, isInitiator, inboxToken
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
        inboxToken: String = ""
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
        self.isInitiator = isInitiator
        self.inboxToken = inboxToken.isEmpty ? BlindMailbox.inboxTokenHex(agreementPublic: agreementPub) : inboxToken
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
        avatarPreset = try c.decodeIfPresent(String.self, forKey: .avatarPreset) ?? "anonim"
        isInitiator = try c.decodeIfPresent(Bool.self, forKey: .isInitiator) ?? true
        let storedInbox = try c.decodeIfPresent(String.self, forKey: .inboxToken) ?? ""
        inboxToken = storedInbox.isEmpty ? BlindMailbox.inboxTokenHex(agreementPublic: agreementPub) : storedInbox
    }

    var resolvedInbox: String {
        inboxToken.isEmpty ? BlindMailbox.inboxTokenHex(agreementPublic: agreementPub) : inboxToken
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

    enum CodingKeys: String, CodingKey {
        case id, contactID, kind, text, audioFile, mediaFile, outgoing
        case createdAt, expiresAt, status, replyTo, reaction, listened, collapsed
        case duration, waveform, viewOnceOpened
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
        viewOnceOpened: Bool = false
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

    var turkishName: String {
        switch self {
        case .oled: return "Saf Siyah (OLED)"
        case .graphite: return "Grafit Koyu"
        case .slate: return "Gece Taşı (Slate)"
        case .paper: return "Kağıt Açık"
        }
    }

    var isLight: Bool { self == .paper }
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
    case available
    case busy
    case invisible
    case offline

    static var switcherCases: [PresenceStatus] { [.online, .available, .busy, .invisible] }

    var turkishLabel: String {
        switch self {
        case .online: return "Çevrimiçi"
        case .available: return "Müsait"
        case .busy: return "Meşgul"
        case .invisible: return "Görünmez"
        case .offline: return "Çevrimdışı"
        }
    }

    var pillLabel: String { turkishLabel }

    var englishLabel: String {
        switch self {
        case .online: return "Online"
        case .available: return "Available"
        case .busy: return "Busy"
        case .invisible: return "Invisible"
        case .offline: return "Offline"
        }
    }

    var pillSymbol: String {
        switch self {
        case .online: return "circle.fill"
        case .available: return "checkmark.circle.fill"
        case .busy: return "minus.circle.fill"
        case .invisible: return "eye.slash.fill"
        case .offline: return "circle"
        }
    }
}

enum AvatarPreset: String, Codable, CaseIterable, Identifiable {
    case woman
    case man
    case anonim

    var id: String { rawValue }
    var turkishLabel: String {
        switch self {
        case .woman: return "Kadın"
        case .man: return "Erkek"
        case .anonim: return "Anonim"
        }
    }
    var symbol: String {
        switch self {
        case .woman: return "person.crop.circle"
        case .man: return "person.crop.square"
        case .anonim: return "circle.hexagongrid.fill"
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
    var statusText: String = "Müsait"
    var bio: String = ""
    var avatarSymbol: String = "circle.hexagongrid.fill"
    var photoFile: String? = nil
    var presence: PresenceStatus = .available
    var avatarPreset: AvatarPreset = .anonim
    var setupComplete: Bool = false

    enum CodingKeys: String, CodingKey {
        case displayName, statusText, bio, avatarSymbol, photoFile, presence, avatarPreset, setupComplete
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        statusText = try c.decodeIfPresent(String.self, forKey: .statusText) ?? "Müsait"
        bio = try c.decodeIfPresent(String.self, forKey: .bio) ?? ""
        avatarSymbol = try c.decodeIfPresent(String.self, forKey: .avatarSymbol) ?? "circle.hexagongrid.fill"
        photoFile = try c.decodeIfPresent(String.self, forKey: .photoFile)
        presence = try c.decodeIfPresent(PresenceStatus.self, forKey: .presence) ?? .available
        avatarPreset = try c.decodeIfPresent(AvatarPreset.self, forKey: .avatarPreset) ?? .anonim
        setupComplete = try c.decodeIfPresent(Bool.self, forKey: .setupComplete) ?? false
    }

    var card: ProfileCard {
        ProfileCard(
            nickname: displayName,
            presence: presence,
            note: bio.isEmpty ? statusText : bio,
            avatarPreset: avatarPreset.rawValue
        )
    }
}

struct KODESettings: Codable, Equatable {
    var theme: AppThemeKind = .graphite
    var accentHex: String = "C81E32"
    var language: String = "system"
    var biometricLock: Bool = false
    var pinLock: Bool = false
    var lockTimeout: LockTimeout = .immediately
    var hideAppSwitcher: Bool = true
    var screenshotAlerts: Bool = true
    var readReceipts: Bool = true
    var typingIndicator: Bool = true
    var blockUnknownInvites: Bool = false
    var defaultDestruct: DestructInterval = .twentyFourHours
    var voiceRule: VoiceDestructRule = .afterListenThenReply
    var callLogRule: CallLogDestructRule = .twentyFourHours
    var forceTURN: Bool = true
    var lowData: Bool = false
    var relayURL: String = "https://kode-relay.apps.grok.bot"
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
    var alternateIcon: String = "AppIcon"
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
