import ActivityKit
import AppIntents
import Foundation

struct ScreenShareAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var peerName: String
    }

    var callID: String
}

struct StopScreenShareIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Durdur"
    static var description = IntentDescription("KODE ekran paylaşımını durdurur.")

    func perform() async throws -> some IntentResult {
        // Widgets may ship without the App Group. Darwin is the stop path the app already observes.
        ScreenShareIPC.defaults()?.set(true, forKey: ScreenShareIPC.defaultsStopKey)
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(ScreenShareIPC.darwinStop),
            nil,
            nil,
            true
        )
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(ScreenShareIPC.darwinState),
            nil,
            nil,
            true
        )
        return .result()
    }
}
