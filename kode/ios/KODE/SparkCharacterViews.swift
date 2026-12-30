import SwiftUI
import KODECore

// MARK: - Character Palettes

enum DumanPalette {
    static let amber = Color(hex: "F5B544")
    static let flame = Color(hex: "FF7A2F")
    static let violet = Color(hex: "A855F7")
    static let burgundy = Color(hex: "8C2D49")
    static let lime = Color(hex: "A3E635")
    static let teal = Color(hex: "5DA9B5")
    static let cream = Color(hex: "F3E8D8")
    static let stageBg = Color(hex: "181324")
    static let deepBg = Color(hex: "0C0915")

    static let gradientColors: [Color] = [amber, flame, violet, burgundy]
}

enum PeraPalette {
    static let pink = Color(hex: "FF6B9D")
    static let pastelPink = Color(hex: "FFA4C4")
    static let crimson = Color(hex: "B91C4A")
    static let teal = Color(hex: "4E8D94")
    static let amber = Color(hex: "F5B544")
    static let sky = Color(hex: "38BDF8")
    static let porcelain = Color(hex: "FFF1E6")
    static let roseGold = Color(hex: "F59E8B")
    static let stageBg = Color(hex: "1F1326")
    static let deepBg = Color(hex: "100A16")

    static let gradientColors: [Color] = [pink, crimson, sky, amber]
}

extension SparkCharacterID {
    var accentColors: [Color] {
        switch self {
        case .mistik: return [MistikPalette.turquoise, MistikPalette.orange, MistikPalette.hotPink]
        case .duman: return [DumanPalette.amber, DumanPalette.flame, DumanPalette.violet]
        case .pera: return [PeraPalette.pink, PeraPalette.crimson, PeraPalette.sky]
        case .kaptan: return [KaptanPalette.paperGold, KaptanPalette.turquoise, KaptanPalette.emeraldBrow]
        case .yanki: return [YankiPalette.cobalt, YankiPalette.roseHair, YankiPalette.crimsonPetal]
        case .lop, .minder, .sakal: return OzelPalette.of(self).accents
        }
    }

    var primaryColor: Color {
        switch self {
        case .mistik: return MistikPalette.turquoise
        case .duman: return DumanPalette.amber
        case .pera: return PeraPalette.pink
        case .kaptan: return KaptanPalette.paperGold
        case .yanki: return YankiPalette.cobalt
        case .lop, .minder, .sakal: return OzelPalette.of(self).primary
        }
    }

    var secondaryColor: Color {
        switch self {
        case .mistik: return MistikPalette.orange
        case .duman: return DumanPalette.violet
        case .pera: return PeraPalette.sky
        case .kaptan: return KaptanPalette.turquoise
        case .yanki: return YankiPalette.roseHair
        case .lop, .minder, .sakal: return OzelPalette.of(self).secondary
        }
    }
}

// MARK: - Unified Circular Character Badge

/// Renders any Spark character (Mıstık, Kibritçi Duman, Tersyüz Pera) inside the exact same
/// circular footprint so other users and Alan lists always see consistent avatar sizes.
struct SparkCharacterBadge: View {
    var character: SparkCharacterID
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    var frameStyle: SparkFrameStyle? = nil
    var showsSavedScene: Bool = false
    var ozelPose: Int? = nil

    var body: some View {
        let resolved = frameStyle ?? character.defaultFrameStyle
        switch character {
        case .mistik:
            MistikProfileBadge(
                size: size,
                animated: animated,
                interactive: interactive,
                frameStyle: resolved.asMistikStyle
            )
        case .duman:
            DumanProfileBadge(
                size: size,
                animated: animated,
                interactive: interactive,
                frameStyle: resolved
            )
        case .pera:
            PeraProfileBadge(
                size: size,
                animated: animated,
                interactive: interactive,
                frameStyle: resolved
            )
        case .kaptan:
            KaptanProfileBadge(
                size: size,
                animated: animated,
                interactive: interactive,
                frameStyle: resolved,
                showsSavedScene: showsSavedScene
            )
        case .yanki:
            YankiProfileBadge(
                size: size,
                animated: animated,
                interactive: interactive,
                frameStyle: resolved
            )
        case .lop, .minder, .sakal:
            OzelProfileBadge(character: character, size: size, animated: animated, interactive: interactive, frameStyle: resolved, pose: ozelPose)
        }
    }
}

// MARK: - Kibritçi Duman Avatar & 4 Exclusive Frames

struct DumanCharacterAvatar: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false

    @State private var flareTick = 0
    @State private var flareScale: CGFloat = 1.0

    private static let frameNames = (0..<8).map { "DumanAvatar_\($0)" }

    var body: some View {
        let view = TimelineView(.animation(minimumInterval: animated ? 1.0 / 12.0 : 12, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let frameIndex = animated ? Int(t * 7.5) % Self.frameNames.count : 0
            let glowPulse = animated ? (0.30 + 0.14 * sin(t * 3.8)) : 0.24

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                DumanPalette.amber.opacity(glowPulse),
                                DumanPalette.violet.opacity(0.24),
                                DumanPalette.stageBg,
                                DumanPalette.deepBg
                            ],
                            center: .center,
                            startRadius: size * 0.06,
                            endRadius: size * 0.56
                        )
                    )

                if animated {
                    // Rising micro-embers inside the circular stage
                    ForEach(0..<3, id: \.self) { idx in
                        let u = (t * 0.55 + Double(idx) * 0.33).truncatingRemainder(dividingBy: 1.0)
                        Circle()
                            .fill(idx == 0 ? DumanPalette.amber : (idx == 1 ? DumanPalette.flame : DumanPalette.lime))
                            .frame(width: max(2.2, size * 0.042), height: max(2.2, size * 0.042))
                            .offset(
                                x: size * (0.24 + 0.09 * CGFloat(sin(u * 6.0 + Double(idx)))),
                                y: size * (0.26 - 0.58 * CGFloat(u))
                            )
                            .opacity(sin(u * .pi) * 0.85)
                    }
                }

                Image(animated ? Self.frameNames[frameIndex] : "DumanAvatar_static")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .sakalLife(animated ? Self.frameNames[frameIndex] : "DumanAvatar_static")
                    .frame(width: size * 0.94, height: size * 0.94)
                    .scaleEffect(flareScale)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        }

        if interactive {
            view
                .contentShape(Circle())
                .onTapGesture {
                    flareTick += 1
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) {
                        flareScale = 1.10
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                            flareScale = 1.0
                        }
                    }
                }
        } else {
            view.allowsHitTesting(false)
        }
    }
}

struct DumanProfileBadge: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    var frameStyle: SparkFrameStyle = .dumanEmber

    var body: some View {
        let inset = max(3.0, size * 0.085)
        ZStack {
            DumanCharacterAvatar(size: max(12, size - inset * 2), animated: animated, interactive: interactive)
            DumanFrameRing(style: frameStyle, size: size, animated: animated)
        }
        .frame(width: size, height: size)
    }
}

struct DumanFrameRing: View {
    var style: SparkFrameStyle
    var size: CGFloat
    var animated: Bool = true

