import SwiftUI
import KODECore

// MARK: - Rare Character Palettes (KODE Gece Harmonized)

enum KaptanPalette {
    static let paperGold = Color(hex: "F5B544")
    static let sunYellow = Color(hex: "FDE047")
    static let turquoise = Color(hex: "2DD4BF")
    static let tealVest = Color(hex: "1D6F78")
    static let emeraldBrow = Color(hex: "2DD4BF")
    static let pinkTongue = Color(hex: "F472B6")
    static let crimsonTie = Color(hex: "BE123C")
    static let cream = Color(hex: "FEF3C7")
    static let stageBg = Color(hex: "0E1F2A")
    static let deepBg = Color(hex: "07080C")

    static let gradientColors: [Color] = [paperGold, turquoise, emeraldBrow, pinkTongue]
}

enum YankiPalette {
    static let cobalt = Color(hex: "38BDF8")
    static let waterGlow = Color(hex: "22D3EE")
    static let deepInk = Color(hex: "0E2439")
    static let roseHair = Color(hex: "FB7185")
    static let pinkBrush = Color(hex: "F472B6")
    static let crimsonPetal = Color(hex: "F87171")
    static let catGold = Color(hex: "FDE68A")
    static let stageBg = Color(hex: "101B2E")
    static let deepBg = Color(hex: "07080C")

    static let gradientColors: [Color] = [cobalt, roseHair, crimsonPetal, catGold]
}

// MARK: - Kaptan Tuş Avatar, Profile Badge & 6 Elaborate Frames

struct KaptanCharacterAvatar: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    /// Kendi avatarımızsa kaydedilmiş piyano sahnesini gösterir.
    var showsSavedScene: Bool = false

    @State private var tapBounce = false

    private var tapModePiano: Bool {
        (interactive || showsSavedScene) && model.profile.kaptanPianoScene
    }

    private static let frameNames = (0..<8).map { "KaptanAvatar_\($0)" }

    var body: some View {
        let base = TimelineView(.animation(minimumInterval: animated ? 1.0 / 12.0 : 10, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let idx = animated ? Int((t * 8.0).truncatingRemainder(dividingBy: 8)) : 0
            let bob = animated ? sin(t * 2.6) * (size * 0.025) : 0
            let sway = animated ? sin(t * 1.9) * 3.0 : 0

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                KaptanPalette.tealVest.opacity(0.65),
                                KaptanPalette.stageBg,
                                KaptanPalette.deepBg
                            ],
                            center: .center,
                            startRadius: size * 0.04,
                            endRadius: size * 0.56
                        )
                    )

                if animated {
                    // Subtle golden piano glow & water shimmer
                    Circle()
                        .stroke(KaptanPalette.turquoise.opacity(0.28 + 0.14 * sin(t * 3.0)), lineWidth: max(1, size * 0.018))
                        .scaleEffect(0.84 + 0.05 * sin(t * 2.2))
                }

                Image(tapModePiano ? "KaptanFull_piano" : (animated ? Self.frameNames[max(0, min(7, idx))] : "KaptanAvatar_static"))
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.92, height: size * 0.92)
                    .offset(y: bob)
                    .rotationEffect(.degrees(sway))
                    .scaleEffect(tapBounce ? 1.12 : 1.0)
                    .animation(.spring(response: 0.28, dampingFraction: 0.52), value: tapBounce)
                    .animation(.spring(response: 0.35, dampingFraction: 0.72), value: tapModePiano)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        }
        .frame(width: size, height: size)

        if interactive {
            base
                .contentShape(Circle())
                .onTapGesture {
                    KODEHaptics.light()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                        model.setKaptanPianoScene(!model.profile.kaptanPianoScene)
                    }
                    tapBounce = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        tapBounce = false
                    }
                }
        } else {
            base
        }
    }
}

struct KaptanProfileBadge: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    var frameStyle: SparkFrameStyle = .kaptanPaperGold
    var showsSavedScene: Bool = false

    var body: some View {
        ZStack {
            KaptanCharacterAvatar(size: size, animated: animated, interactive: interactive, showsSavedScene: showsSavedScene)
            KaptanFrameRing(style: frameStyle, size: size, animated: animated)
        }
        .frame(width: size, height: size)
    }
}

struct KaptanFrameRing: View {
    var style: SparkFrameStyle
    var size: CGFloat
    var animated: Bool = true

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 10, paused: !animated)) { context in
            kaptanRingBody(t: animated ? context.date.timeIntervalSinceReferenceDate : 0)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func kaptanRingBody(t: Double) -> some View {
            let lineW = max(2.2, size * 0.068)
            ZStack {
                switch style {
                case .kaptanPaperGold:
                    // Origami golden ring + turquoise water arc + orbiting notes
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [KaptanPalette.paperGold, KaptanPalette.sunYellow, KaptanPalette.turquoise, KaptanPalette.paperGold],
                                center: .center,
                                angle: .degrees(t * 42)
                            ),
                            lineWidth: lineW
                        )
                    Circle()
                        .stroke(KaptanPalette.cream.opacity(0.35), style: StrokeStyle(lineWidth: max(1, lineW * 0.35), dash: [size * 0.14, size * 0.08]))
                        .padding(lineW * 0.55)
                        .rotationEffect(.degrees(-t * 28))
                    ForEach(0..<4, id: \.self) { i in
                        Image(systemName: i % 2 == 0 ? "music.note" : "sparkle")
                            .font(.system(size: max(6, size * 0.115), weight: .bold))
                            .foregroundStyle(i % 2 == 0 ? KaptanPalette.sunYellow : KaptanPalette.turquoise)
                            .offset(y: -(size * 0.49))
                            .rotationEffect(.degrees(Double(i) * 90 + t * 50))
                    }

                case .kaptanPianoKeys:
                    // Circular black-and-white piano key ring with golden rhythm pulse
                    Circle()
                        .stroke(Color.white.opacity(0.92), lineWidth: lineW * 1.15)
                    Circle()
                        .stroke(
                            Color(hex: "07080C"),
                            style: StrokeStyle(lineWidth: lineW * 0.85, dash: [max(3, size * 0.055), max(4, size * 0.075)])
                        )
                        .rotationEffect(.degrees(t * 18))
                    Circle()
                        .stroke(KaptanPalette.paperGold.opacity(0.75 + 0.25 * sin(t * 4.5)), lineWidth: max(1.2, lineW * 0.36))
                        .padding(-lineW * 0.32)
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(KaptanPalette.sunYellow)
                            .frame(width: max(3.5, size * 0.065), height: max(3.5, size * 0.065))
                            .shadow(color: KaptanPalette.paperGold, radius: 3)
                            .offset(y: -(size * 0.50))
                            .rotationEffect(.degrees(Double(i) * 120 + t * 65))
                    }

                case .kaptanFloatingHands:
                    // Emerald-gold double ring + counter-orbiting rhythmic sparks
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [KaptanPalette.emeraldBrow, KaptanPalette.paperGold, KaptanPalette.turquoise, KaptanPalette.emeraldBrow],
                                center: .center,
                                angle: .degrees(t * 54)
                            ),
                            lineWidth: lineW
                        )
                    Circle()
                        .stroke(KaptanPalette.sunYellow.opacity(0.55), style: StrokeStyle(lineWidth: max(1.2, lineW * 0.4), dash: [size * 0.1, size * 0.1]))
                        .padding(-lineW * 0.35)
                        .rotationEffect(.degrees(-t * 45))
                    ForEach(0..<4, id: \.self) { i in
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: max(5.5, size * 0.105), weight: .bold))
                            .foregroundStyle(KaptanPalette.cream)
                            .shadow(color: KaptanPalette.paperGold.opacity(0.8), radius: 2)
                            .offset(y: -(size * 0.50))
                            .rotationEffect(.degrees(Double(i) * 90 + t * (i % 2 == 0 ? 48 : -36)))
                    }

                case .kaptanTurquoiseTide:
                    // Splashing turquoise waves + coral foam sparkles
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [KaptanPalette.turquoise, Color(hex: "38BDF8"), KaptanPalette.tealVest, KaptanPalette.turquoise],
                                center: .center,
                                angle: .degrees(-t * 48)
                            ),
                            lineWidth: lineW * 1.08
                        )
                    Circle()
                        .stroke(KaptanPalette.pinkTongue.opacity(0.6), style: StrokeStyle(lineWidth: max(1.2, lineW * 0.38), dash: [size * 0.16, size * 0.12]))
                        .padding(lineW * 0.45)
                        .rotationEffect(.degrees(t * 36))
                    ForEach(0..<5, id: \.self) { i in
                        Circle()
                            .fill(i % 2 == 0 ? KaptanPalette.turquoise : Color.white.opacity(0.9))
                            .frame(width: max(3, size * 0.055), height: max(3, size * 0.055))
                            .offset(y: -(size * 0.49))
                            .rotationEffect(.degrees(Double(i) * 72 + t * 55))
                    }

                case .kaptanOrigamiCrown:
                    // Folded golden prism ring + emerald brow glow + top crown star
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [KaptanPalette.paperGold, KaptanPalette.cream, KaptanPalette.emeraldBrow, KaptanPalette.paperGold],
                                center: .center,
                                angle: .degrees(t * 32)
                            ),
                            lineWidth: lineW * 1.1
                        )
                    Circle()
                        .stroke(KaptanPalette.paperGold.opacity(0.5), lineWidth: max(1.2, lineW * 0.35))
                        .padding(-lineW * 0.35)
                    Image(systemName: "crown.fill")
                        .font(.system(size: max(6.5, size * 0.13), weight: .bold))
                        .foregroundStyle(KaptanPalette.sunYellow)
                        .shadow(color: KaptanPalette.paperGold, radius: 3)
                        .offset(y: -(size * 0.50))

                default:
                    // kaptanMaestro: Crimson tie + golden stage double ring + music notes
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [KaptanPalette.crimsonTie, KaptanPalette.paperGold, KaptanPalette.sunYellow, KaptanPalette.crimsonTie],
                                center: .center,
                                angle: .degrees(t * 58)
                            ),
                            lineWidth: lineW * 1.05
                        )
                    Circle()
                        .stroke(KaptanPalette.turquoise.opacity(0.65), style: StrokeStyle(lineWidth: max(1.2, lineW * 0.35), dash: [size * 0.09, size * 0.09]))
                        .padding(-lineW * 0.35)
                        .rotationEffect(.degrees(-t * 42))
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "music.quarternote.3")
                            .font(.system(size: max(6, size * 0.12), weight: .bold))
                            .foregroundStyle(KaptanPalette.sunYellow)
                            .offset(y: -(size * 0.50))
                            .rotationEffect(.degrees(Double(i) * 120 + t * 52))
                    }
                }
            }
            .frame(width: size, height: size)
            .shadow(color: KaptanPalette.paperGold.opacity(0.38), radius: max(3, size * 0.06))
    }
}

