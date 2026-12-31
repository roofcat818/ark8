import SwiftUI
import UIKit
import CryptoKit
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
        Color.clear.frame(height: 14).id("chat-bottom-anchor")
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
    var chat: Bool = false

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.handle = handle
        view.chat = chat
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.handle = handle
        uiView.chat = chat
        uiView.attach()
    }

    final class ProbeView: UIView {
        var handle: KODEScrollHandle?
        var chat = false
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
            if chat { found.refreshControl = nil }
            handle.attach(found)
        }

        private func findScrollView() -> UIScrollView? {
            var node: UIView? = self
            while let current = node {
                if let scroll = current as? UIScrollView, scroll.bounds.height > 40 { return scroll }
                if let scroll = descendantScroll(in: current) { return scroll }
                node = current.superview
            }
            return nil
        }

        private func descendantScroll(in root: UIView) -> UIScrollView? {
            var best: UIScrollView?
            func walk(_ view: UIView) {
                if let scroll = view as? UIScrollView, scroll.bounds.height > 80, scroll.isScrollEnabled {
                    if scroll.bounds.height >= (best?.bounds.height ?? 0) { best = scroll }
                }
                view.subviews.forEach(walk)
            }
            walk(root)
            return best
        }
    }
}

struct KODEScrollButtons: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var handle: KODEScrollHandle
    var unread: Int = 0
    var chat: Bool = false
    var awayFromLatest: Bool = false

    var body: some View {
        VStack(spacing: 10) {
            if !chat, handle.awayFromTop {
                scrollButton(systemName: "chevron.up", label: "Başa dön") {
                    handle.scrollToTop()
                }
            }
            if chat, handle.awayFromBottom || unread > 0 {
                Button {
                    handle.scrollToBottom()
                } label: {
                    Text(unread > 0 ? "yeni mesaj ↓" : "↓")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(model.palette.onAccent)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(model.palette.accent)
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel(unread > 0 ? "yeni mesaj ↓" : "En alta in")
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
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(label)
    }
}

struct KODEScrollChrome: ViewModifier {
    @EnvironmentObject var model: AppModel
    @StateObject private var handle = KODEScrollHandle()
    var unread: Int = 0
    var chat: Bool = false
    var awayFromLatest: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                KODEScrollObserver(handle: handle, chat: chat)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
            )
            .overlay(alignment: .bottomTrailing) {
                KODEScrollButtons(handle: handle, unread: unread, chat: chat, awayFromLatest: awayFromLatest)
            }
            .onChange(of: model.scrollToTopTick) { _, _ in
                handle.scrollToTop()
            }
    }
}

extension View {
    func kodeScrollChrome(unread: Int = 0, chat: Bool = false, awayFromLatest: Bool = false) -> some View {
        modifier(KODEScrollChrome(unread: unread, chat: chat, awayFromLatest: awayFromLatest))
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
            .buttonStyle(KODEPressButtonStyle())
            .padding(.bottom, 10)
            .accessibilityLabel(count > 0 ? "\(count) yeni mesaj" : "En alta in")
        }
    }
}

enum ChatScroll {
    static let bottomID = "chat-bottom-anchor"

    static func scrollToBottom(_ proxy: ScrollViewProxy) {
        pin(proxy, lastID: nil, animated: true)
    }

    static func pin(_ proxy: ScrollViewProxy, lastID: String?, animated: Bool) {
        _ = lastID
        let apply = {
            proxy.scrollTo(bottomID, anchor: .bottom)
        }
        if animated {
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.2), apply)
            }
        } else {
            DispatchQueue.main.async {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction, apply)
            }
        }
    }

    static func pinAfterLayout(_ proxy: ScrollViewProxy, lastID: String?) async {
        pin(proxy, lastID: lastID, animated: false)
        try? await Task.sleep(nanoseconds: 60_000_000)
        pin(proxy, lastID: lastID, animated: false)
    }

    static func scrollTo(_ proxy: ScrollViewProxy, id: String) {
        DispatchQueue.main.async {
            proxy.scrollTo(id, anchor: .center)
        }
    }
}

/// iOS 17 bottom pin: defaultScrollAnchor + scrollPosition, no opening jump.
struct ChatBottomPinModifier: ViewModifier {
    var lastID: String?
    var lastCount: Int = 0
    var lastOutgoing: Bool
    var keyboardTick: Int
    var proxy: ScrollViewProxy
    @Binding var follow: Bool
    @Binding var pendingNew: Int
    @Binding var positionID: String?
    @State private var pinReady = false