    var body: some View {
        let ringWidth = max(2.4, size * 0.062)
        let innerDiameter = max(4, size - ringWidth * 1.9)
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 12, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let angle = animated ? (t * 62).truncatingRemainder(dividingBy: 360) : 22
            let pulse = animated ? (0.76 + 0.24 * sin(t * 4.2)) : 0.88

            ZStack {
                switch style {
                case .dumanSmoke:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.violet, DumanPalette.teal, Color.white.opacity(0.65), DumanPalette.burgundy, DumanPalette.violet],
                                center: .center,
                                angle: .degrees(-angle * 0.7)
                            ),
                            lineWidth: ringWidth * 1.5
                        )
                        .blur(radius: max(1.2, size * 0.035))
                        .opacity(0.45 * pulse)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.violet, DumanPalette.teal, Color.white.opacity(0.75), DumanPalette.burgundy, DumanPalette.violet],
                                center: .center,
                                angle: .degrees(-angle * 0.7)
                            ),
                            lineWidth: ringWidth
                        )
                    Circle()
                        .stroke(DumanPalette.teal.opacity(0.55), style: StrokeStyle(lineWidth: max(0.8, ringWidth * 0.28), lineCap: .round, dash: [max(3, size * 0.07), max(3, size * 0.07)]))
                        .frame(width: innerDiameter, height: innerDiameter)
                        .rotationEffect(.degrees(angle * 0.5))
                    if size >= 30 {
                        ForEach(0..<3, id: \.self) { i in
                            Circle()
                                .fill(i == 0 ? DumanPalette.teal : DumanPalette.violet)
                                .frame(width: max(3, size * 0.085), height: max(3, size * 0.085))
                                .shadow(color: DumanPalette.teal.opacity(0.85), radius: 3)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 120 - angle * 0.85))
                        }
                    }

                case .dumanLime:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.lime, DumanPalette.burgundy, DumanPalette.amber, DumanPalette.teal, DumanPalette.lime],
                                center: .center,
                                angle: .degrees(angle * 1.15)
                            ),
                            lineWidth: ringWidth * 1.45
                        )
                        .blur(radius: max(1, size * 0.03))
                        .opacity(0.48 * pulse)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.lime, DumanPalette.burgundy, DumanPalette.amber, DumanPalette.lime],
                                center: .center,
                                angle: .degrees(angle * 1.15)
                            ),
                            lineWidth: ringWidth
                        )
                    Circle()
                        .stroke(DumanPalette.lime.opacity(0.7), style: StrokeStyle(lineWidth: max(1, ringWidth * 0.34), lineCap: .round, dash: [max(3, size * 0.06), max(2.5, size * 0.05)]))
                        .frame(width: innerDiameter, height: innerDiameter)
                        .rotationEffect(.degrees(-angle * 0.75))
                    if size >= 30 {
                        ForEach(0..<4, id: \.self) { i in
                            Image(systemName: "sparkle")
                                .font(.system(size: max(4, size * 0.12), weight: .black))
                                .foregroundStyle(i % 2 == 0 ? DumanPalette.lime : DumanPalette.amber)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 90 + angle * 0.9))
                        }
                    }

                case .dumanVelvet:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.burgundy, DumanPalette.amber, Color(hex: "FDE68A"), DumanPalette.burgundy],
                                center: .center,
                                angle: .degrees(angle * 0.65)
                            ),
                            lineWidth: ringWidth * 1.15
                        )
                        .shadow(color: DumanPalette.amber.opacity(0.48 * pulse), radius: max(3, size * 0.07))
                    Circle()
                        .stroke(Color(hex: "FDE68A").opacity(0.6), lineWidth: max(0.7, ringWidth * 0.22))
                        .frame(width: innerDiameter, height: innerDiameter)
                    if size >= 30 {
                        ForEach(0..<6, id: \.self) { i in
                            Circle()
                                .fill(i % 2 == 0 ? Color(hex: "FDE68A") : DumanPalette.amber)
                                .frame(width: max(2.8, size * 0.078), height: max(2.8, size * 0.078))
                                .shadow(color: DumanPalette.amber.opacity(0.8), radius: 2.5)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 60 + angle * 0.45))
                        }
                    }

                case .dumanInferno:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Color(hex: "FEF08A"), DumanPalette.flame, Color(hex: "DC2626"), DumanPalette.amber, Color(hex: "FEF08A")],
                                center: .center,
                                angle: .degrees(angle * 1.35)
                            ),
                            lineWidth: ringWidth * 1.65
                        )
                        .blur(radius: max(1.5, size * 0.04))
                        .opacity(0.6 * pulse)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Color(hex: "FEF08A"), DumanPalette.flame, Color(hex: "B91C1C"), DumanPalette.amber, Color(hex: "FEF08A")],
                                center: .center,
                                angle: .degrees(angle * 1.35)
                            ),
                            lineWidth: ringWidth * 1.05
                        )
                    Circle()
                        .stroke(DumanPalette.amber.opacity(0.75), style: StrokeStyle(lineWidth: max(0.9, ringWidth * 0.3), dash: [max(2.5, size * 0.05), max(3, size * 0.06)]))
                        .frame(width: innerDiameter, height: innerDiameter)
                        .rotationEffect(.degrees(-angle * 1.1))
                    if size >= 30 {
                        ForEach(0..<4, id: \.self) { i in
                            Image(systemName: "flame.fill")
                                .font(.system(size: max(4.5, size * 0.125), weight: .bold))
                                .foregroundStyle(i % 2 == 0 ? Color(hex: "FEF08A") : DumanPalette.flame)
                                .shadow(color: DumanPalette.flame.opacity(0.9), radius: 3)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 90 + angle * 1.1))
                        }
                    }

                case .dumanCabaretGold:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.violet, DumanPalette.burgundy, Color(hex: "FDE68A"), DumanPalette.amber, DumanPalette.violet],
                                center: .center,
                                angle: .degrees(-angle * 0.6)
                            ),
                            lineWidth: ringWidth * 1.15
                        )
                        .shadow(color: DumanPalette.violet.opacity(0.55 * pulse), radius: max(3.5, size * 0.08))
                    Circle()
                        .stroke(DumanPalette.burgundy.opacity(0.85), lineWidth: max(1, ringWidth * 0.42))
                        .frame(width: innerDiameter, height: innerDiameter)
                    if size >= 30 {
                        ForEach(0..<8, id: \.self) { i in
                            let lit = !animated || Int(t * 4.5 + Double(i)) % 2 == 0
                            Circle()
                                .fill(lit ? Color(hex: "FEF9C3") : DumanPalette.amber.opacity(0.55))
                                .frame(width: max(2.4, size * 0.072), height: max(2.4, size * 0.072))
                                .shadow(color: lit ? DumanPalette.amber : .clear, radius: 3)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 45 + angle * 0.25))
                        }
                    }

                default: // .dumanEmber
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.amber, DumanPalette.flame, DumanPalette.violet, DumanPalette.flame, DumanPalette.amber],
                                center: .center,
                                angle: .degrees(angle)
                            ),
                            lineWidth: ringWidth * 1.5
                        )
                        .blur(radius: max(1.2, size * 0.035))
                        .opacity(0.5 * pulse)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.amber, DumanPalette.flame, DumanPalette.violet, DumanPalette.flame, DumanPalette.amber],
                                center: .center,
                                angle: .degrees(angle)
                            ),
                            lineWidth: ringWidth
                        )
                    Circle()
                        .stroke(Color.white.opacity(0.55), lineWidth: max(0.6, ringWidth * 0.22))
                        .frame(width: innerDiameter, height: innerDiameter)
                    if size >= 30 {
                        ForEach(0..<3, id: \.self) { i in
                            Circle()
                                .fill(i == 0 ? Color.white : DumanPalette.amber)
                                .frame(width: max(3.0, size * 0.085), height: max(3.0, size * 0.085))
                                .shadow(color: DumanPalette.flame, radius: 4)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 120 + angle * 1.25))
                        }
                    }
                }
            }
            .frame(width: size, height: size)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Tersyüz Pera Avatar & 4 Exclusive Frames

struct PeraCharacterAvatar: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false

    @State private var spinFlip: Double = 0
    @State private var popScale: CGFloat = 1.0

    private static let frameNames = (0..<8).map { "PeraAvatar_\($0)" }

    var body: some View {
        let view = TimelineView(.animation(minimumInterval: animated ? 1.0 / 12.0 : 12, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let frameIndex = animated ? Int(t * 7.2) % Self.frameNames.count : 0
            let shimmer = animated ? (0.30 + 0.12 * sin(t * 3.1)) : 0.24

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                PeraPalette.pink.opacity(shimmer),
                                PeraPalette.crimson.opacity(0.24),
                                PeraPalette.stageBg,
                                PeraPalette.deepBg
                            ],
                            center: .center,
                            startRadius: size * 0.05,
                            endRadius: size * 0.56
                        )
                    )

                if animated {
                    // Two mirrored orbiting heterochromatic glints (sky-blue & amber)
                    ForEach(0..<2, id: \.self) { idx in
                        let ang = t * 1.9 + Double(idx) * .pi
                        Circle()
                            .fill(idx == 0 ? PeraPalette.sky : PeraPalette.amber)
                            .frame(width: max(2.2, size * 0.045), height: max(2.2, size * 0.045))
                            .offset(
                                x: cos(ang) * size * 0.37,
                                y: sin(ang) * size * 0.37
                            )
                            .opacity(0.75)
                    }
                }

                Image(animated ? Self.frameNames[frameIndex] : "PeraAvatar_static")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .sakalLife(animated ? Self.frameNames[frameIndex] : "PeraAvatar_static")
                    .frame(width: size * 0.94, height: size * 0.94)
                    .rotationEffect(.degrees(spinFlip))
                    .scaleEffect(popScale)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        }

        if interactive {
            view
                .contentShape(Circle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) {
                        spinFlip += 180 // Surreal upside-down double-face flip!
                        popScale = 1.09
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                            popScale = 1.0
                        }
                    }
                }
        } else {
            view.allowsHitTesting(false)
        }
    }
}

struct PeraProfileBadge: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    var frameStyle: SparkFrameStyle = .peraRibbon

    var body: some View {
        let inset = max(3.0, size * 0.085)
        ZStack {
            PeraCharacterAvatar(size: max(12, size - inset * 2), animated: animated, interactive: interactive)
            PeraFrameRing(style: frameStyle, size: size, animated: animated)
        }
        .frame(width: size, height: size)
    }
}

struct PeraFrameRing: View {
    var style: SparkFrameStyle
    var size: CGFloat
    var animated: Bool = true

