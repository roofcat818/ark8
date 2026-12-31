import SwiftUI
import KODECore

struct KODEHeaderChrome: ViewModifier {
    @EnvironmentObject var model: AppModel
    var onFeedShare: (() -> Void)? = nil

    func body(content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Button {
                        model.showIdentity = true
                    } label: {
                        Text("KODE")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .tracking(1.4)
                            .foregroundStyle(model.palette.text)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(model.palette.hairline.opacity(0.7), lineWidth: 0.6))
                    }
                    .accessibilityLabel("KODE")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let onFeedShare {
                        Button(action: onFeedShare) {
                            Image(systemName: "plus")
                        }
                        .foregroundStyle(model.palette.accent)
                        .accessibilityLabel("Paylaş")
                    }
                }
            }
    }
}

/// Single bottom clearance for the overlaid tab bar. Screens must not add their own 64/78/88 gaps.
/// Profile bubble: 62 pt avatar / 0.626 hole, plus 8 pt, plus 10 pt top and 4 pt bottom padding ≈ 121.
/// 122 pt keeps the Alan composer above that bubble. The inset sits above the home indicator.
enum KODEChromeMetrics {
    static let tabBarClearance: CGFloat = 122
}

extension View {
    func kodeHeaderChrome(onFeedShare: (() -> Void)? = nil) -> some View {
        modifier(KODEHeaderChrome(onFeedShare: onFeedShare))
    }

    /// Root tab pages share the persistent top bar. Hide the navigation bar so
    /// content does not jump when switching tabs or when lists load.
    func kodeTabRoot() -> some View {
        modifier(KODETabRootChrome())
    }
}

/// Tab roots sit under the overlaid top and bottom bars. The navigation stack
/// itself stays full height, so opening a chat does not resize the pushed page.
private struct KODETabRootChrome: ViewModifier {
    @EnvironmentObject var model: AppModel

    func body(content: Content) -> some View {
        KODETabRootChromeBody(navigation: model.navigation) {
            content
        }
    }
}

private struct KODETabRootChromeBody<Content: View>: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var navigation: AppNavigationState
    @ObservedObject private var keyboard = KODEKeyboardGate.shared
    @ViewBuilder var content: () -> Content

    private var topInset: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 68 : (UIScreen.main.bounds.width <= 375 ? 58 : 62)
    }

    var body: some View {
        content()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarHidden(true)
            .background(KODESwipeBack())
            .safeAreaInset(edge: .top, spacing: 0) {
                if !model.hidesTabBar {
                    // Mini Masa sits above this page. Keep the persistent top bar
                    // clearance so the Alan header never slides under it.
                    Koz.surface.frame(height: model.showsMiniMasaBar ? 0 : topInset)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !model.hidesTabBar && !keyboard.isOpen {
                    Color.clear.frame(height: KODEChromeMetrics.tabBarClearance)
                }
            }
    }
}

struct EmbeddedTabRootChrome: ViewModifier {
    var embedded: Bool

    func body(content: Content) -> some View {
        if embedded {
            content.kodeTabRoot()
        } else {
            content
        }
    }
}

struct CallChatButton: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        KODECallControlButton(
            title: "Sohbet",
            icon: "bubble.left.and.bubble.right",
            active: false,
            badgeCount: model.activeCallUnreadCount
        ) {
            model.minimizeCallToChat()
        }
    }
}

struct CallMinimizedBar: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord

    var body: some View {
        Button {
            model.restoreCallScreen()
        } label: {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                HStack(spacing: 8) {
                    Image(systemName: "phone.fill")
                    Text(CallChrome.minimizedBarText(elapsed: model.minimizedCallElapsed))
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    Text(call.contactName)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Koz.onEmber)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Koz.emberGradient)
            }
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Aramaya dön")
        .background(model.palette.accent.ignoresSafeArea(edges: .top))
    }
}

struct IncomingBannerView: View {
    @EnvironmentObject var model: AppModel
    let banner: IncomingBanner

    var body: some View {
        HStack(spacing: 8) {
            Button {
                model.openIncomingBanner()
            } label: {
                HStack(spacing: 10) {
                    if banner.isNudge {
                        KAvatar(name: banner.name, personID: banner.contactID, size: 36, animated: false)
                        Image(systemName: "bolt.fill")
                            .foregroundStyle(Koz.spark)
                    } else {
                        Image(systemName: "bubble.left.fill")
                            .foregroundStyle(model.palette.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(banner.name).font(.subheadline.weight(.semibold))
                        KODEEmojiText(banner.isNudge ? "Lightning gönderdi ⚡" : banner.preview, size: 12, relativeTo: .caption).font(.caption).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .foregroundStyle(model.palette.text)

            Button {
                model.incomingBanner = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(model.palette.secondary)
                    .frame(width: 28, height: 28)
                    .background(model.palette.surface.opacity(0.7))
                    .clipShape(Circle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Bildirimi kapat")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
        .background(model.palette.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }
}