// MARK: - Mavi Yankı Avatar, Profile Badge & 6 Elaborate Frames

struct YankiCharacterAvatar: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false

    @State private var catEyesWide = false

    private static let frameNames = (0..<8).map { "YankiAvatar_\($0)" }

    var body: some View {
        let base = TimelineView(.animation(minimumInterval: animated ? 1.0 / 12.0 : 10, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let idx = animated ? Int((t * 7.0).truncatingRemainder(dividingBy: 8)) : 0
            let drift = animated ? sin(t * 1.8) * (size * 0.022) : 0

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                YankiPalette.deepInk,
                                YankiPalette.stageBg,
                                YankiPalette.deepBg
                            ],
                            center: .center,
                            startRadius: size * 0.05,
                            endRadius: size * 0.56
                        )
                    )

                if animated {
                    // Subtle moving water reflection sheen at bottom
                    Ellipse()
                        .stroke(YankiPalette.cobalt.opacity(0.32 + 0.18 * sin(t * 2.4)), lineWidth: max(1, size * 0.018))
                        .frame(width: size * (0.62 + 0.12 * sin(t * 2.0)), height: size * 0.18)
                        .offset(y: size * 0.34)
                }

                Image(animated ? Self.frameNames[max(0, min(7, idx))] : "YankiAvatar_static")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.92, height: size * 0.92)
                    .offset(y: drift)

                // On tap: black cat opens glowing golden eyes looking straight at the screen
                if catEyesWide {
                    HStack(spacing: size * 0.08) {
                        Ellipse()
                            .fill(YankiPalette.catGold)
                            .frame(width: size * 0.14, height: size * 0.18)
                            .overlay(Capsule().fill(Color.black).frame(width: size * 0.035, height: size * 0.13))
                        Ellipse()
                            .fill(YankiPalette.catGold)
                            .frame(width: size * 0.14, height: size * 0.18)
                            .overlay(Capsule().fill(Color.black).frame(width: size * 0.035, height: size * 0.13))
                    }
                    .shadow(color: YankiPalette.catGold.opacity(0.9), radius: 6)
                    .offset(x: size * 0.12, y: size * 0.20)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        }
        .frame(width: size, height: size)

        if interactive {
            base
                .contentShape(Circle())
                .onTapGesture {
                    KODEHaptics.soft()
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.6)) {
                        catEyesWide = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
                        withAnimation(.easeOut(duration: 0.3)) {
                            catEyesWide = false
                        }
                    }
                }
        } else {
            base
        }
    }
}

struct YankiProfileBadge: View {
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    var frameStyle: SparkFrameStyle = .yankiWaterMirror

    var body: some View {
        ZStack {
            YankiCharacterAvatar(size: size, animated: animated, interactive: interactive)
            YankiFrameRing(style: frameStyle, size: size, animated: animated)
        }
        .frame(width: size, height: size)
    }
}

struct YankiFrameRing: View {
    var style: SparkFrameStyle
    var size: CGFloat
    var animated: Bool = true

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 10, paused: !animated)) { context in
            yankiRingBody(t: animated ? context.date.timeIntervalSinceReferenceDate : 0)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func yankiRingBody(t: Double) -> some View {
            let lineW = max(2.2, size * 0.068)
            ZStack {
                switch style {
                case .yankiWaterMirror:
                    // Continuously rippling cobalt water mirror ring
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [YankiPalette.cobalt, YankiPalette.waterGlow, YankiPalette.roseHair, YankiPalette.cobalt],
                                center: .center,
                                angle: .degrees(t * 34)
                            ),
                            lineWidth: lineW
                        )
                    Circle()
                        .stroke(YankiPalette.waterGlow.opacity(0.45 + 0.25 * sin(t * 3.0)), lineWidth: max(1.1, lineW * 0.38))
                        .scaleEffect(1.0 + 0.04 * sin(t * 2.5))
                    ForEach(0..<4, id: \.self) { i in
                        Image(systemName: "drop.fill")
                            .font(.system(size: max(5.5, size * 0.105), weight: .bold))
                            .foregroundStyle(YankiPalette.waterGlow)
                            .offset(y: -(size * 0.50))
                            .rotationEffect(.degrees(Double(i) * 90 + t * 38))
                    }

                case .yankiBrushStroke:
                    // Textured pink & cobalt dry-brush dual arcs
                    Circle()
                        .stroke(
                            YankiPalette.cobalt,
                            style: StrokeStyle(lineWidth: lineW * 1.15, lineCap: .round, dash: [size * 0.38, size * 0.12])
                        )
                        .rotationEffect(.degrees(t * 26))
                    Circle()
                        .stroke(
                            YankiPalette.roseHair,
                            style: StrokeStyle(lineWidth: lineW * 0.85, lineCap: .round, dash: [size * 0.28, size * 0.22])
                        )
                        .padding(-lineW * 0.22)
                        .rotationEffect(.degrees(-t * 32 + 45))

                case .yankiBlackCat:
                    // Midnight velvet ring with glowing golden cat eyes at the crest
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Color(hex: "090D16"), YankiPalette.deepInk, YankiPalette.cobalt, Color(hex: "090D16")],
                                center: .center,
                                angle: .degrees(t * 28)
                            ),
                            lineWidth: lineW * 1.18
                        )
                    Circle()
                        .stroke(YankiPalette.catGold.opacity(0.65), lineWidth: max(1, lineW * 0.3))
                        .padding(-lineW * 0.32)
                    HStack(spacing: max(2.5, size * 0.055)) {
                        Ellipse().fill(YankiPalette.catGold).frame(width: max(4, size * 0.08), height: max(5, size * 0.10))
                        Ellipse().fill(YankiPalette.catGold).frame(width: max(4, size * 0.08), height: max(5, size * 0.10))
                    }
                    .shadow(color: YankiPalette.catGold, radius: 4)
                    .offset(y: -(size * 0.49))

                case .yankiCrimsonPetals:
                    // Drifting crimson flower petals + rose ink halo
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [YankiPalette.crimsonPetal, YankiPalette.roseHair, YankiPalette.cobalt, YankiPalette.crimsonPetal],
                                center: .center,
                                angle: .degrees(-t * 36)
                            ),
                            lineWidth: lineW
                        )
                    ForEach(0..<6, id: \.self) { i in
                        Capsule()
                            .fill(i % 2 == 0 ? YankiPalette.crimsonPetal : YankiPalette.roseHair)
                            .frame(width: max(5, size * 0.10), height: max(2.8, size * 0.05))
                            .rotationEffect(.degrees(30))
                            .offset(y: -(size * 0.50))
                            .rotationEffect(.degrees(Double(i) * 60 + t * 40))
                    }

                case .yankiSpiralTide:
                    // Spiral pendant double counter-rotating cobalt-silver halo
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Color.white.opacity(0.85), YankiPalette.cobalt, YankiPalette.deepInk, Color.white.opacity(0.85)],
                                center: .center,
                                angle: .degrees(t * 50)
                            ),
                            lineWidth: lineW
                        )
                    Circle()
                        .stroke(YankiPalette.pinkBrush.opacity(0.75), style: StrokeStyle(lineWidth: max(1.2, lineW * 0.36), dash: [size * 0.12, size * 0.08]))
                        .padding(-lineW * 0.34)
                        .rotationEffect(.degrees(-t * 50))

                default:
                    // yankiMidnightInk: Deep ink + rose bleed + water pearls
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [YankiPalette.deepInk, YankiPalette.cobalt, YankiPalette.pinkBrush, YankiPalette.deepInk],
                                center: .center,
                                angle: .degrees(t * 42)
                            ),
                            lineWidth: lineW * 1.12
                        )
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(i % 2 == 0 ? YankiPalette.waterGlow : YankiPalette.roseHair)
                            .frame(width: max(3.5, size * 0.06), height: max(3.5, size * 0.06))
                            .shadow(color: YankiPalette.cobalt, radius: 3)
                            .offset(y: -(size * 0.49))
                            .rotationEffect(.degrees(Double(i) * 90 + t * 44))
                    }
                }
            }
            .frame(width: size, height: size)
            .shadow(color: YankiPalette.cobalt.opacity(0.36), radius: max(3, size * 0.06))
    }
}

