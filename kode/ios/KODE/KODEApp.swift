import SwiftUI

@main
struct KODEApp: App {
    @StateObject private var model = AppModel()

    init() {
        Hardening.applyProcessWide()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environment(\.locale, model.language.locale)
                .environment(\.layoutDirection, model.layoutDirection)
                .preferredColorScheme(model.settings.theme.isLight ? .light : .dark)
                .id(model.settings.language + model.settings.theme.rawValue + model.settings.accentHex)
        }
    }
}
