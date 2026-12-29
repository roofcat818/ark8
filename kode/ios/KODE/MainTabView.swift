import SwiftUI
import UIKit

struct MainTabView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var keyboard = KODEKeyboardGate.shared
    @State private var statusMenuOpen = false
    @State private var showStatusSheet = false

    private var keyboardOpen: Bool { keyboard.isOpen }

    private var showsChrome: Bool {
        !model.hidesTabBar && !(model.selectedTab == 2 && model.showWorldViewer)
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsChrome {
                KODEPersistentTopBar(statusMenuOpen: $statusMenuOpen)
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
            if showsChrome && !keyboardOpen {
                HStack(spacing: 4) {
                    tabButton(0, "Sohbetler", "bubble.left.and.text.bubble.right", badge: model.chatsUnreadTotal)
                    tabButton(2, "Spark", "sparkles", badge: model.questState.claimableCount)
                    tabButton(3, "Alanlar", "hexagon", badge: model.alanUnreadTotal)
                    tabButton(4, "Ayarlar", "gearshape")
                }
                .padding(6)
                .background(Koz.fold(KozLayout.radiusBar, sharp: 8).fill(Koz.surface.opacity(0.82)))
                .overlay(Koz.fold(KozLayout.radiusBar, sharp: 8).stroke(Koz.line, lineWidth: 1))
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 4)
                .kozChrome(.bottom)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .topTrailing) {
            if statusMenuOpen && showsChrome {
                ZStack(alignment: .topTrailing) {
                    Color.black.opacity(0.25)
                        .ignoresSafeArea()
                        .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { statusMenuOpen = false } }
                    KozStatusDropdown(
                        onClose: { withAnimation(.easeOut(duration: 0.18)) { statusMenuOpen = false } },
                        onMore: { showStatusSheet = true }
                    )
                    .padding(.top, UIDevice.current.userInterfaceIdiom == .pad ? 70 : 62)
                    .padding(.trailing, 12)
                    .transition(.scale(scale: 0.9, anchor: .topTrailing).combined(with: .opacity))
                }
            }
        }
        .onChange(of: model.selectedTab) { _, _ in
            statusMenuOpen = false
            keyboard.reconcile()
        }
        .sheet(isPresented: $showStatusSheet) { PresencePickerSheet() }
        .animation(KODEMotion.fade, value: model.selectedTab)
        .animation(.easeOut(duration: 0.2), value: keyboardOpen)
        .environment(\.kodePauseMotion, keyboardOpen)
        .tint(model.palette.accent)
        .onAppear {
            KODETabChrome.apply()
            if !UserDefaults.standard.bool(forKey: "kode.profileFaceSync35") {
                UserDefaults.standard.set(true, forKey: "kode.profileFaceSync35")
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { model.broadcastProfile(force: true) }
            }
        }
        .background {
            if model.selectedTab == 2 && model.showWorldViewer {
                Color(hex: "05080F").ignoresSafeArea()
            } else {
                KozBackdrop()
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
                        KozSparkTabIcon(active: on, balance: model.sparkCount)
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
    @Binding var statusMenuOpen: Bool

    /// iPhone SE is 320pt wide. Shrink hit targets before anything can overlap.
    private var width: CGFloat { UIScreen.main.bounds.width }
    private var compact: Bool { width <= 375 }
    private var iconSide: CGFloat { width <= 320 ? 30 : (compact ? 33 : 36) }
    private var barHeight: CGFloat { UIDevice.current.userInterfaceIdiom == .pad ? 68 : (compact ? 58 : 62) }
    private var logoSide: CGFloat { width <= 320 ? 24 : (compact ? 27 : 30) }
    private var headerAvatarSide: CGFloat { width <= 320 ? 28 : (compact ? 31 : 34) }

    var body: some View {
        HStack(spacing: compact ? 6 : 8) {
            Button {
                KODEHaptics.tap()
                model.showFeedActivity = false
                model.scrollToTopTick += 1
            } label: {
                KODELogo(size: logoSide)
                    .frame(width: logoSide + 4, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("KODE, başa dön")

            HStack(spacing: 4) {
                NowPlayingTopButton(side: iconSide)
                    .background(RoundedRectangle(cornerRadius: iconSide * 0.35, style: .continuous).fill(Koz.raised.opacity(0.6)))
                KozIconButton(icon: "bell", label: "Bildirimler", side: iconSide, badge: model.unreadActivityCount) {
                    model.showFeedActivity.toggle()
                }
                if model.selectedTab != 4 {
                    FeedCreateTopButton(side: iconSide)
                }
            }
            .padding(3)
            .background(Koz.fold(16, sharp: 5).fill(Koz.layer.opacity(0.7)))
            .overlay(Koz.fold(16, sharp: 5).stroke(Koz.line, lineWidth: 1).allowsHitTesting(false))
            .fixedSize()

            Spacer(minLength: 2)
            profileChip
        }
        .padding(.horizontal, compact ? 10 : 14)
        .frame(maxWidth: .infinity)
        .frame(height: barHeight)
        .kozChrome(.top)
    }

    private var profileChip: some View {
        let status = model.profile.presence
        let shape = UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, bottomTrailingRadius: 7, topTrailingRadius: 22, style: .continuous)
        return HStack(spacing: 6) {
            VStack(alignment: .trailing, spacing: 1) {
                if width > 320 {
                    Button { openProfile() } label: {
                        Text(model.ownNickname)
                            .font(KozFont.body(12.5, weight: .bold, relativeTo: .subheadline))
                            .foregroundStyle(Koz.paper)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Profil kartım")
                }
                Button {
                    KODEHaptics.tap()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) { statusMenuOpen.toggle() }
                } label: {
                    HStack(spacing: 3) {
                        PresenceDot(status: status, size: 10)
                        if width > 320 {
                            Text(status.pillLabel)
                                .font(KozFont.body(10.5, weight: .semibold, relativeTo: .caption2))
                                .foregroundStyle(status.semanticColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Image(systemName: "chevron.down")
                            .font(.system(size: 7, weight: .heavy))
                            .foregroundStyle(status.semanticColor)
                            .rotationEffect(.degrees(statusMenuOpen ? 180 : 0))
                    }
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Durum: \(status.pillLabel), değiştir")
            }
            .frame(width: width <= 320 ? 30 : (compact ? 66 : 78))
            Button { openProfile() } label: {
                KAvatar(name: model.ownFeedAuthorName(), personID: model.kodeID, size: headerAvatarSide, animated: true)
                    .allowsHitTesting(false)
                    .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Profil kartım")
        }
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .frame(height: 46)
        .background(shape.fill(LinearGradient(colors: [status.semanticColor.opacity(0.16), Koz.layer], startPoint: .leading, endPoint: .trailing)))
        .overlay(shape.stroke(status.semanticColor.opacity(0.45), lineWidth: 1).allowsHitTesting(false))
        .fixedSize()
    }

    private func openProfile() {
        statusMenuOpen = false
        model.showOwnProfileCard = true
    }
}

/// Üst bardaki durum açılır menüsü.
struct KozStatusDropdown: View {
    @EnvironmentObject var model: AppModel
    var onClose: () -> Void
    var onMore: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            ForEach(PresenceStatus.switcherCases, id: \.self) { status in
                let on = model.profile.presence == status
                Button {
                    KODEHaptics.selection()
                    model.setPresence(status)
                    onClose()
                } label: {
                    HStack(spacing: 10) {
                        PresenceDot(status: status, size: 16)
                        Text(status.turkishLabel)
                            .font(KozFont.body(13.5, weight: on ? .bold : .medium))
                            .foregroundStyle(on ? status.semanticColor : Koz.paper)
                        Spacer(minLength: 8)
                        if on {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(status.semanticColor)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(on ? status.semanticColor.opacity(0.14) : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            Rectangle().fill(Koz.line).frame(height: 1).padding(.vertical, 3)
            Toggle(isOn: Binding(
                get: { model.powerSavingToggleOn },
                set: { model.setPowerSaving($0) }
            )) {
                Text("Güç tasarrufu")
                    .font(KozFont.body(13, weight: .semibold))
                    .foregroundStyle(Koz.paper)
            }
            .tint(Koz.ember)
            .padding(.horizontal, 10)
            .frame(height: 40)
            Button {
                onClose()
                onMore()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 13, weight: .semibold)).frame(width: 16)
                    Text("Daha fazla…").font(KozFont.body(13, weight: .semibold))
                    Spacer()
                }
                .foregroundStyle(Koz.apricot)
                .padding(.horizontal, 10)
                .frame(height: 38)
                .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
        }
        .padding(6)
        .frame(width: 210)
        .background(Koz.fold(18, sharp: 6).fill(Koz.surface))
        .overlay(Koz.fold(18, sharp: 6).stroke(Koz.lineStrong, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
    }
}

struct FeedCreateTopButton: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var side: CGFloat = 32
    @State private var bounce = false

    private var onFeed: Bool { model.selectedTab == 2 }
    private var quiet: Bool { reduceMotion || model.pausesAmbientMotion }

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

