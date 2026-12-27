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

extension View {
    func kodeHeaderChrome(onFeedShare: (() -> Void)? = nil) -> some View {
        modifier(KODEHeaderChrome(onFeedShare: onFeedShare))
    }

    /// Root tab pages share the persistent top bar. Hide the navigation bar so
    /// content does not jump when switching tabs or when lists load.
    func kodeTabRoot() -> some View {
        self
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarHidden(true)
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
        Button {
            model.minimizeCallToChat()
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .frame(width: 44, height: 44)
                        .background(model.palette.elevated)
                        .clipShape(Circle())
                    if model.activeCallUnreadCount > 0 {
                        Text(model.activeCallUnreadCount > 99 ? "99+" : "\(model.activeCallUnreadCount)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(model.palette.accent)
                            .clipShape(Capsule())
                            .offset(x: 6, y: -4)
                    }
                }
                Text("Sohbet").font(KODEType.micro)
            }
        }
        .foregroundStyle(model.palette.text)
        .accessibilityLabel("Sohbet")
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
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(model.palette.accent)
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
    @State private var nudgeShakeTick = 0

    var body: some View {
        Button {
            model.openIncomingBanner()
        } label: {
            HStack(spacing: 10) {
                if banner.isNudge {
                    KAvatar(name: banner.name, personID: banner.contactID, size: 36, animated: !model.settings.reduceMotion)
                        .shadow(color: model.palette.accent.opacity(0.8), radius: 10)
                        .modifier(NudgeShakeModifier(trigger: nudgeShakeTick))
                    Image(systemName: "iphone.radiowaves.left.and.right")
                        .foregroundStyle(model.palette.accent)
                } else {
                    Image(systemName: "bubble.left.fill")
                        .foregroundStyle(model.palette.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(banner.name).font(.subheadline.weight(.semibold))
                    Text(banner.isNudge ? "Titreşim gönderdi" : banner.preview).font(.caption).lineLimit(1)
                }
                Spacer()
            }
            .padding(12)
            .background(model.palette.elevated)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(banner.isNudge ? model.palette.accent.opacity(0.7) : Color.clear, lineWidth: 1)
            )
            .shadow(color: banner.isNudge ? model.palette.accent.opacity(0.45) : .clear, radius: 12)
            .padding(.horizontal, 16)
        }
        .buttonStyle(KODEPressButtonStyle())
        .foregroundStyle(model.palette.text)
        .onAppear {
            if banner.isNudge, !model.settings.reduceMotion {
                nudgeShakeTick += 1
            }
        }
    }
}

struct MiniPlayerOverlay: View {
    @EnvironmentObject var model: AppModel
    let card: FeedVideoCard
    @State private var offset = CGSize(width: 0, height: 0)
    @State private var drag = CGSize.zero

    var body: some View {
        VStack(spacing: 0) {
            KodeVideoPlayerView(card: card, fillsScreen: false)
                .frame(width: 168, height: 96)
            HStack {
                Button {
                    model.selectedTab = 2
                    model.miniPlayer = nil
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                Spacer()
                Button {
                    model.miniPlayer = nil
                } label: {
                    Image(systemName: "xmark")
                }
            }
            .font(.caption.weight(.bold))
            .padding(8)
            .foregroundStyle(.white)
            .background(Color.black.opacity(0.72))
        }
        .frame(width: 168)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .shadow(radius: 10)
        .offset(x: offset.width + drag.width, y: offset.height + drag.height)
        .gesture(
            DragGesture()
                .onChanged { drag = $0.translation }
                .onEnded { value in
                    offset.width += value.translation.width
                    offset.height += value.translation.height
                    drag = .zero
                }
        )
        .padding(16)
    }
}

struct EmojiFXOverlay: View {
    let effect: EmojiEffect
    let trigger: Int
    @State private var started = Date()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(started)
                guard t < 2.4 else { return }
                switch effect {
                case .splash:
                    drawSplash(context: &context, size: size, t: t)
                case .kiss:
                    drawGlyphs(context: &context, size: size, t: t, glyph: "💋")
                case .shatter:
                    drawShatter(context: &context, size: size, t: t)
                case .winter:
                    drawGlyphs(context: &context, size: size, t: t, glyph: "❄️")
                case .christmas:
                    drawGlyphs(context: &context, size: size, t: t, glyph: "🎄")
                case .rain:
                    drawRain(context: &context, size: size, t: t)
                case .heart:
                    let beat = 1 + 0.18 * abs(sin(t * .pi * 3))
                    context.draw(Text("❤️").font(.system(size: 92 * beat)), at: CGPoint(x: size.width / 2, y: size.height / 2))
                case .heartbreak:
                    let split = min(80, t * 50)
                    context.draw(Text("💔").font(.system(size: 96)), at: CGPoint(x: size.width / 2, y: size.height / 2))
                    context.draw(Text("💔").font(.system(size: 54)), at: CGPoint(x: size.width / 2 - split, y: size.height / 2 + split))
                    context.draw(Text("💔").font(.system(size: 54)), at: CGPoint(x: size.width / 2 + split, y: size.height / 2 + split))
                }
            }
        }
        .allowsHitTesting(false)
        .clipped()
        .onChange(of: trigger) { _, _ in started = Date() }
        .onAppear { started = Date() }
    }

    private func drawSplash(context: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<18 {
            let angle = Double(i) / 18 * .pi * 2
            let radius = 40 + t * 180
            let x = size.width / 2 + cos(angle) * radius
            let y = size.height / 2 + sin(angle) * radius + t * 40
            let rect = CGRect(x: x, y: y, width: 10, height: 16)
            context.fill(Path(ellipseIn: rect), with: .color(.cyan.opacity(max(0, 1 - t / 2.2))))
        }
    }

    private func drawRain(context: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<28 {
            let x = CGFloat((i * 37) % Int(max(size.width, 1)))
            let y = CGFloat((t * 420 + Double(i * 28)).truncatingRemainder(dividingBy: Double(size.height + 40)))
            var path = Path()
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + 2, y: y + 16))
            context.stroke(path, with: .color(.blue.opacity(0.7)), lineWidth: 2)
        }
    }

    private func drawShatter(context: inout GraphicsContext, size: CGSize, t: Double) {
        let origin = CGPoint(x: size.width / 2, y: size.height / 2)
        for i in 0..<16 {
            let angle = Double(i) / 16 * .pi * 2
            var path = Path()
            path.move(to: origin)
            path.addLine(to: CGPoint(x: origin.x + cos(angle) * (80 + t * 220), y: origin.y + sin(angle) * (80 + t * 220)))
            context.stroke(path, with: .color(.white.opacity(max(0, 0.85 - t / 2.4))), lineWidth: 1.4)
        }
    }

    private func drawGlyphs(context: inout GraphicsContext, size: CGSize, t: Double, glyph: String) {
        for i in 0..<12 {
            let x = size.width * CGFloat((i * 17) % 10) / 10
            let y = size.height - CGFloat(t) * 180 - CGFloat(i * 12)
            context.draw(Text(glyph).font(.largeTitle), at: CGPoint(x: x, y: y))
        }
    }
}
