import KODECore
import SwiftUI
import UIKit

/// Aynı mesajın animasyonu oturumda bir kez kendiliğinden oynar.
@MainActor
enum KODEEmojiPlayback {
    private static var played: Set<String> = []

    static func claim(_ id: String) -> Bool {
        if played.count > 2000 { played.removeAll(keepingCapacity: true) }
        return played.insert(id).inserted
    }
}

/// Yalnızca 1–3 emojiden oluşan mesajlar için büyük gösterim.
struct KODEJumboEmoji: View {
    @Environment(\.kodeEmoji) private var prefs
    let text: String
    var size: CGFloat = 46
    var id: String = ""

    var body: some View {
        if prefs.enabled, let clusters = KODEEmojiIndex.jumboClusters(text) {
            let side = clusters.count == 1 ? size * 1.35 : size * 1.15
            HStack(spacing: -side * 0.06) {
                ForEach(Array(clusters.enumerated()), id: \.offset) { item in
                    KODEAnimatedEmoji(emoji: item.element, side: side, playbackID: "j:" + id + ":\(item.offset)")
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(text))
        } else {
            Text(text).font(.system(size: size))
        }
    }
}

struct KODEAnimatedEmoji: View {
    @Environment(\.kodeEmoji) private var prefs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let emoji: String
    let side: CGFloat
    var playbackID: String = ""
    @State private var started: Date?

    private var kind: KODEEmojiAnimation? { KODEEmojiAnimation.animation(for: emoji) }
    private var canAnimate: Bool { kind != nil && prefs.enabled && prefs.motion && !reduceMotion }

    var body: some View {
        Group {
            if let image = KODEEmojiStore.shared.image(for: emoji, large: true) {
                if let started, let kind, canAnimate {
                    TimelineView(.animation) { timeline in
                        let t = timeline.date.timeIntervalSince(started) / kind.duration
                        frame(image, kind: kind, t: t)
                    }
                } else {
                    still(image)
                }
            } else {
                Text(emoji).font(.system(size: side * 0.8))
            }
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { play() })
        .onAppear {
            if canAnimate, KODEEmojiPlayback.claim(playbackID) { play() }
        }
        .onDisappear { started = nil }
    }

    private func play() {
        guard canAnimate, let kind else { return }
        let now = Date()
        started = now
        DispatchQueue.main.asyncAfter(deadline: .now() + kind.duration) {
            if started == now { started = nil }
        }
    }

    private func still(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .renderingMode(.original)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: side, height: side)
    }

    private func frame(_ image: UIImage, kind: KODEEmojiAnimation, t: Double) -> some View {
        let pose = KODEEmojiMotion.pose(kind, at: t)
        let particles = KODEEmojiMotion.particles(kind, at: t)
        let anchor: UnitPoint = pose.anchorBottom ? .bottom : .center
        return ZStack {
            KODEEmojiParticleLayer(particles: particles.filter(\.behind), side: side)
            still(image)
                .scaleEffect(x: CGFloat(pose.scaleX), y: CGFloat(pose.scaleY), anchor: anchor)
                .rotationEffect(.degrees(pose.rotation), anchor: anchor)
                .offset(x: CGFloat(pose.dx) * side, y: CGFloat(pose.dy) * side)
            KODEEmojiParticleLayer(particles: particles.filter { !$0.behind }, side: side)
        }
    }
}

private struct KODEEmojiParticleLayer: View {
    let particles: [KODEEmojiParticle]
    let side: CGFloat

    var body: some View {
        let extent = side * 2.2
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for p in particles where p.alpha > 0.01 && p.radius > 0 {
                let c = CGPoint(x: center.x + CGFloat(p.x) * side, y: center.y + CGFloat(p.y) * side)
                let r = CGFloat(p.radius) * side
                let color = Self.color(p.tint).opacity(min(1, p.alpha))
                switch p.shape {
                case .dot:
                    context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(color))
                case .drop:
                    context.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.7, y: c.y - r, width: r * 1.4, height: r * 2)), with: .color(color))
                case .ring:
                    context.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                                   with: .color(color), lineWidth: max(1, side * 0.025))
                case .line:
                    let a = p.angle
                    var path = Path()
                    let ox = CGFloat(cos(a)) * r, oy = CGFloat(sin(a)) * r
                    path.move(to: CGPoint(x: c.x - ox, y: c.y - oy))
                    path.addLine(to: CGPoint(x: c.x + ox, y: c.y + oy))
                    context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: max(1, side * 0.025), lineCap: .round))
                case .spark:
                    context.fill(Self.spark(c, r, p.angle), with: .color(color))
                case .heart:
                    context.fill(Self.heart(c, r), with: .color(color))
                }
            }
        }
        .frame(width: extent, height: extent)
        .allowsHitTesting(false)
    }

    private static func color(_ tint: KODEEmojiParticle.Tint) -> Color {
        switch tint {
        case .coral: return Color(red: 1, green: 0.478, blue: 0.42)
        case .amber: return Color(red: 1, green: 0.702, blue: 0.42)
        case .paper: return Color(red: 1, green: 0.925, blue: 0.84)
        case .water: return Color(red: 0.337, green: 0.722, blue: 0.933)
        case .leaf: return Color(red: 0.42, green: 0.78, blue: 0.6)
        case .lilac: return Color(red: 0.72, green: 0.6, blue: 0.92)
        }
    }

    private static func spark(_ c: CGPoint, _ r: CGFloat, _ angle: Double) -> Path {
        var path = Path()
        for i in 0..<8 {
            let a = -Double.pi / 2 + angle + Double(i) * .pi / 4
            let rr = i % 2 == 0 ? r : r * 0.27
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * rr, y: c.y + CGFloat(sin(a)) * rr)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    private static func heart(_ c: CGPoint, _ r: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y + r))
        path.addCurve(to: CGPoint(x: c.x, y: c.y - r * 0.45),
                      control1: CGPoint(x: c.x - r * 1.6, y: c.y),
                      control2: CGPoint(x: c.x - r * 0.8, y: c.y - r * 1.3))
        path.addCurve(to: CGPoint(x: c.x, y: c.y + r),
                      control1: CGPoint(x: c.x + r * 0.8, y: c.y - r * 1.3),
                      control2: CGPoint(x: c.x + r * 1.6, y: c.y))
        path.closeSubpath()
        return path
    }
}
