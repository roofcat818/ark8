import SwiftUI
import KODECore

struct KODEHeaderChrome: ViewModifier {
    @EnvironmentObject var model: AppModel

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
                    Button { model.showFeeds = true } label: {
                        Image(systemName: "play.rectangle.fill")
                    }
                    .foregroundStyle(model.palette.accent)
                    .accessibilityLabel(model.t("tab.feeds"))
                    Button { model.showNowPlaying = true } label: {
                        Image(systemName: "music.note")
                    }
                    .foregroundStyle(model.palette.accent)
                    .accessibilityLabel(model.t("settings.nowplaying"))
                    Button { model.showSettings = true } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .foregroundStyle(model.palette.accent)
                    .accessibilityLabel(model.t("tab.settings"))
                }
            }
    }
}

extension View {
    func kodeHeaderChrome() -> some View {
        modifier(KODEHeaderChrome())
    }
}

struct IncomingBannerView: View {
    @EnvironmentObject var model: AppModel
    let banner: IncomingBanner

    var body: some View {
        Button {
            model.openIncomingBanner()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "bubble.left.fill")
                    .foregroundStyle(model.palette.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(banner.name).font(.subheadline.weight(.semibold))
                    Text(banner.preview).font(.caption).lineLimit(1)
                }
                Spacer()
            }
            .padding(12)
            .background(model.palette.elevated)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
        .foregroundStyle(model.palette.text)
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
                    model.showFeeds = true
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
        .ignoresSafeArea()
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
