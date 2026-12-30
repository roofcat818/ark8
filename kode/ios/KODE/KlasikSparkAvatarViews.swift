import SwiftUI
import UIKit

/// Hand-placed sparks around the classic Spark avatar. The sparkle mark stays the identity.
struct KlasikSparkSurroundings: View {
    var size: CGFloat
    var time: TimeInterval
    var animated: Bool

    private let sparks: [(angle: Double, radius: CGFloat, scale: CGFloat, gold: Bool)] = [
        (-78, 0.46, 0.13, true),
        (-28, 0.50, 0.09, false),
        (18, 0.47, 0.11, true),
        (64, 0.51, 0.08, false),
        (118, 0.45, 0.12, true),
        (168, 0.49, 0.08, false),
        (214, 0.46, 0.10, true),
        (258, 0.50, 0.09, false)
    ]

    var body: some View {
        ZStack {
            ForEach(Array(sparks.enumerated()), id: \.offset) { index, spark in
                let twinkle = animated ? 0.45 + 0.55 * (0.5 + 0.5 * sin(time * 2.1 + Double(index) * 0.7)) : 0.7
                Image(systemName: spark.gold ? "sparkle" : "sparkle")
                    .font(.system(size: size * spark.scale, weight: .semibold))
                    .foregroundStyle(spark.gold ? Color(hex: "FFE7A8") : Color(hex: "C4B5FD"))
                    .opacity(twinkle)
                    .offset(
                        x: CGFloat(cos(spark.angle * .pi / 180)) * size * spark.radius,
                        y: CGFloat(sin(spark.angle * .pi / 180)) * size * spark.radius
                    )
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

/// Lightning-strike ring for the Klasik Spark avatar. TimelineView + Canvas, paused off-screen.
struct KlasikSparkRingOverlay: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat
    var animated: Bool = true

    @State private var onScreen = true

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
        canvas.stroke(
            ring,
            with: .linearGradient(
                Gradient(colors: [Color(hex: "FFE7A8"), Color(hex: "F5B544"), Color(hex: "7C3AED"), Color(hex: "FFE7A8")]),
                startPoint: CGPoint(x: center.x - radius, y: center.y - radius),
                endPoint: CGPoint(x: center.x + radius, y: center.y + radius)
            ),
            lineWidth: max(2.0, self.size * 0.055)
        )

        guard animated else { return }

        let cycle = 3.15
        let phase = time.truncatingRemainder(dividingBy: cycle)
        let strikeWindow = 0.34
        guard phase < strikeWindow else { return }

        let flash = 1 - (phase / strikeWindow)
        canvas.stroke(
            ring,
            with: .color(Color(hex: "FFF4C2").opacity(0.7 * flash)),
            lineWidth: max(2.4, self.size * 0.07)
        )

        let seed = Int(time / cycle)
        for bolt in 0..<3 {
            let angle = Double((seed * 47 + bolt * 119) % 360) * .pi / 180
            let hit = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            let outer = CGPoint(
                x: center.x + CGFloat(cos(angle)) * (radius + self.size * 0.18),
                y: center.y + CGFloat(sin(angle)) * (radius + self.size * 0.18)
            )
            var path = Path()
            path.move(to: outer)
            let mid = CGPoint(
                x: (outer.x + hit.x) / 2 + CGFloat(((seed + bolt) % 2 == 0) ? 3.4 : -3.4),
                y: (outer.y + hit.y) / 2 + CGFloat(((seed + bolt) % 3 == 0) ? -2.6 : 2.6)
            )
            path.addLine(to: mid)
            path.addLine(to: hit)
            let boltColor = bolt == 1 ? Color(hex: "C4B5FD") : Color(hex: "FFE7A8")
            canvas.stroke(
                path,
                with: .color(boltColor.opacity(0.35 + 0.65 * flash)),
                style: StrokeStyle(lineWidth: max(1.2, self.size * 0.03), lineCap: .round, lineJoin: .round)
            )
        }
    }
}
