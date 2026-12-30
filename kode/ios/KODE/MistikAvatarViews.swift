import SwiftUI
import KODECore

// MARK: - Mıstık Palette (Vivid Turquoise, Tangerine Orange, Hot Pink, Gold on KODE Gece)

enum MistikPalette {
    static let turquoise = Color(hex: "22D3EE")
    static let skyBlue   = Color(hex: "93D5E8")
    static let orange    = Color(hex: "FF6B35")
    static let hotPink   = Color(hex: "F472B6")
    static let gold      = Color(hex: "F5B544")
    static let cream     = Color(hex: "FFF4C2")
    static let mint      = Color(hex: "6EE7A8")
    static let deepBg    = Color(hex: "07080C")
    static let stageBg   = Color(hex: "132033")

    static func accent(for stickerID: String) -> Color {
        switch stickerID {
        case "selam", "bayildim": return turquoise
        case "naber", "yokartik": return orange
        case "kahve", "tamamdir": return gold
        case "oley", "geliyorum": return hotPink
        default: return mint
        }
    }
}

// MARK: - Mıstık Character Avatar (Small Profile Avatar: Crisp Motion + Static Option)

struct MistikCharacterAvatar: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false

    @State private var tapEmoteIndex: Int? = nil
    @State private var tapBurstTick: Int = 0

    // 0: selam (idle), 1: tamamdir (wink), 2: hahaha (happy blink/laugh), 3: oley (bounce), 4: bayildim (hearts)
    private static let frameNames = [
        "MistikAvatar_0",
        "MistikAvatar_1",
        "MistikAvatar_2",
        "MistikAvatar_3",
        "MistikAvatar_4",
    ]

    /// The source art is a full-body Sparkle Mıstık whose widest pixels sit near the
    /// corners of its square canvas. Drawn at ~0.94 of the circle those corners
    /// spill outside the circle, so the art is scaled down until its farthest
    /// opaque pixel (about 0.61 of the canvas width from the centre) stays
    /// inside the disc, with a little breathing room.
    static let artFit: CGFloat = 0.72

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 10, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let autoIndex: Int = {
                guard animated else { return 0 }
                // Expressive idle rhythm: mostly idle, periodic blink/wink & cheerful bounce
                let cycle = Int(t * 1.6) % 10
                switch cycle {
                case 0, 1, 2: return 0
                case 3: return 1
                case 4, 5: return 0
                case 6: return 2
                case 7: return 3
                case 8: return 4
                default: return 0
                }
            }()
            let frameIndex = tapEmoteIndex ?? autoIndex
            let bouncePhase = t * 4.2
            // Motion stays small and centred so the fitted character never leaves the circle.
            let bob = animated ? -abs(sin(bouncePhase)) * max(0.6, size * 0.02) : 0
            let squash = animated ? 0.025 * cos(bouncePhase * 2) : 0
            let tilt = animated ? sin(t * 2.6) * 2.5 : 0

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                MistikPalette.turquoise.opacity(0.34),
                                MistikPalette.stageBg,
                                MistikPalette.deepBg,
                            ],
                            center: .top,
                            startRadius: 1,
                            endRadius: size * 0.8
                        )
                    )
                if animated {
                    ForEach(0..<4, id: \.self) { index in
                        let col: Color = index == 0 ? MistikPalette.turquoise
                            : (index == 1 ? MistikPalette.orange : (index == 2 ? MistikPalette.hotPink : MistikPalette.cream))
                        Image(systemName: index.isMultiple(of: 2) ? "sparkle" : "star.fill")
                            .font(.system(size: max(4, size * 0.09), weight: .bold))
                            .foregroundStyle(col)
                            .offset(y: -size * 0.40)
                            .rotationEffect(.degrees(Double(index) * 90 + 45 + t * 42))
                            .opacity(0.9)
                    }
                }
                Image(animated ? Self.frameNames[frameIndex] : "MistikAvatar_static")
                    .resizable()
                    .scaledToFit()
                    .sakalLife(animated ? Self.frameNames[frameIndex] : "MistikAvatar_static")
                    .frame(width: size * Self.artFit, height: size * Self.artFit)
                    .scaleEffect(x: 1 + squash, y: 1 - squash, anchor: .center)
                    .rotationEffect(.degrees(tilt))
                    .offset(y: bob + size * 0.015)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        }
        .frame(width: size, height: size)
        .modifier(ConditionalTapModifier(enabled: interactive) {
            KODEHaptics.soft()
            tapBurstTick += 1
            let choices = [2, 3, 4, 1]
            tapEmoteIndex = choices[tapBurstTick % choices.count]
            let currentTick = tapBurstTick
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if tapBurstTick == currentTick { tapEmoteIndex = nil }
            }
        })
    }
}

private struct ConditionalTapModifier: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                .contentShape(Circle())
                .onTapGesture(perform: action)
        } else {
            content.allowsHitTesting(false)
        }
    }
}