    var body: some View {
        let ringWidth = max(2.4, size * 0.062)
        let innerDiameter = max(4, size - ringWidth * 1.9)
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 12, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let angle = animated ? (t * 54).truncatingRemainder(dividingBy: 360) : 18
            let sway = animated ? sin(t * 2.6) * 10.0 : 0
            let pulse = animated ? (0.76 + 0.24 * sin(t * 3.8)) : 0.88

            ZStack {
                switch style {
                case .peraMirror:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.sky, PeraPalette.porcelain, PeraPalette.amber, PeraPalette.pink, PeraPalette.sky],
                                center: .center,
                                angle: .degrees(angle)
                            ),
                            lineWidth: ringWidth * 1.5
                        )
                        .blur(radius: max(1.2, size * 0.035))
                        .opacity(0.48 * pulse)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.sky, PeraPalette.porcelain, PeraPalette.amber, PeraPalette.pink, PeraPalette.sky],
                                center: .center,
                                angle: .degrees(angle)
                            ),
                            lineWidth: ringWidth
                        )
                    Circle()
                        .stroke(PeraPalette.porcelain.opacity(0.6), lineWidth: max(0.7, ringWidth * 0.24))
                        .frame(width: innerDiameter, height: innerDiameter)
                    if size >= 30 {
                        Circle()
                            .fill(PeraPalette.sky)
                            .frame(width: max(3.4, size * 0.09), height: max(3.4, size * 0.09))
                            .shadow(color: PeraPalette.sky, radius: 4)
                            .offset(y: -(size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(angle))
                        Circle()
                            .fill(PeraPalette.amber)
                            .frame(width: max(3.4, size * 0.09), height: max(3.4, size * 0.09))
                            .shadow(color: PeraPalette.amber, radius: 4)
                            .offset(y: (size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(angle))
                    }

                case .peraPorcelain:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.porcelain, PeraPalette.pastelPink, PeraPalette.amber, PeraPalette.porcelain],
                                center: .center,
                                angle: .degrees(-angle * 0.5)
                            ),
                            lineWidth: ringWidth * 1.1
                        )
                        .shadow(color: PeraPalette.pastelPink.opacity(0.55 * pulse), radius: max(3.5, size * 0.07))
                    Circle()
                        .stroke(PeraPalette.amber.opacity(0.55), lineWidth: max(0.7, ringWidth * 0.22))
                        .frame(width: innerDiameter, height: innerDiameter)
                    if size >= 30 {
                        ForEach(0..<8, id: \.self) { i in
                            Circle()
                                .fill(i % 2 == 0 ? PeraPalette.porcelain : PeraPalette.pastelPink)
                                .frame(width: max(2.6, size * 0.072), height: max(2.6, size * 0.072))
                                .shadow(color: Color.white.opacity(0.7), radius: 2)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 45 + sway))
                        }
                    }

                case .peraPrism:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.pink, PeraPalette.teal, PeraPalette.amber, PeraPalette.crimson, PeraPalette.pink],
                                center: .center,
                                angle: .degrees(angle * 1.1)
                            ),
                            lineWidth: ringWidth * 1.45
                        )
                        .blur(radius: max(1.2, size * 0.032))
                        .opacity(0.48 * pulse)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.pink, PeraPalette.teal, PeraPalette.amber, PeraPalette.crimson, PeraPalette.pink],
                                center: .center,
                                angle: .degrees(angle * 1.1)
                            ),
                            lineWidth: ringWidth
                        )
                    Circle()
                        .stroke(PeraPalette.pastelPink.opacity(0.65), style: StrokeStyle(lineWidth: max(1, ringWidth * 0.32), lineCap: .round, dash: [max(3, size * 0.06), max(3.5, size * 0.07)]))
                        .frame(width: innerDiameter, height: innerDiameter)
                        .rotationEffect(.degrees(-angle * 0.7))
                    if size >= 30 {
                        ForEach(0..<4, id: \.self) { i in
                            Image(systemName: "sparkle")
                                .font(.system(size: max(4, size * 0.12), weight: .black))
                                .foregroundStyle(i % 2 == 0 ? PeraPalette.teal : PeraPalette.pastelPink)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 90 + angle * 0.8))
                        }
                    }

                case .peraTwinEclipse:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Color(hex: "312E81"), PeraPalette.sky, PeraPalette.porcelain, PeraPalette.crimson, Color(hex: "312E81")],
                                center: .center,
                                angle: .degrees(angle * 0.85)
                            ),
                            lineWidth: ringWidth * 1.5
                        )
                        .blur(radius: max(1.2, size * 0.035))
                        .opacity(0.55 * pulse)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Color(hex: "1E1B4B"), PeraPalette.sky, PeraPalette.porcelain, PeraPalette.pink, PeraPalette.crimson, Color(hex: "1E1B4B")],
                                center: .center,
                                angle: .degrees(angle * 0.85)
                            ),
                            lineWidth: ringWidth * 1.05
                        )
                    Circle()
                        .stroke(PeraPalette.sky.opacity(0.55), style: StrokeStyle(lineWidth: max(0.8, ringWidth * 0.28), dash: [max(4, size * 0.08), max(3, size * 0.06)]))
                        .frame(width: innerDiameter, height: innerDiameter)
                        .rotationEffect(.degrees(-angle * 0.5))
                    if size >= 30 {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: max(4.5, size * 0.125), weight: .bold))
                            .foregroundStyle(PeraPalette.sky)
                            .shadow(color: PeraPalette.sky, radius: 3)
                            .offset(y: -(size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(angle * 0.7))
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: max(4.5, size * 0.125), weight: .bold))
                            .foregroundStyle(PeraPalette.amber)
                            .shadow(color: PeraPalette.amber, radius: 3)
                            .offset(y: (size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(angle * 0.7))
                    }

                case .peraMusicBox:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Color(hex: "FDE68A"), PeraPalette.pastelPink, PeraPalette.crimson, PeraPalette.porcelain, Color(hex: "FDE68A")],
                                center: .center,
                                angle: .degrees(-angle * 0.65)
                            ),
                            lineWidth: ringWidth * 1.1
                        )
                        .shadow(color: PeraPalette.amber.opacity(0.5 * pulse), radius: max(3, size * 0.07))
                    Circle()
                        .stroke(Color(hex: "FDE68A").opacity(0.7), style: StrokeStyle(lineWidth: max(1, ringWidth * 0.34), dash: [max(2, size * 0.04), max(3, size * 0.06)]))
                        .frame(width: innerDiameter, height: innerDiameter)
                        .rotationEffect(.degrees(angle * 0.4))
                    if size >= 30 {
                        ForEach(0..<4, id: \.self) { i in
                            Image(systemName: i % 2 == 0 ? "star.fill" : "music.note")
                                .font(.system(size: max(4, size * 0.115), weight: .bold))
                                .foregroundStyle(i % 2 == 0 ? PeraPalette.porcelain : PeraPalette.crimson)
                                .shadow(color: PeraPalette.pink.opacity(0.85), radius: 2.5)
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 90 + sway))
                        }
                    }

                default: // .peraRibbon
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.crimson, PeraPalette.pink, PeraPalette.pastelPink, PeraPalette.crimson],
                                center: .center,
                                angle: .degrees(angle * 0.8)
                            ),
                            lineWidth: ringWidth * 1.45
                        )
                        .blur(radius: max(1.1, size * 0.032))
                        .opacity(0.45 * pulse)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.crimson, PeraPalette.pink, PeraPalette.pastelPink, PeraPalette.crimson],
                                center: .center,
                                angle: .degrees(angle * 0.8)
                            ),
                            lineWidth: ringWidth
                        )
                    Circle()
                        .stroke(PeraPalette.porcelain.opacity(0.6), lineWidth: max(0.6, ringWidth * 0.22))
                        .frame(width: innerDiameter, height: innerDiameter)
                    if size >= 30 {
                        Capsule()
                            .fill(PeraPalette.crimson)
                            .frame(width: max(6.5, size * 0.18), height: max(3.2, size * 0.072))
                            .overlay(Capsule().stroke(PeraPalette.porcelain.opacity(0.65), lineWidth: 0.6))
                            .offset(y: -(size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(sway))
                        Capsule()
                            .fill(PeraPalette.pink)
                            .frame(width: max(6.5, size * 0.18), height: max(3.2, size * 0.072))
                            .overlay(Capsule().stroke(PeraPalette.porcelain.opacity(0.65), lineWidth: 0.6))
                            .offset(y: (size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(sway))
                    }
                }
            }
            .frame(width: size, height: size)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Distinct Unlock Celebration Overlays

struct SparkUnlockCelebrationOverlay: View {
    var character: SparkCharacterID
    var reduceMotionSetting: Bool
    var onDismiss: () -> Void

    @State private var appeared = false

    var body: some View {
        switch character {
        case .mistik:
            MistikUnlockCelebrationOverlay(reduceMotionSetting: reduceMotionSetting, onDismiss: onDismiss)
        case .duman:
            dumanCelebration
        case .pera:
            peraCelebration
        case .kaptan:
            rareCelebration(.kaptan)
        case .yanki:
            rareCelebration(.yanki)
        case .lop, .minder, .sakal:
            OzelUnlockCelebration(character: character, reduceMotionSetting: reduceMotionSetting, onDismiss: onDismiss)
        }
    }

    private func rareCelebration(_ rare: SparkCharacterID) -> some View {
        let isKaptan = rare == .kaptan
        return ZStack {
            Color(hex: "070B13").opacity(0.92).ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(spacing: 18) {
                HStack(spacing: 6) {
                    Image(systemName: "crown.fill")
                        .font(.caption.weight(.bold))
                    Text("NADİR SPARK AÇILDI!")
                        .font(.caption.weight(.heavy))
                        .tracking(1.0)
                }
                .foregroundStyle(Color(hex: "07080C"))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(
                        LinearGradient(
                            colors: isKaptan ? [KaptanPalette.sunYellow, KaptanPalette.paperGold] : [YankiPalette.waterGlow, YankiPalette.roseHair],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                )

                RareHeroProfileScene(
                    character: rare,
                    frameStyle: rare.defaultFrameStyle,
                    size: 164,
                    animated: !reduceMotionSetting,
                    showcase: true
                )

                Text(rare.displayName)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color(hex: "E6EDF7"))

                Text(rare.tagline)
                    .font(.subheadline)
                    .foregroundStyle(Color(hex: "8A97AD"))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                Button {
                    onDismiss()
                } label: {
                    Text("Harika!")
                }
                .buttonStyle(KODEPrimaryButtonStyle())
                .frame(maxWidth: 220)
                .padding(.top, 6)
            }
            .padding(24)
        }
    }

