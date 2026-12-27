import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView(selection: $model.selectedTab) {
            ChatsListView()
                .tabItem { Label("Sohbetler", systemImage: "bubble.left.and.bubble.right") }
                .badge(model.chatsUnreadTotal)
                .tag(0)
            AlanlarView()
                .tabItem { Label("Alanlar", systemImage: "square.grid.2x2") }
                .badge(model.alanUnreadTotal)
                .tag(1)
            KodeFeedView()
                .tabItem { Label("KODE Feed", systemImage: "rectangle.stack") }
                .tag(2)
            SettingsRootView()
                .tabItem { Label("Ayarlar", systemImage: "gearshape") }
                .tag(3)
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
        .overlay(alignment: .top) {
            if model.regionBlocked {
                Text("KODE şu an yalnızca Türkiye'de kullanılabilir.")
                    .font(KODEType.caption.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(model.palette.elevated)
                    .clipShape(Capsule())
                    .padding(.top, 54)
            }
        }
    }
}
