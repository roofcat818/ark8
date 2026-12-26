import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView(selection: $model.selectedTab) {
            ChatsListView()
                .tabItem { Label(model.t("tab.chats"), systemImage: "bubble.left.and.bubble.right") }
                .tag(0)
            FeedsView()
                .tabItem { Label(model.t("tab.feeds"), systemImage: "play.rectangle") }
                .tag(1)
            CallsListView()
                .tabItem { Label(model.t("tab.calls"), systemImage: "phone") }
                .tag(2)
            ContactsView()
                .tabItem { Label(model.t("tab.contacts"), systemImage: "person.2") }
                .tag(3)
            SettingsRootView()
                .tabItem { Label(model.t("tab.settings"), systemImage: "gearshape") }
                .tag(4)
        }
        .toolbarBackground(model.palette.surface, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .background(model.palette.background.ignoresSafeArea())
    }
}
