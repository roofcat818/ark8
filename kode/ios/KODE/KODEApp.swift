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
    var onTapUserInfo: (([AnyHashable: Any]) -> Void)?
    var onQuickReply: (([AnyHashable: Any], String, @escaping () -> Void) -> Void)?
    var onBackgroundPush: (([AnyHashable: Any], @escaping (UIBackgroundFetchResult) -> Void) -> Void)?

    func configure(application: UIApplication) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        registerCategories(on: center)
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async {
                application.registerForRemoteNotifications()
            }
        }
    }

    private func registerCategories(on center: UNUserNotificationCenter) {
        let replyAction = UNTextInputNotificationAction(
            identifier: NotificationContentRules.quickReplyActionID,
            title: "Yanıtla",
            options: [],
            textInputButtonTitle: "Gönder",
            textInputPlaceholder: "Mesaj yaz..."
        )
        let replyCategory = UNNotificationCategory(
            identifier: NotificationContentRules.quickReplyCategoryID,
            actions: [replyAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        let messageCategory = UNNotificationCategory(
            identifier: NotificationContentRules.messageCategoryID,
            actions: [],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([replyCategory, messageCategory])
    }

    func handleBackgroundRemoteNotification(
        userInfo: [AnyHashable: Any],
        completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        if let onBackgroundPush {
            onBackgroundPush(userInfo, completionHandler)
        } else {
            completionHandler(.noData)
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
        let userInfo = response.notification.request.content.userInfo
        if response.actionIdentifier == NotificationContentRules.quickReplyActionID,
           let textResponse = response as? UNTextInputNotificationResponse {
            let trimmed = textResponse.userText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, let onQuickReply {
                onQuickReply(userInfo, trimmed, completionHandler)
                return
            }
            completionHandler()
            return
        }
        let kind = userInfo["kodeKind"] as? String
        if let onTapUserInfo {
            onTapUserInfo(userInfo)
        } else {
            onTap?(kind)
        }
        completionHandler()
    }
}

final class KODEAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        PushNotificationBridge.shared.configure(application: application)
        VoIPPushRegistry.shared.start()
        return true
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        ScreenShareOrientation.mask
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushNotificationBridge.shared.handleDeviceToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        _ = error
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        PushNotificationBridge.shared.handleBackgroundRemoteNotification(
            userInfo: userInfo,
            completionHandler: completionHandler
        )
    }
}

@main
struct KODEApp: App {
    @UIApplicationDelegateAdaptor(KODEAppDelegate.self) private var appDelegate
    @StateObject private var model: AppModel = {
        let model = AppModel()
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            model.disableVaultWritesForUnitTests()
        }
        #endif
        return model
    }()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Hardening.applyProcessWide()
        KODEEmojiStore.preload()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(KODETheme.shared)
                .environment(\.sakalReduceMotion, model.pausesAmbientMotion)
                .environment(\.kodeEmoji, KODEEmojiPreferences(enabled: model.settings.kodeEmoji, motion: !model.pausesAmbientMotion))
                .environment(\.locale, model.language.locale)
                .environment(\.layoutDirection, model.layoutDirection)
                .environment(\.colorScheme, model.settings.theme.isLight ? .light : .dark)
                // Tema kök kimliğinde kalır; (d) bütün ekranları taşıyana kadar eski Koz okumaları yenilenir.
                .id("\(model.settings.language)-\(model.settings.theme.rawValue)")
                .onAppear {
                    model.applyInterfaceStyle()
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("-KODEScreenshotDemo") {
                        model.ensureDemoPeer()
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEKagitStage1Preview")
                        || ProcessInfo.processInfo.arguments.contains("-KODEThemePaper")
                        || ProcessInfo.processInfo.arguments.contains("-KODEKagitStage1Tabs")
                        || ProcessInfo.processInfo.arguments.contains("-KODEKagitFirstSahne") {
                        model.settings.theme = .paper
                        KODETheme.shared.apply(.paper)
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEKagitStage1Tabs") {
                        model.ensureKagitHomeDemo()
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEKagitFirstSahne") {
                        model.ensureKagitFirstSahneVisit()
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEAlanDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEAlanInviteDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEAlanKodiIntroDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEAlanMasaJoinedDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEStoryInviteCardPreview")
                        || ProcessInfo.processInfo.arguments.contains("-KODEStoryInviteCardPreviewCover")
                        || ProcessInfo.processInfo.arguments.contains("-KODEStoryInvitePublishedDemo")
                        || ProcessInfo.processInfo.arguments.contains("-KODEAlanStoryShareDemo") {
                        model.ensureAlanScreenshotDemo()
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEDestroyDemo") {
                        model.ensureDestroyScreenshotDemo()
                    }
                    if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-KODEIntegration") })
                        || ProcessInfo.processInfo.arguments.contains("-KODEProfilePera")
                        || ProcessInfo.processInfo.arguments.contains("-KODEProfileLop")
                        || ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-KODEProfileFrame=") }) {
                        model.ensureIntegrationScreenshotDemo()
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEProfilePera") {
                        model.updateProfile {
                            $0.avatarPreset = .pera
                            $0.peraFrameStyle = SparkFrameStyle.peraSwing.rawValue
                            $0.ozelPoses[SparkCharacterID.pera.rawValue] = 0
                            $0.profileCoverStyle = SparkProfileCoverStyle.peraSalincak.rawValue
                            $0.profileCoverEnabled = true
                        }
                        model.showOwnProfileCard = true
                    }
                    if let frameArg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-KODEProfileFrame=") }) {
                        let raw = String(frameArg.dropFirst("-KODEProfileFrame=".count))
                        if let style = SparkFrameStyle(rawValue: raw) {
                            model.updateProfile {
                                switch style.character {
                                case .pera:
                                    $0.avatarPreset = .pera
                                    $0.peraFrameStyle = style.rawValue
                                case .lop:
                                    $0.avatarPreset = .lop
                                    $0.ozelFrameStyles[SparkCharacterID.lop.rawValue] = style.rawValue
                                default:
                                    break
                                }
                                $0.profileCoverEnabled = true
                            }
                            model.showOwnProfileCard = true
                        }
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEProfileLop") {
                        model.updateProfile {
                            $0.avatarPreset = .lop
                            $0.ozelFrameStyles[SparkCharacterID.lop.rawValue] = SparkFrameStyle.lopNight.rawValue
                            $0.ozelPoses[SparkCharacterID.lop.rawValue] = 1
                            $0.profileCoverEnabled = true
                        }
                        model.showOwnProfileCard = true
                    }
                    if ProcessInfo.processInfo.arguments.contains("-KODEIntegrationCoverCombos") {
                        model.ensureIntegrationScreenshotDemo()
                    }
                    if let route = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-KODESettings=") }) {
                        model.ensureDestroyScreenshotDemo()
                        model.pendingSettingsRoute = String(route.dropFirst("-KODESettings=".count))
                    }
                    #endif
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
                    } else if phase == .active {
                        // Shield must drop on every return to active. Leaving it up
                        // after a lock or a missed unlock paints a blank dark screen.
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
