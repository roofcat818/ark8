import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView(selection: tabSelection) {
            ChatsListView()
                .tabItem { Label("Sohbetler", systemImage: "bubble.left.and.bubble.right") }
                .badge(model.chatsUnreadTotal)
                .tag(0)
            KodeFeedView()
                .tabItem { Label("Akış", systemImage: "house") }
                .tag(1)
            AlanlarView()
                .tabItem { Label("Alanlar", systemImage: "square.grid.2x2") }
                .badge(model.alanUnreadTotal)
                .tag(2)
            CallsListView()
                .tabItem { Label("Aramalar", systemImage: "phone") }
                .tag(3)
            SettingsRootView()
                .tabItem { Label("Profil", systemImage: "person") }
                .tag(4)
        }
        .toolbarBackground(model.palette.surface, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .tint(model.palette.accent)
        .background(model.palette.background.ignoresSafeArea())
        .sheet(isPresented: $model.showNowPlaying) {
            NavigationStack { NowPlayingSettings() }
        }
        .sheet(isPresented: $model.showIdentity) {
            IdentityView()
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsHubView()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.regionBlocked {
                Text("KODE şu an yalnızca Türkiye'de kullanılabilir.")
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(model.palette.elevated)
                    .clipShape(Capsule())
                    .padding(.bottom, 58)
            }
        }
    }

    private var tabSelection: Binding<Int> {
        Binding(
            get: { model.selectedTab },
            set: { next in
                if next == model.selectedTab {
                    model.scrollToTopTick += 1
                }
                model.selectedTab = next
            }
        )
    }
}
