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
        }
    }

    var primaryColor: Color {
        switch self {
        case .mistik: return MistikPalette.turquoise
        case .duman: return DumanPalette.amber
        case .pera: return PeraPalette.pink
        }
    }

    var secondaryColor: Color {
        switch self {
        case .mistik: return MistikPalette.orange
        case .duman: return DumanPalette.violet
        case .pera: return PeraPalette.sky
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
        let ringWidth = max(2.2, size * 0.056)
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 12, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let angle = animated ? (t * 62).truncatingRemainder(dividingBy: 360) : 20
            let pulse = animated ? (0.78 + 0.22 * sin(t * 4.2)) : 0.85

            ZStack {
                switch style {
                case .dumanSmoke:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.violet, DumanPalette.teal, Color.white.opacity(0.6), DumanPalette.burgundy, DumanPalette.violet],
                                center: .center,
                                angle: .degrees(-angle * 0.7)
                            ),
                            lineWidth: ringWidth
                        )
                        .shadow(color: DumanPalette.violet.opacity(0.42 * pulse), radius: max(3, size * 0.07))
                    if animated && size >= 34 {
                        Circle()
                            .fill(DumanPalette.teal.opacity(0.9))
                            .frame(width: max(3, size * 0.08), height: max(3, size * 0.08))
                            .offset(y: -(size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(-angle * 0.9))
                    }

                case .dumanLime:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.lime, DumanPalette.burgundy, DumanPalette.amber, DumanPalette.lime],
                                center: .center,
                                angle: .degrees(angle * 1.15)
                            ),
                            lineWidth: ringWidth
                        )
                        .shadow(color: DumanPalette.lime.opacity(0.40 * pulse), radius: max(3, size * 0.07))
                    Circle()
                        .stroke(DumanPalette.lime.opacity(0.42), style: StrokeStyle(lineWidth: max(1, ringWidth * 0.32), dash: [4, 4]))
                        .padding(ringWidth * 0.85)
                        .rotationEffect(.degrees(-angle * 0.6))

                case .dumanVelvet:
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [DumanPalette.burgundy, DumanPalette.amber, DumanPalette.cream, DumanPalette.burgundy],
                                center: .center,
                                angle: .degrees(angle * 0.65)
                            ),
                            lineWidth: ringWidth * 1.05
                        )
                        .shadow(color: DumanPalette.amber.opacity(0.38 * pulse), radius: max(3, size * 0.06))
                    if size >= 34 {
                        ForEach(0..<4, id: \.self) { i in
                            Circle()
                                .fill(DumanPalette.amber)
                                .frame(width: max(2.8, size * 0.075), height: max(2.8, size * 0.075))
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 90 + angle * 0.45))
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
                            lineWidth: ringWidth
                        )
                        .shadow(color: DumanPalette.flame.opacity(0.50 * pulse), radius: max(3.5, size * 0.08))
                    if animated && size >= 34 {
                        Circle()
                            .fill(Color.white)
                            .frame(width: max(3.2, size * 0.088), height: max(3.2, size * 0.088))
                            .shadow(color: DumanPalette.amber, radius: 4)
                            .offset(y: -(size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(angle * 1.25))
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
        let ringWidth = max(2.2, size * 0.056)
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 12, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let angle = animated ? (t * 54).truncatingRemainder(dividingBy: 360) : 15
            let sway = animated ? sin(t * 2.6) * 14.0 : 0

            ZStack {
                switch style {
                case .peraMirror:
                    // Split heterochromatic mirror ring (sky blue vs amber gold)
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.sky, PeraPalette.porcelain, PeraPalette.amber, PeraPalette.pink, PeraPalette.sky],
                                center: .center,
                                angle: .degrees(angle * 0.9)
                            ),
                            lineWidth: ringWidth
                        )
                        .shadow(color: PeraPalette.sky.opacity(0.42), radius: max(3, size * 0.07))
                    if size >= 34 {
                        Circle()
                            .fill(PeraPalette.sky)
                            .frame(width: max(3.2, size * 0.082), height: max(3.2, size * 0.082))
                            .offset(y: -(size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(angle))
                        Circle()
                            .fill(PeraPalette.amber)
                            .frame(width: max(3.2, size * 0.082), height: max(3.2, size * 0.082))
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
                            lineWidth: ringWidth
                        )
                        .shadow(color: PeraPalette.pastelPink.opacity(0.4), radius: max(3, size * 0.06))
                    if size >= 34 {
                        ForEach(0..<6, id: \.self) { i in
                            Circle()
                                .fill(PeraPalette.porcelain)
                                .frame(width: max(2.4, size * 0.062), height: max(2.4, size * 0.062))
                                .offset(y: -(size - ringWidth) * 0.5)
                                .rotationEffect(.degrees(Double(i) * 60 + sway))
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
                            lineWidth: ringWidth
                        )
                        .shadow(color: PeraPalette.pink.opacity(0.45), radius: max(3.5, size * 0.075))
                    Circle()
                        .stroke(PeraPalette.pastelPink.opacity(0.45), style: StrokeStyle(lineWidth: max(1, ringWidth * 0.3), dash: [3, 5]))
                        .padding(ringWidth * 0.85)
                        .rotationEffect(.degrees(-angle * 0.7))

                default: // .peraRibbon
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [PeraPalette.crimson, PeraPalette.pink, PeraPalette.pastelPink, PeraPalette.crimson],
                                center: .center,
                                angle: .degrees(angle * 0.8)
                            ),
                            lineWidth: ringWidth
                        )
                        .shadow(color: PeraPalette.pink.opacity(0.48), radius: max(3.5, size * 0.075))
                    if size >= 34 {
                        // Two mirrored crimson ribbon accents at top & bottom
                        Capsule()
                            .fill(PeraPalette.crimson)
                            .frame(width: max(6, size * 0.17), height: max(3, size * 0.065))
                            .offset(y: -(size - ringWidth) * 0.5)
                            .rotationEffect(.degrees(sway))
                        Capsule()
                            .fill(PeraPalette.pink)
                            .frame(width: max(6, size * 0.17), height: max(3, size * 0.065))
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

                        Text("Hareketli avatar, 4 çerçeve, 10 çıkartma, kabare davet kartları, arama sahnesi, caz zil sesi ve alevli titreşim hazır!")
                            .font(.caption)
                            .foregroundStyle(Color(hex: "8A97AD"))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)

                        Button {
                            onDismiss()
                        } label: {
                            Text("Harika!")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color(hex: "0B111C"))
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

                        Text("Çift yüzlü animasyonlu avatar, 4 çerçeve, 3 pozlu 10 çıkartma, kurdele davet kartları, salıncak arama sahnesi ve müzik kutusu zil sesi hazır!")
                            .font(.caption)
                            .foregroundStyle(Color(hex: "8A97AD"))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)

                        Button {
                            onDismiss()
                        } label: {
                            Text("Harika!")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color(hex: "0B111C"))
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

