import SwiftUI
import UIKit

struct MainTabView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if !model.hidesTabBar && !(model.selectedTab == 1 && model.showWorldViewer) {
                KODEPersistentTopBar()
                    .padding(.top, 2)
            }
            if model.callMinimized, let call = model.activeCall, !model.isAlanHangout {
                CallMinimizedBar(call: call)
            }
            ZStack {
                tabPage(0) { KisilerHubView() }
                tabPage(1) {
                    ZStack {
                        KWorldHubView()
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
                tabPage(2) { AlanlarView() }
                tabPage(3) { SettingsHubView(embedded: true) }
                if model.showFeedActivity, !model.hidesTabBar {
                    Color.black.opacity(0.18)
                        .ignoresSafeArea()
                        .onTapGesture { model.showFeedActivity = false }
                    VStack {
                        HStack {
                            Spacer()
                            FeedActivityView()
                                .frame(
                                    width: min(320, UIScreen.main.bounds.width - 24),
                                    height: min(UIScreen.main.bounds.height * 0.6, 460)
                                )
                                .background(model.palette.background)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(model.palette.hairline, lineWidth: 1)
                                )
                                .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                                .padding(.trailing, 16)
                        }
                        Spacer()
                    }
                    .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .animation(KODEMotion.fade, value: model.selectedTab)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !model.hidesTabBar {
                VStack(spacing: 0) {
                    if model.showsMiniMasaBar {
                        MiniMasaBar()
                    }
                    HStack(spacing: 2) {
                        tabButton(0, "Kişiler", .sohbetler, badge: model.chatsUnreadTotal)
                        tabButton(1, "KODE World", .world)
                        tabButton(2, "Alanlar", .alanlar, badge: model.alanUnreadTotal)
                        tabButton(3, "Ayarlar", .settings)
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                    .background(Color(hex: "101218"))
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(Color(hex: "242938"))
                            .frame(height: 1)
                    }
                }
            }
        }
        .tint(Color(hex: "2DD4BF"))
        .onChange(of: model.selectedTab) { _, _ in
            KODEKeyboard.dismiss()
        }
        .onAppear { KODETabChrome.apply() }
        .background(model.palette.background.ignoresSafeArea())
        .safeAreaPadding(.top)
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
            NewPostView()
        }
        .fullScreenCover(isPresented: $model.showStoryCreator) {
            StoryCreatorView()
        }
        .sheet(isPresented: $model.showCallHistory) {
            CallsHistoryView()
        }
        .sheet(isPresented: $model.showIdentity) {
            IdentityView()
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsHubView()
        }
        .sheet(isPresented: $model.showProfileCard) {
            ProfilKartiScreen()
                .environmentObject(model)
                .presentationBackground(Color(hex: "07080C"))
        }
        .sheet(item: $model.personCardContact) { contact in
            KisiKartiScreen(contact: contact)
                .environmentObject(model)
                .presentationBackground(Color(hex: "07080C"))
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

    /// Dual-mode Akış / K-WORLD tab button:
    /// - Off tab 2: "Akış" + house icon -> opens Akış.
    /// - On Akış (tab 2, World closed): morphs to "K-WORLD" + globe icon -> opens KODE World.
    /// - On KODE World (tab 2, World open): shows "Akış" + house icon while staying selected -> returns to Akış.
    /// - Leaving tab 2 resets World state so next visit opens Akış.
    private var feedWorldTabButton: some View {
        let onTab = model.selectedTab == 2
        let offersWorld = onTab && !model.showWorldViewer
        let label = offersWorld ? "KODE World" : "Akış"
        let reduceMotion = model.settings.reduceMotion || UIAccessibility.isReduceMotionEnabled
        return Button {
            KODEHaptics.selection()
            if !onTab {
                model.showWorldViewer = false
                model.selectedTab = 2
            } else if model.showWorldViewer {
                model.showWorldViewer = false
            } else {
                model.worldHubScopeKWorld.toggle()
            }
        } label: {
            VStack(spacing: 3) {
                Group {
                    if offersWorld {
                        KWorldTabIcon(cutoutColor: model.palette.surface)
                            .frame(width: 24, height: 20)
                            .id("kworld-custom")
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.86)))
                    } else {
                        KODEIcon(kind: .akis, size: 20)
                            .frame(height: 20)
                            .foregroundStyle(onTab ? Color(hex: "2DD4BF") : model.palette.secondary)
                            .id("akis-icon")
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.86)))
                    }
                }
                Text(label)
                    .font(.caption2.weight(offersWorld ? .bold : .regular))
                    .foregroundStyle(
                        offersWorld
                            ? AnyShapeStyle(KWorldTabIcon.labelGradient)
                            : AnyShapeStyle(onTab ? Color(hex: "2DD4BF") : model.palette.secondary)
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .id(label)
                    .transition(.opacity)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: offersWorld)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(offersWorld ? "KODE World" : "Akış")
    }

    private func tabButton(_ index: Int, _ title: String, _ icon: KODEIconKind, badge: Int = 0) -> some View {
        Button {
            KODEKeyboard.dismiss()
            if model.selectedTab == index {
                model.scrollToTopTick += 1
            } else if model.showWorldViewer {
                model.showWorldViewer = false
            }
            model.selectedTab = index
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    KODEIcon(kind: icon, size: 22, stroke: 1.7, style: model.selectedTab == index ? .chrome : .line)
                        .frame(height: 22)
                    if badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(model.palette.onAccent)
                            .padding(.horizontal, 4)
                            .background(Color(hex: "2DD4BF"))
                            .clipShape(Capsule())
                            .offset(x: 10, y: -6)
                    }
                }
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(model.selectedTab == index ? Color(hex: "2DD4BF") : model.palette.secondary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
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

    private var width: CGFloat { UIScreen.main.bounds.width }
    private var compact: Bool { width <= 375 }
    private var barHeight: CGFloat { UIDevice.current.userInterfaceIdiom == .pad ? 68 : (compact ? 58 : 62) }

    var body: some View {
        HStack(spacing: 10) {
            KODEHeaderHexMark()
            Button {
                KODEKeyboard.dismiss()
                model.showProfileCard = true
            } label: {
                KAvatar(
                    name: model.ownFeedAuthorName(),
                    personID: model.kodeID,
                    size: 36,
                    animated: true
                )
                .clipShape(Circle())
                .contentShape(Circle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Profil Kartı")
            Spacer(minLength: 8)
            HStack(spacing: 8) {
                GucModuTopButton()
                MusicHeaderButton()
                NotificationHeaderButton()
                SparkTopButton(side: 36)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(height: barHeight)
        .background(Color(hex: "101218"))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(hex: "242938"))
                .frame(height: 1)
        }
    }
}

struct KODEHeaderMark: View {
    var body: some View {
        Canvas { context, size in
            let tile = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 11)
            context.fill(tile, with: .linearGradient(
                Gradient(colors: [Color(hex: "161B26"), Color(hex: "0D1017")]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            ))
            var stem = Path()
            stem.addRoundedRect(
                in: CGRect(x: size.width * 0.24, y: size.height * 0.22, width: 3.4, height: size.height * 0.56),
                cornerSize: CGSize(width: 1.7, height: 1.7)
            )
            context.fill(stem, with: .color(.white))
            var arms = Path()
            let mid = CGPoint(x: size.width * 0.40, y: size.height * 0.50)
            arms.move(to: mid)
            arms.addLine(to: CGPoint(x: size.width * 0.74, y: size.height * 0.24))
            arms.move(to: mid)
            arms.addLine(to: CGPoint(x: size.width * 0.74, y: size.height * 0.76))
            context.stroke(arms, with: .color(Color(hex: "2DD4BF")), style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 34, height: 34)
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
        )
        .accessibilityHidden(true)
    }
}

struct MatteHeaderButton<Content: View>: View {
    var active: Bool = false
    var action: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        Button(action: {
            KODEKeyboard.dismiss()
            action()
        }) {
            content
                .frame(width: 36, height: 36)
                .background(active ? Color(hex: "2DD4BF").opacity(0.16) : Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(active ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: 1)
                )
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct GucModuTopButton: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        MatteHeaderButton(active: model.powerModeEnabled) {
            model.togglePowerMode()
        } content: {
            KODEIcon(kind: .bolt, size: 16, stroke: 1.8, style: model.powerModeEnabled ? .chrome : .line)
                .foregroundStyle(model.powerModeEnabled ? Color(hex: "2DD4BF") : Color(hex: "F4F7FB"))
        }
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
            model.toast = model.powerModeEnabled
                ? "Güç Modu açık · animasyonlar durdu"
                : "Güç Modu kapalı"
        })
        .accessibilityLabel("Güç Modu")
        .accessibilityValue(model.powerModeEnabled ? "Açık" : "Kapalı")
        .accessibilityAddTraits(model.powerModeEnabled ? .isSelected : [])
    }
}