// MARK: - Interactive Rare Hero Profile Scenes (Tap-to-Transform)

struct RareHeroProfileScene: View {
    @EnvironmentObject var model: AppModel
    var character: SparkCharacterID
    var frameStyle: SparkFrameStyle
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = true
    /// Kendi profilimizse kaydedilmiş piyano sahnesini gösterir (başkalarının profilinde kayık kalır).
    var showsSavedScene: Bool = false

    @State private var yankiCatAwake = false
    @State private var tapPulse = false

    private var kaptanAtPiano: Bool {
        (interactive || showsSavedScene) && model.profile.kaptanPianoScene
    }

    var body: some View {
        let scene = TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 10, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            ZStack {
                if character == .kaptan {
                    kaptanHeroBody(t: t)
                } else {
                    yankiHeroBody(t: t)
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                if character == .kaptan {
                    KaptanFrameRing(style: frameStyle, size: size, animated: animated)
                } else {
                    YankiFrameRing(style: frameStyle, size: size, animated: animated)
                }
            }
            .overlay(alignment: .bottom) {
                if interactive {
                    Text(character == .kaptan ? (kaptanAtPiano ? "Piyano · Dokun" : "Kayık · Dokun") : (yankiCatAwake ? "Kedi Bakıyor" : "Dokun"))
                        .font(.system(size: max(9, size * 0.085), weight: .bold))
                        .foregroundStyle(Color(hex: "07080C"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(
                                LinearGradient(
                                    colors: character == .kaptan
                                        ? [KaptanPalette.sunYellow, KaptanPalette.paperGold]
                                        : [YankiPalette.waterGlow, YankiPalette.roseHair],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        )
                        .shadow(color: .black.opacity(0.45), radius: 4, y: 2)
                        .offset(y: size * 0.08)
                }
            }
            .scaleEffect(tapPulse ? 1.05 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.58), value: tapPulse)
        }
        .frame(width: size, height: size)

        if interactive {
            scene
                .contentShape(Circle())
                .onTapGesture {
                    KODEHaptics.light()
                    tapPulse = true
                    if character == .kaptan {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) {
                            model.setKaptanPianoScene(!model.profile.kaptanPianoScene)
                        }
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.62)) {
                            yankiCatAwake = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            withAnimation(.easeOut(duration: 0.35)) {
                                yankiCatAwake = false
                            }
                        }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        tapPulse = false
                    }
                }
        } else {
            scene
        }
    }

    @ViewBuilder
    private func kaptanHeroBody(t: Double) -> some View {
        ZStack {
            RadialGradient(
                colors: [
                    (kaptanAtPiano ? KaptanPalette.crimsonTie : KaptanPalette.tealVest).opacity(0.75),
                    KaptanPalette.stageBg,
                    KaptanPalette.deepBg
                ],
                center: .center,
                startRadius: size * 0.06,
                endRadius: size * 0.58
            )

            // Live turquoise water ripples when in boat, golden sound waves when at piano
            if !kaptanAtPiano {
                ForEach(0..<2, id: \.self) { i in
                    let rippleW = size * (0.72 + CGFloat(i) * 0.14 + CGFloat(sin(t * 2.4 + Double(i))) * 0.05)
                    Ellipse()
                        .stroke(KaptanPalette.turquoise.opacity(0.45 - Double(i) * 0.14), lineWidth: 1.8)
                        .frame(width: rippleW, height: size * 0.22)
                        .offset(y: size * 0.32)
                }
            } else {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.11, weight: .bold))
                        .foregroundStyle(KaptanPalette.sunYellow.opacity(0.85))
                        .offset(
                            x: CGFloat(sin(t * 2.5 + Double(i) * 2.1)) * size * 0.32,
                            y: -size * 0.26 - CGFloat((t * 16 + Double(i) * 14).truncatingRemainder(dividingBy: 26))
                        )
                }
            }

            Image(kaptanAtPiano ? "KaptanFull_piano" : "KaptanFull_boat")
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.90, height: size * 0.90)
                .offset(y: animated ? CGFloat(sin(t * 2.4) * Double(size * 0.025)) : 0)
                .rotationEffect(.degrees(animated ? sin(t * 1.8) * (kaptanAtPiano ? 2.2 : 3.4) : 0))
                .transition(.asymmetric(insertion: .scale(scale: 0.84).combined(with: .opacity), removal: .scale(scale: 1.1).combined(with: .opacity)))
        }
    }

    @ViewBuilder
    private func yankiHeroBody(t: Double) -> some View {
        ZStack {
            RadialGradient(
                colors: [YankiPalette.deepInk, YankiPalette.stageBg, YankiPalette.deepBg],
                center: .center,
                startRadius: size * 0.05,
                endRadius: size * 0.58
            )

            // Continuously moving water reflection ripples
            ForEach(0..<3, id: \.self) { i in
                let phase = (t * 0.55 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let rippleW = size * (0.28 + CGFloat(phase) * 0.62)
                let rippleH = size * (0.08 + CGFloat(phase) * 0.16)
                Ellipse()
                    .stroke(YankiPalette.waterGlow.opacity((1.0 - phase) * 0.55), lineWidth: 1.6)
                    .frame(width: rippleW, height: rippleH)
                    .offset(y: size * 0.33)
            }

            Image("YankiFull_water")
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.94, height: size * 0.94)
                .offset(y: animated ? CGFloat(sin(t * 1.6) * Double(size * 0.02)) : 0)

            // Black cat opens wide golden eyes on tap
            if yankiCatAwake {
                ZStack {
                    Image("YankiPart_cat")
                        .resizable()
                        .scaledToFit()
                        .frame(width: size * 0.42, height: size * 0.42)
                    HStack(spacing: size * 0.05) {
                        Ellipse()
                            .fill(YankiPalette.catGold)
                            .frame(width: size * 0.08, height: size * 0.105)
                            .overlay(Capsule().fill(Color.black).frame(width: size * 0.022, height: size * 0.075))
                        Ellipse()
                            .fill(YankiPalette.catGold)
                            .frame(width: size * 0.08, height: size * 0.105)
                            .overlay(Capsule().fill(Color.black).frame(width: size * 0.022, height: size * 0.075))
                    }
                    .shadow(color: YankiPalette.catGold, radius: 6)
                    .offset(y: -size * 0.04)
                }
                .offset(x: size * 0.18, y: size * 0.16)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
    }
}

// MARK: - Rare Multi-Stage Theatrical Vibration Overlays

struct KaptanNudgeShowOverlay: View {
    var burst: NudgeBurstState
    var reduceMotionSetting: Bool

    @State private var startedAt = Date()
    @State private var fading = false

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotionSetting ? 0.5 : 1.0 / 30.0)) { context in
            kaptanShowBody(t: max(0, context.date.timeIntervalSince(startedAt)))
        }
        .allowsHitTesting(false)
        .onAppear {
            startedAt = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.45) {
                withAnimation(.easeOut(duration: 0.38)) {
                    fading = true
                }
            }
        }
    }

    private func kaptanShowBody(t: Double) -> some View {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                // Stage timings (seconds):
                // 0.00 - 0.85: Independent hands emerge from both sides & slam screen -> golden piano waves
                // 0.70 - 1.95: Paper boat arrives splashing water, hands orbit around him, paper hat lifts off
                // 1.85 - 2.75: Finale — long pink tongue sweeps across screen collecting everything
                let slapProgress = min(1.0, max(0.0, t / 0.42))
                let slapImpact = t >= 0.36 ? min(1.0, (t - 0.36) / 0.55) : 0.0
                let boatProgress = min(1.0, max(0.0, (t - 0.72) / 0.45))
                let orbitPhase = max(0.0, t - 0.92)
                let hatLift = t >= 1.15 ? min(1.0, (t - 1.15) / 0.55) : 0.0
                let tongueProgress = min(1.0, max(0.0, (t - 1.88) / 0.68))

                ZStack {
                    // Stage backdrop glow
                    RadialGradient(
                        colors: [
                            KaptanPalette.paperGold.opacity(fading ? 0 : 0.32),
                            KaptanPalette.turquoise.opacity(fading ? 0 : 0.24),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: max(w, h) * 0.72
                    )
                    .ignoresSafeArea()

                    // STAGE 1: Golden piano-key shockwaves on hand slam
                    if slapImpact > 0 && tongueProgress < 0.85 {
                        ForEach(0..<3, id: \.self) { ring in
                            let rp = max(0.0, min(1.0, slapImpact - Double(ring) * 0.14))
                            Circle()
                                .stroke(
                                    ring % 2 == 0 ? KaptanPalette.sunYellow : KaptanPalette.paperGold,
                                    style: StrokeStyle(lineWidth: 6 * (1 - rp), dash: [14, 8])
                                )
                                .frame(width: 80 + rp * w * 1.1, height: 80 + rp * w * 1.1)
                                .opacity((1 - rp) * 0.85)
                                .position(x: w * 0.5, y: h * 0.46)
                        }

                        // Piano key flash strip across center
                        HStack(spacing: 3) {
                            ForEach(0..<12, id: \.self) { k in
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(k % 2 == 0 ? KaptanPalette.cream.opacity(0.85) : KaptanPalette.paperGold.opacity(0.9))
                                    .frame(width: max(12, w / 16), height: 42 + CGFloat(sin(t * 14 + Double(k))) * 14)
                            }
                        }
                        .opacity(max(0, 1.0 - max(0, (t - 1.1) * 1.4)))
                        .position(x: w * 0.5, y: h * 0.46)
                    }

                    // STAGE 2: Paper boat splashes in + hat lifts off
                    if boatProgress > 0 {
                        let sweepPullX = tongueProgress > 0.1 ? CGFloat((tongueProgress - 0.1) * Double(w * 1.15)) : 0
                        let boatY = h * (1.08 - 0.60 * CGFloat(boatProgress))

                        // Splashing turquoise water rings
                        ForEach(0..<3, id: \.self) { r in
                            Ellipse()
                                .stroke(KaptanPalette.turquoise.opacity(0.75 - Double(r) * 0.2), lineWidth: 3.5)
                                .frame(width: 170 + CGFloat(r) * 58 + CGFloat(sin(t * 6)) * 12, height: 46 + CGFloat(r) * 14)
                                .position(x: w * 0.5 + sweepPullX, y: boatY + 76)
                        }

                        Image("KaptanFull_boat")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 224, height: 224)
                            .rotationEffect(.degrees(sin(t * 5.2) * 6.0))
                            .position(x: w * 0.5 + sweepPullX, y: boatY)
                            .shadow(color: KaptanPalette.paperGold.opacity(0.6), radius: 18)

                        // Golden paper hat lifts off and spins above him
                        if hatLift > 0 {
                            Image("KaptanPart_hat")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 112, height: 84)
                                .rotationEffect(.degrees(hatLift * 380))
                                .position(
                                    x: w * 0.5 + CGFloat(sin(t * 4.5) * 18) + sweepPullX,
                                    y: boatY - 92 - CGFloat(hatLift * 62)
                                )
                                .shadow(color: KaptanPalette.sunYellow.opacity(0.7), radius: 10)
                        }
                    }

                    // STAGE 1 & 2: Independent floating hands — slam from edges, then orbit around Kaptan!
                    let handSweepX = tongueProgress > 0.15 ? CGFloat((tongueProgress - 0.15) * Double(w * 1.25)) : 0
                    let leftX: CGFloat = orbitPhase > 0
                        ? w * 0.5 + CGFloat(cos(orbitPhase * 4.4 + .pi)) * 136 + handSweepX
                        : (-60 + CGFloat(slapProgress) * (w * 0.36 + 60))
                    let leftY: CGFloat = orbitPhase > 0
                        ? h * 0.48 + CGFloat(sin(orbitPhase * 4.4 + .pi)) * 116
                        : h * 0.46 + CGFloat(sin(slapProgress * .pi) * -24)

                    let rightX: CGFloat = orbitPhase > 0
                        ? w * 0.5 + CGFloat(cos(orbitPhase * 4.4)) * 136 + handSweepX
                        : (w + 60 - CGFloat(slapProgress) * (w * 0.36 + 60))
                    let rightY: CGFloat = orbitPhase > 0
                        ? h * 0.48 + CGFloat(sin(orbitPhase * 4.4)) * 116
                        : h * 0.46 + CGFloat(sin(slapProgress * .pi) * -24)

                    Image("KaptanPart_handL")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .rotationEffect(.degrees(orbitPhase > 0 ? orbitPhase * 180 : -15 + slapProgress * 30))
                        .scaleEffect(t >= 0.34 && t <= 0.52 ? 1.24 : 1.0)
                        .position(x: leftX, y: leftY)
                        .shadow(color: KaptanPalette.paperGold.opacity(0.7), radius: 10)

                    Image("KaptanPart_handR")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .rotationEffect(.degrees(orbitPhase > 0 ? -orbitPhase * 180 : 15 - slapProgress * 30))
                        .scaleEffect(t >= 0.34 && t <= 0.52 ? 1.24 : 1.0)
                        .position(x: rightX, y: rightY)
                        .shadow(color: KaptanPalette.paperGold.opacity(0.7), radius: 10)

                    // STAGE 3 FINALE: Long pink tongue sweeps across screen collecting everything!
                    if tongueProgress > 0 {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [KaptanPalette.pinkTongue, Color(hex: "FB7185"), KaptanPalette.pinkTongue.opacity(0.85)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .overlay(
                                Capsule().stroke(Color(hex: "9D174D").opacity(0.55), lineWidth: 3)
                            )
                            .frame(width: w * 1.35, height: 68)
                            .rotationEffect(.degrees(-10 + tongueProgress * 18))
                            .position(
                                x: -w * 0.6 + CGFloat(tongueProgress) * (w * 2.3),
                                y: h * 0.52 + CGFloat(sin(tongueProgress * .pi) * -32)
                            )
                            .shadow(color: KaptanPalette.pinkTongue.opacity(0.75), radius: 16)
                    }

                    // Top Rare Banner
                    VStack {
                        HStack(spacing: 8) {
                            Image(systemName: "pianokeys")
                                .foregroundStyle(KaptanPalette.sunYellow)
                            Text("NADİR · Kaptan Tuş · (burst.senderName) titretti!")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color(hex: "E6EDF7"))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(Color(hex: "07080C").opacity(0.92))
                                .overlay(
                                    Capsule().stroke(
                                        LinearGradient(colors: [KaptanPalette.paperGold, KaptanPalette.turquoise], startPoint: .leading, endPoint: .trailing),
                                        lineWidth: 1.6
                                    )
                                )
                        )
                        .shadow(color: KaptanPalette.paperGold.opacity(0.45), radius: 12)
                        .padding(.top, 56)
                        Spacer()
                    }
                    .opacity(fading ? 0 : 1)
                }
                .opacity(fading ? 0 : 1)
            }
    }
}