/// Sparkle Mıstık profile badge: the character sits centred in a circle and a
/// dedicated circular frame wraps that circle evenly. Everything, frame and
/// sparkles included, stays inside the given size, so the badge occupies exactly
/// the same footprint as any other avatar of that size (feed bubbles, posts, lists).
struct MistikProfileBadge: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    var frameStyle: MistikFrameStyle = .prismatic

    var body: some View {
        let ringWidth = max(1.6, size * 0.062)
        let gap = max(0.8, size * 0.028)
        let inner = max(4, size - 2 * (ringWidth + gap))
        ZStack {
            MistikCharacterAvatar(size: inner, animated: animated, interactive: interactive)
            MistikOrbitFrame(size: size, ringWidth: ringWidth, animated: animated, frameStyle: frameStyle)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .allowsHitTesting(interactive)
    }
}

/// Even circular frame for the Mıstık badge: supports the selectable Sparkle Mıstık frame styles.
struct MistikOrbitFrame: View {
    var size: CGFloat
    var ringWidth: CGFloat
    var animated: Bool = true
    var frameStyle: MistikFrameStyle = .prismatic

    private var glowColors: [Color] {
        switch frameStyle {
        case .prismatic:
            return [MistikPalette.turquoise, MistikPalette.orange, MistikPalette.hotPink, MistikPalette.gold, MistikPalette.turquoise]
        case .aurora:
            return [Color(hex: "2DD4BF"), Color(hex: "6EE7A8"), Color(hex: "38BDF8"), Color(hex: "2DD4BF")]
        case .starlight:
            return [Color(hex: "F5B544"), Color(hex: "FDE68A"), Color(hex: "FB923C"), Color(hex: "F5B544")]
        case .neonRose:
            return [Color(hex: "F43F5E"), Color(hex: "F87171"), Color(hex: "C084FC"), Color(hex: "F43F5E")]
        case .nebula:
            return [Color(hex: "22D3EE"), Color(hex: "818CF8"), Color(hex: "E879F9"), Color(hex: "22D3EE")]
        case .solarFlare:
            return [Color(hex: "FDE047"), Color(hex: "FB923C"), Color(hex: "F43F5E"), Color(hex: "FDE047")]
        }
    }

    private var ringColors: [Color] {
        switch frameStyle {
        case .prismatic:
            return [MistikPalette.turquoise, MistikPalette.skyBlue, MistikPalette.orange, MistikPalette.hotPink, MistikPalette.gold, MistikPalette.turquoise]
        case .aurora:
            return [Color(hex: "2DD4BF"), Color(hex: "6EE7A8"), Color(hex: "14B8A6"), Color(hex: "38BDF8"), Color(hex: "6EE7A8"), Color(hex: "2DD4BF")]
        case .starlight:
            return [Color(hex: "F5B544"), Color(hex: "FEF3C7"), Color(hex: "F59E0B"), Color(hex: "FB923C"), Color(hex: "FDE68A"), Color(hex: "F5B544")]
        case .neonRose:
            return [Color(hex: "FB7185"), Color(hex: "F43F5E"), Color(hex: "E879F9"), Color(hex: "A855F7"), Color(hex: "F87171"), Color(hex: "FB7185")]
        case .nebula:
            return [Color(hex: "06B6D4"), Color(hex: "6366F1"), Color(hex: "D946EF"), Color(hex: "38BDF8"), Color(hex: "A78BFA"), Color(hex: "06B6D4")]
        case .solarFlare:
            return [Color(hex: "FEF08A"), Color(hex: "F59E0B"), Color(hex: "F97316"), Color(hex: "FB7185"), Color(hex: "FACC15"), Color(hex: "FEF08A")]
        }
    }