    private var dumanCelebration: some View {
        ZStack {
            Color(hex: "08060F").opacity(0.90).ignoresSafeArea()
                .onTapGesture { onDismiss() }

            TimelineView(.animation(minimumInterval: reduceMotionSetting ? 10 : 1.0 / 24.0, paused: reduceMotionSetting)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let fullIdx = reduceMotionSetting ? 0 : Int(t * 5.0) % 4
                ZStack {
                    // Smoky amber & violet stage glow
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [DumanPalette.flame.opacity(0.42), DumanPalette.violet.opacity(0.24), Color.clear],
                                center: .center,
                                startRadius: 12,
                                endRadius: 195
                            )
                        )
                        .frame(width: 390, height: 390)

                    // Rising embers
                    if !reduceMotionSetting {
                        ForEach(0..<14, id: \.self) { i in
                            let u = (t * 0.48 + Double(i) * 0.071).truncatingRemainder(dividingBy: 1.0)
                            Circle()
                                .fill(i % 3 == 0 ? DumanPalette.amber : (i % 3 == 1 ? DumanPalette.flame : DumanPalette.violet))
                                .frame(width: CGFloat(4 + (i % 4) * 2), height: CGFloat(4 + (i % 4) * 2))
                                .offset(
                                    x: CGFloat(sin(Double(i) * 1.9 + u * 5.0) * 125),
                                    y: CGFloat(140 - u * 310)
                                )
                                .opacity(sin(u * .pi) * 0.9)
                        }
                    }

                    VStack(spacing: 16) {
                        Text("YENİ SPARK KARAKTERİ AÇILDI")
                            .font(.caption.weight(.heavy))
                            .tracking(1.6)
                            .foregroundStyle(DumanPalette.amber)

                        Image("DumanFull_\(fullIdx)")
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .frame(width: 230, height: 230)
                            .shadow(color: DumanPalette.flame.opacity(0.55), radius: 22)
                            .scaleEffect(appeared ? 1.0 : 0.72)

                        Text(SparkStoreCatalog.dumanCharacterName)
                            .font(.title.weight(.bold))
                            .foregroundStyle(Color(hex: "E6EDF7"))

                        Text("Hareketli avatar, \(SparkFrameStyle.styles(for: .duman).count) çerçeve, 10 çıkartma, kabare davet kartı çerçeveleri, arama sahnesi, caz zil sesi ve alevli Lightning hazır!")
                            .font(.caption)
                            .foregroundStyle(Color(hex: "8A97AD"))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)

                        Button {
                            onDismiss()
                        } label: {
                            Text("Harika!")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color(hex: "07080C"))
                                .padding(.horizontal, 32)
                                .padding(.vertical, 12)
                                .background(
                                    LinearGradient(colors: [DumanPalette.amber, DumanPalette.flame], startPoint: .leading, endPoint: .trailing)
                                )
                                .clipShape(Capsule())
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .padding(.top, 6)
                    }
                    .padding(24)
                }
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.48, dampingFraction: 0.68)) {
                appeared = true
            }
        }
    }

    private var peraCelebration: some View {
        ZStack {
            Color(hex: "0E0814").opacity(0.90).ignoresSafeArea()
                .onTapGesture { onDismiss() }

            TimelineView(.animation(minimumInterval: reduceMotionSetting ? 10 : 1.0 / 24.0, paused: reduceMotionSetting)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let sway = reduceMotionSetting ? 0 : sin(t * 2.4) * 7.0
                let showHandstand = !reduceMotionSetting && (Int(t * 0.7) % 2 == 1)

                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [PeraPalette.pink.opacity(0.42), PeraPalette.sky.opacity(0.22), Color.clear],
                                center: .center,
                                startRadius: 12,
                                endRadius: 195
                            )
                        )
                        .frame(width: 390, height: 390)

                    if !reduceMotionSetting {
                        ForEach(0..<14, id: \.self) { i in
                            let ang = t * 0.9 + Double(i) * (2 * .pi / 14)
                            let rad = 115 + 32 * sin(t * 1.8 + Double(i))
                            Image(systemName: i % 2 == 0 ? "heart.fill" : "sparkle")
                                .font(.system(size: CGFloat(10 + (i % 3) * 4)))
                                .foregroundStyle(i % 3 == 0 ? PeraPalette.pink : (i % 3 == 1 ? PeraPalette.sky : PeraPalette.amber))
                                .offset(x: cos(ang) * rad, y: sin(ang) * rad - 24)
                                .opacity(0.85)
                        }
                    }

                    VStack(spacing: 16) {
                        Text("YENİ SPARK KARAKTERİ AÇILDI")
                            .font(.caption.weight(.heavy))
                            .tracking(1.6)
                            .foregroundStyle(PeraPalette.pink)

                        Image(showHandstand ? "PeraFull_handstand" : "PeraFull_swing")
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .frame(width: 230, height: 230)
                            .rotationEffect(.degrees(sway))
                            .shadow(color: PeraPalette.pink.opacity(0.55), radius: 22)
                            .scaleEffect(appeared ? 1.0 : 0.72)

                        Text(SparkStoreCatalog.peraCharacterName)
                            .font(.title.weight(.bold))
                            .foregroundStyle(Color(hex: "E6EDF7"))

                        Text("Çift yüzlü animasyonlu avatar, \(SparkFrameStyle.styles(for: .pera).count) çerçeve, 3 pozlu 10 çıkartma, kurdele davet kartı çerçeveleri, salıncak arama sahnesi ve müzik kutusu zil sesi hazır!")
                            .font(.caption)
                            .foregroundStyle(Color(hex: "8A97AD"))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)

                        Button {
                            onDismiss()
                        } label: {
                            Text("Harika!")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color(hex: "07080C"))
                                .padding(.horizontal, 32)
                                .padding(.vertical, 12)
                                .background(
                                    LinearGradient(colors: [PeraPalette.pink, PeraPalette.amber], startPoint: .leading, endPoint: .trailing)
                                )
                                .clipShape(Capsule())
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .padding(.top, 6)
                    }
                    .padding(24)
                }
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.48, dampingFraction: 0.68)) {
                appeared = true
            }
        }
    }
}

// MARK: - Distinct Call Backdrops & Call Stage Views (Animates while ringing, switches to fixed Call Wallpaper when answered!)

struct SparkCallBackdrop: View {
    var character: SparkCharacterID
    var wallpaperStyle: SparkCallWallpaperStyle? = nil
    var quiet: Bool
    var settled: Bool = false

    private var resolvedWallpaper: SparkCallWallpaperStyle {
        wallpaperStyle ?? character.defaultCallWallpaperStyle
    }

    var body: some View {
        ZStack {
            if settled {
                Image(resolvedWallpaper.assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .sakalLife(resolvedWallpaper.assetName)
                    .ignoresSafeArea()
                    .overlay(
                        RadialGradient(
                            colors: [Color(hex: "07080C").opacity(0.28), Color(hex: "07080C").opacity(0.52)],
                            center: .center,
                            startRadius: 40,
                            endRadius: 520
                        )
                        .ignoresSafeArea()
                    )
                    .transition(.opacity)
            } else {
                ringingBackdrop
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: settled)
    }

    @ViewBuilder
    private var ringingBackdrop: some View {
        switch character {
        case .mistik:
            MistikCallBackdrop(quiet: quiet)
        case .duman:
            TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 24.0, paused: quiet)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: "1B0E24"), Color(hex: "0E0A16"), Color(hex: "241118")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .ignoresSafeArea()
                    Circle()
                        .fill(DumanPalette.flame.opacity(quiet ? 0.16 : 0.28 + 0.08 * sin(t * 3.2)))
                        .frame(width: 360, height: 360)
                        .blur(radius: 68)
                        .offset(x: quiet ? -40 : CGFloat(sin(t * 0.8) * 65), y: -140)
                    Circle()
                        .fill(DumanPalette.violet.opacity(quiet ? 0.14 : 0.26 + 0.06 * cos(t * 2.3)))
                        .frame(width: 320, height: 320)
                        .blur(radius: 72)
                        .offset(x: quiet ? 50 : CGFloat(cos(t * 0.7) * 60), y: 170)
                    if !quiet {
                        ForEach(0..<10, id: \.self) { i in
                            let u = (t * 0.35 + Double(i) * 0.11).truncatingRemainder(dividingBy: 1.0)
                            let xOff = CGFloat(sin(t * 1.6 + Double(i) * 1.4) * 130)
                            let yOff = CGFloat(340 - u * 680)
                            Circle()
                                .fill(i % 3 == 0 ? DumanPalette.lime : (i % 2 == 0 ? DumanPalette.amber : DumanPalette.flame))
                                .frame(width: i % 2 == 0 ? 5 : 3.5, height: i % 2 == 0 ? 5 : 3.5)
                                .shadow(color: DumanPalette.flame, radius: 5)
                                .offset(x: xOff, y: yOff)
                                .opacity(sin(u * .pi) * 0.85)
                        }
                    }
                }
            }
        case .pera:
            TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 24.0, paused: quiet)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: "22102A"), Color(hex: "0F0A18"), Color(hex: "161D30")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()
                    Circle()
                        .fill(PeraPalette.pink.opacity(quiet ? 0.16 : 0.28 + 0.07 * sin(t * 2.6)))
                        .frame(width: 350, height: 350)
                        .blur(radius: 68)
                        .offset(x: quiet ? 45 : CGFloat(cos(t * 0.85) * 60), y: -130)
                    Circle()
                        .fill(PeraPalette.sky.opacity(quiet ? 0.12 : 0.24 + 0.06 * sin(t * 1.9)))
                        .frame(width: 300, height: 300)
                        .blur(radius: 66)
                        .offset(x: quiet ? -45 : CGFloat(sin(t * 0.75) * 55), y: 165)
                    if !quiet {
                        ForEach(0..<10, id: \.self) { i in
                            let ang = t * 0.45 + Double(i) * (.pi * 2 / 10)
                            let r: CGFloat = 125 + CGFloat(i % 3) * 42
                            Image(systemName: i % 2 == 0 ? "sparkle" : "star.fill")
                                .font(.system(size: i % 3 == 0 ? 13 : 9, weight: .bold))
                                .foregroundStyle(i % 3 == 0 ? PeraPalette.porcelain : (i % 2 == 0 ? PeraPalette.pink : PeraPalette.sky))
                                .offset(x: cos(ang) * r, y: sin(ang) * r * 1.4)
                                .opacity(0.45 + 0.45 * sin(t * 3.0 + Double(i)))
                        }
                    }
                }
            }
        case .kaptan:
            RareCallBackdrop(character: .kaptan, quiet: quiet)
        case .yanki:
            RareCallBackdrop(character: .yanki, quiet: quiet)
        case .lop, .minder, .sakal:
            OzelCallBackdrop(character: character, quiet: quiet)
        }
    }
}

struct SparkCallStageView: View {
    var character: SparkCharacterID
    var size: CGFloat
    var quiet: Bool
    var ringing: Bool
    var settled: Bool = false
    var speaking: Bool = false
    var ozelPose: Int = 0
    var ozelFrame: SparkFrameStyle? = nil

    private var animate: Bool { !quiet && ringing && !settled }