struct MusicHeaderButton: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        MatteHeaderButton {
            model.showNowPlaying = true
        } content: {
            KODEIcon(kind: .music, size: 16, stroke: 1.8, style: .chrome)
                .foregroundStyle(Color(hex: "F4F7FB"))
        }
        .accessibilityLabel("Müzik")
    }
}

struct NotificationHeaderButton: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        MatteHeaderButton {
            model.showFeedActivity.toggle()
        } content: {
            ZStack(alignment: .topTrailing) {
                KODEIcon(kind: .bell, size: 16, stroke: 1.8, style: .chrome)
                    .foregroundStyle(Color(hex: "F4F7FB"))
                    .frame(width: 36, height: 36)
                if model.unreadActivityCount > 0 {
                    Circle()
                        .fill(Color(hex: "2DD4BF"))
                        .frame(width: 7, height: 7)
                        .padding(6)
                }
            }
        }
        .accessibilityLabel("Bildirimler")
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
        let discSide = max(26, side - 6)
        Button { model.showFeedCreateSheet = true } label: {
            ZStack {
                if onFeed {
                    Circle()
                        .fill(Color(hex: "2DD4BF"))
                        .frame(width: discSide, height: discSide)
                        .overlay(
                            Circle().stroke(Color(hex: "242938"), lineWidth: 1)
                        )
                        .scaleEffect(bounce && !quiet ? 1.07 : 1)
                }
                KODEIcon(kind: .plus, size: side > 34 ? 16 : 14, stroke: 1.9)
                    .foregroundStyle(onFeed ? Color(hex: "07080C") : model.palette.text)
            }
            .frame(width: side, height: side)
            .contentShape(Circle())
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
                ? [Color(hex: "0B111C").opacity(0.92), Color(hex: "0B111C").opacity(0)]
                : [Color(hex: "0B111C").opacity(0), Color(hex: "0B111C").opacity(0.92)],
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
        let selected = UIColor(red: 0.176, green: 0.831, blue: 0.749, alpha: 1)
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

/// Custom colorful K-WORLD tab icon: vibrant violet/pink/gold/cyan globe with a tilted orbit ring and sparkles.
private struct KWorldTabIcon: View {
    var cutoutColor: Color = Color(hex: "131B29")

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