    private var orbitColors: [Color] {
        switch frameStyle {
        case .prismatic:
            return [MistikPalette.cream, MistikPalette.turquoise, MistikPalette.hotPink, MistikPalette.orange, MistikPalette.cream]
        case .aurora:
            return [Color(hex: "E6EDF7"), Color(hex: "6EE7A8"), Color(hex: "2DD4BF"), Color(hex: "38BDF8"), Color(hex: "E6EDF7")]
        case .starlight:
            return [Color(hex: "FFFBEB"), Color(hex: "FDE68A"), Color(hex: "F5B544"), Color(hex: "FBBF24"), Color(hex: "FFFBEB")]
        case .neonRose:
            return [Color(hex: "FCE7F3"), Color(hex: "F87171"), Color(hex: "E879F9"), Color(hex: "F43F5E"), Color(hex: "FCE7F3")]
        case .nebula:
            return [Color(hex: "CFFAFE"), Color(hex: "38BDF8"), Color(hex: "E879F9"), Color(hex: "818CF8"), Color(hex: "CFFAFE")]
        case .solarFlare:
            return [Color(hex: "FEF9C3"), Color(hex: "FDE047"), Color(hex: "FB923C"), Color(hex: "F43F5E"), Color(hex: "FEF9C3")]
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 10, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let speed: Double = frameStyle == .starlight ? 42 : (frameStyle == .neonRose ? 68 : 56)
            let angle = animated ? t * speed : 24
            let pulse = animated ? 0.5 + 0.5 * sin(t * 3.2) : 0.65
            let ringDiameter = size - ringWidth
            let sparkleSide = max(3.5, size * 0.13)
            let sparkleCount = frameStyle == .starlight ? (size >= 30 ? 6 : 4) : (size >= 30 ? 4 : 3)

            ZStack {
                Circle()
                    .stroke(
                        AngularGradient(
                            colors: glowColors,
                            center: .center,
                            angle: .degrees(angle)
                        ),
                        lineWidth: ringWidth * 1.6
                    )
                    .frame(width: ringDiameter, height: ringDiameter)
                    .blur(radius: max(1, size * 0.035))
                    .opacity(0.45 + 0.3 * pulse)

                Circle()
                    .stroke(
                        AngularGradient(
                            colors: ringColors,
                            center: .center,
                            angle: .degrees(angle)
                        ),
                        lineWidth: ringWidth
                    )
                    .frame(width: ringDiameter, height: ringDiameter)

                Circle()
                    .stroke(Color.white.opacity(frameStyle == .starlight ? 0.7 : 0.55), lineWidth: max(0.5, ringWidth * 0.22))
                    .frame(width: ringDiameter - ringWidth * 0.7, height: ringDiameter - ringWidth * 0.7)

                Circle()
                    .stroke(
                        AngularGradient(
                            colors: orbitColors,
                            center: .center,
                            angle: .degrees(-angle * 0.7)
                        ),
                        style: StrokeStyle(lineWidth: max(0.6, size * 0.014), lineCap: .round, dash: [max(1.5, size * 0.035), max(2, size * 0.05)])
                    )
                    .frame(width: max(2, size - 2 * ringWidth - max(1, size * 0.02)), height: max(2, size - 2 * ringWidth - max(1, size * 0.02)))
                    .opacity(0.9)

                ForEach(0..<sparkleCount, id: \.self) { index in
                    let orbit = Double(index) * (360.0 / Double(sparkleCount)) + (animated ? t * 34 : 30)
                    let twinkle = animated ? 0.75 + 0.25 * sin(t * 4.1 + Double(index) * 1.7) : 1
                    let col: Color = index % 3 == 0 ? MistikPalette.cream
                        : (index % 3 == 1 ? MistikPalette.gold : MistikPalette.hotPink)
                    Image(systemName: "sparkle")
                        .font(.system(size: sparkleSide, weight: .black))
                        .foregroundStyle(col)
                        .shadow(color: col.opacity(0.9), radius: max(1, size * 0.03))
                        .scaleEffect(twinkle)
                        // Keep the sparkle fully inside the badge footprint.
                        .offset(y: -(size / 2 - sparkleSide * 0.62))
                        .rotationEffect(.degrees(orbit))
                }
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

// MARK: - Rich, Eye-Catching Custom Mıstık Frame (Turquoise / Orange / Hot Pink / Gold)

struct MistikFrameRing: View {
    var size: CGFloat
    var animated: Bool = true

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 10, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let angle = animated ? t * 56 : 24
            let pulse = animated ? 0.5 + 0.5 * sin(t * 3.2) : 0.65
            let mainStroke = max(2.8, size * 0.088)

            ZStack {
                // Outer ambient glow halo
                Circle()
                    .stroke(
                        AngularGradient(
                            colors: [
                                MistikPalette.turquoise.opacity(0.55),
                                MistikPalette.orange.opacity(0.55),
                                MistikPalette.hotPink.opacity(0.55),
                                MistikPalette.gold.opacity(0.55),
                                MistikPalette.turquoise.opacity(0.55),
                            ],
                            center: .center,
                            angle: .degrees(angle)
                        ),
                        lineWidth: mainStroke + 2
                    )
                    .blur(radius: size >= 64 ? 5 : 2.5)
                    .opacity(0.65 + 0.25 * pulse)
                    .frame(width: size + 9, height: size + 9)

                // Primary vivid prismatic ring
                Circle()
                    .stroke(
                        AngularGradient(
                            colors: [
                                MistikPalette.turquoise,
                                MistikPalette.skyBlue,
                                MistikPalette.orange,
                                MistikPalette.hotPink,
                                MistikPalette.gold,
                                MistikPalette.turquoise,
                            ],
                            center: .center,
                            angle: .degrees(angle)
                        ),
                        lineWidth: mainStroke
                    )
                    .frame(width: size + 8, height: size + 8)

                // Counter-rotating dashed energy orbit
                Circle()
                    .stroke(
                        AngularGradient(
                            colors: [MistikPalette.cream, MistikPalette.turquoise, MistikPalette.hotPink, MistikPalette.orange, MistikPalette.cream],
                            center: .center,
                            angle: .degrees(-angle * 0.7)
                        ),
                        style: StrokeStyle(lineWidth: max(1.2, size * 0.028), lineCap: .round, dash: [4, 6])
                    )
                    .frame(width: size + 14, height: size + 14)

                // Decorative orbiting gems & stars (extra richness for collectible frame)
                if size >= 40 {
                    ForEach(0..<6, id: \.self) { index in
                        let orbitAngle = Double(index) * 60.0 + (animated ? t * 34 : 30)
                        let isStar = index.isMultiple(of: 2)
                        let col: Color = index % 3 == 0 ? MistikPalette.turquoise
                            : (index % 3 == 1 ? MistikPalette.orange : MistikPalette.hotPink)
                        Group {
                            if isStar {
                                Image(systemName: "sparkle")
                                    .font(.system(size: max(7, size * 0.145), weight: .bold))
                                    .foregroundStyle(col)
                                    .shadow(color: col.opacity(0.9), radius: 4)
                            } else {
                                Circle()
                                    .fill(MistikPalette.cream)
                                    .frame(width: max(3.5, size * 0.068), height: max(3.5, size * 0.068))
                                    .overlay(Circle().stroke(col, lineWidth: 1.2))
                            }
                        }
                        .offset(y: -(size * 0.5 + 7))
                        .rotationEffect(.degrees(orbitAngle))
                    }
                }
            }
            .frame(width: size + 18, height: size + 18)
        }
        .frame(width: size + 18, height: size + 18)
    }
}

// MARK: - Purchase Unlock Celebration Overlay (Sparkle Mıstık Reveal + Bursting Sparks)

struct MistikUnlockCelebrationOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var reduceMotionSetting: Bool
    var onDismiss: () -> Void

    @State private var popped = false
    @State private var burst = false
    @State private var poseFlip = false

    private var quiet: Bool { reduceMotion || reduceMotionSetting }

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [
                    MistikPalette.turquoise.opacity(0.28),
                    MistikPalette.hotPink.opacity(0.18),
                    MistikPalette.deepBg.opacity(0.92),
                ],
                center: .center,
                startRadius: 20,
                endRadius: 420
            )
            .ignoresSafeArea()
            .onTapGesture { onDismiss() }

