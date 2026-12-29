import Foundation

public enum PresenceKind: String, Codable, Sendable, CaseIterable {
    case online
    case away
    case dnd
    case invisible
    case offline

    public static func migrate(_ raw: String) -> PresenceKind {
        switch raw {
        case "available": return .online
        case "busy": return .dnd
        default: return PresenceKind(rawValue: raw) ?? .offline
        }
    }

    public var turkishLabel: String {
        switch self {
        case .online: return "Çevrimiçi"
        case .away: return "Uzakta"
        case .dnd: return "Rahatsız etmeyin"
        case .invisible: return "Görünmez"
        case .offline: return "Çevrimdışı"
        }
    }

    public var explanation: String {
        switch self {
        case .online: return "Kişilerin seni çevrimiçi görür."
        case .away: return "Bir süredir uygulamada değilsin."
        case .dnd: return "Bildirimler sessiz, aramalar çalmaz."
        case .invisible: return "Başkalarına çevrimdışı görünürsün."
        case .offline: return "Şu an bağlı değil."
        }
    }

    public var symbol: String {
        switch self {
        case .online: return "circle.fill"
        case .away: return "moon.fill"
        case .dnd: return "minus.circle.fill"
        case .invisible, .offline: return "circle"
        }
    }

    public var semanticHex: String {
        switch self {
        case .online: return "5FD3B3"
        case .away: return "FFB36B"
        case .dnd: return "FF5A6E"
        case .invisible: return "9B8CFF"
        case .offline: return "8A90B0"
        }
    }

    public static var pickerCases: [PresenceKind] { [.online, .away, .dnd, .invisible] }
}

public enum PresenceDuration: String, Codable, Sendable, CaseIterable {
    case oneHour
    case today
    case untilChanged

    public var turkishLabel: String {
        switch self {
        case .oneHour: return "1 saat"
        case .today: return "Bugün"
        case .untilChanged: return "Ben değiştirene kadar"
        }
    }

    public func expiry(from now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .oneHour: return now.addingTimeInterval(60 * 60)
        case .today: return calendar.date(bySettingHour: 23, minute: 59, second: 59, of: now)
        case .untilChanged: return nil
        }
    }
}

public enum PresenceRules {
    public static let idleAway: TimeInterval = 10 * 60
    public static let noteLimit = 40

    public static func clampNote(_ raw: String) -> String {
        String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(noteLimit))
    }

    public static func afterActivity(current: PresenceKind, manual: Bool) -> PresenceKind {
        if manual { return current }
        return current == .away ? .online : current
    }

    public static func afterIdle(current: PresenceKind, idle: TimeInterval, manual: Bool, backgrounded: Bool) -> PresenceKind {
        if manual { return current }
        if current == .online, backgrounded || idle >= idleAway { return .away }
        return current
    }

    public static func visibleToOthers(_ kind: PresenceKind) -> PresenceKind {
        kind == .invisible ? .offline : kind
    }

    public static func shouldRingIncomingCall(local: PresenceKind) -> Bool {
        local != .dnd
    }

    public static func shouldNotify(local: PresenceKind) -> Bool {
        local != .dnd
    }

    public static func manualExpired(expiresAt: Date?, now: Date) -> Bool {
        guard let expiresAt else { return false }
        return now >= expiresAt
    }
}
