import SwiftUI
import UIKit

struct MainTabView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        MainTabChrome(navigation: model.navigation)
    }
}

private struct MainTabChrome: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var navigation: AppNavigationState
    @ObservedObject private var keyboard = KODEKeyboardGate.shared
    @State private var statusMenuOpen = false
    @State private var showStatusSheet = false

    private var keyboardOpen: Bool { keyboard.isOpen }

    private var showsChrome: Bool {
        !model.hidesTabBar && !(model.selectedTab == 2 && model.showWorldViewer)
    }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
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
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showsChrome {
                VStack(spacing: 0) {
                    KODEPersistentTopBar(statusMenuOpen: $statusMenuOpen)
                    Spacer(minLength: 0)
                        .allowsHitTesting(false)
                    if !keyboardOpen {
                        ZStack(alignment: .top) {
                            HStack(spacing: 4) {
                                tabButton(0, "Sohbetler", "bubble.left.and.text.bubble.right", badge: model.chatsUnreadTotal)
                                tabButton(2, "Spark", "sparkles", badge: model.questState.claimableCount)
                                Color.clear.frame(width: 58, height: 50)
                                tabButton(3, "Alanlar", "hexagon", badge: model.alanUnreadTotal)
                                tabButton(4, "Ayarlar", "gearshape")
                            }
                            .padding(6)
                            .background(Koz.fold(KozLayout.radiusBar, sharp: 8).fill(Koz.surface.opacity(0.82)))
                            .overlay(Koz.fold(KozLayout.radiusBar, sharp: 8).stroke(Koz.line, lineWidth: 1))
                            .padding(.horizontal, 12)
                            .padding(.top, 18)
                            .padding(.bottom, 4)

                            FeedCreateCenterButton()
                                .offset(y: -6)
                        }
                        .kozChrome(.bottom)
                    }
                }
            }
        }
        .background(KODESwipeBack())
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
            .presentationDetents([.height(560)])
            .presentationDragIndicator(.visible)
            .presentationBackground(Koz.ink)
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
                    .padding(.bottom, model.hidesTabBar ? 8 : 78)
            }
        }
    }

    private func tabPage<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        let on = model.selectedTab == index
        return content()
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .background(KODEPageInteraction(enabled: on))
            .accessibilityHidden(!on)
            .zIndex(on ? 1 : 0)
            .environment(\.kodePauseMotion, keyboardOpen || !on)
    }

    private func tabButton(_ index: Int, _ title: String, _ icon: String, badge: Int = 0) -> some View {
        let on = model.selectedTab == index
        return Button {
            KODEHaptics.selection()
            model.showFeedActivity = false
            if index == 3 {
                model.showWorldViewer = false
                model.returnToAlanlarList()
            } else if on {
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
        .accessibilityIdentifier("tab-\(title)")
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
    private var headerAvatarSide: CGFloat { width <= 320 ? 36 : (compact ? 40 : 44) }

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
                PowerSavingTopButton(side: iconSide)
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
                        HStack(spacing: 4) {
                            Text(model.ownNickname)
                                .font(KozFont.body(12.5, weight: .bold, relativeTo: .subheadline))
                                .foregroundStyle(Koz.paper)
                                .lineLimit(1)
                            KozLevelBadge(
                                level: model.questState.level,
                                size: 16,
                                character: model.activeSparkCharacter,
                                animated: false,
                                themeIndependent: true
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Profil kartım, seviye \(model.questState.level)")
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
            .frame(width: width <= 320 ? 36 : (compact ? 78 : 96))
            ZStack(alignment: .topLeading) {
                Button { openProfile() } label: {
                    HStack(spacing: 4) {
                        KAvatar(name: model.ownFeedAuthorName(), personID: model.kodeID, size: headerAvatarSide, animated: true)
                            .allowsHitTesting(false)
                        if width <= 320 {
                            KozLevelBadge(
                                level: model.questState.level,
                                size: 16,
                                character: model.activeSparkCharacter,
                                animated: false,
                                themeIndependent: true
                            )
                        }
                    }
                    .frame(height: headerAvatarSide + 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Profil kartım, seviye \(model.questState.level)")
                OwnStorySparkButton(side: 13)
                    .offset(x: -7, y: -5)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .frame(height: 52)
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

/// Raised center create control. A folded Köz card with an ember spark, not a plus.
struct FeedCreateCenterButton: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Button {
            KODEHaptics.tap()
            model.showFeedActivity = false
            model.showFeedCreateSheet = true
        } label: {
            ZStack {
                Circle()
                    .fill(Koz.emberGradient)
                    .frame(width: 58, height: 58)
                    .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1.2))
                    .shadow(color: Koz.ember.opacity(0.5), radius: 10, y: 4)
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Koz.onEmber)
            }
            .frame(width: 64, height: 64)
            .contentShape(Circle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Paylaş")
    }
}

struct KozCreateGlyph: View {
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            Koz.fold(size * 0.28, sharp: size * 0.1)
                .fill(Koz.onEmber.opacity(0.92))
                .frame(width: size * 0.72, height: size * 0.86)
                .rotationEffect(.degrees(-8))
                .offset(x: -size * 0.06, y: size * 0.04)
            Koz.fold(size * 0.28, sharp: size * 0.1)
                .stroke(Koz.paper.opacity(0.9), lineWidth: max(1.2, size * 0.06))
                .frame(width: size * 0.72, height: size * 0.86)
                .rotationEffect(.degrees(7))
                .offset(x: size * 0.08, y: -size * 0.02)
            SparkEmblemShape(pinch: 0.16)
                .fill(Koz.apricot)
                .frame(width: size * 0.34, height: size * 0.34)
                .offset(x: size * 0.22, y: -size * 0.28)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct PowerSavingTopButton: View {
    @EnvironmentObject var model: AppModel
    var side: CGFloat = 32

    private var on: Bool { model.powerSavingToggleOn }

    var body: some View {
        Button {
            KODEHaptics.selection()
            model.togglePowerSaving()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.35, style: .continuous)
                    .fill(on ? Koz.ok.opacity(0.22) : Koz.layer)
                PowerSavingGlyph(size: side * 0.62, lit: on)
            }
            .frame(width: side, height: side)
            .overlay(
                RoundedRectangle(cornerRadius: side * 0.35, style: .continuous)
                    .stroke(on ? Koz.ok.opacity(0.85) : Koz.line, lineWidth: on ? 1.4 : 1)
            )
            .shadow(color: on ? Koz.ok.opacity(0.45) : .clear, radius: on ? 6 : 0)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(on ? "Güç tasarrufu açık" : "Güç tasarrufu kapalı")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Leaf over a small battery, lit when Güç tasarrufu is on.
struct PowerSavingGlyph: View {
    var size: CGFloat
    var lit: Bool

    var body: some View {
        let tint = lit ? Koz.ok : Koz.muted
        ZStack(alignment: .bottomTrailing) {
            Image(systemName: "leaf.fill")
                .font(.system(size: size * 0.78, weight: .semibold))
                .foregroundStyle(tint)
                .offset(x: -size * 0.08, y: -size * 0.06)
            RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                .stroke(tint, lineWidth: max(1, size * 0.07))
                .frame(width: size * 0.42, height: size * 0.26)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: size * 0.04, style: .continuous)
                        .fill(tint)
                        .frame(width: lit ? size * 0.28 : size * 0.12, height: size * 0.14)
                        .padding(.leading, size * 0.04)
                }
                .overlay(alignment: .trailing) {
                    Capsule()
                        .fill(tint)
                        .frame(width: size * 0.05, height: size * 0.12)
                        .offset(x: size * 0.06)
                }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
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

/// Hidden tab and hub pages stay mounted. This gate disables only a container that holds this page alone.
struct KODEPageInteraction: UIViewRepresentable {
    var enabled: Bool

    func makeUIView(context: Context) -> GateView {
        let view = GateView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ uiView: GateView, context: Context) {
        uiView.enabled = enabled
        uiView.apply()
    }

    static func dismantleUIView(_ uiView: GateView, coordinator: ()) {
        uiView.releaseOwnedContainer()
    }

    final class GateView: UIView {
        var enabled = true
        private weak var owned: UIView?

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            apply()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        func apply() {
            guard window != nil else { return }
            let container = exclusiveContainer()
            if let owned, owned !== container {
                owned.isUserInteractionEnabled = true
            }
            owned = container
            container?.isUserInteractionEnabled = enabled
        }

        func releaseOwnedContainer() {
            owned?.isUserInteractionEnabled = true
            owned = nil
        }

        /// Only the nearest container that holds this page alone may be switched.
        /// Climbing higher can disable a host shared with the visible page.
        private func exclusiveContainer() -> UIView? {
            guard let parent = superview, !(parent is UIWindow) else { return nil }
            let gates = Self.gates(in: parent)
            guard gates.count == 1, gates[0] === self else { return nil }
            return parent
        }

        private static func gates(in root: UIView) -> [GateView] {
            var found: [GateView] = []
            func walk(_ view: UIView) {
                if let gate = view as? GateView { found.append(gate) }
                view.subviews.forEach(walk)
            }
            walk(root)
            return found
        }
    }
}

