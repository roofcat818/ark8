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
                .environment(\.colorScheme, model.settings.theme.isLight ? .light : .dark)
                .id(model.settings.language)
                .onAppear { model.applyInterfaceStyle() }
                .onOpenURL { url in
                    if url.host == "spotify-callback" || url.absoluteString.contains("spotify-callback") {
                        model.nowPlayingManager.handleSpotifyCallback(url)
                    }
                }
        }
    }
}
