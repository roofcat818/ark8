import SwiftUI
import UIKit

struct MainTabView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if !model.hidesTabBar && !(model.selectedTab == 2 && model.showWorldViewer) {
                KODEPersistentTopBar()
            }
            if model.showsMiniMasaBar {
                MiniMasaBar()
            } else if model.callMinimized, let call = model.activeCall, !model.isAlanHangout {
                CallMinimizedBar(call: call)
            }
            ZStack {
                tabPage(0) { ChatsHubView() }
                tabPage(2) {
                    ZStack {
                        WorldHubView()
                            .opacity(model.showWorldViewer ? 0 : 1)
                            .allowsHitTesting(!model.showWorldViewer)
                        if model.showWorldViewer {
                            WorldStoryViewer(onClose: {
                                withAnimation(.easeInOut(duration: 0.22)) {
                                    model.showWorldViewer = false
                                }
                            })
                            .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.22), value: model.showWorldViewer)
                }
                tabPage(3) { AlanlarView() }
                tabPage(4) { SettingsHubView(embedded: true) }
                if model.showFeedActivity, !model.hidesTabBar {
                    FeedActivityView()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                        .zIndex(5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .animation(KODEMotion.fade, value: model.selectedTab)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !model.hidesTabBar {
                HStack(spacing: 4) {
                    tabButton(0, "Sohbetler", "bubble.left.and.text.bubble.right", badge: model.chatsUnreadTotal)
                    tabButton(2, "KODE World", "globe.europe.africa", badge: model.questState.claimableCount)
                    tabButton(3, "Alanlar", "hexagon", badge: model.alanUnreadTotal)
                    tabButton(4, "Ayarlar", "gearshape")
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(hex: "181D2F")))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Koz.lineStrong, lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 4)
                .background(Koz.ink.ignoresSafeArea(edges: .bottom))
            }
        }
        .tint(model.palette.accent)
        .onAppear { KODETabChrome.apply() }
        .background(KozBackdrop())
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
            .presentationDetents([.height(420)])
            .presentationDragIndicator(.visible)
            .presentationBackground(model.palette.background)
        }
        .sheet(isPresented: $model.showNewPost) {
            KodeTermsGate { NewPostView() }
        }
        .fullScreenCover(isPresented: $model.showStoryCreator) {
            KodeTermsGate { StoryCreatorView() }
        }
        .sheet(isPresented: $model.showCallHistory) {
            CallsHistoryView()
        }
        .sheet(isPresented: Binding(
            get: { model.showSpark && !model.showOwnProfileCard },
            set: { model.showSpark = $0 }
        )) {
            SparkStoreSheet()
        }
        .sheet(isPresented: $model.showIdentity) {
            IdentityView()
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsHubView()
        }
        .sheet(isPresented: $model.showOwnProfileCard) {
            SettingsHubView(profileOnly: true)
                .presentationDragIndicator(.visible)
        }
        .animation(KODEMotion.fade, value: model.showFeedActivity)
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
        let on = model.selectedTab == index
        return Button {
            KODEHaptics.selection()
            model.showFeedActivity = false
            if on {
                if model.showWorldViewer {
                    model.showWorldViewer = false
                } else {
                    model.scrollToTopTick += 1
                }
            } else {
                model.showWorldViewer = false
                if index == 2 { model.worldHubSection = .feed }
            }
            model.selectedTab = index
        } label: {
            VStack(spacing: 3) {
                Group {
                    if index == 2 {
                        KODEWorldIcon(size: 23, monochrome: !on)
                    } else {
                        Image(systemName: icon)
                            .font(.system(size: 18, weight: .semibold))
                    }
                }
                    .frame(height: 22)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            KozCount(count: badge).fixedSize().offset(x: 12, y: -6)
                        }
                    }
                Text(title)
                    .font(KozFont.body(10.5, weight: .semibold, relativeTo: .caption2))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 2)
            }
            .foregroundStyle(on ? Koz.apricot : Koz.dim)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [Koz.apricot.opacity(0.2), Koz.ember.opacity(0.14)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Koz.ember.opacity(0.35), lineWidth: 1))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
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

    /// iPhone SE is 320pt wide. Shrink hit targets before anything can overlap.
    private var width: CGFloat { UIScreen.main.bounds.width }
    private var compact: Bool { width <= 375 }
    private var iconSide: CGFloat { width <= 320 ? 34 : (compact ? 36 : 40) }
    private var barHeight: CGFloat { UIDevice.current.userInterfaceIdiom == .pad ? 68 : (compact ? 58 : 62) }
    private var logoSide: CGFloat { compact ? 28 : 32 }
    private var headerAvatarSide: CGFloat { width <= 320 ? 30 : (compact ? 32 : 36) }

    var body: some View {
        HStack(spacing: 10) {
            kAvatar
            Spacer(minLength: 4)
            HStack(spacing: compact ? 6 : 8) {
                NowPlayingTopButton(side: iconSide)
                    .background(RoundedRectangle(cornerRadius: iconSide * 0.35, style: .continuous).fill(Koz.layer))
                    .overlay(RoundedRectangle(cornerRadius: iconSide * 0.35, style: .continuous).stroke(Koz.line, lineWidth: 1).allowsHitTesting(false))
                KozIconButton(icon: "bell", label: "Bildirimler", side: iconSide, badge: model.unreadActivityCount) {
                    model.showFeedActivity.toggle()
                }
                if model.selectedTab != 4 {
                    FeedCreateTopButton(side: iconSide)
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(height: barHeight)
        .background(Koz.ink.ignoresSafeArea(edges: .top))
    }

    private var kAvatar: some View {
        let shape = Koz.fold(24, sharp: 8)
        return Button { model.showOwnProfileCard = true } label: {
            HStack(spacing: compact ? 6 : 8) {
                KODELogo(size: logoSide)
                    .allowsHitTesting(false)
                KAvatar(
                    name: model.ownFeedAuthorName(),
                    personID: model.kodeID,
                    size: headerAvatarSide,
                    animated: true
                )
                .allowsHitTesting(false)
                if width > 320 {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.ownNickname)
                            .font(KozFont.body(13.5, weight: .bold, relativeTo: .subheadline))
                            .foregroundStyle(Koz.paper)
                            .lineLimit(1)
                        Text("Profil kartım")
                            .font(KozFont.body(10.5, relativeTo: .caption2))
                            .foregroundStyle(Koz.muted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: compact ? 64 : 84, alignment: .leading)
                }
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .frame(height: 48)
            .background(shape.fill(LinearGradient(colors: [Color(hex: "232A44"), Color(hex: "171C2F")], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(shape.stroke(Koz.lineStrong, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Profil kartım")
    }
}

struct FeedCreateTopButton: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var side: CGFloat = 32
    @State private var bounce = false

    private var onFeed: Bool { model.selectedTab == 2 }
    private var quiet: Bool { reduceMotion || model.settings.reduceMotion }

    var body: some View {
        Button {
            if model.selectedTab == 3 {
                model.showFeedActivity = false
                model.alanCreateRequest += 1
            } else {
                model.showFeedCreateSheet = true
            }
        } label: {
            KozIconTile(icon: "plus", side: side, filled: true)
                .shadow(color: Koz.ember.opacity(0.3), radius: 8, y: 4)
                .scaleEffect(bounce && !quiet ? 1.07 : 1)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Oluştur")
        .onAppear {
            if onFeed { playEnter() }
        }
        .onChange(of: model.selectedTab) { previous, tab in
            if tab == 2, previous != 2 {
                playEnter()
            } else if tab != 2 {
                bounce = false
            }
        }
    }

    private func playEnter() {
        guard !quiet else {
            bounce = false
            return
        }
        bounce = false
        withAnimation(.spring(response: 0.26, dampingFraction: 0.58)) {
            bounce = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                bounce = false
            }
        }
    }
}

struct KODEEdgeFade: View {
    enum Edge { case top, bottom }
    let edge: Edge

    var body: some View {
        LinearGradient(
            colors: edge == .top
                ? [Color(hex: "0C0F1B").opacity(0.92), Color(hex: "0C0F1B").opacity(0)]
                : [Color(hex: "0C0F1B").opacity(0), Color(hex: "0C0F1B").opacity(0.92)],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 12)
        .allowsHitTesting(false)
    }
}

enum KODETabChrome {
    static func apply() {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        let muted = UIColor(red: 0.54, green: 0.59, blue: 0.68, alpha: 1)
        let selected = UIColor(red: 1.0, green: 0.70, blue: 0.42, alpha: 1)
        for item in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
            item.normal.iconColor = muted
            item.normal.titleTextAttributes = [.foregroundColor: muted]
            item.selected.iconColor = selected
            item.selected.titleTextAttributes = [.foregroundColor: selected]
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        if let title = UIFont(name: "BricolageGrotesque-SemiBold", size: 17) {
            UINavigationBar.appearance().titleTextAttributes = [.font: title, .foregroundColor: UIColor(Koz.paper)]
        }
        if let large = UIFont(name: "BricolageGrotesque-Bold", size: 30) {
            UINavigationBar.appearance().largeTitleTextAttributes = [.font: large, .foregroundColor: UIColor(Koz.paper)]
        }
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

/// Custom colorful K-WORLD tab icon: vibrant violet/pink/gold/cyan globe with a tilted orbit ring and sparkles.
private struct KWorldTabIcon: View {
    var cutoutColor: Color = Color(hex: "151A2C")

    static let globeGradient = LinearGradient(
        colors: [
            KODESparkPalette.violet,
            KODESparkPalette.pink,
            KODESparkPalette.gold,
            KODESparkPalette.cyan,
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let orbitGradient = LinearGradient(
        colors: [
            KODESparkPalette.pink,
            KODESparkPalette.gold,
            KODESparkPalette.cyan,
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let labelGradient = LinearGradient(
        colors: [
            KODESparkPalette.pink,
            KODESparkPalette.violet,
            KODESparkPalette.gold,
            KODESparkPalette.cyan,
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        ZStack {
            // Vibrant globe with carved latitude/longitude grid
            ZStack {
                Circle()
                    .fill(Self.globeGradient)
                // Central meridian oval + equator & parallels
                Ellipse()
                    .stroke(cutoutColor, lineWidth: 1.15)
                    .frame(width: 7.2, height: 14.2)
                Rectangle()
                    .fill(cutoutColor)
                    .frame(width: 14.5, height: 1.1)
                Ellipse()
                    .stroke(cutoutColor, lineWidth: 1.0)
                    .frame(width: 15.5, height: 7.0)
                    .offset(y: -4.8)
                Ellipse()
                    .stroke(cutoutColor, lineWidth: 1.0)
                    .frame(width: 15.5, height: 7.0)
                    .offset(y: 4.8)
            }
            .frame(width: 14.5, height: 14.5)
            .clipShape(Circle())

            // Tilted diagonal orbit ring (dark halo for separation + bright gradient arc)
            Capsule()
                .stroke(cutoutColor, lineWidth: 3.4)
                .frame(width: 21.5, height: 5.4)
                .rotationEffect(.degrees(-28))
                .mask(
                    Rectangle()
                        .frame(width: 24, height: 12)
                        .offset(y: 3.5)
                        .rotationEffect(.degrees(-28))
                )
            Ellipse()
                .stroke(Self.orbitGradient, lineWidth: 1.75)
                .frame(width: 21.2, height: 5.8)
                .rotationEffect(.degrees(-28))
                .mask(
                    Rectangle()
                        .frame(width: 24, height: 12)
                        .offset(y: 3.2)
                        .rotationEffect(.degrees(-28))
                )

            // Upper-right gold sparkle
            SparkEmblemShape()
                .fill(KODESparkPalette.gold)
                .frame(width: 6.5, height: 6.5)
                .offset(x: 8.0, y: -6.4)

            // Lower-left pink sparkle
            SparkEmblemShape()
                .fill(KODESparkPalette.pink)
                .frame(width: 4.6, height: 4.6)
                .offset(x: -8.2, y: 6.8)
        }
        .frame(width: 24, height: 20)
        .drawingGroup()
    }
}
