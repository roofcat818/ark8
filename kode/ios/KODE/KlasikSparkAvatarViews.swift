import SwiftUI
import UIKit

/// Lightning-strike ring for the Klasik Spark avatar. TimelineView + Canvas, paused off-screen.
struct KlasikSparkRingOverlay: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat
    var animated: Bool = true

    @State private var onScreen = false

    private var motion: Bool {
        animated
            && onScreen
            && model.sparkAvatarMotionEnabled
            && !reduceMotion
            && !UIAccessibility.isReduceMotionEnabled
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: motion ? 1.0 / 20.0 : 12, paused: !motion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { canvas, canvasSize in
                drawRing(in: &canvas, size: canvasSize, time: t, animated: motion)
            }
        }
        .frame(width: size + 10, height: size + 10)
        .allowsHitTesting(false)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .accessibilityHidden(true)
    }

    private func drawRing(in canvas: inout GraphicsContext, size: CGSize, time: TimeInterval, animated: Bool) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2 - 2.2
        var ring = Path()
        ring.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        canvas.stroke(ring, with: .color(Color(hex: "2DD4BF").opacity(0.92)), lineWidth: max(2.0, self.size * 0.055))

        guard animated else { return }

        let cycle = 3.15
        let phase = time.truncatingRemainder(dividingBy: cycle)
        let strikeWindow = 0.30
        guard phase < strikeWindow else { return }

        let flash = 1 - (phase / strikeWindow)
        canvas.stroke(
            ring,
            with: .color(Color.white.opacity(0.55 * flash)),
            lineWidth: max(2.4, self.size * 0.07)
        )
        canvas.fill(
            Path(ellipseIn: CGRect(x: center.x - radius - 3, y: center.y - radius - 3, width: (radius + 3) * 2, height: (radius + 3) * 2)),
            with: .color(Color(hex: "2DD4BF").opacity(0.10 * flash))
        )

        let seed = Int(time / cycle)
        for bolt in 0..<3 {
            let angle = Double((seed * 47 + bolt * 119) % 360) * .pi / 180
            let hit = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            let outer = CGPoint(
                x: center.x + CGFloat(cos(angle)) * (radius + self.size * 0.16),
                y: center.y + CGFloat(sin(angle)) * (radius + self.size * 0.16)
            )
            var path = Path()
            path.move(to: outer)
            let mid = CGPoint(
                x: (outer.x + hit.x) / 2 + CGFloat(((seed + bolt) % 2 == 0) ? 3.2 : -3.2),
                y: (outer.y + hit.y) / 2 + CGFloat(((seed + bolt) % 3 == 0) ? -2.4 : 2.4)
            )
            path.addLine(to: mid)
            path.addLine(to: hit)
            canvas.stroke(
                path,
                with: .color(Color(hex: "E0FFFB").opacity(0.35 + 0.65 * flash)),
                style: StrokeStyle(lineWidth: max(1.1, self.size * 0.028), lineCap: .round, lineJoin: .round)
            )
        }
    }
}