    func body(content: Content) -> some View {
        content
            .defaultScrollAnchor(.bottom)
            .background(ChatFollowProbe(follow: $follow, pendingNew: $pendingNew))
            .background(ChatTrueBottomPinner(follow: follow, tick: lastCount &+ keyboardTick &+ (lastID?.hashValue ?? 0)))
            .task(id: lastID ?? "chat-empty") {
                if !pinReady {
                    await ChatScroll.pinAfterLayout(proxy, lastID: lastID)
                    positionID = lastID ?? ChatScroll.bottomID
                    follow = true
                    pendingNew = 0
                } else if follow {
                    await ChatScroll.pinAfterLayout(proxy, lastID: lastID)
                    positionID = lastID ?? ChatScroll.bottomID
                    pendingNew = 0
                }
                pinReady = true
            }
            .onChange(of: lastID) { _, newID in
                pinForNewMessage(proxy: proxy, newID: newID)
            }
            .onChange(of: keyboardTick) { _, _ in
                guard follow else { return }
            positionID = ChatScroll.bottomID
            ChatScroll.pin(proxy, lastID: nil, animated: false)
            }
    }

    private func pinForNewMessage(proxy: ScrollViewProxy, newID: String?) {
        guard pinReady, let newID else { return }
        if lastOutgoing || follow {
            follow = true
            pendingNew = 0
            positionID = ChatScroll.bottomID
            ChatScroll.pin(proxy, lastID: nil, animated: true)
        } else {
            pendingNew += 1
        }
    }
}

/// Pins the underlying scroll view to its true content bottom while the user is following.
/// Scrolling to a row id stops short when the row, composer inset, or late layout grows.
private struct ChatTrueBottomPinner: UIViewRepresentable {
    var follow: Bool
    var tick: Int

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.follow = follow
        uiView.attach()
        if follow { uiView.pinIfFollowing() }
    }

    final class ProbeView: UIView {
        var follow = true
        private weak var scrollView: UIScrollView?
        private var observations: [NSKeyValueObservation] = []

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            attach()
            pinIfFollowing()
        }

        func attach() {
            guard window != nil, let found = findScrollView() else { return }
            found.clipsToBounds = true
            found.layer.masksToBounds = true
            if found.refreshControl != nil {
                found.refreshControl?.endRefreshing()
                found.refreshControl = nil
            }
            if found !== scrollView {
                scrollView = found
                observations = [
                    found.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                        self?.pinIfFollowing()
                    },
                    found.observe(\.bounds, options: [.new]) { [weak self] _, _ in
                        self?.pinIfFollowing()
                    },
                    found.observe(\.contentInset, options: [.new]) { [weak self] _, _ in
                        self?.pinIfFollowing()
                    },
                ]
            }
        }

        func pinIfFollowing() {
            guard follow, let scroll = scrollView else { return }
            guard !scroll.isDragging, !scroll.isTracking, !scroll.isDecelerating else { return }
            scroll.layoutIfNeeded()
            let inset = scroll.adjustedContentInset
            let topY = -inset.top
            let visibleHeight = scroll.bounds.height - inset.top - inset.bottom
            // Short threads carry bottom padding for the jump button. That padding
            // must not pin the list and clip the first message.
            let overflow = scroll.contentSize.height - visibleHeight
            let y = overflow <= 80 ? topY : max(topY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
            guard abs(scroll.contentOffset.y - y) > 0.5 else { return }
            scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: y), animated: false)
        }

        private func findScrollView() -> UIScrollView? {
            kodeNearestScrollView(from: self)
        }
    }
}

/// The pin probe sits in a background, which is often a sibling of the scroll view.
private func kodeNearestScrollView(from view: UIView) -> UIScrollView? {
    var node: UIView? = view
    while let current = node {
        if let scroll = current as? UIScrollView, scroll.bounds.height > 40 { return scroll }
        if let scroll = kodeScrollView(in: current, containing: view) { return scroll }
        node = current.superview
    }
    return nil
}

private func kodeScrollView(in root: UIView, containing view: UIView) -> UIScrollView? {
    let probe = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
    var best: UIScrollView?
    var bestArea = CGFloat.greatestFiniteMagnitude
    func consider(_ scroll: UIScrollView) {
        guard scroll.bounds.height > 40 else { return }
        let frame = scroll.convert(scroll.bounds, to: nil)
        guard probe == .zero || frame.contains(probe) else { return }
        let area = frame.width * frame.height
        if area < bestArea {
            best = scroll
            bestArea = area
        }
    }
    func walk(_ node: UIView) {
        if let scroll = node as? UIScrollView { consider(scroll) }
        for sub in node.subviews { walk(sub) }
    }
    for sub in root.subviews { walk(sub) }
    return best
}

