import KODECore
import SwiftUI
import UIKit
import UserNotifications

/// Bridges standard APNs device token registration and foreground/tap notification handling.
final class PushNotificationBridge: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PushNotificationBridge()
    private(set) var latestToken = ""
    var onToken: ((String) -> Void)?
    var onTap: ((String?) -> Void)?

    func configure(application: UIApplication) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async {
                application.registerForRemoteNotifications()
            }
        }
    }

    func refreshRegistration(application: UIApplication = .shared) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                DispatchQueue.main.async {
                    application.registerForRemoteNotifications()
                }
            default:
                break
            }
        }
    }

    func handleDeviceToken(_ deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        guard !hex.isEmpty else { return }
        latestToken = hex
        onToken?(hex)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let isActive = UIApplication.shared.applicationState == .active
        if PushNotificationRules.shouldPresentSystemBanner(isAppActive: isActive) {
            completionHandler([.banner, .list, .sound, .badge])
        } else {
            completionHandler([])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let kind = response.notification.request.content.userInfo["kodeKind"] as? String
        onTap?(kind)
        completionHandler()
    }
}

final class KODEAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        PushNotificationBridge.shared.configure(application: application)
        VoIPPushRegistry.shared.start()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushNotificationBridge.shared.handleDeviceToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        _ = error
    }
}

@main
struct KODEApp: App {
    @UIApplicationDelegateAdaptor(KODEAppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Hardening.applyProcessWide()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environment(\.locale, model.language.locale)
                .environment(\.layoutDirection, model.layoutDirection)
                .environment(\.colorScheme, model.settings.theme.isLight ? .light : .dark)
                .id(model.settings.language)
                .onAppear {
                    model.applyInterfaceStyle()
                    if ProcessInfo.processInfo.arguments.contains("-KODEScreenshotDemo") {
                        model.ensureDemoPeer()
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEAlanDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo") {
                        model.ensureAlanScreenshotDemo()
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEDestroyDemo") {
                        model.ensureDestroyScreenshotDemo()
                    }
                    if let route = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-KODESettings=") }) {
                        model.ensureDestroyScreenshotDemo()
                        model.pendingSettingsRoute = String(route.dropFirst("-KODESettings=".count))
                    }
                }
                .onOpenURL { url in
                    model.handleOpenURL(url)
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL {
                        model.handleOpenURL(url)
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active, model.settings.hideAppSwitcher {
                        model.switcherShield = true
                    } else if phase == .active, !model.locked {
                        model.switcherShield = false
                    }
                    if phase == .active {
                        model.handleAppBecameActive()
                    }
                    if phase == .active, model.onboarded, model.backupPendingRestore {
                        Task { _ = await model.retryPendingBackupRestore() }
                    }
                }
        }
    }
}
