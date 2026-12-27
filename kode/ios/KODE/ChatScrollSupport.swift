import SwiftUI
import UIKit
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

final class KODEScrollHandle: ObservableObject {
    weak var scrollView: UIScrollView?
    @Published var awayFromTop = false
    @Published var awayFromBottom = false

    func attach(_ scrollView: UIScrollView) {
        self.scrollView = scrollView
        refresh(scrollView)
    }

    func refresh(_ scrollView: UIScrollView) {
        let top = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
        let visibleBottom = scrollView.contentOffset.y + scrollView.bounds.height - scrollView.adjustedContentInset.bottom
        let distanceFromBottom = scrollView.contentSize.height - visibleBottom
        let canScroll = scrollView.contentSize.height > scrollView.bounds.height - scrollView.adjustedContentInset.top - scrollView.adjustedContentInset.bottom + 24
        let nextTop = canScroll && top > 140
        let nextBottom = canScroll && distanceFromBottom > 64
        if awayFromTop != nextTop { awayFromTop = nextTop }
        if awayFromBottom != nextBottom { awayFromBottom = nextBottom }
    }

    func scrollToTop() {
        guard let scrollView else { return }
        let y = -scrollView.adjustedContentInset.top
        scrollView.setContentOffset(CGPoint(x: 0, y: y), animated: true)
    }

    func scrollToBottom() {
        guard let scrollView else { return }
        let inset = scrollView.adjustedContentInset
        let y = max(-inset.top, scrollView.contentSize.height - scrollView.bounds.height + inset.bottom)
        scrollView.setContentOffset(CGPoint(x: 0, y: y), animated: true)
    }
}

struct KODEScrollObserver: UIViewRepresentable {
    var handle: KODEScrollHandle

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.handle = handle
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.handle = handle
        uiView.attach()
    }

    final class ProbeView: UIView {
        var handle: KODEScrollHandle?
        private weak var scrollView: UIScrollView?
        private var observations: [NSKeyValueObservation] = []

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            attach()
        }

        func attach() {
            guard window != nil, let handle else { return }
            guard let found = findScrollView() else { return }
            if found !== scrollView {
                scrollView = found
                observations = [
                    found.observe(\.contentOffset, options: [.new]) { [weak self] scroll, _ in
                        self?.handle?.refresh(scroll)
                    },
                    found.observe(\.contentSize, options: [.new]) { [weak self] scroll, _ in
                        self?.handle?.refresh(scroll)
                    },
                    found.observe(\.bounds, options: [.new]) { [weak self] scroll, _ in
                        self?.handle?.refresh(scroll)
                    },
                ]
            }
            handle.attach(found)
        }

        private func findScrollView() -> UIScrollView? {
            var node: UIView? = superview
            while let current = node {
                if let scroll = current as? UIScrollView { return scroll }
                node = current.superview
            }
            guard let window else { return nil }
            let point = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: window)
            var best: UIScrollView?
            func walk(_ view: UIView) {
                if let scroll = view as? UIScrollView {
                    let frame = scroll.convert(scroll.bounds, to: window)
                    if frame.contains(point), scroll.bounds.height >= (best?.bounds.height ?? 0) {
                        best = scroll
                    }
                }
                view.subviews.forEach(walk)
            }
            walk(window)
            return best
        }
    }
}

struct KODEScrollButtons: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var handle: KODEScrollHandle
    var unread: Int = 0
    var preferBottom: Bool = false

    var body: some View {
        VStack(spacing: 10) {
            if handle.awayFromTop {
                scrollButton(systemName: "chevron.up", label: "Başa dön") {
                    handle.scrollToTop()
                }
            }
            if handle.awayFromBottom || unread > 0 || preferBottom && handle.awayFromBottom {
                scrollButton(systemName: "chevron.down", label: unread > 0 ? "\(unread) yeni mesaj" : "En alta in", badge: unread) {
                    handle.scrollToBottom()
                }
            }
        }
        .padding(.trailing, 14)
        .padding(.bottom, 14)
    }

    private func scrollButton(systemName: String, label: String, badge: Int = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: systemName)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(model.palette.onAccent)
                    .frame(width: 44, height: 44)
                    .background(model.palette.accent)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                if badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(model.palette.onAccent)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(model.palette.text)
                        .clipShape(Capsule())
                        .offset(x: 6, y: -4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct KODEScrollChrome: ViewModifier {
    @EnvironmentObject var model: AppModel
    @StateObject private var handle = KODEScrollHandle()
    var unread: Int = 0

    func body(content: Content) -> some View {
        content
            .background(KODEScrollObserver(handle: handle))
            .overlay(alignment: .bottomTrailing) {
                KODEScrollButtons(handle: handle, unread: unread)
            }
            .onChange(of: model.scrollToTopTick) { _, _ in
                handle.scrollToTop()
            }
    }
}

extension View {
    func kodeScrollChrome(unread: Int = 0) -> some View {
        modifier(KODEScrollChrome(unread: unread))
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
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(model.palette.onAccent)
                        .frame(width: 44, height: 44)
                        .background(model.palette.accent)
                        .clipShape(Circle())
                    if count > 0 {
                        Text(count > 99 ? "99+" : "\(count)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(model.palette.onAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(model.palette.text)
                            .clipShape(Capsule())
                            .offset(x: 6, y: -4)
                    }
                }
            }
            .buttonStyle(.plain)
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