    var body: some View {
        ZStack {
            stageBody
            if speaking && character == .yanki {
                let archH = size * 1.22
                let archW = archH * 0.68
                UnevenRoundedRectangle(
                    topLeadingRadius: archW / 2 + 5,
                    bottomLeadingRadius: archW * 0.15 + 5,
                    bottomTrailingRadius: archW * 0.15 + 5,
                    topTrailingRadius: archW / 2 + 5,
                    style: .continuous
                )
                .stroke(Color(hex: "6EE7A8"), lineWidth: 4)
                .frame(width: archW + 10, height: archH + 10)
                .shadow(color: Color(hex: "2DD4BF").opacity(0.9), radius: 14)
                .transition(.opacity)
            } else if speaking {
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [Color(hex: "6EE7A8"), Color(hex: "2DD4BF")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 4.5
                    )
                    .frame(width: size + 14, height: size + 14)
                    .shadow(color: Color(hex: "2DD4BF").opacity(0.9), radius: 18)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: speaking)
    }

    @ViewBuilder
    private var stageBody: some View {
        switch character {
        case .mistik:
            MistikCallStageView(size: size, quiet: quiet, ringing: ringing, settled: settled)
        case .duman:
            TimelineView(.animation(minimumInterval: animate ? 1.0 / 20.0 : 10, paused: !animate)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let idx = animate ? Int(t * 6.5) % 4 : 0
                let sway = animate ? sin(t * 3.2) * 4.5 : 0
                let bob = animate ? CGFloat(sin(t * 4.4) * 6.0) : 0

                ZStack {
                    if animate {
                        ForEach(0..<3, id: \.self) { i in
                            let u = (t * 0.78 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                            Circle()
                                .stroke(i == 0 ? DumanPalette.amber : (i == 1 ? DumanPalette.flame : DumanPalette.violet), lineWidth: 2.2)
                                .frame(width: size * (0.85 + 0.58 * CGFloat(u)), height: size * (0.85 + 0.58 * CGFloat(u)))
                                .opacity((1.0 - u) * 0.6)
                        }
                    }

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [DumanPalette.flame.opacity(settled ? 0.24 : 0.36), DumanPalette.stageBg, DumanPalette.deepBg],
                                center: .center,
                                startRadius: size * 0.08,
                                endRadius: size * 0.56
                            )
                        )
                        .frame(width: size, height: size)

                    Image(animate ? "DumanFull_\(idx)" : "DumanFull_0")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: size * 0.92, height: size * 0.92)
                        .rotationEffect(.degrees(sway))
                        .offset(y: bob)

                    DumanFrameRing(style: .dumanInferno, size: size, animated: animate)
                }
                .frame(width: size * 1.15, height: size * 1.15)
            }
        case .pera:
            TimelineView(.animation(minimumInterval: animate ? 1.0 / 24.0 : 10, paused: !animate)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let swingAngle = animate ? sin(t * 2.6) * 9.5 : 0
                let lift = animate ? CGFloat(abs(sin(t * 2.6)) * -6.0) : 0

                ZStack {
                    if animate {
                        ForEach(0..<3, id: \.self) { i in
                            let u = (t * 0.72 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                            Circle()
                                .stroke(i % 2 == 0 ? PeraPalette.pink : PeraPalette.sky, lineWidth: 2.2)
                                .frame(width: size * (0.85 + 0.58 * CGFloat(u)), height: size * (0.85 + 0.58 * CGFloat(u)))
                                .opacity((1.0 - u) * 0.6)
                        }
                    }

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [PeraPalette.pink.opacity(settled ? 0.24 : 0.36), PeraPalette.stageBg, PeraPalette.deepBg],
                                center: .center,
                                startRadius: size * 0.08,
                                endRadius: size * 0.56
                            )
                        )
                        .frame(width: size, height: size)

                    Image("PeraFull_swing")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: size * 0.92, height: size * 0.92)
                        .rotationEffect(.degrees(swingAngle), anchor: .top)
                        .offset(y: lift)

                    PeraFrameRing(style: .peraRibbon, size: size, animated: animate)
                }
                .frame(width: size * 1.15, height: size * 1.15)
            }
        case .kaptan:
            RareCallStageView(character: .kaptan, size: size, quiet: quiet, ringing: ringing, settled: settled)
        case .yanki:
            RareCallStageView(character: .yanki, size: size, quiet: quiet, ringing: ringing, settled: settled)
        case .lop, .minder, .sakal:
            OzelCallStageView(character: character, size: size, quiet: quiet, ringing: ringing, settled: settled, pose: ozelPose, frameStyle: ozelFrame)
        }
    }
}

// MARK: - Distinct Theatrical Nudge / Vibration Flood Overlays

struct SparkNudgeFloodOverlay: View {
    var character: SparkCharacterID
    var burst: NudgeBurstState
    var reduceMotionSetting: Bool

    @State private var startedAt = Date()
    @State private var launched = false
    @State private var fading = false

    private struct FloodSlot: Identifiable {
        let id: Int
        let asset: String
        let xFrac: CGFloat
        let yFrac: CGFloat
        let size: CGFloat
        let rotation: Double
        let wobbleAmp: Double
        let inverted: Bool
    }

    private static let dumanSlots: [FloodSlot] = [
        .init(id: 0, asset: "DumanPose_ates", xFrac: 0.50, yFrac: 0.44, size: 176, rotation: 0, wobbleAmp: 8, inverted: false),
        .init(id: 1, asset: "DumanFull_1", xFrac: 0.16, yFrac: 0.22, size: 102, rotation: -14, wobbleAmp: 12, inverted: false),
        .init(id: 2, asset: "DumanPose_duman", xFrac: 0.84, yFrac: 0.22, size: 102, rotation: 14, wobbleAmp: 12, inverted: false),
        .init(id: 3, asset: "DumanPose_efsane", xFrac: 0.14, yFrac: 0.48, size: 96, rotation: -18, wobbleAmp: 14, inverted: false),
        .init(id: 4, asset: "DumanPose_havali", xFrac: 0.86, yFrac: 0.48, size: 96, rotation: 18, wobbleAmp: 14, inverted: false),
        .init(id: 5, asset: "DumanPose_kahkaha", xFrac: 0.22, yFrac: 0.72, size: 100, rotation: -10, wobbleAmp: 11, inverted: false),
        .init(id: 6, asset: "DumanPose_keyif", xFrac: 0.78, yFrac: 0.72, size: 100, rotation: 10, wobbleAmp: 11, inverted: false),
        .init(id: 7, asset: "DumanFull_2", xFrac: 0.50, yFrac: 0.15, size: 92, rotation: 6, wobbleAmp: 10, inverted: false),
        .init(id: 8, asset: "DumanPose_selam", xFrac: 0.50, yFrac: 0.79, size: 94, rotation: -6, wobbleAmp: 10, inverted: false),
        .init(id: 9, asset: "DumanAvatar_2", xFrac: 0.34, yFrac: 0.30, size: 74, rotation: -22, wobbleAmp: 15, inverted: false),
        .init(id: 10, asset: "DumanAvatar_5", xFrac: 0.66, yFrac: 0.30, size: 74, rotation: 22, wobbleAmp: 15, inverted: false),
        .init(id: 11, asset: "DumanAvatar_1", xFrac: 0.32, yFrac: 0.61, size: 76, rotation: 15, wobbleAmp: 13, inverted: false),
        .init(id: 12, asset: "DumanAvatar_6", xFrac: 0.68, yFrac: 0.61, size: 76, rotation: -15, wobbleAmp: 13, inverted: false),
        .init(id: 13, asset: "DumanFull_3", xFrac: 0.12, yFrac: 0.85, size: 80, rotation: 20, wobbleAmp: 12, inverted: false),
    ]

    private static let peraSlots: [FloodSlot] = [
        .init(id: 0, asset: "PeraFull_swing", xFrac: 0.50, yFrac: 0.43, size: 178, rotation: 0, wobbleAmp: 10, inverted: false),
        .init(id: 1, asset: "PeraPose_tersyuz", xFrac: 0.17, yFrac: 0.21, size: 102, rotation: -16, wobbleAmp: 12, inverted: true),
        .init(id: 2, asset: "PeraFull_handstand", xFrac: 0.83, yFrac: 0.21, size: 102, rotation: 16, wobbleAmp: 12, inverted: false),
        .init(id: 3, asset: "PeraPose_dortgoz", xFrac: 0.14, yFrac: 0.47, size: 96, rotation: -12, wobbleAmp: 14, inverted: false),
        .init(id: 4, asset: "PeraPose_sallan", xFrac: 0.86, yFrac: 0.47, size: 96, rotation: 12, wobbleAmp: 14, inverted: true),
        .init(id: 5, asset: "PeraPose_saka", xFrac: 0.22, yFrac: 0.72, size: 98, rotation: -10, wobbleAmp: 12, inverted: false),
        .init(id: 6, asset: "PeraPose_tatli", xFrac: 0.78, yFrac: 0.72, size: 98, rotation: 10, wobbleAmp: 12, inverted: false),
        .init(id: 7, asset: "PeraFull_pencil", xFrac: 0.50, yFrac: 0.15, size: 94, rotation: 180, wobbleAmp: 9, inverted: false),
        .init(id: 8, asset: "PeraPose_bayildim", xFrac: 0.50, yFrac: 0.79, size: 94, rotation: -6, wobbleAmp: 10, inverted: false),
        .init(id: 9, asset: "PeraAvatar_1", xFrac: 0.34, yFrac: 0.30, size: 74, rotation: -20, wobbleAmp: 15, inverted: true),
        .init(id: 10, asset: "PeraAvatar_4", xFrac: 0.66, yFrac: 0.30, size: 74, rotation: 20, wobbleAmp: 15, inverted: false),
        .init(id: 11, asset: "PeraAvatar_2", xFrac: 0.32, yFrac: 0.61, size: 76, rotation: 14, wobbleAmp: 13, inverted: false),
        .init(id: 12, asset: "PeraAvatar_6", xFrac: 0.68, yFrac: 0.61, size: 76, rotation: -14, wobbleAmp: 13, inverted: true),
        .init(id: 13, asset: "PeraPose_selam", xFrac: 0.88, yFrac: 0.85, size: 80, rotation: -18, wobbleAmp: 12, inverted: false),
    ]

    /// ÖZEL karakterlerin Lightning şovu: tam boy pozlar ve çıkartmalar ekrana saçılır.
    private static func ozelSlots(for character: SparkCharacterID) -> [FloodSlot] {
        let fulls = OzelSparkPose.all(for: character).map(\.fullAsset)
        let stickers = SparkSticker.all(for: character).map(\.assetName)
        let assets = fulls + stickers
        guard !assets.isEmpty else { return [] }
        return dumanSlots.enumerated().map { idx, slot in
            FloodSlot(id: slot.id, asset: assets[idx % assets.count], xFrac: slot.xFrac, yFrac: slot.yFrac, size: slot.size, rotation: slot.rotation, wobbleAmp: slot.wobbleAmp, inverted: false)
        }
    }

