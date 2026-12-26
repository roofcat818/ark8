import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView(selection: $model.selectedTab) {
            CallsListView()
                .tabItem { Label(model.t("tab.calls"), systemImage: "phone") }
                .tag(0)
            ContactsView()
                .tabItem { Label(model.t("tab.contacts"), systemImage: "person.2") }
                .tag(1)
            ChatsListView()
                .tabItem { Label(model.t("tab.chats"), systemImage: "bubble.left.and.bubble.right") }
                .tag(2)
        }
        .toolbarBackground(model.palette.surface, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .tint(model.palette.accent)
        .background(model.palette.background.ignoresSafeArea())
        .fullScreenCover(isPresented: $model.showFeeds) {
            FeedsView()
        }
        .sheet(isPresented: $model.showNowPlaying) {
            NavigationStack { NowPlayingSettings() }
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsRootView()
        }
        .sheet(isPresented: $model.showIdentity) {
            IdentityView()
        }
    }
}
