import SwiftUI
import UIKit

// MARK: - Köz yerleşim sistemi
//
// Kurallar:
// 1. Zemin tektir: KozBackdrop ekran koordinatlarına bağlıdır, her sayfada aynı görünür.
// 2. Üst ve alt çubuklar kozChrome(.top/.bottom) yüzeyini kullanır ve VStack içinde yer alır.
// 3. Alt başlıklar kozSubHeader ile kaydırma alanına bağlanır; dinlenirken şeffaftır.
// 4. İçerik boşlukları KozLayout değerlerinden gelir.
// 5. Kaydırma alanının üstüne sabit geçiş/gölge katmanı konmaz.

enum KozLayout {
    static let gutter: CGFloat = 16
    static let stack: CGFloat = 10
    static let section: CGFloat = 18
    static let contentTop: CGFloat = 8
    static let contentBottom: CGFloat = 24
    static let fabClearance: CGFloat = 96
    static let barHeight: CGFloat = 62
    static let radiusSmall: CGFloat = 12
    static let radiusCard: CGFloat = 20
    static let radiusBar: CGFloat = 24
    static let chromeOpacity: Double = 0.78
}

extension View {
    /// Ortak ekran zemini.
    func kozScreen() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KozBackdrop())
    }

    /// Kaydırılan içeriğin standart kenar boşlukları.
    func kozContentInsets(horizontal: CGFloat = KozLayout.gutter, bottom: CGFloat = KozLayout.contentBottom) -> some View {
        padding(.horizontal, horizontal)
            .padding(.top, KozLayout.contentTop)
            .padding(.bottom, bottom)
    }

    /// Kaydırma alanının üstünde duran alt başlık.
    func kozSubHeader<Header: View>(@ViewBuilder _ header: () -> Header) -> some View {
        let content = header()
        return modifier(KozStickyHeader { _ in
            VStack(spacing: KozLayout.stack) { content }
                .padding(.top, KozLayout.contentTop)
                .padding(.bottom, KozLayout.stack)
        })
    }
}

/// Standart kaydırılan ekran iskeleti.
struct KozScrollScreen<Content: View>: View {
    var spacing: CGFloat = KozLayout.section
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content() }
                .kozContentInsets()
        }
        .scrollDismissesKeyboard(.interactively)
        .kozScreen()
    }
}

/// Sohbet benzeri ekranlar: başlık, içerik ve yazma alanı üst üste binmeden dizilir.
struct KozConversationScaffold<Header: View, Content: View, Composer: View>: View {
    var showsComposer = true
    @ViewBuilder var header: () -> Header
    @ViewBuilder var content: () -> Content
    @ViewBuilder var composer: () -> Composer

    var body: some View {
        VStack(spacing: 0) {
            header().kozChrome(.top).zIndex(2)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            if showsComposer {
                composer().kozChrome(.bottom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Dinlenirken şeffaf, içerik altına kayınca hafif malzeme alan yapışkan başlık.
struct KozStickyHeader<Header: View>: ViewModifier {
    var header: (Bool) -> Header
    @StateObject private var tracker = KozHeaderTracker()

    init(@ViewBuilder header: @escaping (Bool) -> Header) {
        self.header = header
    }

    func body(content: Content) -> some View {
        content
            .background(KozHeaderProbe(tracker: tracker).allowsHitTesting(false))
            .safeAreaInset(edge: .top, spacing: 0) {
                header(tracker.scrolled)
                    .frame(maxWidth: .infinity)
                    .background {
                        Rectangle()
                            .fill(.ultraThinMaterial)
                            .overlay(Koz.ink.opacity(0.55))
                            .overlay(alignment: .bottom) { Rectangle().fill(Koz.line.opacity(0.5)).frame(height: 0.5) }
                            .opacity(tracker.scrolled ? 1 : 0)
                    }
                    .clipped()
                    .animation(.easeInOut(duration: 0.22), value: tracker.scrolled)
            }
    }
}

final class KozHeaderTracker: ObservableObject {
    @Published var scrolled = false

    func update(_ scroll: UIScrollView) {
        let next = scroll.contentOffset.y + scroll.adjustedContentInset.top > 6
        guard next != scrolled else { return }
        DispatchQueue.main.async {
            if self.scrolled != next { self.scrolled = next }
        }
    }
}

struct KozHeaderProbe: UIViewRepresentable {
    let tracker: KozHeaderTracker

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.tracker = tracker
        return view
    }

    func updateUIView(_ uiView: Probe, context: Context) {
        uiView.tracker = tracker
        uiView.attach()
    }

    final class Probe: UIView {
        weak var tracker: KozHeaderTracker?
        private weak var scrollView: UIScrollView?
        private var observation: NSKeyValueObservation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            DispatchQueue.main.async { [weak self] in self?.attach() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            attach()
        }

        func attach() {
            guard window != nil, scrollView?.window == nil else { return }
            var node = superview
            var found: UIScrollView?
            var depth = 0
            while let current = node, found == nil, depth < 6 {
                found = Self.find(in: current)
                node = current.superview
                depth += 1
            }
            guard let found else { return }
            scrollView = found
            observation = found.observe(\.contentOffset, options: [.initial, .new]) { [weak self] scroll, _ in
                self?.tracker?.update(scroll)
            }
        }

        private static func find(in root: UIView) -> UIScrollView? {
            var best: UIScrollView?
            func walk(_ view: UIView) {
                if let scroll = view as? UIScrollView, !(scroll is UITextView), scroll.bounds.height > 120,
                   scroll.bounds.height > (best?.bounds.height ?? 0) {
                    best = scroll
                }
                view.subviews.forEach(walk)
            }
            walk(root)
            return best
        }
    }
}