    var body: some View {
        switch character {
        case .mistik:
            MistikNudgeFloodOverlay(burst: burst, reduceMotionSetting: reduceMotionSetting)
        case .duman:
            choreographedFlood(
                slots: Self.dumanSlots,
                primary: DumanPalette.flame,
                secondary: DumanPalette.violet,
                tertiary: DumanPalette.lime,
                bannerIcon: "flame.fill",
                bannerTitle: "\(burst.name) sana Lightning gönderdi ⚡"
            )
        case .pera:
            choreographedFlood(
                slots: Self.peraSlots,
                primary: PeraPalette.pink,
                secondary: PeraPalette.sky,
                tertiary: PeraPalette.crimson,
                bannerIcon: "sparkles",
                bannerTitle: "\(burst.name) sana Lightning gönderdi ⚡"
            )
        case .kaptan:
            KaptanNudgeShowOverlay(burst: burst, reduceMotionSetting: reduceMotionSetting)
        case .yanki:
            YankiNudgeShowOverlay(burst: burst, reduceMotionSetting: reduceMotionSetting)
        case .lop:
            LopNudgeShowOverlay(burst: burst)
        case .minder:
            MinderNudgeShowOverlay(burst: burst)
        case .sakal:
            SakalNudgeShowOverlay(burst: burst)
        }
    }

    private func choreographedFlood(
        slots: [FloodSlot],
        primary: Color,
        secondary: Color,
        tertiary: Color,
        bannerIcon: String,
        bannerTitle: String
    ) -> some View {
        TimelineView(.animation(minimumInterval: reduceMotionSetting ? 0.5 : 1.0 / 30.0)) { context in
            let t = max(0, context.date.timeIntervalSince(startedAt))
            GeometryReader { geo in
                ZStack {
                    RadialGradient(
                        colors: [
                            primary.opacity(fading ? 0 : 0.34),
                            secondary.opacity(fading ? 0 : 0.22),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 12,
                        endRadius: max(geo.size.width, geo.size.height) * 0.7
                    )
                    .ignoresSafeArea()

                    if !reduceMotionSetting && character.isOzel {
                        OzelAmbientParticles(character: character, t: t * 4, count: 28)
                            .opacity(fading ? 0 : 1)
                            .ignoresSafeArea()
                    }

                    if !reduceMotionSetting {
                        ForEach(0..<3, id: \.self) { i in
                            let u = min(1.0, max(0, (t - Double(i) * 0.14) / 0.95))
                            let ringColor = i == 0 ? primary : (i == 1 ? secondary : tertiary)
                            Circle()
                                .stroke(ringColor, lineWidth: i == 0 ? 4 : 2.5)
                                .frame(width: 70 + CGFloat(u) * geo.size.width * 1.15, height: 70 + CGFloat(u) * geo.size.width * 1.15)
                                .position(x: geo.size.width / 2, y: geo.size.height * 0.44)
                                .opacity(fading ? 0 : (1.0 - u) * 0.78)
                        }

                        ForEach(0..<18, id: \.self) { idx in
                            let angle = Double(idx) / 18.0 * .pi * 2 + t * 0.35
                            let dist: CGFloat = launched ? CGFloat(min(1.0, t * 1.4)) * (135 + CGFloat(idx % 3) * 58) : 12
                            let col = idx % 3 == 0 ? primary : (idx % 3 == 1 ? secondary : tertiary)
                            let sym = character == .lop
                                ? (idx.isMultiple(of: 2) ? "circle" : "drop.fill")
                                : character == .sakal
                                ? (idx.isMultiple(of: 2) ? "leaf.fill" : "circle.fill")
                                : character == .duman
                                ? (idx.isMultiple(of: 2) ? "flame.fill" : "sparkle")
                                : (idx.isMultiple(of: 3) ? "heart.fill" : (idx.isMultiple(of: 2) ? "star.fill" : "sparkle"))
                            Image(systemName: sym)
                                .font(.system(size: idx.isMultiple(of: 2) ? 18 : 13, weight: .bold))
                                .foregroundStyle(col)
                                .shadow(color: col.opacity(0.85), radius: 6)
                                .position(
                                    x: geo.size.width / 2 + cos(angle) * dist,
                                    y: geo.size.height * 0.44 + sin(angle) * dist
                                )
                                .opacity(fading ? 0 : (launched ? 0.92 : 0))
                        }

                        ForEach(slots) { slot in
                            let wobble = sin(t * 7.2 + Double(slot.id) * 0.85) * slot.wobbleAmp
                            let bounceY = -abs(sin(t * 5.8 + Double(slot.id) * 0.7)) * (slot.id == 0 ? 15 : 9)
                            let baseRot = slot.rotation + (slot.inverted ? 180 : 0)
                            Image(slot.asset)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .sakalLife(slot.asset)
                                .frame(width: slot.size, height: slot.size)
                                .rotationEffect(.degrees(launched ? baseRot + wobble : baseRot + 40))
                                .scaleEffect(launched ? (fading ? 0.65 : 1.0) : 0.12)
                                .opacity(fading ? 0 : (launched ? 1.0 : 0))
                                .shadow(
                                    color: (slot.id.isMultiple(of: 2) ? primary : secondary).opacity(0.68),
                                    radius: slot.id == 0 ? 26 : 12
                                )
                                .position(
                                    x: geo.size.width * slot.xFrac,
                                    y: geo.size.height * slot.yFrac + CGFloat(bounceY)
                                )
                                .animation(
                                    .spring(response: 0.42, dampingFraction: 0.62).delay(Double(slot.id) * 0.025),
                                    value: launched
                                )
                        }
                    }

                    VStack {
                        Spacer()
                        HStack(spacing: 8) {
                            Image(systemName: bannerIcon)
                                .foregroundStyle(primary)
                            Text(bannerTitle)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "07080C").opacity(0.92), secondary.opacity(0.45)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(primary.opacity(0.75), lineWidth: 1.4))
                        .shadow(color: primary.opacity(0.45), radius: 14)
                        .opacity(fading ? 0 : (launched ? 1 : 0))
                        .padding(.bottom, 108)
                    }
                }
            }
            .allowsHitTesting(false)
            .onAppear {
                startedAt = Date()
                launched = false
                fading = false
                withAnimation(.spring(response: 0.38, dampingFraction: 0.66)) {
                    launched = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.75) {
                    withAnimation(.easeOut(duration: 0.45)) {
                        fading = true
                    }
                }
            }
        }
    }
}

// MARK: - Distinct Vibration Icons

struct SparkVibrationIcon: View {
    var character: SparkCharacterID
    var side: CGFloat = 24

