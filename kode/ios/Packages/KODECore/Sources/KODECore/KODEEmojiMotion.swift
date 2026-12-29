import Foundation

/// KODE Emoji animasyonlarının kare hesapları. Tüm eğriler KODE için yazılmıştır.
/// Konumlar emoji kenar uzunluğuna göre oransaldır; (0, 0) emojinin merkezidir.
public struct KODEEmojiPose: Equatable, Sendable {
    public var scaleX: Double = 1
    public var scaleY: Double = 1
    public var rotation: Double = 0
    public var dx: Double = 0
    public var dy: Double = 0
    public var anchorBottom: Bool = false
    public init() {}
}

public struct KODEEmojiParticle: Equatable, Sendable {
    public enum Shape: String, Sendable { case dot, drop, spark, ring, line, heart }
    public enum Tint: String, Sendable { case coral, amber, paper, water, leaf, lilac }
    public var shape: Shape
    public var tint: Tint
    public var x: Double
    public var y: Double
    public var radius: Double
    public var alpha: Double
    public var angle: Double = 0
    public var behind: Bool = false
}

public enum KODEEmojiMotion {
    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func easeOut(_ x: Double) -> Double { let c = clamp(x); return 1 - pow(1 - c, 3) }
    private static func window(_ t: Double, _ a: Double, _ b: Double) -> Double { clamp((t - a) / (b - a)) }
    private static func bump(_ t: Double, _ a: Double, _ b: Double) -> Double {
        guard t > a, t < b else { return 0 }
        return sin((t - a) / (b - a) * .pi)
    }
    private static func wave(_ t: Double, _ cycles: Double, _ phase: Double = 0) -> Double {
        sin(t * 2 * .pi * cycles + phase)
    }
    /// Başta ve sonda yumuşakça sıfıra inen zarf.
    private static func envelope(_ t: Double) -> Double { sin(clamp(t) * .pi) }
    private static func decay(_ t: Double) -> Double { pow(1 - clamp(t), 1.5) }

