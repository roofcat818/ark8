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
    var action: () -> Void

    var body: some View {
        if count > 0 {
            Button(action: action) {
                Text(ChatScrollPolicy.pillLabel(count: count))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color(hex: "C81E32"))
                    .clipShape(Capsule())
            }
            .padding(.bottom, 8)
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