struct YankiNudgeShowOverlay: View {
    var burst: NudgeBurstState
    var reduceMotionSetting: Bool

    @State private var startedAt = Date()
    @State private var fading = false

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotionSetting ? 0.5 : 1.0 / 30.0)) { context in
            yankiShowBody(t: max(0, context.date.timeIntervalSince(startedAt)))
        }
        .allowsHitTesting(false)
        .onAppear {
            startedAt = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.50) {
                withAnimation(.easeOut(duration: 0.38)) {
                    fading = true
                }
            }
        }
    }

    private func yankiShowBody(t: Double) -> some View {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                // Stage timings (seconds):
                // 0.00 - 0.85: Pink & blue brush strokes spread across screen
                // 0.55 - 1.55: Black cat walks in from right edge & touches water -> expanding ripples
                // 1.15 - 2.15: Character's reflection rises from water & blue face paint ripples
                // 1.75 - 2.75: Finale — red flower petals cover the screen
                let brushProgress = min(1.0, max(0.0, t / 0.62))
                let catWalk = min(1.0, max(0.0, (t - 0.52) / 0.65))
                let rippleT = max(0.0, t - 1.02)
                let riseProgress = min(1.0, max(0.0, (t - 1.15) / 0.65))
                let petalProgress = min(1.0, max(0.0, (t - 1.72) / 0.95))

                ZStack {
                    // STAGE 1: Pink & blue painterly brush strokes spreading across screen
                    ForEach(0..<6, id: \.self) { i in
                        let isBlue = i % 2 == 0
                        let delay = Double(i) * 0.06
                        let p = min(1.0, max(0.0, (brushProgress - delay) / (1.0 - delay)))
                        let brushColors: [Color] = isBlue
                            ? [YankiPalette.cobalt.opacity(0.45), YankiPalette.waterGlow.opacity(0.2)]
                            : [YankiPalette.roseHair.opacity(0.42), YankiPalette.pinkBrush.opacity(0.18)]
                        let brushW = w * 1.15 * CGFloat(p)
                        let brushH = 46 + CGFloat(i % 3) * 18
                        let brushX = isBlue ? (w * 0.5 * CGFloat(p)) : (w - w * 0.5 * CGFloat(p))
                        let brushY = h * (0.18 + CGFloat(i) * 0.13)
                        RoundedRectangle(cornerRadius: 24)
                            .fill(
                                LinearGradient(
                                    colors: brushColors,
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: brushW, height: brushH)
                            .rotationEffect(.degrees(isBlue ? -14 : 11))
                            .position(x: brushX, y: brushY)
                            .blur(radius: 3)
                    }

                    // STAGE 2: Expanding concentric water ripples when cat touches water
                    if rippleT > 0 {
                        ForEach(0..<4, id: \.self) { r in
                            let rp = (rippleT * 0.85 - Double(r) * 0.18)
                            if rp > 0 && rp < 1.3 {
                                Ellipse()
                                    .stroke(YankiPalette.waterGlow.opacity(max(0, 1.0 - rp / 1.3) * 0.85), lineWidth: 3.2)
                                    .frame(width: 90 + CGFloat(rp) * w * 0.92, height: 28 + CGFloat(rp) * 130)
                                    .position(x: w * 0.5, y: h * 0.67)
                            }
                        }
                    }

                    // STAGE 3: Character reflection rises from water & blue paint ripples
                    if riseProgress > 0 {
                        ZStack {
                            Image("YankiPart_face")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 215, height: 215)
                                .shadow(color: YankiPalette.cobalt.opacity(0.75), radius: 18)

                            // Blue paint ripple shimmer over face
                            ForEach(0..<3, id: \.self) { k in
                                Capsule()
                                    .fill(YankiPalette.cobalt.opacity(0.32))
                                    .frame(width: 96 + CGFloat(k) * 18, height: 10)
                                    .offset(
                                        x: CGFloat(sin(t * 6.5 + Double(k) * 1.4)) * 16,
                                        y: CGFloat(-22 + k * 18)
                                    )
                                    .blur(radius: 2)
                            }
                        }
                        .scaleEffect(0.78 + CGFloat(riseProgress) * 0.28)
                        .opacity(riseProgress)
                        .position(
                            x: w * 0.5,
                            y: h * (0.68 - 0.24 * CGFloat(riseProgress))
                        )
                    }

                    // STAGE 2: Black cat walks in from right edge & touches water
                    if catWalk > 0 {
                        Image("YankiPart_cat")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 126, height: 126)
                            .rotationEffect(.degrees(catWalk < 1.0 ? sin(t * 14) * 6 : 0))
                            .position(
                                x: w + 70 - CGFloat(catWalk) * (w * 0.44 + 70),
                                y: h * 0.64 + (catWalk < 1.0 ? CGFloat(abs(sin(t * 14)) * -8) : 0)
                            )
                            .shadow(color: YankiPalette.catGold.opacity(0.55), radius: 12)
                    }

                    // STAGE 4 FINALE: Red flower petals cover the screen!
                    if petalProgress > 0 {
                        ForEach(0..<18, id: \.self) { pIdx in
                            let fx = CGFloat((pIdx * 53 + 17) % 100) / 100.0
                            let fall = min(1.15, petalProgress * 1.25 - Double(pIdx % 5) * 0.08)
                            if fall > 0 {
                                Capsule()
                                    .fill(pIdx % 3 == 0 ? YankiPalette.roseHair : YankiPalette.crimsonPetal)
                                    .frame(width: 24 + CGFloat(pIdx % 3) * 8, height: 11 + CGFloat(pIdx % 2) * 4)
                                    .rotationEffect(.degrees(Double(pIdx * 37) + t * 140))
                                    .position(
                                        x: w * fx + CGFloat(sin(t * 3.5 + Double(pIdx))) * 26,
                                        y: -30 + CGFloat(fall) * (h + 80)
                                    )
                                    .shadow(color: YankiPalette.crimsonPetal.opacity(0.5), radius: 4)
                            }
                        }

                        Image("YankiPart_flower")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 110, height: 130)
                            .rotationEffect(.degrees(-18 + petalProgress * 28))
                            .opacity(min(1.0, petalProgress * 1.8))
                            .position(x: w * 0.16, y: h * 0.72)
                    }

                    // Top Rare Banner
                    VStack {
                        HStack(spacing: 8) {
                            Image(systemName: "drop.fill")
                                .foregroundStyle(YankiPalette.waterGlow)
                            Text("NADİR · Mavi Yankı · (burst.senderName) titretti!")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color(hex: "E6EDF7"))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(Color(hex: "07080C").opacity(0.92))
                                .overlay(
                                    Capsule().stroke(
                                        LinearGradient(colors: [YankiPalette.cobalt, YankiPalette.roseHair], startPoint: .leading, endPoint: .trailing),
                                        lineWidth: 1.6
                                    )
                                )
                        )
                        .shadow(color: YankiPalette.cobalt.opacity(0.45), radius: 12)
                        .padding(.top, 56)
                        Spacer()
                    }
                    .opacity(fading ? 0 : 1)
                }
                .opacity(fading ? 0 : 1)
            }
    }
}