    public static func pose(_ kind: KODEEmojiAnimation, at time: Double) -> KODEEmojiPose {
        let t = clamp(time)
        var p = KODEEmojiPose()
        guard t > 0, t < 1 else { return p }
        let env = envelope(t)
        func scale(_ s: Double) { p.scaleX = s; p.scaleY = s }
        switch kind {
        case .laugh:
            let w = wave(t, 3)
            p.rotation = 8 * w * env
            p.scaleY = 1 + 0.05 * wave(t, 6) * env
            p.scaleX = 1 - 0.03 * wave(t, 6) * env
            p.dy = -0.04 * abs(w) * env
        case .heartbeat:
            scale(1 + 0.18 * pow(bump(t, 0.04, 0.28), 1.5) + 0.11 * pow(bump(t, 0.32, 0.54), 1.5))
        case .swoon:
            scale(1 + 0.12 * bump(t, 0, 0.4) + 0.07 * bump(t, 0.4, 0.75))
            p.rotation = 6 * wave(t, 1) * env
        case .roll:
            p.rotation = 360 * easeOut(window(t, 0.05, 0.7))
            p.dx = 0.06 * wave(t, 1) * env
            p.dy = -0.08 * bump(t, 0.05, 0.7)
            if t >= 0.7 { p.rotation = 0 }
        case .sway:
            p.rotation = 9 * wave(t, 1.5) * env
            p.dy = -0.03 * env
        case .bow:
            let b = bump(t, 0.05, 0.55) + 0.6 * bump(t, 0.55, 0.95)
            p.dy = 0.07 * b
            p.scaleY = 1 - 0.07 * b
            p.anchorBottom = true
        case .sob:
            p.dx = 0.025 * wave(t, 9) * env
            p.scaleY = 1 + 0.05 * wave(t, 4) * env
            p.dy = 0.02 * abs(wave(t, 4)) * env
        case .kiss:
            let b = bump(t, 0.05, 0.45)
            p.dx = 0.08 * b
            p.rotation = -10 * b
            scale(1 + 0.08 * b)
        case .thumbsUp:
            let up = bump(t, 0, 0.45)
            p.dy = -0.16 * up
            p.rotation = -12 * up + 5 * bump(t, 0.4, 0.7)
            scale(1 + 0.08 * up)
        case .sweat:
            p.rotation = 5 * wave(t, 2) * env
            p.dy = 0.03 * bump(t, 0.2, 0.6)
        case .clap:
            let c = abs(wave(t, 2)) * env
            p.scaleX = 1 - 0.14 * c
            p.scaleY = 1 + 0.08 * c
            p.rotation = 6 * wave(t, 2) * env
        case .grin:
            let b = bump(t, 0, 0.5)
            p.scaleX = 1 + 0.12 * b
            p.scaleY = 1 - 0.06 * b
            p.dy = -0.05 * bump(t, 0.4, 0.8)
        case .flame:
            let f = (wave(t, 5) * 0.6 + wave(t, 8, 1.3) * 0.4) * env
            p.scaleY = 1 + 0.08 * f
            p.scaleX = 1 - 0.04 * f
            p.rotation = 3 * wave(t, 4, 0.6) * env
            p.anchorBottom = true
        case .crack:
            p.dx = 0.04 * wave(t, 10) * decay(t)
            p.rotation = 4 * wave(t, 7) * decay(t)
            p.dy = 0.05 * bump(t, 0.3, 1)
        case .tear:
            p.rotation = -6 * env
            p.dy = 0.05 * env
            p.scaleY = 1 - 0.04 * env
            p.anchorBottom = true
        case .cool:
            let b = easeOut(window(t, 0, 0.3)) * (1 - easeOut(window(t, 0.7, 1)))
            p.rotation = -9 * b
            p.dy = -0.04 * b
            scale(1 + 0.05 * b)
        case .wink:
            let b = bump(t, 0.05, 0.6)
            p.rotation = 12 * b
            scale(1 + 0.07 * b)
        case .ponder:
            p.rotation = 10 * wave(t, 1) * env
            p.dx = 0.03 * wave(t, 1) * env
        case .eyeRoll:
            let a = t * 2 * .pi
            p.dx = 0.05 * sin(a) * env
            p.dy = -0.05 * (1 - cos(a)) * env
            p.rotation = 7 * sin(a) * env
        case .flex:
            let b = bump(t, 0.05, 0.4) + bump(t, 0.45, 0.8)
            scale(1 + 0.14 * b)
            p.rotation = -6 * b
        case .party:
            let b = bump(t, 0, 0.35)
            p.dx = -0.06 * b
            p.dy = 0.06 * b
            p.rotation = -12 * b + 4 * wave(t, 3) * env
            scale(1 + 0.1 * bump(t, 0.1, 0.4))
        case .twinkle:
            scale(1 + 0.12 * wave(t, 1.5) * env)
            p.rotation = 14 * wave(t, 1) * env
        case .stamp:
            let drop = window(t, 0, 0.25)
            if t < 0.25 {
                scale(1 + 0.45 * sin(drop * .pi))
            } else {
                let s = bump(t, 0.25, 0.5)
                p.scaleX = 1 + 0.12 * s
                p.scaleY = 1 - 0.1 * s
            }
            p.rotation = -8 * bump(t, 0, 0.4)
        case .bloom:
            scale(1 - 0.2 * bump(t, 0, 0.3) + 0.12 * bump(t, 0.3, 0.8))
            p.rotation = 8 * wave(t, 1) * env
            p.anchorBottom = true
        case .rattle:
            p.dx = 0.035 * wave(t, 8) * env
            p.rotation = 6 * wave(t, 6, 1) * env
        case .shake:
            p.dy = 0.07 * wave(t, 2.5) * env
            p.rotation = 4 * wave(t, 2.5) * env
        case .shock:
            let b = bump(t, 0, 0.3)
            scale(1 + 0.16 * b)
            p.dy = -0.08 * b
            p.dx = 0.02 * wave(t, 12) * decay(t)
        case .hug:
            let b = bump(t, 0.05, 0.85)
            p.scaleX = 1 + 0.14 * b
            p.scaleY = 1 - 0.05 * b
            p.rotation = 4 * wave(t, 1.5) * env
        }
        return p
    }

    private static func burst(_ t: Double, from a: Double, to b: Double, count: Int,
                              tints: [KODEEmojiParticle.Tint], shape: KODEEmojiParticle.Shape = .spark,
                              spread: Double = 0.7, size: Double = 0.07) -> [KODEEmojiParticle] {
        guard t > a, t < b else { return [] }
        let u = (t - a) / (b - a)
        return (0..<count).map { i in
            let angle = -Double.pi / 2 + Double(i) / Double(count) * 2 * .pi + (i % 2 == 0 ? 0.12 : -0.08)
            let dist = 0.3 + (spread - 0.3) * easeOut(u)
            return KODEEmojiParticle(shape: i % 3 == 2 && shape == .spark ? .dot : shape,
                                     tint: tints[i % tints.count],
                                     x: cos(angle) * dist, y: sin(angle) * dist + u * u * 0.08,
                                     radius: size * (i % 2 == 0 ? 1 : 0.7) * (1 - u * 0.6),
                                     alpha: 1 - u, angle: shape == .line ? angle : u * 1.2)
        }
    }