    var body: some View {
        switch character {
        case .mistik:
            MistikVibrationIcon(side: side)
        case .duman:
            // Distinct lit matchstick & flickering flame icon in amber-violet ring
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [DumanPalette.stageBg, DumanPalette.burgundy.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .stroke(
                        LinearGradient(colors: [DumanPalette.amber, DumanPalette.flame, DumanPalette.violet], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: max(1.4, side * 0.08)
                    )
                Image(systemName: "flame.fill")
                    .font(.system(size: side * 0.48, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(colors: [Color(hex: "FFF3B0"), DumanPalette.amber, DumanPalette.flame], startPoint: .top, endPoint: .bottom)
                    )
                    .shadow(color: DumanPalette.flame.opacity(0.7), radius: 3)
            }
            .frame(width: side, height: side)
        case .pera:
            // Distinct mirrored heterochromatic twin-eyes icon in pink-crimson ring
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [PeraPalette.stageBg, PeraPalette.crimson.opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .stroke(
                        LinearGradient(colors: [PeraPalette.pink, PeraPalette.sky, PeraPalette.amber], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: max(1.4, side * 0.08)
                    )
                HStack(spacing: side * 0.07) {
                    Circle()
                        .fill(PeraPalette.sky)
                        .frame(width: side * 0.24, height: side * 0.24)
                        .overlay(Circle().stroke(Color.white, lineWidth: max(0.8, side * 0.04)))
                    Circle()
                        .fill(PeraPalette.amber)
                        .frame(width: side * 0.24, height: side * 0.24)
                        .overlay(Circle().stroke(Color.white, lineWidth: max(0.8, side * 0.04)))
                }
            }
            .frame(width: side, height: side)
        case .kaptan:
            // Golden piano & turquoise wave vibration icon
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [KaptanPalette.stageBg, KaptanPalette.tealVest.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .stroke(
                        LinearGradient(colors: [KaptanPalette.paperGold, KaptanPalette.turquoise, KaptanPalette.sunYellow], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: max(1.4, side * 0.08)
                    )
                Image(systemName: "pianokeys")
                    .font(.system(size: side * 0.44, weight: .bold))
                    .foregroundStyle(KaptanPalette.sunYellow)
                    .shadow(color: KaptanPalette.paperGold.opacity(0.8), radius: 3)
            }
            .frame(width: side, height: side)
        case .yanki:
            // Cobalt water drop & rose reflection vibration icon
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [YankiPalette.deepInk, YankiPalette.stageBg],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .stroke(
                        LinearGradient(colors: [YankiPalette.cobalt, YankiPalette.roseHair, YankiPalette.crimsonPetal], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: max(1.4, side * 0.08)
                    )
                Image(systemName: "drop.fill")
                    .font(.system(size: side * 0.46, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(colors: [YankiPalette.waterGlow, YankiPalette.cobalt], startPoint: .top, endPoint: .bottom)
                    )
                    .shadow(color: YankiPalette.cobalt.opacity(0.8), radius: 3)
            }
            .frame(width: side, height: side)
        case .lop, .minder, .sakal:
            OzelVibrationIcon(character: character, side: side)
        }
    }
}

// MARK: - Unified Sticker Bubble & Sticker Pack Grid

struct SparkStickerBubble: View {
    var sticker: SparkSticker
    var outgoing: Bool

    var body: some View {
        if sticker.character == .mistik, let legacy = MistikSticker.find(id: sticker.stickerID) {
            MistikStickerBubble(sticker: legacy, outgoing: outgoing)
        } else {
            let accent = sticker.character.primaryColor
            let second = sticker.character.secondaryColor
            VStack(spacing: 6) {
                KODECachedAssetImage(name: sticker.assetName)
                    .scaledToFit()
                    .sakalLife(sticker.assetName)
                    .frame(width: 128, height: 128)
                    .shadow(color: accent.opacity(0.35), radius: 10)
                Text(sticker.caption)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "E6EDF7"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(Color(hex: "101218").opacity(0.92))
                            .overlay(
                                Capsule()
                                    .stroke(
                                        LinearGradient(colors: [accent.opacity(0.75), second.opacity(0.65)], startPoint: .leading, endPoint: .trailing),
                                        lineWidth: 1
                                    )
                            )
                    )
            }
            .padding(6)
        }
    }
}

struct SparkStickerPackGrid: View {
    @EnvironmentObject var model: AppModel
    var character: SparkCharacterID
    var onSelect: (SparkSticker) -> Void

    private var owned: Bool { model.ownsSparkCharacter(character) }

    var body: some View {
        if owned {
            let cols = [GridItem(.adaptive(minimum: 84), spacing: 10)]
            LazyVGrid(columns: cols, spacing: 10) {
                ForEach(SparkSticker.all(for: character)) { sticker in
                    Button {
                        onSelect(sticker)
                    } label: {
                        VStack(spacing: 4) {
                            Image(sticker.assetName)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .sakalLife(sticker.assetName)
                                .frame(width: 66, height: 66)
                            Text(sticker.caption)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(model.palette.text)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                        .background(model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(character.primaryColor.opacity(0.28), lineWidth: 0.9)
                        )
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
        } else {
            VStack(spacing: 12) {
                SparkCharacterBadge(character: character, size: 74, animated: !model.pausesAmbientMotion)
                Text("\(character.displayName) Çıkartmaları")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(model.palette.text)
                Text("Bu 10 özel çıkartmayı göndermek için \(character.displayName) paketini Spark Mağazası’ndan açabilirsin.")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    model.showSpark = true
                } label: {
                    Label("Spark Mağazası’nı Aç", systemImage: "sparkles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "07080C"))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(
                            LinearGradient(colors: [character.primaryColor, character.secondaryColor], startPoint: .leading, endPoint: .trailing)
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            .frame(maxWidth: .infinity)
            .padding(16)
        }
    }
}


/// Exclusive, elevated animated Alan guild emblem avatar for each Spark character.
/// Distinct from the circular profile avatar — rendered as an ornate crest emblem.
struct SparkAlanEmblemBadge: View {
    let character: SparkCharacterID
    var size: CGFloat
    var animated: Bool = true

    private var frameNames: [String] {
        switch character {
        case .mistik: return (0..<4).map { "MistikAlanAvatar_\($0)" }
        case .duman: return (0..<4).map { "DumanAlanAvatar_\($0)" }
        case .pera: return (0..<4).map { "PeraAlanAvatar_\($0)" }
        case .kaptan: return (0..<4).map { "KaptanAlanAvatar_\($0)" }
        case .yanki: return (0..<4).map { "YankiAlanAvatar_\($0)" }
        case .lop: return (0..<4).map { "LopAlanAvatar_\($0)" }
        case .minder: return (0..<4).map { "MinderAlanAvatar_\($0)" }
        case .sakal: return (0..<4).map { "SakalAlanAvatar_\($0)" }
        }
    }

    private var staticName: String {
        switch character {
        case .mistik: return "MistikAlanAvatar_static"
        case .duman: return "DumanAlanAvatar_static"
        case .pera: return "PeraAlanAvatar_static"
        case .kaptan: return "KaptanAlanAvatar_static"
        case .yanki: return "YankiAlanAvatar_static"
        case .lop: return "LopAlanAvatar_static"
        case .minder: return "MinderAlanAvatar_static"
        case .sakal: return "SakalAlanAvatar_static"
        }
    }

    private var rimColors: [Color] {
        switch character {
        case .mistik: return [MistikPalette.turquoise, MistikPalette.gold, MistikPalette.hotPink, MistikPalette.turquoise]
        case .duman: return [DumanPalette.flame, DumanPalette.lime, DumanPalette.violet, DumanPalette.flame]
        case .pera: return [PeraPalette.crimson, PeraPalette.roseGold, PeraPalette.sky, PeraPalette.crimson]
        case .kaptan: return [KaptanPalette.paperGold, KaptanPalette.turquoise, KaptanPalette.sunYellow, KaptanPalette.paperGold]
        case .yanki: return [YankiPalette.cobalt, YankiPalette.roseHair, YankiPalette.crimsonPetal, YankiPalette.cobalt]
        case .lop, .minder, .sakal: return OzelPalette.of(character).accents + [OzelPalette.of(character).primary]
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 16.0 : 60, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            let idx = animated ? Int((t * 4.5).rounded(.down)) % frameNames.count : 0
            let pulse = animated ? 1.0 + 0.022 * sin(t * 2.6) : 1.0
            let ringWidth = max(1.8, size * 0.055)

            ZStack {
                Image(animated ? frameNames[idx] : staticName)
                    .resizable()
                    .scaledToFill()
                    .sakalLife(animated ? frameNames[idx] : staticName)
                    .frame(width: size - ringWidth, height: size - ringWidth)
                    .scaleEffect(pulse)
                    .clipShape(Circle())
                Circle()
                    .strokeBorder(
                        AngularGradient(colors: rimColors, center: .center, angle: .degrees(animated ? t * 38 : 0)),
                        lineWidth: ringWidth
                    )
                    .frame(width: size, height: size)
                    .shadow(color: rimColors[0].opacity(0.45), radius: max(2, size * 0.08))
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

/// Ornate Alan / invite frame with a transparent center so the cover or avatar shows through.
struct SparkAlanInviteFrame: View {
    var character: SparkCharacterID?
    var frameStyle: SparkFrameStyle? = nil
    var size: CGFloat
    var animated: Bool = true

    private var colors: [Color] {
        guard let character else { return [Koz.apricot, Koz.ember, Koz.spark, Koz.apricot] }
        switch character {
        case .mistik: return [MistikPalette.turquoise, MistikPalette.gold, MistikPalette.hotPink, MistikPalette.turquoise]
        case .duman: return [DumanPalette.flame, DumanPalette.amber, DumanPalette.violet, DumanPalette.flame]
        case .pera: return [PeraPalette.pink, PeraPalette.sky, PeraPalette.crimson, PeraPalette.pink]
        case .kaptan: return [KaptanPalette.paperGold, KaptanPalette.turquoise, KaptanPalette.sunYellow, KaptanPalette.paperGold]
        case .yanki: return [YankiPalette.cobalt, YankiPalette.waterGlow, YankiPalette.roseHair, YankiPalette.cobalt]
        case .lop, .minder, .sakal:
            let p = OzelPalette.of(character)
            return [p.primary, p.accent, p.secondary, p.primary]
        }
    }

    private var ornament: String {
        switch frameStyle ?? character?.defaultFrameStyle {
        case .mistikPrismatic, .mistikAurora, .mistikStarlight, .mistikNeonRose, .mistikNebula, .mistikSolarFlare: return "sparkle"
        case .dumanEmber, .dumanSmoke, .dumanLime, .dumanVelvet, .dumanInferno, .dumanCabaretGold: return "flame.fill"
        case .peraRibbon, .peraMirror, .peraPorcelain, .peraPrism, .peraTwinEclipse, .peraMusicBox: return "seal.fill"
        case .kaptanPaperGold, .kaptanPianoKeys, .kaptanFloatingHands, .kaptanTurquoiseTide, .kaptanOrigamiCrown, .kaptanMaestro: return "music.note"
        case .yankiWaterMirror, .yankiBrushStroke, .yankiBlackCat, .yankiCrimsonPetals, .yankiSpiralTide, .yankiMidnightInk: return "drop.fill"
        case .lopTentacle, .lopBubble, .lopZigzag: return "circle.fill"
        case .minderLips, .minderKnit, .minderInk: return "heart.fill"
        case .sakalMandarin, .sakalCoffee, .sakalBeard: return "leaf.fill"
        case .none: return "sparkle"
        }
    }

    var body: some View {
        let ring = max(3.2, size * 0.11)
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 20.0 : 30, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            let pulse = animated ? 0.55 + 0.45 * sin(t * 2.4) : 0.7
            ZStack {
                Circle()
                    .stroke(
                        AngularGradient(colors: colors, center: .center, angle: .degrees(t * 28)),
                        lineWidth: ring * 1.55
                    )
                    .blur(radius: max(1, size * 0.03))
                    .opacity(0.35 + 0.25 * pulse)
                Circle()
                    .stroke(
                        AngularGradient(colors: colors, center: .center, angle: .degrees(t * 36)),
                        lineWidth: ring
                    )
                Circle()
                    .stroke(Color.white.opacity(0.55), lineWidth: max(0.6, ring * 0.22))
                    .padding(ring * 0.42)
                Circle()
                    .stroke(
                        AngularGradient(colors: colors.reversed(), center: .center, angle: .degrees(-t * 22)),
                        style: StrokeStyle(lineWidth: max(0.7, size * 0.016), dash: [size * 0.04, size * 0.035])
                    )
                    .padding(ring * 0.95)
                ForEach(0..<6, id: \.self) { i in
                    Image(systemName: i.isMultiple(of: 2) ? ornament : "sparkle")
                        .font(.system(size: max(5, size * 0.11), weight: .bold))
                        .foregroundStyle(colors[i % colors.count])
                        .shadow(color: colors[i % colors.count].opacity(0.7), radius: 2)
                        .offset(y: -(size * 0.46))
                        .rotationEffect(.degrees(Double(i) * 60 + t * 18))
                }
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}


// MARK: - Spark Profile Cover & Magnificent Hero Avatar (Build 18)

/// Full-bleed character-specific profile cover banner with subtle character-themed ambient motion.
struct SparkProfileCoverView: View {
    var style: SparkProfileCoverStyle
    var height: CGFloat = 172
    var animated: Bool = true
    var fadeToColor: Color = Color(hex: "151A2C")
    var fit: Bool = false

    var body: some View {
        switch style {
        case .kaptanHarbor:
            KaptanAnimatedProfileCoverView(height: height, animated: animated, fadeToColor: fadeToColor)
        case .yankiMirror:
            YankiAnimatedProfileCoverView(height: height, animated: animated, fadeToColor: fadeToColor, fit: fit)
        case .lopLagoon, .minderDusk, .sakalGrove:
            OzelAnimatedProfileCoverView(style: style, height: height, animated: animated, fadeToColor: fadeToColor, fit: fit)
        default:
            standardCoverBody
        }
    }

    private var standardCoverBody: some View {
        let accent = style.character.primaryColor
        let secondary = style.character.secondaryColor

        return TimelineView(.animation(minimumInterval: animated ? 1.0 / 15.0 : 60, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            let drift = animated ? CGFloat(sin(t * 0.45) * 4.5) : 0
            let shimmer = animated ? (0.14 + 0.08 * sin(t * 1.4)) : 0.12

            GeometryReader { geo in
                ZStack {
                    Image(style.assetName)
                        .resizable()
                        .aspectRatio(contentMode: fit ? .fit : .fill)
                        .sakalLife(style.assetName)
                        .frame(width: geo.size.width + (fit ? 0 : 14), height: height + (fit ? 0 : 14))
                        .offset(x: drift, y: -drift * 0.45)
                        .clipped()

                    // Soft character-tinted ambient light sweep
                    RadialGradient(
                        colors: [
                            accent.opacity(shimmer),
                            secondary.opacity(shimmer * 0.5),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.5 + (animated ? sin(t * 0.6) * 0.12 : 0), y: 0.42),
                        startRadius: 12,
                        endRadius: max(geo.size.width * 0.58, height)
                    )

                    // Subtle floating ambient particles per character
                    if animated {
                        ForEach(0..<6, id: \.self) { idx in
                            let seed = Double(idx)
                            let u = (t * (0.18 + seed * 0.03) + seed * 0.19).truncatingRemainder(dividingBy: 1.0)
                            let px = geo.size.width * (0.10 + 0.80 * CGFloat(((idx * 37 + 13) % 100)) / 100.0)
                            let py = height * (0.85 - CGFloat(u) * 0.72)
                            let alpha = sin(u * .pi) * 0.72
                            let pSize: CGFloat = idx.isMultiple(of: 2) ? 7.5 : 4.5
                            Group {
                                if idx.isMultiple(of: 2) {
                                    SparkEmblemShape(pinch: 0.15)
                                        .fill(idx == 0 ? Color(hex: "F5B544") : accent)
                                        .frame(width: pSize, height: pSize)
                                } else {
                                    Circle()
                                        .fill(secondary)
                                        .frame(width: pSize, height: pSize)
                                }
                            }
                            .position(x: px + CGFloat(sin(t * 1.1 + seed) * 5), y: py)
                            .opacity(alpha)
                        }
                    }

                    // Smooth bottom vignette feathering into the profile card surface
                    LinearGradient(
                        stops: [
                            .init(color: Color.black.opacity(0.16), location: 0.0),
                            .init(color: Color.clear, location: 0.35),
                            .init(color: fadeToColor.opacity(0.45), location: 0.76),
                            .init(color: fadeToColor, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: geo.size.width, height: height)
                .clipped()
            }
        }
        .frame(height: height)
        .clipped()
        .allowsHitTesting(false)
    }
}

/// Grand, theatrical profile hero avatar exclusively for Spark character users.
/// Respects both the user's Animasyonlu/Hareketsiz setting and Reduce Motion.
struct SparkHeroProfileAvatar: View {
    var character: SparkCharacterID
    var frameStyle: SparkFrameStyle
    var size: CGFloat = 124
    var animated: Bool = true
    var interactive: Bool = false
    var unlockedUpgradeIDs: Set<String> = []
    var showsSavedScene: Bool = false
    var ozelPose: Int? = nil

    var body: some View {
        let stageSize = size + 36
        let colors = character.accentColors
        let primary = character.primaryColor
        let secondary = character.secondaryColor

        TimelineView(.animation(minimumInterval: animated ? 1.0 / 20.0 : 60, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            let breathe = animated ? (1.0 + 0.026 * sin(t * 2.1)) : 1.0
            let floatY = animated ? CGFloat(sin(t * 1.8) * 3.0) : 0
            let auraPulse = animated ? (0.42 + 0.14 * sin(t * 2.4)) : 0.30
            let outerAngle = animated ? t * 22 : 18
            let innerAngle = animated ? -t * 32 : -24

            ZStack {
                // Deep radial spotlight halo
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                primary.opacity(auraPulse),
                                secondary.opacity(auraPulse * 0.52),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: size * 0.36,
                            endRadius: stageSize * 0.56
                        )
                    )
                    .frame(width: stageSize * 1.12, height: stageSize * 1.12)

                // Outer rotating prismatic orbital ring
                Circle()
                    .strokeBorder(
                        AngularGradient(
                            colors: colors + [Color(hex: "F5B544"), colors[0]],
                            center: .center,
                            angle: .degrees(outerAngle)
                        ),
                        style: StrokeStyle(lineWidth: 2.0, dash: [14, 8, 4, 8])
                    )
                    .frame(width: size + 24, height: size + 24)
                    .opacity(animated ? 0.78 : 0.45)

                // Inner counter-rotating gossamer halo ring
                Circle()
                    .strokeBorder(
                        AngularGradient(
                            colors: [Color.white.opacity(0.65), primary.opacity(0.18), secondary.opacity(0.55), Color.white.opacity(0.65)],
                            center: .center,
                            angle: .degrees(innerAngle)
                        ),
                        lineWidth: 1.4
                    )
                    .frame(width: size + 12, height: size + 12)
                    .opacity(0.82)

                // Orbiting Spark constellation stars around the hero ring
                ForEach(0..<6, id: \.self) { idx in
                    let angleDeg = Double(idx) * 60.0 + (animated ? t * 26.0 : 15.0)
                    let rad = angleDeg * .pi / 180.0
                    let orbitR = (size + 26) * 0.5
                    let twinkle = animated ? (0.55 + 0.45 * sin(t * 3.4 + Double(idx) * 1.2)) : 0.78
                    let starSize: CGFloat = idx.isMultiple(of: 2) ? 10 : 6.5
                    SparkEmblemShape(pinch: 0.15)
                        .fill(idx.isMultiple(of: 3) ? Color(hex: "F5B544") : (idx.isMultiple(of: 2) ? primary : secondary))
                        .frame(width: starSize, height: starSize)
                        .shadow(color: primary.opacity(0.75), radius: 4)
                        .offset(x: CGFloat(cos(rad)) * orbitR, y: CGFloat(sin(rad)) * orbitR)
                        .opacity(twinkle)
                }

                // Elevated backdrop ring separating avatar cleanly from cover art
                Circle()
                    .fill(Color(hex: "07080C"))
                    .frame(width: size + 6, height: size + 6)
                    .shadow(color: Color.black.opacity(0.55), radius: 14, y: 6)

                // Core Spark character circular badge at grand hero size
                Group {
                    if character.isRare {
                        RareHeroProfileScene(
                            character: character,
                            frameStyle: frameStyle,
                            size: size,
                            animated: animated,
                            interactive: interactive,
                            showsSavedScene: showsSavedScene
                        )
                    } else {
                        SparkCharacterBadge(
                            character: character,
                            size: size,
                            animated: animated,
                            interactive: false,
                            frameStyle: frameStyle,
                            ozelPose: ozelPose
                        )
                    }
                }
                .scaleEffect(breathe)
                .offset(y: floatY)
                .shadow(color: primary.opacity(0.45), radius: 16, y: 4)

                SparkCharacterUpgradeOverlay(
                    character: character,
                    activeUpgradeIDs: unlockedUpgradeIDs,
                    size: size,
                    animated: animated
                )
            }
            .frame(width: stageSize, height: stageSize)
        }
        .frame(width: stageSize, height: stageSize)
        .allowsHitTesting(interactive)
    }
}

/// Interactive horizontal selector for Spark profile covers (whole card tappable).
struct SparkProfileCoverPickerStrip: View {
    @EnvironmentObject var model: AppModel
    var onSelect: (SparkProfileCoverStyle) -> Void

    var body: some View {
        let activeCover = model.activeProfileCover
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(SparkProfileCoverStyle.allCases.sorted { model.ownsSparkCharacter($0.character) && !model.ownsSparkCharacter($1.character) }) { style in
                    let owned = model.ownsSparkCharacter(style.character)
                    let selected = activeCover == style
                    Button {
                        onSelect(style)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            ZStack(alignment: .topTrailing) {
                                Image(style.assetName)
                                    .resizable()
                                    .scaledToFill()
                                    .sakalLife(style.assetName)
                                    .frame(width: 146, height: 82)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(
                                                selected ? style.character.primaryColor : model.palette.hairline,
                                                lineWidth: selected ? 2.2 : 1
                                            )
                                    )
                                    .opacity(owned ? 1.0 : 0.45)

                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(style.character.primaryColor)
                                        .background(Circle().fill(Color(hex: "07080C")).padding(1))
                                        .padding(6)
                                } else if !owned {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Color(hex: "F5B544"))
                                        .padding(5)
                                        .background(Color(hex: "07080C").opacity(0.82))
                                        .clipShape(Circle())
                                        .padding(6)
                                }
                            }
                            Text(style.title)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(model.palette.text)
                                .lineLimit(1)
                            Text(owned ? style.character.displayName : "Mağaza · \(style.character.displayName)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(selected ? style.character.primaryColor : model.palette.secondary)
                                .lineLimit(1)
                        }
                        .frame(width: 146, alignment: .leading)
                        .padding(7)
                        .background(selected ? style.character.primaryColor.opacity(0.12) : model.palette.elevated.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
        }
    }
}
