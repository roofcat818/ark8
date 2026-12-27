import SwiftUI
import KODECore

struct ChatScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct ChatScrollState {
    var distanceFromBottom: CGFloat = 0
    var pendingNew = 0
    var follow = true
}

struct ChatBottomAnchor: View {
    var body: some View {
        Color.clear.frame(height: 1).id("chat-bottom-anchor")
    }
}

struct NewMessagesPill: View {
    @EnvironmentObject var model: AppModel
    let count: Int
    var visible: Bool = true
    var action: () -> Void

    var body: some View {
        if visible || count > 0 {
            Button(action: action) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.down")
                    if count > 0 {
                        Text(count > 99 ? "99+" : "\(count)")
                            .font(KODEType.micro.weight(.bold))
                    }
                }
                .foregroundStyle(model.palette.onAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(model.palette.accent)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            }
            .padding(.bottom, 10)
            .accessibilityLabel(count > 0 ? "\(count) yeni mesaj" : "En alta in")
        }
    }
}

enum ChatScroll {
    static func scrollToBottom(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo("chat-bottom-anchor", anchor: .bottom)
            }
        }
    }

    static func scrollTo(_ proxy: ScrollViewProxy, id: String) {
        DispatchQueue.main.async {
            proxy.scrollTo(id, anchor: .center)
        }
    }
}
