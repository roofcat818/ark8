import SwiftUI

@main
struct KODEApp: App {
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
                }
                .onOpenURL { url in
                    model.handleOpenURL(url)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active, model.settings.hideAppSwitcher {
                        model.switcherShield = true
                    } else if phase == .active, !model.locked {
                        model.switcherShield = false
                    }
                }
        }
    }
}