    private static func rise(_ t: Double, count: Int, tints: [KODEEmojiParticle.Tint],
                             shape: KODEEmojiParticle.Shape, size: Double, width: Double = 0.3,
                             height: Double = 0.7, behind: Bool = false) -> [KODEEmojiParticle] {
        let env = envelope(t)
        return (0..<count).map { i in
            let u = (t * 1.4 + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1)
            let lane = (Double((i * 37) % 11) - 5) / 5
            return KODEEmojiParticle(shape: shape, tint: tints[i % tints.count],
                                     x: lane * width + sin(u * 3 * .pi + Double(i)) * 0.05,
                                     y: 0.05 - u * height,
                                     radius: size * (1 - u * 0.5),
                                     alpha: sin(u * .pi) * env, angle: u, behind: behind)
        }
    }

    private static func glint(_ t: Double, _ a: Double, _ b: Double, x: Double = 0.36, y: Double = -0.34,
                              size: Double = 0.13, tint: KODEEmojiParticle.Tint = .paper) -> [KODEEmojiParticle] {
        let g = bump(t, a, b)
        guard g > 0 else { return [] }
        return [KODEEmojiParticle(shape: .spark, tint: tint, x: x, y: y, radius: size * g, alpha: 1, angle: (t - a) * 3)]
    }

    private static func ring(_ t: Double, _ a: Double, _ b: Double, tint: KODEEmojiParticle.Tint) -> [KODEEmojiParticle] {
        guard t > a, t < b else { return [] }
        let u = (t - a) / (b - a)
        return [KODEEmojiParticle(shape: .ring, tint: tint, x: 0, y: 0, radius: 0.42 + 0.25 * easeOut(u), alpha: 0.8 * (1 - u), behind: true)]
    }

    private static func drops(_ t: Double, count: Int, cycles: Double, outward: Double) -> [KODEEmojiParticle] {
        let env = envelope(t)
        return (0..<count).map { i in
            let side: Double = i % 2 == 0 ? -1 : 1
            let u = (t * cycles + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1)
            return KODEEmojiParticle(shape: .drop, tint: .water,
                                     x: side * (0.34 + u * outward),
                                     y: 0.02 - sin(u * .pi) * 0.16 * (outward > 0.1 ? 1 : 0) + u * 0.3,
                                     radius: 0.045 * (1 - u * 0.5), alpha: (1 - u) * env)
        }
    }