            if !quiet {
                // Triple colorful shockwave rings
                ForEach(0..<3, id: \.self) { idx in
                    let col = idx == 0 ? MistikPalette.turquoise : (idx == 1 ? MistikPalette.orange : MistikPalette.hotPink)
                    Circle()
                        .stroke(col.opacity(burst ? 0 : 0.9), lineWidth: 4)
                        .frame(width: burst ? 330 + CGFloat(idx) * 48 : 48, height: burst ? 330 + CGFloat(idx) * 48 : 48)
                }

                // 28 bursting vivid sparks & stars
                ForEach(0..<28, id: \.self) { idx in
                    let angle = (Double(idx) / 28.0) * .pi * 2.0
                    let radius: CGFloat = burst ? (idx.isMultiple(of: 2) ? 178 : 130) : 14
                    let col: Color = idx % 4 == 0 ? MistikPalette.turquoise
                        : (idx % 4 == 1 ? MistikPalette.orange : (idx % 4 == 2 ? MistikPalette.hotPink : MistikPalette.gold))
                    Image(systemName: idx.isMultiple(of: 3) ? "star.fill" : "sparkle")
                        .font(.system(size: idx.isMultiple(of: 2) ? 18 : 12, weight: .bold))
                        .foregroundStyle(col)
                        .offset(x: cos(angle) * radius, y: sin(angle) * radius)
                        .scaleEffect(burst ? 1.2 : 0.2)
                        .opacity(burst ? 0.12 : 1)
                }
            }

            VStack(spacing: 18) {
                ZStack {
                    MistikFrameRing(size: 146, animated: !quiet)
                    Image(poseFlip ? "MistikPose_hazir" : "MistikPose_oley")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 142, height: 142)
                        .shadow(color: MistikPalette.turquoise.opacity(0.65), radius: 22)
                        .offset(y: quiet ? 0 : (poseFlip ? -6 : 2))
                }
                .scaleEffect(popped ? 1 : 0.22)

                VStack(spacing: 8) {
                    Text("\(SparkStoreCatalog.mistikCharacterName) açıldı!")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.white)
                        .shadow(color: MistikPalette.turquoise.opacity(0.65), radius: 10)
                    Text("Hareketli Sparkle Mıstık avatarı, seçilebilir çerçeveler, özel hareketli Alan avatarı, özel Alan davet kartı çerçeveleri, özel Lightning simgesi, 10 çıkartma, arama animasyonu, zil sesi ve ekranı basan Sparkle Lightning hazır! Çerçeve ve davet kartı çerçevesi tasarımlarını Profil > Sparkle Mıstık ayarlarından seçebilirsin.")
                        .font(.subheadline)
                        .foregroundStyle(Color(hex: "E6EDF7").opacity(0.92))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .opacity(popped ? 1 : 0)

                Button("Harika!") { onDismiss() }
                    .font(.headline.weight(.bold))
                    .foregroundStyle(MistikPalette.deepBg)
                    .padding(.horizontal, 34)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(
                            colors: [MistikPalette.turquoise, MistikPalette.gold],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(Capsule())
                    .shadow(color: MistikPalette.turquoise.opacity(0.5), radius: 12)
                    .buttonStyle(KODEPressButtonStyle())
                    .padding(.top, 4)
            }
            .padding(24)
        }
        .onAppear {
            if quiet {
                popped = true
                burst = true
                return
            }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.54)) {
                popped = true
            }
            withAnimation(.easeOut(duration: 1.25)) {
                burst = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.58)) {
                    poseFlip = true
                }
            }
        }
    }
}

// MARK: - Elaborate Call Screen Animation for Mıstık (Incoming & Active 1:1 Normal Calls)

