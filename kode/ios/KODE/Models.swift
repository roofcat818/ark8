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
        case localNickname, archived, blocked, avatarPreset, isInitiator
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
        isInitiator: Bool = true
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
    case available
    case busy
    case invisible
    case offline

    var turkishLabel: String {
        switch self {
        case .available: return "Müsait"
        case .busy: return "Meşgul"
        case .invisible: return "Görünmez"
        case .offline: return "Çevrimdışı"
        }
    }

    var pillLabel: String {
        switch self {
        case .available: return "Çevrimiçi"
        case .busy: return "Meşgul"
        case .invisible: return "Görünmez"
        case .offline: return "Çevrimdışı"
        }
    }

    var pillSymbol: String {
        switch self {
        case .available: return "circle.fill"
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
