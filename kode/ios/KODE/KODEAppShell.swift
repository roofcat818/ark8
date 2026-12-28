import SwiftUI
import UIKit

struct KODEAppShell: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if !model.hidesTabBar && !(model.selectedTab == 1 && model.showWorldViewer) {
                shellTopBar
            }
            if model.callMinimized, let call = model.activeCall, !model.isAlanHangout {
                CallMinimizedBar(call: call)
            }
            ZStack {
                page(0) { KisilerHubView() }
                page(1) {
                    ZStack {
                        KodeWorldScreen()
                            .opacity(model.showWorldViewer ? 0 : 1)
                            .allowsHitTesting(!model.showWorldViewer)
                        if model.showWorldViewer {
                            WorldStoryViewer {
                                model.showWorldViewer = false
                            }
                        }
                    }
                }
                page(2) { AlanCanliSahneView() }
                page(3) { AyarlarScreen() }
                if model.showFeedActivity, !model.hidesTabBar {
                    Color.black.opacity(0.18).ignoresSafeArea()
                        .onTapGesture { model.showFeedActivity = false }
                    VStack {
                        HStack {
                            Spacer()
                            FeedActivityView()
                                .frame(width: min(320, UIScreen.main.bounds.width - 24), height: min(UIScreen.main.bounds.height * 0.6, 460))
                                .background(Color(hex: "101218"))
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !model.hidesTabBar {
                VStack(spacing: 0) {
                    if model.showsMiniMasaBar { MiniMasaBar() }
                    HStack(spacing: 2) {
                        tab(0, "Kişiler", .sohbetler, badge: model.chatsUnreadTotal)
                        tab(1, "KODE World", .world)
                        tab(2, "Alanlar", .alanlar, badge: model.alanUnreadTotal)
                        tab(3, "Ayarlar", .settings)
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                    .background(Color(hex: "101218"))
                    .overlay(alignment: .top) {
                        Rectangle().fill(Color(hex: "242938")).frame(height: 1)
                    }
                }
            }
        }
        .background(Color(hex: "07080C").ignoresSafeArea())
        .safeAreaPadding(.top)
        .onAppear { restoreChromeIfIdle() }
        .onChange(of: model.selectedTab) { _, _ in
            KODEKeyboard.dismiss()
            restoreChromeIfIdle()
        }
        .sheet(isPresented: $model.showNowPlaying) {
            NavigationStack { NowPlayingSettings() }
        }
        .sheet(isPresented: $model.showCallHistory) { CallsHistoryView() }
        .sheet(isPresented: $model.showIdentity) { IdentityView() }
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
            .environmentObject(model)
        }
        .sheet(isPresented: $model.showNewPost) { NewPostView().environmentObject(model) }
        .fullScreenCover(isPresented: $model.showStoryCreator) { StoryCreatorView().environmentObject(model) }
    }

    private var shellTopBar: some View {
        HStack(spacing: 10) {
            KODEHeaderHexMark()
            Button {
                KODEKeyboard.dismiss()
                model.showProfileCard = true
            } label: {
                KAvatar(name: model.ownFeedAuthorName(), personID: model.kodeID, size: 36, animated: model.sparkAvatarMotionEnabled)
                    .clipShape(Circle())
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
        .frame(height: 62)
        .background(Color(hex: "101218"))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(hex: "242938")).frame(height: 1)
        }
    }

    private func page<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        content()
            .opacity(model.selectedTab == index ? 1 : 0)
            .allowsHitTesting(model.selectedTab == index)
            .accessibilityHidden(model.selectedTab != index)
    }

    private func tab(_ index: Int, _ title: String, _ icon: KODEIconKind, badge: Int = 0) -> some View {
        Button {
            KODEKeyboard.dismiss()
            if model.showWorldViewer { model.showWorldViewer = false }
            if model.selectedTab == index { model.scrollToTopTick += 1 }
            model.selectedTab = index
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    KODEIcon(kind: icon, size: 22, stroke: 1.7, style: model.selectedTab == index ? .chrome : .line)
                    if badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(hex: "042423"))
                            .padding(.horizontal, 4)
                            .background(Color(hex: "2DD4BF"))
                            .clipShape(Capsule())
                            .offset(x: 10, y: -6)
                    }
                }
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(model.selectedTab == index ? Color(hex: "2DD4BF") : Color(hex: "A1A7B5"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func restoreChromeIfIdle() {
        let chatPresented = model.selectedTab == 0 && (
            model.pendingOpenChatID.map { id in model.contacts.contains(where: { $0.id == id }) } == true
            || model.pendingOpenGroupID.map { id in model.groups.contains(where: { $0.id == id }) } == true
        )
        let overlayOpen = model.showWorldViewer
            || model.showsExpandedAlanMasa
            || (model.activeCall != nil && !model.callMinimized && !model.isAlanHangout)
        guard !chatPresented && !overlayOpen else { return }
        if !model.conversationChromeIDs.isEmpty {
            model.conversationChromeIDs.removeAll()
        }
        if model.pendingOpenChatID != nil { model.pendingOpenChatID = nil }
        if model.pendingOpenGroupID != nil { model.pendingOpenGroupID = nil }
    }
}