struct MistikCallBackdrop: View {
    var quiet: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 24.0, paused: quiet)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                LinearGradient(
                    colors: [
                        MistikPalette.deepBg,
                        Color(hex: "0E2334"),
                        Color(hex: "1B1730"),
                        MistikPalette.deepBg,
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if !quiet {
                    // Sweeping vivid turquoise, orange & hot-pink aurora orbs
                    GeometryReader { geo in
                        let w = geo.size.width
                        let h = geo.size.height

                        Circle()
                            .fill(MistikPalette.turquoise.opacity(0.26))
                            .frame(width: 280, height: 280)
                            .blur(radius: 70)
                            .position(x: w * (0.28 + 0.18 * sin(t * 0.7)), y: h * (0.26 + 0.08 * cos(t * 0.6)))

                        Circle()
                            .fill(MistikPalette.orange.opacity(0.24))
                            .frame(width: 260, height: 260)
                            .blur(radius: 68)
                            .position(x: w * (0.74 + 0.16 * cos(t * 0.55)), y: h * (0.42 + 0.10 * sin(t * 0.65)))

                        Circle()
                            .fill(MistikPalette.hotPink.opacity(0.22))
                            .frame(width: 240, height: 240)
                            .blur(radius: 64)
                            .position(x: w * (0.50 + 0.22 * sin(t * 0.45)), y: h * (0.72 + 0.08 * cos(t * 0.5)))

                        // Floating sparkle constellation
                        ForEach(0..<16, id: \.self) { index in
                            let speed = 0.42 + Double(index % 5) * 0.13
                            let xNorm = 0.08 + 0.84 * (0.5 + 0.5 * sin(t * speed + Double(index) * 1.45))
                            let yNorm = 0.10 + 0.78 * (0.5 + 0.5 * cos(t * speed * 0.85 + Double(index) * 1.1))
                            let col: Color = index % 4 == 0 ? MistikPalette.turquoise
                                : (index % 4 == 1 ? MistikPalette.orange : (index % 4 == 2 ? MistikPalette.hotPink : MistikPalette.cream))
                            Image(systemName: index.isMultiple(of: 2) ? "sparkle" : "star.fill")
                                .font(.system(size: index.isMultiple(of: 3) ? 15 : 10, weight: .bold))
                                .foregroundStyle(col)
                                .opacity(0.32 + 0.55 * (0.5 + 0.5 * sin(t * 2.6 + Double(index))))
                                .position(x: w * xNorm, y: h * yNorm)
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct MistikCallStageView: View {
    var size: CGFloat = 190
    var quiet: Bool = false
    var ringing: Bool = true
    /// After the call is answered, freeze on a static pose and stop timelines.
    var settled: Bool = false

    @State private var tappedEmote: String? = nil
    @State private var tapTick = 0

    private static let ringingRoutine = [
        "MistikPose_selam",
        "MistikPose_oley",
        "MistikPose_geliyorum",
        "MistikPose_hazir",
        "MistikPose_bayildim",
        "MistikPose_tamamdir",
    ]
    private static let activeRoutine = [
        "MistikPose_kahve",
        "MistikPose_selam",
        "MistikPose_hahaha",
        "MistikPose_tamamdir",
        "MistikPose_hazir",
    ]

    var body: some View {
        Group {
            if settled {
                settledStage
                    .transition(.opacity)
            } else {
                animatedStage
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: settled)
    }

    private var settledStage: some View {
        ZStack {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                MistikPalette.turquoise.opacity(0.32),
                                MistikPalette.stageBg.opacity(0.95),
                                MistikPalette.deepBg,
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: size * 0.56
                        )
                    )
                    .frame(width: size * 0.86, height: size * 0.86)
                MistikFrameRing(size: size * 0.86, animated: false)
            }

            Ellipse()
                .fill(Color.black.opacity(0.35))
                .frame(width: size * 0.46, height: 14)
                .blur(radius: 4)
                .offset(y: size * 0.34)

            Image("MistikAvatar_static")
                .resizable()
                .scaledToFit()
                .sakalLife("MistikAvatar_static")
                .frame(width: size * 0.94, height: size * 0.94)
                .offset(y: -4)
                .shadow(color: MistikPalette.turquoise.opacity(0.55), radius: 18)
        }
        .frame(width: size * 1.45, height: size * 1.45)
        .allowsHitTesting(false)
    }

    private var animatedStage: some View {
        TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 30.0, paused: quiet)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let poses = ringing ? Self.ringingRoutine : Self.activeRoutine
            let beatRate = ringing ? 1.35 : 0.65
            let poseName = tappedEmote ?? poses[quiet ? 0 : Int(t * beatRate) % poses.count]

            // Lively Sparkle Mıstık bounce with real squash & stretch
            let hopFreq = ringing ? 5.6 : 3.0
            let hopSin = abs(sin(t * hopFreq))
            let hopY: CGFloat = quiet ? 0 : -CGFloat(hopSin) * (ringing ? 18 : 8)
            let squashX: CGFloat = quiet ? 1.0 : 1.0 + CGFloat(cos(t * hopFreq * 2)) * (ringing ? 0.065 : 0.03)
            let squashY: CGFloat = quiet ? 1.0 : 1.0 - CGFloat(cos(t * hopFreq * 2)) * (ringing ? 0.065 : 0.03)
            let tilt: Double = quiet ? 0 : sin(t * (ringing ? 3.8 : 2.0)) * (ringing ? 8.5 : 4.2)

            ZStack {
                // Expanding neon acoustic waves
                if !quiet {
                    ForEach(0..<4, id: \.self) { ring in
                        let expand = (t * (ringing ? 0.85 : 0.45) + Double(ring) * 0.25).truncatingRemainder(dividingBy: 1.0)
                        let col: Color = ring % 3 == 0 ? MistikPalette.turquoise
                            : (ring % 3 == 1 ? MistikPalette.orange : MistikPalette.hotPink)
                        Circle()
                            .stroke(col.opacity((1.0 - expand) * 0.72), lineWidth: 3)
                            .frame(
                                width: size * (0.76 + CGFloat(expand) * 0.74),
                                height: size * (0.76 + CGFloat(expand) * 0.74)
                            )
                    }
                }

                // Glowing Sparkle Mıstık stage disc + custom frame
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    MistikPalette.turquoise.opacity(0.32),
                                    MistikPalette.stageBg.opacity(0.95),
                                    MistikPalette.deepBg,
                                ],
                                center: .center,
                                startRadius: 8,
                                endRadius: size * 0.56
                            )
                        )
                        .frame(width: size * 0.86, height: size * 0.86)
                    MistikFrameRing(size: size * 0.86, animated: !quiet)
                }

                // Ground contact shadow that shrinks when Mıstık jumps
                Ellipse()
                    .fill(Color.black.opacity(0.35))
                    .frame(width: size * (0.46 - CGFloat(quiet ? 0 : hopSin) * 0.12), height: 14)
                    .blur(radius: 4)
                    .offset(y: size * 0.34)

                // Animated Sparkle Mıstık
                Image(poseName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.94, height: size * 0.94)
                    .scaleEffect(x: squashX, y: squashY, anchor: .bottom)
                    .rotationEffect(.degrees(tilt))
                    .offset(y: hopY - 4)
                    .shadow(color: MistikPalette.turquoise.opacity(0.55), radius: 18)
            }
            .frame(width: size * 1.45, height: size * 1.45)
        }
        .contentShape(Circle())
        .onTapGesture {
            KODEHaptics.soft()
            tapTick += 1
            let reactions = ["MistikPose_bayildim", "MistikPose_oley", "MistikPose_hahaha", "MistikPose_hazir"]
            tappedEmote = reactions[tapTick % reactions.count]
            let current = tapTick
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                if tapTick == current { tappedEmote = nil }
            }
        }
    }
}

