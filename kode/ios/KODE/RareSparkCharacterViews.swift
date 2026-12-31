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


// MARK: - Kaptan Tuş Avatar, Profile Badge & 6 Elaborate Frames

struct KaptanCharacterAvatar: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    /// Kendi avatarımızsa kaydedilmiş piyano sahnesini gösterir.
    var showsSavedScene: Bool = false
    var frameStyle: SparkFrameStyle = .kaptanPaperGoldYeni
    var pose: Int? = nil

    @State private var tapBounce = false

    private var selectedPose: Int {
        pose ?? model.profile.ozelPose(for: .kaptan)
    }

    private var tapModePiano: Bool {
        if interactive || showsSavedScene {
            return selectedPose == 1 || ((pose == nil) && model.profile.kaptanPianoScene)
        }
        return selectedPose == 1
    }

    /// Parked filled-scene names. Live avatars use the selected pose, not the frame.
    private var parkedFrameAvatarName: String {
        let styles = SparkFrameStyle.styles(for: .kaptan)
        let idx = styles.firstIndex(of: frameStyle) ?? 0
        return "KaptanFrameAvatar_\(max(0, min(5, idx)))"
    }

    private var poseAvatarName: String {
        _ = parkedFrameAvatarName
        return tapModePiano ? "KaptanFull_piano" : "KaptanFull_boat"
    }

    var body: some View {
        let base = TimelineView(.animation(minimumInterval: animated ? 1.0 / 12.0 : 10, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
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

                Image(poseAvatarName)
                    .resizable()
                    .scaledToFit()
                    .sakalLife(poseAvatarName)
                    .id(poseAvatarName)
                    .frame(width: size, height: size)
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
    var frameStyle: SparkFrameStyle = .kaptanPaperGoldYeni
    var showsSavedScene: Bool = false
    var pose: Int? = nil
    var level: Int? = nil

    var body: some View {
        let live = frameStyle.liveEquivalent
        let canvas = SparkFrameMetrics.canvasSide(avatar: size)
        let avatar = SparkFrameMetrics.avatarSide(canvas: canvas, style: live)
        ZStack {
            KaptanCharacterAvatar(
                size: avatar,
                animated: animated,
                interactive: interactive,
                showsSavedScene: showsSavedScene,
                frameStyle: live,
                pose: pose
            )
            SparkFrameArt(style: live.usesPaintedFrame ? live : .kaptanPaperGoldYeni, canvas: canvas, level: level)
        }
        .frame(width: canvas, height: canvas)
        .allowsHitTesting(interactive)
    }
}

/// Parked Build 49 sleeve renderer. Kept so the old filled Tuş frames can be restored.
struct KaptanParkedSleeveBadge: View {
    var size: CGFloat
    var animated: Bool = true
    var frameStyle: SparkFrameStyle
    var level: Int? = nil

    var body: some View {
        let base: SparkFrameStyle = {
            switch frameStyle {
            case .kaptanPaperGoldYeni: return .kaptanPaperGold
            case .kaptanPianoKeysYeni: return .kaptanPianoKeys
            case .kaptanMaestroYeni: return .kaptanMaestro
            default: return .kaptanPaperGold
            }
        }()
        let sleeve = SparkFrameMetrics.kaptanSleeveCanvas(filled: size)
        ZStack {
            KaptanCharacterAvatar(size: size, animated: animated, frameStyle: base)
            KaptanProceduralFrameRing(style: base, size: size, animated: animated)
            SparkFrameArt(style: frameStyle, canvas: sleeve, level: level)
        }
        .frame(width: sleeve, height: sleeve)
        .allowsHitTesting(false)
    }
}

struct KaptanFrameRing: View {
    var style: SparkFrameStyle
    var size: CGFloat
    var animated: Bool = true
    var level: Int? = nil

    var body: some View {
        if style.usesPaintedFrame {
            SparkFrameArt(style: style, canvas: size, level: level)
        } else {
            KaptanProceduralFrameRing(style: style, size: size, animated: animated)
        }
    }
}

struct KaptanProceduralFrameRing: View {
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
    var showcase: Bool = false
    var level: Int? = nil

    @State private var tapPulse = false

    private var kaptanAtPiano: Bool {
        (interactive || showsSavedScene) && model.profile.kaptanPianoScene
    }

    var body: some View {
        let scene = TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 10, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            let canvas = SparkFrameMetrics.canvasSide(avatar: size)
            ZStack {
                kaptanHeroBody(t: t)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                SparkFrameArt(style: frameStyle.liveEquivalent, canvas: canvas, level: level)
            }
            .frame(width: canvas, height: canvas)
            .overlay(alignment: .bottom) {
                if interactive {
                    Text(kaptanAtPiano ? "Piyano · Dokun" : "Kayık · Dokun")
                        .font(.system(size: max(9, size * 0.085), weight: .bold))
                        .foregroundStyle(Color(hex: "07080C"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(
                                LinearGradient(
                                    colors: [KaptanPalette.sunYellow, KaptanPalette.paperGold],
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
        .frame(width: SparkFrameMetrics.canvasSide(avatar: size), height: SparkFrameMetrics.canvasSide(avatar: size))

        if interactive {
            scene
                .contentShape(Circle())
                .onTapGesture {
                    KODEHaptics.light()
                    tapPulse = true
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) {
                        model.setKaptanPianoScene(!model.profile.kaptanPianoScene)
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
                            Text("\(burst.name) sana Lightning gönderdi ⚡")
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
                    .fill(KaptanPalette.turquoise.opacity(0.22))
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
                                    colors: [KaptanPalette.sunYellow, KaptanPalette.paperGold, KaptanPalette.turquoise],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        )

                        Text("Etkileşimli Sahneler & Çok Aşamalı Şovlar")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(hex: "E6EDF7"))
                            .lineLimit(2)

                        Text("Dokununca değişen profil sahnesi, \(SparkFrameStyle.styles(for: .kaptan).count) çerçeve ve tam ekran Lightning şovu")
                            .font(.caption2)
                            .foregroundStyle(Color(hex: "8A97AD"))
                            .lineLimit(2)
                    }

                    ZStack {
                        Image("KaptanFull_piano")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 50, height: 66, alignment: .top)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(KaptanPalette.paperGold.opacity(0.7), lineWidth: 1.2))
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
                            colors: [KaptanPalette.paperGold.opacity(0.75), KaptanPalette.turquoise.opacity(0.65), KaptanPalette.sunYellow.opacity(0.6)],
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