    public static func particles(_ kind: KODEEmojiAnimation, at time: Double) -> [KODEEmojiParticle] {
        let t = clamp(time)
        guard t > 0, t < 1 else { return [] }
        switch kind {
        case .laugh:
            return drops(t, count: 4, cycles: 3, outward: 0.22) + glint(t, 0.6, 0.95)
        case .heartbeat:
            return burst(t, from: 0.08, to: 0.7, count: 10, tints: [.coral, .coral, .amber]) + ring(t, 0.32, 0.7, tint: .coral)
        case .swoon:
            return rise(t, count: 6, tints: [.coral, .amber], shape: .heart, size: 0.07, width: 0.42)
        case .roll:
            return drops(t, count: 4, cycles: 2, outward: 0.3)
        case .sway:
            return glint(t, 0.2, 0.6, tint: .amber) + glint(t, 0.45, 0.85, x: -0.38, y: -0.25, size: 0.09)
        case .bow:
            return rise(t, count: 5, tints: [.paper, .amber], shape: .spark, size: 0.05, width: 0.25, behind: true)
        case .sob:
            return drops(t, count: 6, cycles: 3, outward: 0.06)
        case .kiss:
            guard t > 0.2, t < 0.95 else { return [] }
            let u = window(t, 0.2, 0.95)
            return (0..<3).map { i in
                let v = clamp(u * 1.3 - Double(i) * 0.15)
                return KODEEmojiParticle(shape: .heart, tint: i == 1 ? .amber : .coral,
                                         x: 0.3 + v * 0.4, y: 0.05 - v * (0.2 + 0.12 * Double(i)),
                                         radius: 0.08 * (1 - v * 0.4), alpha: v > 0 ? 1 - v : 0)
            }
        case .thumbsUp:
            var out = glint(t, 0.15, 0.6) + glint(t, 0.2, 0.6, x: -0.38, y: -0.2, size: 0.08, tint: .amber)
            if t > 0.15, t < 0.55 {
                let u = window(t, 0.15, 0.55)
                for i in 0..<3 {
                    out.append(KODEEmojiParticle(shape: .line, tint: .amber, x: -0.45 - Double(i) * 0.03,
                                                 y: 0.1 + Double(i) * 0.1 + u * 0.1, radius: 0.06,
                                                 alpha: 1 - u, angle: .pi / 2))
                }
            }
            return out
        case .sweat:
            let u = window(t, 0.1, 0.9)
            return [KODEEmojiParticle(shape: .drop, tint: .water, x: 0.38, y: -0.2 + u * 0.45, radius: 0.06, alpha: sin(u * .pi))]
        case .clap:
            return burst(t, from: 0.1, to: 0.45, count: 6, tints: [.amber, .paper], shape: .line, spread: 0.6, size: 0.06)
                + burst(t, from: 0.5, to: 0.85, count: 6, tints: [.amber, .paper], shape: .line, spread: 0.6, size: 0.06)
        case .grin:
            return glint(t, 0.15, 0.55, x: 0.2, y: 0.15, size: 0.1) + glint(t, 0.4, 0.8)
        case .flame:
            return rise(t, count: 9, tints: [.coral, .amber], shape: .dot, size: 0.035, width: 0.25, height: 0.75, behind: true)
        case .crack:
            return burst(t, from: 0.05, to: 0.6, count: 6, tints: [.coral, .lilac], shape: .line, spread: 0.6, size: 0.05)
        case .tear:
            let u = window(t, 0.1, 0.95)
            return [KODEEmojiParticle(shape: .drop, tint: .water, x: 0.22, y: 0.1 + u * 0.45, radius: 0.055, alpha: sin(u * .pi))]
        case .cool:
            return glint(t, 0.2, 0.6, x: 0.18, y: -0.08, size: 0.12) + glint(t, 0.35, 0.7, x: -0.2, y: -0.08, size: 0.08)
        case .wink:
            return glint(t, 0.15, 0.7, x: 0.4, y: -0.25, size: 0.14, tint: .amber)
        case .ponder:
            return (0..<3).compactMap { i in
                let g = bump(t, 0.1 + Double(i) * 0.15, 0.6 + Double(i) * 0.15)
                guard g > 0 else { return nil }
                return KODEEmojiParticle(shape: .dot, tint: .paper, x: 0.3 + Double(i) * 0.1,
                                         y: -0.35 - Double(i) * 0.1, radius: (0.03 + Double(i) * 0.015) * g, alpha: 1)
            }
        case .eyeRoll:
            return glint(t, 0.3, 0.7, x: -0.36, y: -0.36, size: 0.08, tint: .lilac)
        case .flex:
            return burst(t, from: 0.15, to: 0.5, count: 6, tints: [.amber, .coral], shape: .line, spread: 0.65, size: 0.06)
                + glint(t, 0.5, 0.9)
        case .party:
            return burst(t, from: 0.1, to: 0.9, count: 14, tints: [.coral, .amber, .water, .leaf, .lilac], shape: .dot, spread: 0.85, size: 0.05)
                + burst(t, from: 0.15, to: 0.8, count: 6, tints: [.paper, .amber], spread: 0.7, size: 0.06)
        case .twinkle:
            return glint(t, 0.05, 0.45, x: -0.35, y: -0.3) + glint(t, 0.3, 0.7, x: 0.38, y: 0.2, tint: .amber)
                + glint(t, 0.55, 0.95, x: 0.3, y: -0.38, size: 0.1)
        case .stamp:
            return ring(t, 0.25, 0.7, tint: .coral) + burst(t, from: 0.25, to: 0.75, count: 8, tints: [.coral, .amber], shape: .line, size: 0.06)
        case .bloom:
            return rise(t, count: 6, tints: [.coral, .leaf], shape: .drop, size: 0.04, width: 0.35)
        case .rattle:
            return burst(t, from: 0.2, to: 0.7, count: 5, tints: [.paper, .lilac], shape: .dot, spread: 0.6, size: 0.035)
        case .shake:
            return glint(t, 0.3, 0.75, x: 0, y: -0.45, tint: .amber)
        case .shock:
            return burst(t, from: 0.02, to: 0.5, count: 8, tints: [.paper, .water], shape: .line, spread: 0.7, size: 0.07)
        case .hug:
            return ring(t, 0.15, 0.8, tint: .amber) + rise(t, count: 3, tints: [.coral], shape: .heart, size: 0.06, width: 0.4)
        }
    }

    /// Tepki balonunun kısa zıplaması.
    public static func pop(at time: Double) -> Double {
        let t = clamp(time)
        if t >= 1 { return 1 }
        return 1 - 0.6 * exp(-6 * t) * cos(t * 3 * .pi)
    }
}