// MARK: - Elaborate Full-Screen Sparkle Vibration / Nudge Flood (Mıstık Takes Over!)

struct MistikNudgeFloodOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let burst: NudgeBurstState
    var reduceMotionSetting: Bool

    @State private var launched = false
    @State private var fading = false

    private var quiet: Bool { reduceMotion || reduceMotionSetting }

    private struct FloodSlot: Identifiable {
        let id: Int
        let pose: String
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let rotation: Double
        let delay: Double
        let wobbleAmp: Double
    }

    private static let slots: [FloodSlot] = [
        // Hero center Sparkle Mıstık
        FloodSlot(id: 0,  pose: "MistikPose_oley",      x: 0.50, y: 0.43, size: 196, rotation: 0,   delay: 0.00, wobbleAmp: 8),
        // Bottom peekers
        FloodSlot(id: 1,  pose: "MistikPose_naber",     x: 0.17, y: 0.86, size: 132, rotation: -8,  delay: 0.04, wobbleAmp: 6),
        FloodSlot(id: 2,  pose: "MistikPose_naber",     x: 0.83, y: 0.86, size: 132, rotation: 8,   delay: 0.07, wobbleAmp: 6),
        FloodSlot(id: 3,  pose: "MistikPose_kahve",     x: 0.50, y: 0.87, size: 118, rotation: 0,   delay: 0.10, wobbleAmp: 5),
        // Upper corners & crown
        FloodSlot(id: 4,  pose: "MistikPose_hahaha",    x: 0.16, y: 0.18, size: 118, rotation: -14, delay: 0.06, wobbleAmp: 9),
        FloodSlot(id: 5,  pose: "MistikPose_selam",     x: 0.84, y: 0.19, size: 118, rotation: 13,  delay: 0.09, wobbleAmp: 9),
        FloodSlot(id: 6,  pose: "MistikPose_hazir",     x: 0.50, y: 0.14, size: 112, rotation: 3,   delay: 0.12, wobbleAmp: 7),
        // Mid-flank swarm
        FloodSlot(id: 7,  pose: "MistikPose_bayildim",  x: 0.13, y: 0.49, size: 112, rotation: -10, delay: 0.11, wobbleAmp: 8),
        FloodSlot(id: 8,  pose: "MistikPose_yokartik",  x: 0.87, y: 0.49, size: 114, rotation: 11,  delay: 0.14, wobbleAmp: 8),
        // Inner diagonal accents
        FloodSlot(id: 9,  pose: "MistikPose_geliyorum", x: 0.30, y: 0.69, size: 106, rotation: -7,  delay: 0.16, wobbleAmp: 10),
        FloodSlot(id: 10, pose: "MistikPose_tamamdir",  x: 0.71, y: 0.69, size: 106, rotation: 8,   delay: 0.18, wobbleAmp: 10),
        FloodSlot(id: 11, pose: "MistikPose_oley",      x: 0.27, y: 0.30, size: 96,  rotation: -13, delay: 0.20, wobbleAmp: 11),
        FloodSlot(id: 12, pose: "MistikPose_hahaha",    x: 0.74, y: 0.31, size: 96,  rotation: 14,  delay: 0.22, wobbleAmp: 11),
        FloodSlot(id: 13, pose: "MistikPose_bayildim",  x: 0.50, y: 0.28, size: 88,  rotation: -4,  delay: 0.15, wobbleAmp: 7),
    ]

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 30.0, paused: quiet)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    RadialGradient(
                        colors: [
                            MistikPalette.turquoise.opacity(0.32),
                            MistikPalette.hotPink.opacity(0.22),
                            MistikPalette.deepBg.opacity(0.84),
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: max(geo.size.width, geo.size.height) * 0.85
                    )
                    .ignoresSafeArea()
                    .opacity(fading ? 0 : 1)

                    if quiet {
                        VStack(spacing: 12) {
                            Image("MistikPose_oley")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 170, height: 170)
                            bannerPill
                        }
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.44)
                        .opacity(fading ? 0 : 1)
                    } else {
                        // Triple neon shockwaves
                        ForEach(0..<3, id: \.self) { idx in
                            let col = idx == 0 ? MistikPalette.turquoise : (idx == 1 ? MistikPalette.orange : MistikPalette.hotPink)
                            Circle()
                                .stroke(col.opacity(launched ? 0 : 0.9), lineWidth: 4)
                                .frame(width: launched ? 380 + CGFloat(idx) * 60 : 40, height: launched ? 380 + CGFloat(idx) * 60 : 40)
                                .position(x: geo.size.width / 2, y: geo.size.height * 0.44)
                                .animation(.easeOut(duration: 0.85).delay(Double(idx) * 0.08), value: launched)
                        }

                        // 24 bursting colorful confetti sparks
                        ForEach(0..<24, id: \.self) { idx in
                            let angle = Double(idx) / 24.0 * .pi * 2.0
                            let r: CGFloat = launched ? (idx.isMultiple(of: 2) ? 215 : 155) : 20
                            let col: Color = idx % 4 == 0 ? MistikPalette.turquoise
                                : (idx % 4 == 1 ? MistikPalette.orange : (idx % 4 == 2 ? MistikPalette.hotPink : MistikPalette.gold))
                            Image(systemName: idx.isMultiple(of: 3) ? "star.fill" : "sparkle")
                                .font(.system(size: idx.isMultiple(of: 2) ? 18 : 12, weight: .bold))
                                .foregroundStyle(col)
                                .position(
                                    x: geo.size.width / 2 + cos(angle) * r,
                                    y: geo.size.height * 0.44 + sin(angle) * r
                                )
                                .opacity(fading ? 0 : (launched ? 0.9 : 0))
                                .animation(.easeOut(duration: 0.75), value: launched)
                        }

                        // 14 animated Mıstıks flooding the entire screen!
                        ForEach(Self.slots) { slot in
                            let wobble = sin(t * 7.5 + Double(slot.id) * 0.9) * slot.wobbleAmp
                            let bounceY = -abs(sin(t * 6.2 + Double(slot.id) * 0.7)) * (slot.id == 0 ? 14 : 8)
                            Image(slot.pose)
                                .resizable()
                                .scaledToFit()
                                .frame(width: slot.size, height: slot.size)
                                .rotationEffect(.degrees(launched ? slot.rotation + wobble : slot.rotation * 2.4))
                                .scaleEffect(launched ? (fading ? 0.65 : 1.0) : 0.1)
                                .opacity(fading ? 0 : (launched ? 1 : 0))
                                .shadow(
                                    color: (slot.id.isMultiple(of: 2) ? MistikPalette.turquoise : MistikPalette.orange).opacity(0.6),
                                    radius: slot.id == 0 ? 24 : 10
                                )
                                .position(x: geo.size.width * slot.x, y: geo.size.height * slot.y + CGFloat(bounceY))
                                .animation(
                                    .spring(response: 0.34, dampingFraction: 0.52).delay(slot.delay),
                                    value: launched
                                )
                        }

                        bannerPill
                            .position(x: geo.size.width / 2, y: geo.size.height * 0.58)
                            .scaleEffect(launched ? 1 : 0.55)
                            .opacity(fading ? 0 : (launched ? 1 : 0))
                    }
                }
            }
            .onAppear { start() }
        }
        .allowsHitTesting(false)
    }

    private var bannerPill: some View {
        Text("\(burst.name) · Sparkle Mıstık Lightning!")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(MistikPalette.stageBg.opacity(0.95))
                    .overlay(
                        Capsule().stroke(
                            LinearGradient(
                                colors: [MistikPalette.turquoise, MistikPalette.orange, MistikPalette.hotPink],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: 1.6
                        )
                    )
            )
            .shadow(color: MistikPalette.turquoise.opacity(0.45), radius: 12)
    }

    private func start() {
        withAnimation(.easeOut(duration: 0.22)) {
            launched = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.75) {
            withAnimation(.easeIn(duration: 0.42)) {
                fading = true
            }
        }
    }
}