// MARK: - Distinct Call Backdrops & Call Stage Views (Animates while ringing, static when answered!)

struct SparkCallBackdrop: View {
    var character: SparkCharacterID
    var quiet: Bool

    var body: some View {
        switch character {
        case .mistik:
            MistikCallBackdrop(quiet: quiet)
        case .duman:
            TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 20.0, paused: quiet)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: "160E21"), Color(hex: "0E0A16"), Color(hex: "1C1118")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Circle()
                        .fill(DumanPalette.flame.opacity(quiet ? 0.14 : 0.24 + 0.06 * sin(t * 3.0)))
                        .frame(width: 340, height: 340)
                        .blur(radius: 65)
                        .offset(x: quiet ? -40 : CGFloat(sin(t * 0.7) * 60), y: -150)
                    Circle()
                        .fill(DumanPalette.violet.opacity(quiet ? 0.12 : 0.22))
                        .frame(width: 300, height: 300)
                        .blur(radius: 70)
                        .offset(x: quiet ? 50 : CGFloat(cos(t * 0.6) * 55), y: 170)
                }
            }
        case .pera:
            TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 20.0, paused: quiet)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: "1E0F24"), Color(hex: "0F0A18"), Color(hex: "141B29")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    Circle()
                        .fill(PeraPalette.pink.opacity(quiet ? 0.14 : 0.24 + 0.06 * sin(t * 2.4)))
                        .frame(width: 330, height: 330)
                        .blur(radius: 68)
                        .offset(x: quiet ? 45 : CGFloat(cos(t * 0.8) * 55), y: -130)
                    Circle()
                        .fill(PeraPalette.sky.opacity(quiet ? 0.10 : 0.20))
                        .frame(width: 280, height: 280)
                        .blur(radius: 65)
                        .offset(x: quiet ? -45 : CGFloat(sin(t * 0.7) * 50), y: 160)
                }
            }
        }
    }
}

