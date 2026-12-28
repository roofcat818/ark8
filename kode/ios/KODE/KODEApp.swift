import SwiftUI
import UIKit
import UserNotifications

final class KODEAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async { application.registerForRemoteNotifications() }
        }
        VoIPPushRegistry.shared.start()
        return true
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
                    if phase == .active, model.onboarded, model.backupPendingRestore {
                        Task { _ = await model.retryPendingBackupRestore() }
                    }
                }
        }
    }
}