// MARK: - Exclusive Colorful Mıstık Sticker Bubble & Drawer Pack

struct MistikStickerBubble: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let sticker: MistikSticker
    var outgoing: Bool
    @State private var appeared = false
    @State private var wiggle = false

    private var quiet: Bool { reduceMotion || model.pausesAmbientMotion }
    private var accent: Color { MistikPalette.accent(for: sticker.id) }

    var body: some View {
        VStack(alignment: outgoing ? .trailing : .leading, spacing: 5) {
            Image(sticker.assetName)
                .resizable()
                .scaledToFit()
                .sakalLife(sticker.assetName)
                .frame(width: 146, height: 146)
                .shadow(color: accent.opacity(0.32), radius: 10, y: 4)
                .scaleEffect(appeared ? (wiggle ? 1.12 : 1.0) : 0.65)
                .rotationEffect(.degrees(wiggle ? (outgoing ? -6 : 6) : 0))
                .onTapGesture {
                    guard !quiet else { return }
                    KODEHaptics.soft()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) { wiggle = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { wiggle = false }
                    }
                }
            Text(sticker.caption)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(model.palette.elevated)
                        .overlay(Capsule().stroke(accent.opacity(0.85), lineWidth: 1.2))
                )
        }
        .padding(.vertical, 2)
        .onAppear {
            if quiet {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.56)) {
                    appeared = true
                }
            }
        }
        .accessibilityLabel("Sparkle Mıstık çıkartması: \(sticker.caption)")
    }
}