/// Tracks whether the chat is parked at the latest message. `scrollPosition` reports
/// an earlier row even while the bottom anchor is visible, which used to clear follow
/// and stop incoming messages from scrolling into view.
private struct ChatFollowProbe: UIViewRepresentable {
    @Binding var follow: Bool
    @Binding var pendingNew: Int

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.follow = follow
        view.onChange = { next in
            if follow != next { follow = next }
            if next { pendingNew = 0 }
        }
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.follow = follow
        uiView.onChange = { next in
            if follow != next { follow = next }
            if next { pendingNew = 0 }
        }
        uiView.attach()
    }

    final class ProbeView: UIView {
        var follow = true
        var onChange: ((Bool) -> Void)?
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
            guard window != nil, let found = findScrollView() else { return }
            found.clipsToBounds = true
            found.layer.masksToBounds = true
            if found !== scrollView {
                scrollView = found
                observations = [
                    found.observe(\.contentOffset, options: [.new]) { [weak self] scroll, _ in
                        self?.refresh(scroll)
                    },
                    found.observe(\.contentSize, options: [.new]) { [weak self] scroll, _ in
                        self?.refresh(scroll)
                    },
                ]
            }
            refresh(found)
        }

        private func refresh(_ scroll: UIScrollView) {
            let inset = scroll.adjustedContentInset
            let visibleBottom = scroll.contentOffset.y + scroll.bounds.height - inset.bottom
            let distance = scroll.contentSize.height - visibleBottom
            let fits = scroll.contentSize.height <= scroll.bounds.height - inset.top - inset.bottom + 8
            let next = fits || distance <= 72
            let userScrolling = scroll.isDragging || scroll.isDecelerating || scroll.isTracking
            // Follow changes only while the person is scrolling. A layout jump
            // must not turn follow back on while they are reading history.
            if userScrolling, follow != next {
                follow = next
                DispatchQueue.main.async { self.onChange?(next) }
            }
        }

        private func findScrollView() -> UIScrollView? {
            kodeNearestScrollView(from: self)
        }
    }
}

/// Holds live composer text without publishing into AppModel or the chat screen.
final class ChatDraftBridge {
    var text = ""
    var appendHandler: ((String) -> Void)?
    var replaceHandler: ((String) -> Void)?

    func append(_ chunk: String) {
        appendHandler?(chunk)
    }

    func replace(_ value: String) {
        replaceHandler?(value)
        text = value
    }
}

enum ChatDraftIO {
    static func scheduleSave(_ work: @escaping () -> Void) -> Task<Void, Never> {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            work()
        }
    }

    static func emitTyping(_ send: @escaping () -> Void) {
        Task.detached(priority: .utility) {
            send()
        }
    }
}

enum KODEImageCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func contentKey(_ prefix: String, data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return prefix + "-" + digest.map { String(format: "%02x", $0) }.joined()
    }

    static func image(key: String, data: Data) -> UIImage? {
        let nsKey = key as NSString
        if let hit = cache.object(forKey: nsKey) { return hit }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: nsKey)
        return image
    }

    static func asset(_ name: String) -> UIImage? {
        let key = "asset:\(name)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = UIImage(named: name) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

struct KODECachedAssetImage: View {
    let name: String

    var body: some View {
        if let image = KODEImageCache.asset(name) {
            Image(uiImage: image).resizable()
        } else {
            Image(name).resizable()
        }
    }
}

private struct KODEPauseMotionKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var kodePauseMotion: Bool {
        get { self[KODEPauseMotionKey.self] }
        set { self[KODEPauseMotionKey.self] = newValue }
    }
}

/// Text field whose keystrokes stay inside this view.
struct IsolatedChatTextField: View {
    let placeholder: String
    var axis: Axis = .vertical
    var lineLimit: ClosedRange<Int> = 1...5
    var vertical: Bool = true
    var seed: String
    var bridge: ChatDraftBridge
    var focused: FocusState<Bool>.Binding? = nil
    var disablePredictive: Bool = false
    var onChange: (String) -> Void

    @State private var text = ""

    var body: some View {
        Group {
            if let focused {
                field.focused(focused)
            } else {
                field
            }
        }
        .onAppear {
            if text.isEmpty { text = seed }
            bridge.text = text
            bridge.appendHandler = { chunk in
                text += chunk
                bridge.text = text
                onChange(text)
            }
            bridge.replaceHandler = { value in
                text = value
                bridge.text = text
                onChange(text)
            }
        }
        .onChange(of: text) { _, value in
            bridge.text = value
            onChange(value)
        }
    }

    private var field: some View {
        Group {
            if vertical {
                TextField(placeholder, text: $text, axis: .vertical)
                    .lineLimit(lineLimit)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textInputAutocapitalization(disablePredictive ? .never : .sentences)
        .autocorrectionDisabled(disablePredictive)
    }
}

extension View {
    func chatBottomPin(
        lastID: String?,
        lastCount: Int = 0,
        lastOutgoing: Bool,
        keyboardTick: Int,
        proxy: ScrollViewProxy,
        follow: Binding<Bool>,
        pendingNew: Binding<Int>,
        positionID: Binding<String?>
    ) -> some View {
        modifier(ChatBottomPinModifier(
            lastID: lastID,
            lastCount: lastCount,
            lastOutgoing: lastOutgoing,
            keyboardTick: keyboardTick,
            proxy: proxy,
            follow: follow,
            pendingNew: pendingNew,
            positionID: positionID
        ))
    }
}