struct SparkCallStageView: View {
    var character: SparkCharacterID
    var size: CGFloat
    var quiet: Bool
    var ringing: Bool
    var settled: Bool = false

    private var animate: Bool { !quiet && ringing && !settled }

    var body: some View {
        switch character {
        case .mistik:
            MistikCallStageView(size: size, quiet: quiet, ringing: ringing, settled: settled)
        case .duman:
            TimelineView(.animation(minimumInterval: animate ? 1.0 / 18.0 : 10, paused: !animate)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let idx = animate ? Int(t * 6.0) % 4 : 0
                let sway = animate ? sin(t * 3.0) * 3.5 : 0
                let bob = animate ? CGFloat(sin(t * 4.2) * 5.0) : 0

                ZStack {
                    // Expanding ember pulse rings while ringing
                    if animate {
                        ForEach(0..<3, id: \.self) { i in
                            let u = (t * 0.75 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                            Circle()
                                .stroke(i == 0 ? DumanPalette.amber : DumanPalette.violet, lineWidth: 2)
                                .frame(width: size * (0.85 + 0.55 * CGFloat(u)), height: size * (0.85 + 0.55 * CGFloat(u)))
                                .opacity((1.0 - u) * 0.55)
                        }
                    }

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [DumanPalette.flame.opacity(0.32), DumanPalette.stageBg, DumanPalette.deepBg],
                                center: .center,
                                startRadius: size * 0.1,
                                endRadius: size * 0.55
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

                    DumanFrameRing(style: .dumanEmber, size: size, animated: animate)
                }
                .frame(width: size * 1.15, height: size * 1.15)
            }
        case .pera:
            TimelineView(.animation(minimumInterval: animate ? 1.0 / 24.0 : 10, paused: !animate)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                // Pendulum swing while ringing; calm centered static when answered!
                let swingAngle = animate ? sin(t * 2.5) * 8.5 : 0
                let lift = animate ? CGFloat(abs(sin(t * 2.5)) * -5.0) : 0

                ZStack {
                    if animate {
                        ForEach(0..<3, id: \.self) { i in
                            let u = (t * 0.70 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                            Circle()
                                .stroke(i % 2 == 0 ? PeraPalette.pink : PeraPalette.sky, lineWidth: 2)
                                .frame(width: size * (0.85 + 0.55 * CGFloat(u)), height: size * (0.85 + 0.55 * CGFloat(u)))
                                .opacity((1.0 - u) * 0.55)
                        }
                    }

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [PeraPalette.pink.opacity(0.32), PeraPalette.stageBg, PeraPalette.deepBg],
                                center: .center,
                                startRadius: size * 0.1,
                                endRadius: size * 0.55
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
        }
    }
}

// MARK: - Distinct Nudge / Vibration Flood Overlays

struct SparkNudgeFloodOverlay: View {
    var character: SparkCharacterID
    var burst: NudgeBurstState
    var reduceMotionSetting: Bool

    @State private var startedAt = Date()

    var body: some View {
        switch character {
        case .mistik:
            MistikNudgeFloodOverlay(burst: burst, reduceMotionSetting: reduceMotionSetting)
        case .duman:
            dumanFlood
        case .pera:
            peraFlood
        }
    }

    private var dumanFlood: some View {
        TimelineView(.animation(minimumInterval: reduceMotionSetting ? 0.5 : 1.0 / 30.0)) { context in
            let elapsed = max(0, context.date.timeIntervalSince(startedAt))
            let fade = elapsed > 1.7 ? max(0, 1.0 - (elapsed - 1.7) / 0.55) : 1.0
            GeometryReader { geo in
                ZStack {
                    RadialGradient(
                        colors: [DumanPalette.flame.opacity(0.30 * fade), DumanPalette.violet.opacity(0.18 * fade), Color.clear],
                        center: .center,
                        startRadius: 10,
                        endRadius: max(geo.size.width, geo.size.height) * 0.65
                    )
                    .ignoresSafeArea()

                    if !reduceMotionSetting {
                        ForEach(0..<10, id: \.self) { i in
                            let u = min(1.0, elapsed / 2.0)
                            let xFrac = CGFloat((i * 37 + 13) % 86 + 7) / 100.0
                            let yStart = geo.size.height + 60
                            let yEnd = -80.0
                            let y = yStart + (yEnd - yStart) * CGFloat(min(1.0, max(0, u * 1.35 - Double(i % 4) * 0.12)))
                            Image(i % 2 == 0 ? "DumanAvatar_\(i % 8)" : "DumanPose_ates")
                                .resizable()
                                .scaledToFit()
                                .frame(width: i % 3 == 0 ? 78 : 58, height: i % 3 == 0 ? 78 : 58)
                                .rotationEffect(.degrees(sin(elapsed * 6 + Double(i)) * 18))
                                .position(x: geo.size.width * xFrac, y: y)
                                .opacity(fade * 0.92)
                        }
                    }

                    VStack(spacing: 10) {
                        Image("DumanFull_0")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 148, height: 148)
                            .shadow(color: DumanPalette.flame.opacity(0.65), radius: 18)
                            .scaleEffect(reduceMotionSetting ? 1.0 : (0.94 + 0.08 * sin(elapsed * 12)))
                        Text("\(burst.name) seni alevledi!")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(hex: "0B111C"))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                LinearGradient(colors: [DumanPalette.amber, DumanPalette.flame], startPoint: .leading, endPoint: .trailing)
                            )
                            .clipShape(Capsule())
                    }
                    .opacity(fade)
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { startedAt = Date() }
        .onChange(of: burst.trigger) { _, _ in startedAt = Date() }
    }

    private var peraFlood: some View {
        TimelineView(.animation(minimumInterval: reduceMotionSetting ? 0.5 : 1.0 / 30.0)) { context in
            let elapsed = max(0, context.date.timeIntervalSince(startedAt))
            let fade = elapsed > 1.7 ? max(0, 1.0 - (elapsed - 1.7) / 0.55) : 1.0
            let poses = ["PeraFull_handstand", "PeraFull_swing", "PeraFull_pencil"]
            GeometryReader { geo in
                ZStack {
                    RadialGradient(
                        colors: [PeraPalette.pink.opacity(0.30 * fade), PeraPalette.sky.opacity(0.18 * fade), Color.clear],
                        center: .center,
                        startRadius: 10,
                        endRadius: max(geo.size.width, geo.size.height) * 0.65
                    )
                    .ignoresSafeArea()

                    if !reduceMotionSetting {
                        ForEach(0..<10, id: \.self) { i in
                            let u = min(1.0, elapsed / 2.0)
                            let xFrac = CGFloat((i * 41 + 9) % 86 + 7) / 100.0
                            let y = -70 + (geo.size.height + 150) * CGFloat(min(1.0, max(0, u * 1.3 - Double(i % 4) * 0.11)))
                            Image(poses[i % poses.count])
                                .resizable()
                                .scaledToFit()
                                .frame(width: i % 3 == 0 ? 82 : 60, height: i % 3 == 0 ? 82 : 60)
                                .rotationEffect(.degrees(elapsed * (i % 2 == 0 ? 110 : -110)))
                                .position(x: geo.size.width * xFrac, y: y)
                                .opacity(fade * 0.92)
                        }
                    }

                    VStack(spacing: 10) {
                        Image("PeraFull_handstand")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 148, height: 148)
                            .shadow(color: PeraPalette.pink.opacity(0.65), radius: 18)
                            .rotationEffect(.degrees(reduceMotionSetting ? 0 : sin(elapsed * 8) * 10))
                        Text("\(burst.name) seni tersyüz etti!")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(hex: "0B111C"))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                LinearGradient(colors: [PeraPalette.pink, PeraPalette.amber], startPoint: .leading, endPoint: .trailing)
                            )
                            .clipShape(Capsule())
                    }
                    .opacity(fade)
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { startedAt = Date() }
        .onChange(of: burst.trigger) { _, _ in startedAt = Date() }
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
                Image(sticker.assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 128, height: 128)
                    .shadow(color: accent.opacity(0.35), radius: 10)
                Text(sticker.caption)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "E6EDF7"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(Color(hex: "131B29").opacity(0.92))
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
                SparkCharacterBadge(character: character, size: 74, animated: !model.settings.reduceMotion)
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
                        .foregroundStyle(Color(hex: "0B111C"))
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
        }
    }

    private var staticName: String {
        switch character {
        case .mistik: return "MistikAlanAvatar_static"
        case .duman: return "DumanAlanAvatar_static"
        case .pera: return "PeraAlanAvatar_static"
        }
    }

    private var rimColors: [Color] {
        switch character {
        case .mistik: return [MistikPalette.turquoise, MistikPalette.gold, MistikPalette.hotPink, MistikPalette.turquoise]
        case .duman: return [DumanPalette.flame, DumanPalette.lime, DumanPalette.violet, DumanPalette.flame]
        case .pera: return [PeraPalette.crimson, PeraPalette.roseGold, PeraPalette.sky, PeraPalette.crimson]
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


// MARK: - Spark Profile Cover & Magnificent Hero Avatar (Build 18)

/// Full-bleed character-specific profile cover banner with subtle character-themed ambient motion.
struct SparkProfileCoverView: View {
    var style: SparkProfileCoverStyle
    var height: CGFloat = 172
    var animated: Bool = true
    var fadeToColor: Color = Color(hex: "131B29")

    var body: some View {
        let accent = style.character.primaryColor
        let secondary = style.character.secondaryColor

        TimelineView(.animation(minimumInterval: animated ? 1.0 / 15.0 : 60, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            let drift = animated ? CGFloat(sin(t * 0.45) * 4.5) : 0
            let shimmer = animated ? (0.14 + 0.08 * sin(t * 1.4)) : 0.12

            GeometryReader { geo in
                ZStack {
                    Image(style.assetName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width + 14, height: height + 14)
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
                    .fill(Color(hex: "0B111C"))
                    .frame(width: size + 6, height: size + 6)
                    .shadow(color: Color.black.opacity(0.55), radius: 14, y: 6)

                // Core Spark character circular badge at grand hero size
                SparkCharacterBadge(
                    character: character,
                    size: size,
                    animated: animated,
                    interactive: false,
                    frameStyle: frameStyle
                )
                .scaleEffect(breathe)
                .offset(y: floatY)
                .shadow(color: primary.opacity(0.45), radius: 16, y: 4)
            }
            .frame(width: stageSize, height: stageSize)
        }
        .frame(width: stageSize, height: stageSize)
        .allowsHitTesting(false)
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
                ForEach(SparkProfileCoverStyle.allCases) { style in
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
                                        .background(Circle().fill(Color(hex: "0B111C")).padding(1))
                                        .padding(6)
                                } else if !owned {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Color(hex: "F5B544"))
                                        .padding(5)
                                        .background(Color(hex: "0B111C").opacity(0.82))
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
