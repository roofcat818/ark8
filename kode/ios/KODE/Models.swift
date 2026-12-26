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

    var publicIdentity: IdentityPublic {
        IdentityPublic(agreement: agreementPub, signing: signingPub)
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

struct ProfileState: Codable, Equatable {
    var displayName: String = "Ben"
    var statusText: String = "İz bırakmam."
    var bio: String = ""
    var avatarSymbol: String = "circle.hexagongrid.fill"
    var photoFile: String? = nil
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
