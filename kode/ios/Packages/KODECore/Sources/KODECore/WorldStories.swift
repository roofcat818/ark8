import Foundation

public enum WorldStories {
    public static let ttl: TimeInterval = 12 * 60 * 60
    public static let dailyLimit = 10
    public static let hideAfterReports = 3
    public static let maxBytes = 1_200_000
    public static let pageSize = 8
    public static let reasons = ["uygunsuz", "taciz", "spam", "siddet", "diger"]

    public static func turkishReason(_ reason: String) -> String {
        switch reason {
        case "uygunsuz": return "Uygunsuz içerik"
        case "taciz": return "Taciz"
        case "spam": return "Spam"
        case "siddet": return "Şiddet"
        default: return "Diğer"
        }
    }
}