// MARK: - Rare Full-Screen Call Backdrops & Ringing Stages

struct RareCallBackdrop: View {
    var character: SparkCharacterID
    var quiet: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 24.0, paused: quiet)) { context in
            rareBackdropBody(t: quiet ? 0 : context.date.timeIntervalSinceReferenceDate)
        }
    }

    private func rareBackdropBody(t: Double) -> some View {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                ZStack {
                    if character == .kaptan {
                        LinearGradient(
                            colors: [Color(hex: "07080C"), Color(hex: "0E232E"), Color(hex: "1B1722")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Circle()
                            .fill(KaptanPalette.paperGold.opacity(quiet ? 0.16 : 0.26 + 0.08 * sin(t * 2.4)))
                            .frame(width: 320, height: 320)
                            .blur(radius: 72)
                            .offset(x: CGFloat(sin(t * 0.7) * 55), y: -140)
                        Circle()
                            .fill(KaptanPalette.turquoise.opacity(quiet ? 0.15 : 0.28 + 0.07 * cos(t * 2.1)))
                            .frame(width: 340, height: 340)
                            .blur(radius: 80)
                            .offset(x: CGFloat(cos(t * 0.65) * 60), y: 175)
                        if !quiet {
                            // Subtle pulsing golden piano notes & water ripples
                            ForEach(0..<4, id: \.self) { i in
                                let phase = (t * 0.45 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                                let rippleW = 120 + CGFloat(phase) * w * 0.85
                                let rippleH = 42 + CGFloat(phase) * 140
                                Ellipse()
                                    .stroke(KaptanPalette.turquoise.opacity((1 - phase) * 0.35), lineWidth: 2)
                                    .frame(width: rippleW, height: rippleH)
                                    .position(x: w * 0.5, y: h * 0.68)
                            }
                            ForEach(0..<6, id: \.self) { i in
                                Image(systemName: i % 2 == 0 ? "music.note" : "sparkle")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(KaptanPalette.sunYellow.opacity(0.45))
                                    .position(
                                        x: w * (0.14 + CGFloat(i) * 0.14),
                                        y: h * (0.20 + CGFloat(sin(t * 1.4 + Double(i))) * 0.12)
                                    )
                            }
                        }
                    } else {
                        LinearGradient(
                            colors: [Color(hex: "07080C"), Color(hex: "0D1E32"), Color(hex: "211323")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Circle()
                            .fill(YankiPalette.cobalt.opacity(quiet ? 0.16 : 0.28 + 0.08 * sin(t * 2.0)))
                            .frame(width: 340, height: 340)
                            .blur(radius: 80)
                            .offset(x: CGFloat(cos(t * 0.6) * 55), y: 150)
                        Circle()
                            .fill(YankiPalette.roseHair.opacity(quiet ? 0.14 : 0.25 + 0.06 * sin(t * 2.5)))
                            .frame(width: 300, height: 300)
                            .blur(radius: 75)
                            .offset(x: CGFloat(sin(t * 0.7) * 50), y: -155)
                        if !quiet {
                            ForEach(0..<4, id: \.self) { i in
                                let phase = (t * 0.4 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                                Ellipse()
                                    .stroke(YankiPalette.waterGlow.opacity((1 - phase) * 0.40), lineWidth: 2)
                                    .frame(width: 110 + CGFloat(phase) * w * 0.88, height: 32 + CGFloat(phase) * 120)
                                    .position(x: w * 0.5, y: h * 0.72)
                            }
                            ForEach(0..<7, id: \.self) { i in
                                Capsule()
                                    .fill(YankiPalette.crimsonPetal.opacity(0.55))
                                    .frame(width: 14, height: 6)
                                    .rotationEffect(.degrees(Double(i * 40) + t * 50))
                                    .position(
                                        x: w * (0.1 + CGFloat(i) * 0.13) + CGFloat(sin(t + Double(i)) * 18),
                                        y: CGFloat(((t * 38 + Double(i * 95)).truncatingRemainder(dividingBy: Double(h + 40)))) - 20
                                    )
                            }
                        }
                    }
                }
            }
            .ignoresSafeArea()
    }
}

struct RareCallStageView: View {
    var character: SparkCharacterID
    var size: CGFloat
    var quiet: Bool
    var ringing: Bool
    var settled: Bool

    private var animate: Bool { !quiet && ringing && !settled }

    var body: some View {
        TimelineView(.animation(minimumInterval: animate ? 1.0 / 24.0 : 10, paused: !animate)) { context in
            let t = animate ? context.date.timeIntervalSinceReferenceDate : 0
            ZStack {
                if character == .kaptan {
                    // Orbiting independent hands & floating hat around Kaptan Tuş while ringing!
                    if animate {
                        Image("KaptanPart_handL")
                            .resizable()
                            .scaledToFit()
                            .frame(width: size * 0.30, height: size * 0.30)
                            .offset(
                                x: CGFloat(cos(t * 2.8 + .pi)) * size * 0.54,
                                y: CGFloat(sin(t * 2.8 + .pi)) * size * 0.44
                            )
                        Image("KaptanPart_handR")
                            .resizable()
                            .scaledToFit()
                            .frame(width: size * 0.30, height: size * 0.30)
                            .offset(
                                x: CGFloat(cos(t * 2.8)) * size * 0.54,
                                y: CGFloat(sin(t * 2.8)) * size * 0.44
                            )
                        Image("KaptanPart_hat")
                            .resizable()
                            .scaledToFit()
                            .frame(width: size * 0.34, height: size * 0.25)
                            .offset(y: -size * 0.54 - CGFloat(abs(sin(t * 3.0)) * Double(size * 0.08)))
                            .rotationEffect(.degrees(sin(t * 2.6) * 14))
                    }

                    KaptanProfileBadge(
                        size: size,
                        animated: !quiet && !settled,
                        interactive: false,
                        frameStyle: .kaptanPaperGold
                    )
                    .scaleEffect(animate ? 1.0 + 0.04 * sin(t * 3.6) : 1.0)
                } else {
                    // Floating cat & water ripple halo around Mavi Yankı while ringing!
                    if animate {
                        Circle()
                            .stroke(YankiPalette.waterGlow.opacity(0.45), lineWidth: 2.5)
                            .frame(width: size * (1.12 + 0.08 * sin(t * 2.4)), height: size * (1.12 + 0.08 * sin(t * 2.4)))
                        Image("YankiPart_cat")
                            .resizable()
                            .scaledToFit()
                            .frame(width: size * 0.34, height: size * 0.34)
                            .offset(x: size * 0.44, y: size * 0.28 + CGFloat(sin(t * 2.2) * 5))
                            .shadow(color: YankiPalette.catGold.opacity(0.6), radius: 8)
                    }

                    YankiProfileBadge(
                        size: size,
                        animated: !quiet && !settled,
                        interactive: false,
                        frameStyle: .yankiWaterMirror
                    )
                    .scaleEffect(animate ? 1.0 + 0.035 * sin(t * 2.6) : 1.0)
                }
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Rare Store Intro Showcase Banner

struct RareSparkIntroBanner: View {
    var reduceMotion: Bool
    @State private var appeared = false

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 10 : 1.0 / 24.0, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "111C2D"), Color(hex: "1A162B"), Color(hex: "10212D")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Ambient glowing orbs
                Circle()
                    .fill(KaptanPalette.paperGold.opacity(0.22))
                    .frame(width: 140, height: 140)
                    .blur(radius: 36)
                    .offset(x: -90, y: -15)
                Circle()
                    .fill(YankiPalette.cobalt.opacity(0.22))
                    .frame(width: 140, height: 140)
                    .blur(radius: 36)
                    .offset(x: 90, y: 15)

                HStack(spacing: 14) {
                    ZStack {
                        Image("KaptanFull_boat")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 62, height: 62)
                            .offset(y: reduceMotion ? 0 : CGFloat(sin(t * 2.6) * 4))
                            .scaleEffect(appeared ? 1.0 : 0.72)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color(hex: "07080C"))
                            Text("NADİR KOLEKSİYON")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(Color(hex: "07080C"))
                                .tracking(0.8)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(
                                LinearGradient(
                                    colors: [KaptanPalette.sunYellow, KaptanPalette.paperGold, YankiPalette.waterGlow],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        )

                        Text("Etkileşimli Sahneler & Çok Aşamalı Şovlar")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(hex: "E6EDF7"))
                            .lineLimit(2)

                        Text("Dokununca değişen profil sahnesi, 6 çerçeve ve tam ekran Lightning şovu")
                            .font(.caption2)
                            .foregroundStyle(Color(hex: "8A97AD"))
                            .lineLimit(2)
                    }

                    ZStack {
                        Image("YankiFull_water")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 62, height: 62)
                            .offset(y: reduceMotion ? 0 : CGFloat(cos(t * 2.2) * 4))
                            .scaleEffect(appeared ? 1.0 : 0.72)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [KaptanPalette.paperGold.opacity(0.75), YankiPalette.cobalt.opacity(0.65), YankiPalette.roseHair.opacity(0.6)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.4
                    )
            )
            .shadow(color: KaptanPalette.paperGold.opacity(0.18), radius: 14, y: 6)
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.72)) {
                appeared = true
            }
        }
    }
}

// MARK: - Animated Rare Profile Covers (Single Instance, Looping, Respects animated/reduceMotion)

private struct StageCurtainShape: Shape {
    var isLeft: Bool
    /// 0 = closed toward center, 1 = parted open to the edge
    var openness: CGFloat

    var animatableData: CGFloat {
        get { openness }
        set { openness = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        // When openness = 0, curtain covers ~48% of width; when openness = 1, ~18% of width at top and ~10% at mid-drape
        let topReach = w * (0.49 - 0.31 * openness)
        let midReach = w * (0.47 - 0.37 * openness)
        let botReach = w * (0.49 - 0.35 * openness)

        var p = Path()
        if isLeft {
            p.move(to: CGPoint(x: 0, y: 0))
            p.addLine(to: CGPoint(x: topReach, y: 0))
            p.addCurve(
                to: CGPoint(x: midReach, y: h * 0.54),
                control1: CGPoint(x: topReach * 0.94, y: h * 0.22),
                control2: CGPoint(x: midReach * 1.04, y: h * 0.38)
            )
            p.addCurve(
                to: CGPoint(x: botReach, y: h),
                control1: CGPoint(x: midReach * 0.92, y: h * 0.72),
                control2: CGPoint(x: botReach * 0.96, y: h * 0.88)
            )
            p.addLine(to: CGPoint(x: 0, y: h))
            p.closeSubpath()
        } else {
            p.move(to: CGPoint(x: w, y: 0))
            p.addLine(to: CGPoint(x: w - topReach, y: 0))
            p.addCurve(
                to: CGPoint(x: w - midReach, y: h * 0.54),
                control1: CGPoint(x: w - topReach * 0.94, y: h * 0.22),
                control2: CGPoint(x: w - midReach * 1.04, y: h * 0.38)
            )
            p.addCurve(
                to: CGPoint(x: w - botReach, y: h),
                control1: CGPoint(x: w - midReach * 0.92, y: h * 0.72),
                control2: CGPoint(x: w - botReach * 0.96, y: h * 0.88)
            )
            p.addLine(to: CGPoint(x: w, y: h))
            p.closeSubpath()
        }
        return p
    }
}

private struct StageWaterWaveShape: Shape {
    var phase: CGFloat
    var amplitude: CGFloat
    var baselineFraction: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let baseY = rect.height * baselineFraction
        p.move(to: CGPoint(x: 0, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: baseY))
        let steps = 36
        for i in 0...steps {
            let frac = CGFloat(i) / CGFloat(steps)
            let x = frac * rect.width
            let y = baseY + sin(frac * .pi * 3.2 + phase) * amplitude
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.closeSubpath()
        return p
    }
}

/// Kaptan Tuş animated profile cover: hands smoothly open the theater curtains while
/// Kaptan chills peacefully in place in his paper boat as the water glides beneath him.
struct KaptanAnimatedProfileCoverView: View {
    var height: CGFloat = 172
    var animated: Bool = true
    var fadeToColor: Color = Color(hex: "151A2C")

    /// Smooth 7.5-second continuous loop: curtains open wide, hold open while Kaptan chills,
    /// gently sway, then briefly draw slightly and reopen smoothly.
    private static func curtainOpenness(at t: TimeInterval) -> CGFloat {
        let cycle = t.truncatingRemainder(dividingBy: 7.5)
        if cycle < 1.35 {
            // Smooth ease-out open from 0.18 -> 1.0
            let u = cycle / 1.35
            let eased = 1.0 - pow(1.0 - u, 3.0)
            return CGFloat(0.18 + 0.82 * eased)
        } else if cycle < 5.8 {
            // Chill open hold with very gentle theatrical breath
            let u = (cycle - 1.35) / 4.45
            return CGFloat(0.96 + 0.04 * cos(u * .pi * 2.0))
        } else if cycle < 6.75 {
            // Smooth gentle draw back to 0.18
            let u = (cycle - 5.8) / 0.95
            let eased = u * u * (3.0 - 2.0 * u)
            return CGFloat(1.0 - 0.82 * eased)
        } else {
            // Brief beat before reopening
            return 0.18
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 60, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 2.5
            let openness: CGFloat = animated ? Self.curtainOpenness(at: t) : 1.0
            let wavePhase1 = animated ? CGFloat(t * 1.15) : 0.4
            let wavePhase2 = animated ? CGFloat(-t * 0.85 + 1.6) : 1.8
            let wavePhase3 = animated ? CGFloat(t * 0.65 + 3.0) : 3.1
            // Kaptan stays calmly in place in chill mode (only the softest breathing shimmer)
            let chillFloat = animated ? CGFloat(sin(t * 1.1) * 1.4) : 0

            GeometryReader { geo in
                let w = geo.size.width
                let h = height
                let boatSize = min(h * 0.82, w * 0.42)
                let handSize = max(32, min(h * 0.25, 44))
                let midReach = w * (0.47 - 0.37 * openness)

                ZStack {
                    // Deep ocean-stage midnight sky
                    LinearGradient(
                        colors: [
                            Color(hex: "07080C"),
                            Color(hex: "0E2230"),
                            Color(hex: "123647"),
                            Color(hex: "0C2130")
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    // Warm golden stage spotlight
                    RadialGradient(
                        colors: [
                            KaptanPalette.paperGold.opacity(animated ? 0.24 + 0.05 * sin(t * 1.4) : 0.22),
                            KaptanPalette.turquoise.opacity(0.14),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.5, y: 0.45),
                        startRadius: 8,
                        endRadius: max(w * 0.45, h * 0.85)
                    )

                    // Twinkling golden stars in the stage sky
                    ForEach(0..<6, id: \.self) { idx in
                        let xs: [CGFloat] = [0.24, 0.33, 0.41, 0.61, 0.70, 0.77]
                        let ys: [CGFloat] = [0.20, 0.13, 0.24, 0.18, 0.14, 0.25]
                        let twinkle = animated ? (0.45 + 0.50 * (0.5 + 0.5 * sin(t * 2.1 + Double(idx) * 1.1))) : 0.78
                        SparkEmblemShape(pinch: 0.18)
                            .fill(KaptanPalette.sunYellow)
                            .frame(width: idx.isMultiple(of: 2) ? 7 : 5, height: idx.isMultiple(of: 2) ? 7 : 5)
                            .position(x: w * xs[idx], y: h * ys[idx])
                            .opacity(twinkle)
                    }

                    // Gently moving layered water behind & around Kaptan
                    StageWaterWaveShape(phase: wavePhase1, amplitude: 3.5, baselineFraction: 0.61)
                        .fill(KaptanPalette.turquoise.opacity(0.22))
                    StageWaterWaveShape(phase: wavePhase2, amplitude: 4.0, baselineFraction: 0.69)
                        .fill(Color(hex: "167B8E").opacity(0.32))
                    StageWaterWaveShape(phase: wavePhase3, amplitude: 3.2, baselineFraction: 0.78)
                        .fill(Color(hex: "0F5468").opacity(0.42))

                    // Gentle expanding concentric water ripples around Kaptan's boat
                    ForEach(0..<3, id: \.self) { ring in
                        let prog = animated
                            ? CGFloat((t * 0.36 + Double(ring) / 3.0).truncatingRemainder(dividingBy: 1.0))
                            : CGFloat(0.25 + Double(ring) * 0.28)
                        Ellipse()
                            .stroke(
                                KaptanPalette.turquoise.opacity(Double(1.0 - prog) * 0.45),
                                lineWidth: 1.3
                            )
                            .frame(width: boatSize * (0.85 + prog * 1.25), height: boatSize * (0.14 + prog * 0.20))
                            .position(x: w * 0.5, y: h * 0.74)
                    }

                    // ONE single Kaptan Tuş relaxing peacefully in place in the water.
                    // Cover art omits the seated character's gloves; curtain hands stay separate.
                    Image("KaptanFull_boat_cover")
                        .resizable()
                        .scaledToFit()
                        .frame(width: boatSize, height: boatSize)
                        .offset(y: chillFloat)
                        .position(x: w * 0.5, y: h * 0.52)

                    // Subtle foreground water sheen gliding past the boat hull
                    StageWaterWaveShape(phase: wavePhase1 * 1.15 + 0.8, amplitude: 2.6, baselineFraction: 0.84)
                        .fill(KaptanPalette.turquoise.opacity(0.16))

                    // Left & right crimson velvet stage curtains
                    let curtainGrad = LinearGradient(
                        colors: [Color(hex: "6E1436"), Color(hex: "4C0D24"), Color(hex: "340818")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    StageCurtainShape(isLeft: true, openness: openness)
                        .fill(curtainGrad)
                        .overlay(
                            StageCurtainShape(isLeft: true, openness: openness)
                                .stroke(KaptanPalette.paperGold.opacity(0.75), lineWidth: 1.5)
                        )
                    StageCurtainShape(isLeft: false, openness: openness)
                        .fill(curtainGrad)
                        .overlay(
                            StageCurtainShape(isLeft: false, openness: openness)
                                .stroke(KaptanPalette.paperGold.opacity(0.75), lineWidth: 1.5)
                        )

                    // Top velvet valance bar
                    Rectangle()
                        .fill(Color(hex: "420B1F"))
                        .frame(width: w, height: 6)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(KaptanPalette.paperGold.opacity(0.75)).frame(height: 1.2)
                        }
                        .position(x: w * 0.5, y: 3)

                    // Hands gripping and opening the left and right curtains
                    Image("KaptanPart_handL")
                        .resizable()
                        .scaledToFit()
                        .frame(width: handSize, height: handSize)
                        .rotationEffect(.degrees(Double((1.0 - openness) * 12.0)))
                        .position(x: midReach + handSize * 0.08, y: h * 0.52)

                    Image("KaptanPart_handR")
                        .resizable()
                        .scaledToFit()
                        .frame(width: handSize, height: handSize)
                        .rotationEffect(.degrees(Double(-(1.0 - openness) * 12.0)))
                        .position(x: w - midReach - handSize * 0.08, y: h * 0.52)

                    // Smooth bottom vignette into card surface
                    LinearGradient(
                        stops: [
                            .init(color: Color.black.opacity(0.14), location: 0.0),
                            .init(color: Color.clear, location: 0.34),
                            .init(color: fadeToColor.opacity(0.45), location: 0.78),
                            .init(color: fadeToColor, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: w, height: h)
                .clipped()
            }
        }
        .frame(height: height)
        .clipped()
        .allowsHitTesting(false)
    }
}

/// Mavi Yankı animated profile cover: distinct poetic twilight water-mirror scene with
/// softly breathing cobalt & rose aurora watercolor ribbons, expanding water ripples,
/// drifting coral petals, and ONE serene Mavi Yankı with her black cat.
struct YankiAnimatedProfileCoverView: View {
    var height: CGFloat = 172
    var animated: Bool = true
    var fadeToColor: Color = Color(hex: "151A2C")

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 60, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            let glowBreath = animated ? (0.24 + 0.07 * sin(t * 1.15)) : 0.24
            let yankiBreath = animated ? CGFloat(sin(t * 0.95) * 1.6) : 0

            GeometryReader { geo in
                let w = geo.size.width
                let h = height
                let artSize = min(h * 0.86, w * 0.44)

                ZStack {
                    // Twilight cobalt-indigo sky & mirror water
                    LinearGradient(
                        colors: [
                            Color(hex: "07080C"),
                            Color(hex: "121D36"),
                            Color(hex: "102642"),
                            Color(hex: "0B172A")
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    // Softly undulating vertical cobalt & rose aurora ribbons (distinct painterly aesthetic)
                    ForEach(0..<10, id: \.self) { idx in
                        let xs: [CGFloat] = [0.07, 0.14, 0.21, 0.28, 0.35, 0.65, 0.72, 0.79, 0.86, 0.93]
                        let isBlue = idx.isMultiple(of: 2)
                        let swayY = animated ? CGFloat(sin(t * 0.9 + Double(idx) * 0.75) * 6.0) : 0
                        let alpha = animated ? (0.22 + 0.12 * (0.5 + 0.5 * sin(t * 1.2 + Double(idx) * 0.9))) : 0.26
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.clear,
                                        (isBlue ? YankiPalette.cobalt : YankiPalette.pinkBrush).opacity(alpha),
                                        (isBlue ? YankiPalette.waterGlow : YankiPalette.roseHair).opacity(alpha * 0.6),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: isBlue ? 9 : 7, height: h * 0.72)
                            .blur(radius: 3.5)
                            .position(x: w * xs[idx], y: h * 0.44 + swayY)
                    }

                    // Ethereal rose-cobalt aura behind Mavi Yankı
                    RadialGradient(
                        colors: [
                            YankiPalette.pinkBrush.opacity(glowBreath),
                            YankiPalette.cobalt.opacity(glowBreath * 0.65),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.5, y: 0.46),
                        startRadius: 8,
                        endRadius: max(w * 0.42, h * 0.80)
                    )

                    // Continuously expanding concentric water-mirror ripples
                    ForEach(0..<4, id: \.self) { ring in
                        let prog = animated
                            ? CGFloat((t * 0.28 + Double(ring) / 4.0).truncatingRemainder(dividingBy: 1.0))
                            : CGFloat(0.20 + Double(ring) * 0.22)
                        Ellipse()
                            .stroke(
                                YankiPalette.cobalt.opacity(Double(1.0 - prog) * 0.52),
                                lineWidth: 1.3
                            )
                            .frame(width: artSize * (0.80 + prog * 1.65), height: artSize * (0.14 + prog * 0.24))
                            .position(x: w * 0.5, y: h * 0.78)
                    }

                    // ONE single Mavi Yankı (water reflection pose with her black cat)
                    Image("YankiFull_water")
                        .resizable()
                        .scaledToFit()
                        .frame(width: artSize, height: artSize)
                        .offset(y: yankiBreath)
                        .position(x: w * 0.5, y: h * 0.49)

                    // Gently drifting coral petals & golden firefly motes
                    ForEach(0..<6, id: \.self) { idx in
                        let seed = Double(idx)
                        let u = animated
                            ? CGFloat((t * (0.12 + seed * 0.018) + seed * 0.17).truncatingRemainder(dividingBy: 1.0))
                            : CGFloat(0.25 + seed * 0.12)
                        let startX: CGFloat = idx < 3 ? (0.12 + CGFloat(idx) * 0.10) : (0.68 + CGFloat(idx - 3) * 0.10)
                        let px = w * startX + CGFloat(sin(t * 1.1 + seed * 1.4) * (animated ? 10.0 : 0.0))
                        let py = h * (0.14 + u * 0.72)
                        let alpha = animated ? sin(Double(u) * .pi) * 0.82 : 0.65
                        Group {
                            if idx.isMultiple(of: 2) {
                                Ellipse()
                                    .fill(YankiPalette.roseHair)
                                    .frame(width: 7.5, height: 3.5)
                                    .rotationEffect(.degrees(animated ? Double(sin(t * 1.4 + seed) * 28.0) : 18))
                            } else {
                                SparkEmblemShape(pinch: 0.2)
                                    .fill(YankiPalette.catGold)
                                    .frame(width: 5.5, height: 5.5)
                            }
                        }
                        .position(x: px, y: py)
                        .opacity(alpha)
                    }

                    // Smooth bottom vignette into card surface
                    LinearGradient(
                        stops: [
                            .init(color: Color.black.opacity(0.14), location: 0.0),
                            .init(color: Color.clear, location: 0.34),
                            .init(color: fadeToColor.opacity(0.45), location: 0.78),
                            .init(color: fadeToColor, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: w, height: h)
                .clipped()
            }
        }
        .frame(height: height)
        .clipped()
        .allowsHitTesting(false)
    }
}
