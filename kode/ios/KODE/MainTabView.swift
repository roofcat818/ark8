import SwiftUI
import UIKit

struct MainTabView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            tabPage(0) { ChatsListView() }
            tabPage(1) { ContactsView() }
            tabPage(2) { KodeFeedView() }
            tabPage(3) { AlanlarView() }
            tabPage(4) { SettingsHubView(embedded: true) }
        }
        .animation(KODEMotion.fade, value: model.selectedTab)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !model.hidesTabBar {
                HStack {
                    tabButton(0, "Sohbetler", "bubble.left.and.bubble.right.fill", badge: model.chatsUnreadTotal)
                    tabButton(1, "Kişiler", "person.2.fill")
                    tabButton(2, "Akış", "house.fill")
                    tabButton(3, "Alanlar", "square.grid.2x2.fill", badge: model.alanUnreadTotal)
                    tabButton(4, "Profil", "person.fill")
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .padding(.bottom, 6)
                .background(.ultraThinMaterial)
            }
        }
        .tint(model.palette.accent)
        .onAppear { KODETabChrome.apply() }
        .background(model.palette.background.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if !model.hidesTabBar {
                    KODEPersistentTopBar()
                }
                if model.showsAlanHangoutBar, let call = model.activeCall {
                    AlanHangoutBar(title: call.contactName)
                } else if model.callMinimized, let call = model.activeCall, !model.isAlanHangout {
                    CallMinimizedBar(call: call)
                }
            }
        }
        .background(TabReselectHook {
            model.scrollToTopTick += 1
        })
        .sheet(isPresented: $model.showNowPlaying) {
            NavigationStack { NowPlayingSettings() }
        }
        .sheet(isPresented: $model.showFeedCreateSheet) {
            FeedShareSheet(
                onPost: {
                    model.showFeedCreateSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { model.showNewPost = true }
                },
                onStory: {
                    model.showFeedCreateSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { model.showStoryCreator = true }
                }
            )
            .presentationDetents([.height(280)])
            .presentationDragIndicator(.visible)
            .presentationBackground(model.palette.background)
        }
        .sheet(isPresented: $model.showNewPost) {
            NewPostView()
        }
        .fullScreenCover(isPresented: $model.showStoryCreator) {
            StoryCreatorView()
        }
        .sheet(isPresented: $model.showSpark) {
            SparkComingSoonSheet()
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
                    .padding(.bottom, model.hidesTabBar ? 8 : 58)
            }
        }
    }

    private func tabPage<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        content()
            .opacity(model.selectedTab == index ? 1 : 0)
            .allowsHitTesting(model.selectedTab == index)
            .accessibilityHidden(model.selectedTab != index)
    }

    private func tabButton(_ index: Int, _ title: String, _ icon: String, badge: Int = 0) -> some View {
        Button {
            if model.selectedTab == index {
                model.scrollToTopTick += 1
            }
            model.selectedTab = index
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                    if badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(model.palette.onAccent)
                            .padding(.horizontal, 4)
                            .background(model.palette.accent)
                            .clipShape(Capsule())
                            .offset(x: 10, y: -6)
                    }
                }
                Text(title).font(.caption2)
            }
            .foregroundStyle(model.selectedTab == index ? model.palette.accent : model.palette.secondary)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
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

struct KODEPersistentTopBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack {
            Button { model.showSettings = true } label: {
                HStack(spacing: 8) {
                    KODELogo(size: 28)
                    ZStack {
                        Circle()
                            .stroke(model.profile.presence.semanticColor, lineWidth: 2)
                            .frame(width: 34, height: 34)
                        Group {
                            if let image = model.profileImage() {
                                Image(uiImage: image).resizable().scaledToFill()
                            } else {
                                KAvatar(name: model.ownFeedAuthorName(), size: 28)
                            }
                        }
                        .frame(width: 28, height: 28)
                        .clipShape(Circle())
                        .compositingGroup()
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(model.palette.elevated)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(model.palette.hairline, lineWidth: 1))
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Ayarlar")
            Spacer()
            HStack(spacing: 10) {
                Button { model.showFeedCreateSheet = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(model.palette.text)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Oluştur")
                Button { model.selectedTab = 2; model.showFeedActivity = true } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "bell")
                            .foregroundStyle(model.palette.text)
                            .frame(width: 32, height: 32)
                        if model.unreadActivityCount > 0 {
                            Circle().fill(model.palette.accent).frame(width: 8, height: 8)
                        }
                    }
                }
                .accessibilityLabel("Bildirimler")
                NowPlayingTopButton()
                SparkTopButton()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, UIDevice.current.userInterfaceIdiom == .pad ? 18 : 4)
        .padding(.bottom, 4)
        .background(model.palette.background)
    }
}

enum KODETabChrome {
    static func apply() {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        let muted = UIColor(red: 0.54, green: 0.59, blue: 0.68, alpha: 1)
        let selected = UIColor(red: 0.13, green: 0.77, blue: 0.37, alpha: 1)
        for item in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
            item.normal.iconColor = muted
            item.normal.titleTextAttributes = [.foregroundColor: muted]
            item.selected.iconColor = selected
            item.selected.titleTextAttributes = [.foregroundColor: selected]
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
}

/// SwiftUI does not call the tab binding again when the already selected tab is tapped.
struct TabReselectHook: UIViewRepresentable {
    var onReselect: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        context.coordinator.onReselect = onReselect
        DispatchQueue.main.async { context.coordinator.attach(from: view) }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onReselect = onReselect
        context.coordinator.attach(from: uiView)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onReselect: () -> Void = {}
        private weak var tabBar: UITabBar?
        private var selectedIndex = 0

        func attach(from view: UIView) {
            guard let tab = findTabBar(from: view) else { return }
            if tabBar !== tab {
                tabBar = tab
                selectedIndex = tab.items?.firstIndex(of: tab.selectedItem ?? UITabBarItem()) ?? 0
                let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
                tap.cancelsTouchesInView = false
                tap.delegate = self
                tab.addGestureRecognizer(tap)
            }
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let tabBar, let items = tabBar.items, !items.isEmpty else { return }
            let width = tabBar.bounds.width / CGFloat(items.count)
            let index = min(items.count - 1, max(0, Int(gesture.location(in: tabBar).x / width)))
            let current = items.firstIndex(of: tabBar.selectedItem ?? items[0]) ?? selectedIndex
            if index == current { onReselect() }
            selectedIndex = index
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        private func findTabBar(from view: UIView) -> UITabBar? {
            var node: UIView? = view
            while let current = node {
                if let tab = current as? UITabBar { return tab }
                node = current.superview
            }
            guard let window = view.window else { return nil }
            var found: UITabBar?
            func walk(_ view: UIView) {
                if let tab = view as? UITabBar { found = tab }
                view.subviews.forEach(walk)
            }
            walk(window)
            return found
        }
    }
}