struct MistikStickerPackGrid: View {
    @EnvironmentObject var model: AppModel
    var onSelect: (MistikSticker) -> Void

    private var owned: Bool {
        KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: model.ownedSparkItems)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !owned {
                HStack(spacing: 10) {
                    Image("MistikAvatar_0")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 38, height: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sparkle Mıstık Özel Çıkartmaları")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(model.palette.text)
                        Text("Sadece Sparkle Mıstık sahipleri gönderebilir.")
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                    Spacer()
                    Button("Mağaza") {
                        model.showSpark = true
                    }
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        LinearGradient(
                            colors: [MistikPalette.turquoise, MistikPalette.orange],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .buttonStyle(KODEPressButtonStyle())
                }
                .padding(10)
                .background(model.palette.elevated)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
                ForEach(MistikSticker.all) { sticker in
                    let accent = MistikPalette.accent(for: sticker.id)
                    Button {
                        if owned {
                            onSelect(sticker)
                        } else {
                            model.toast = "Bu çıkartmalar Sparkle Mıstık paketiyle açılır"
                            model.showSpark = true
                        }
                    } label: {
                        VStack(spacing: 4) {
                            ZStack(alignment: .topTrailing) {
                                Image(sticker.assetName)
                                    .resizable()
                                    .scaledToFit()
                                    .sakalLife(sticker.assetName)
                                    .frame(width: 64, height: 64)
                                    .opacity(owned ? 1 : 0.45)
                                if !owned {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(MistikPalette.gold)
                                        .padding(4)
                                        .background(MistikPalette.deepBg.opacity(0.85))
                                        .clipShape(Circle())
                                }
                            }
                            Text(sticker.caption)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(owned ? model.palette.text : model.palette.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(owned ? accent.opacity(0.35) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
        }
    }
}

/// Custom vibration icon for a user who owns Sparkle Mıstık and is using it as the profile avatar.
/// Sized to the normal vibration glyph footprint so the button itself does not change size.
struct MistikVibrationIcon: View {
    var side: CGFloat = 30

    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    AngularGradient(
                        colors: [
                            MistikPalette.turquoise,
                            MistikPalette.orange,
                            MistikPalette.hotPink,
                            MistikPalette.gold,
                            MistikPalette.turquoise,
                        ],
                        center: .center
                    ),
                    lineWidth: max(1.4, side * 0.055)
                )
                .frame(width: side * 0.92, height: side * 0.92)

            Image("MistikAvatar_static")
                .resizable()
                .scaledToFit()
                .sakalLife("MistikAvatar_static")
                .frame(width: side * 0.78, height: side * 0.78)

            Image(systemName: "sparkle")
                .font(.system(size: side * 0.22, weight: .bold))
                .foregroundStyle(MistikPalette.gold)
                .offset(x: side * 0.36, y: -side * 0.34)

            Image(systemName: "sparkle")
                .font(.system(size: side * 0.16, weight: .bold))
                .foregroundStyle(MistikPalette.hotPink)
                .offset(x: -side * 0.38, y: side * 0.30)

            vibrationArc(color: MistikPalette.turquoise)
                .offset(x: -side * 0.46)
            vibrationArc(color: MistikPalette.orange)
                .scaleEffect(x: -1, y: 1)
                .offset(x: side * 0.46)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private func vibrationArc(color: Color) -> some View {
        Capsule()
            .stroke(color, lineWidth: max(1.2, side * 0.05))
            .frame(width: side * 0.16, height: side * 0.42)
            .mask(
                HStack(spacing: 0) {
                    Rectangle()
                    Color.clear
                }
            )
    }
}
