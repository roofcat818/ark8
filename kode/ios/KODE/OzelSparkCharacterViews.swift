import SwiftUI
import KODECore

// MARK: - ÖZEL Spark karakterleri: palet

struct OzelPalette {
    let primary: Color
    let secondary: Color
    let accent: Color
    let background: [Color]

    var accents: [Color] { [primary, secondary, accent] }

    static func of(_ character: SparkCharacterID) -> OzelPalette {
        switch character {
        case .lop: return OzelPalette(primary: Color(hex: "2DD4BF"), secondary: Color(hex: "D946EF"), accent: Color(hex: "FBBF24"), background: [Color(hex: "1B6E78"), Color(hex: "0B2230"), Color(hex: "07080C")])
        case .minder: return OzelPalette(primary: Color(hex: "F5B544"), secondary: Color(hex: "E5484D"), accent: Color(hex: "FDE68A"), background: [Color(hex: "F3D9A4"), Color(hex: "C98A4B"), Color(hex: "5A2A1E")])
        case .sakal: return OzelPalette(primary: Color(hex: "FB923C"), secondary: Color(hex: "A3E635"), accent: Color(hex: "C084FC"), background: [Color(hex: "3F6B3A"), Color(hex: "16261A"), Color(hex: "07080C")])
        default:
            return OzelPalette(primary: Color(hex: "2DD4BF"), secondary: Color(hex: "F5B544"), accent: Color(hex: "E6EDF7"), background: [Color(hex: "1E293B"), Color(hex: "101218"), Color(hex: "07080C")])
        }
    }

    static func cardColors(_ style: SparkInviteCardStyle) -> [Color] {
        _ = style
        return [Color(hex: "2DD4BF"), Color(hex: "F5B544")]
    }

    static func symbol(_ character: SparkCharacterID) -> String {
        switch character {
        case .lop: return "bubbles.and.sparkles.fill"
        case .minder: return "heart.circle.fill"
        case .sakal: return "cup.and.saucer.fill"
        default: return "sparkles"
        }
    }
}

private func ozelColor(_ hex: String) -> Color { Color(hex: hex) }

// MARK: - Avatar + rozet

struct OzelProfileBadge: View {
    @EnvironmentObject var model: AppModel
    var character: SparkCharacterID
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false
    var frameStyle: SparkFrameStyle
    /// nil ise kendi kaydettiğimiz poz gösterilir.
    var pose: Int? = nil
    var level: Int? = nil

    var body: some View {
        let canvas = SparkFrameMetrics.canvasSide(avatar: size)
        let avatar = SparkFrameMetrics.avatarSide(canvas: canvas, style: frameStyle)
        let index = pose ?? model.profile.ozelPose(for: character)
        ZStack {
            OzelCharacterAvatar(
                character: character,
                pose: index,
                size: avatar,
                animated: animated,
                interactive: interactive
            )
            OzelFrameRing(style: frameStyle, size: canvas, animated: animated, level: level)
        }
        .frame(width: canvas, height: canvas)
    }
}

struct OzelCharacterAvatar: View {
    var character: SparkCharacterID
    var pose: Int
    var size: CGFloat
    var animated: Bool = true
    var interactive: Bool = false

    @State private var tappedAt: Date? = nil

    var body: some View {
        let running = animated || tappedAt != nil
        let view = TimelineView(.animation(minimumInterval: running ? 1.0 / 24.0 : 12, paused: !running)) { context in
            stage(now: context.date)
        }
        .frame(width: size, height: size)

        if interactive {
            view
                .contentShape(Circle())
                .onTapGesture { trigger() }
        } else {
            view.allowsHitTesting(false)
        }
    }

    private func trigger() {
        let now = Date()
        tappedAt = now
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            if tappedAt == now { tappedAt = nil }
        }
    }

    private func progress(_ now: Date) -> Double? {
        guard let tappedAt else { return nil }
        let p = now.timeIntervalSince(tappedAt) / 1.2
        return p >= 0 && p < 1 ? p : nil
    }

    private func stage(now: Date) -> some View {
        let palette = OzelPalette.of(character)
        let t = animated ? now.timeIntervalSinceReferenceDate : 0
        let p = progress(now)
        let resolved = OzelSparkPose.resolved(pose, for: character)
        let asset = resolved?.avatarAsset ?? ""
        let idle = animated ? CGFloat(sin(t * 2.0)) * size * 0.012 : 0
        let hop: CGFloat = (character == .minder && p != nil) ? -abs(CGFloat(sin((p ?? 0) * .pi * 2))) * size * 0.12 : 0
        let wobble: Double = (character == .lop && p != nil) ? sin((p ?? 0) * .pi * 4) * 5 : 0
        let pop: CGFloat = p.map { 1 + 0.08 * CGFloat(sin($0 * .pi)) } ?? 1
        return ZStack {
            Circle().fill(RadialGradient(colors: palette.background, center: .center, startRadius: 0, endRadius: size * 0.6))
            Group {
                if let resolved, let video = resolved.videoResource {
                    SparkLoopingVideoView(videoName: video, stillAsset: resolved.avatarAsset, circular: true, animated: animated)
                        .id("\(video)-\(pose)")
                } else {
                    Image(asset)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .sakalLife(asset)
                }
            }
                .frame(width: size, height: size)
                .scaleEffect(pop)
                .rotationEffect(.degrees(wobble))
                .offset(y: idle + hop)
            if let p {
                OzelTapEffect(character: character, progress: p)
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// Mağaza ve stüdyoda dokununca oynayan karaktere özel efekt.
struct OzelTapEffect: View {
    var character: SparkCharacterID
    var progress: Double

    var body: some View {
        Canvas { ctx, size in
            let s = size.width
            let p = CGFloat(progress)
            switch character {
            case .lop: drawLop(&ctx, s, p)
            case .minder: drawMinder(&ctx, s, p)
            case .sakal: drawSakal(&ctx, s, p)
            default: break
            }
        }
        .allowsHitTesting(false)
    }

    private func drawLop(_ ctx: inout GraphicsContext, _ s: CGFloat, _ p: CGFloat) {
        let reach = sin(p * .pi)
        let start = CGPoint(x: s * 0.5, y: s * 0.36)
        let end = CGPoint(x: s * (0.5 + 0.22 * reach), y: s * (0.36 + 0.42 * reach))
        var tongue = Path()
        tongue.move(to: start)
        tongue.addQuadCurve(to: end, control: CGPoint(x: s * 0.78, y: s * 0.5))
        ctx.stroke(tongue, with: .color(ozelColor("7E22CE")), style: StrokeStyle(lineWidth: s * 0.09, lineCap: .round))
        ctx.stroke(tongue, with: .color(ozelColor("D946EF")), style: StrokeStyle(lineWidth: s * 0.065, lineCap: .round))
        for i in 0..<12 {
            let a = Double(i) / 12 * .pi * 2
            let d = s * (0.12 + 0.38 * p)
            let c = CGPoint(x: s / 2 + CGFloat(cos(a)) * d, y: s / 2 + CGFloat(sin(a)) * d - s * 0.1 * p)
            let r = s * (0.02 + 0.012 * CGFloat(i % 3))
            let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
            let col = i % 3 == 0 ? ozelColor("E9D5FF") : ozelColor("A5F3FC")
            ctx.fill(Path(ellipseIn: rect), with: .color(col.opacity(0.3 * Double(1 - p))))
            ctx.stroke(Path(ellipseIn: rect), with: .color(col.opacity(Double(1 - p))), lineWidth: max(1, s * 0.012))
        }
    }

    private func drawMinder(_ ctx: inout GraphicsContext, _ s: CGFloat, _ p: CGFloat) {
        var heart = ctx.resolve(Image(systemName: "heart.fill"))
        heart.shading = .color(ozelColor("F43F5E"))
        for i in 0..<8 {
            let a = Double(i) / 8 * .pi * 2 - .pi / 2
            let d = s * (0.15 + 0.32 * p)
            let c = CGPoint(x: s / 2 + CGFloat(cos(a)) * d, y: s / 2 + CGFloat(sin(a)) * d)
            let r = s * (0.05 + 0.015 * CGFloat(i % 2))
            var layer = ctx
            layer.opacity = Double(1 - p * 0.9)
            layer.draw(heart, in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }
    }

    private func drawSakal(_ ctx: inout GraphicsContext, _ s: CGFloat, _ p: CGFloat) {
        let lift = sin(p * .pi)
        let c = CGPoint(x: s * (0.3 + 0.4 * p), y: s * (0.62 - 0.48 * lift))
        let r = s * 0.07
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(ozelColor("FB923C")))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x, y: c.y - r * 1.5, width: r, height: r * 0.55)), with: .color(ozelColor("A3E635")))
        for i in 0..<3 {
            let x = s * (0.3 + 0.2 * CGFloat(i))
            let y0 = s * 0.8 - s * 0.4 * p
            var steam = Path()
            steam.move(to: CGPoint(x: x, y: y0))
            steam.addCurve(to: CGPoint(x: x, y: y0 - s * 0.25), control1: CGPoint(x: x + s * 0.08, y: y0 - s * 0.08), control2: CGPoint(x: x - s * 0.08, y: y0 - s * 0.17))
            ctx.stroke(steam, with: .color(Color.white.opacity(0.7 * Double(1 - p))), style: StrokeStyle(lineWidth: s * 0.025, lineCap: .round))
        }
    }
}

// MARK: - Çerçeveler

struct OzelFrameRing: View {
    var style: SparkFrameStyle
    var size: CGFloat
    var animated: Bool = true
    var level: Int? = nil

    var body: some View {
        SparkFrameArt(style: style, canvas: size, level: level)
    }
}

// MARK: - Hareketli arka plan parçacıkları

struct OzelAmbientParticles: View {
    var character: SparkCharacterID
    var t: Double
    var count: Int = 14

    var body: some View {
        Canvas { ctx, size in
            switch character {
            case .lop: lagoon(&ctx, size)
            case .minder: dusk(&ctx, size)
            case .sakal: grove(&ctx, size)
            default: break
            }
        }
        .allowsHitTesting(false)
    }

    private func seed(_ i: Int, _ k: Double) -> Double {
        let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }

    private func loop(_ i: Int, _ speed: Double) -> Double {
        let v = t * speed + seed(i, 3)
        return v - v.rounded(.down)
    }

    private func lagoon(_ ctx: inout GraphicsContext, _ s: CGSize) {
        for i in 0..<4 {
            let x = s.width * (0.15 + 0.23 * CGFloat(i)) + CGFloat(sin(t * 0.7 + Double(i))) * s.width * 0.04
            var ray = Path()
            ray.move(to: CGPoint(x: x, y: 0))
            ray.addLine(to: CGPoint(x: x + s.width * 0.06, y: 0))
            ray.addLine(to: CGPoint(x: x + s.width * 0.14, y: s.height))
            ray.addLine(to: CGPoint(x: x - s.width * 0.04, y: s.height))
            ray.closeSubpath()
            let g = Gradient(colors: [ozelColor("A5F3FC").opacity(0.22), .clear])
            ctx.fill(ray, with: .linearGradient(g, startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x, y: s.height)))
        }
        for i in 0..<count {
            let u = loop(i, 0.12 + seed(i, 1) * 0.1)
            let x = s.width * CGFloat(seed(i, 2)) + CGFloat(sin(t * 1.5 + Double(i))) * 4
            let y = s.height * CGFloat(1.05 - u * 1.1)
            let r = CGFloat(1.5 + seed(i, 4) * 3.5)
            let path = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            ctx.fill(path, with: .color(ozelColor("A5F3FC").opacity(0.18)))
            ctx.stroke(path, with: .color(ozelColor("CFFAFE").opacity(0.7)), lineWidth: 0.8)
        }
    }

    private func dusk(_ ctx: inout GraphicsContext, _ s: CGSize) {
        let flicker = 0.22 + 0.06 * sin(t * 7) + 0.04 * sin(t * 13.1)
        let lamp = CGPoint(x: s.width * 0.08, y: s.height * 0.3)
        let g = Gradient(colors: [ozelColor("FDE68A").opacity(flicker), .clear])
        let r = max(s.width, s.height) * 0.45
        ctx.fill(Path(CGRect(origin: .zero, size: s)), with: .radialGradient(g, center: lamp, startRadius: 0, endRadius: r))
        for i in 0..<count {
            let u = loop(i, 0.04 + seed(i, 1) * 0.04)
            let x = s.width * CGFloat((seed(i, 2) + u * 0.2).truncatingRemainder(dividingBy: 1))
            let y = s.height * CGFloat(seed(i, 5)) + CGFloat(sin(t * 0.8 + Double(i))) * 6
            let d = CGFloat(1.2 + seed(i, 4) * 2)
            let a = 0.25 + 0.45 * sin(u * .pi)
            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(ozelColor("FEF3C7").opacity(a)))
        }
    }

    private func grove(_ ctx: inout GraphicsContext, _ s: CGSize) {
        for i in 0..<max(4, count / 2) {
            let u = loop(i, 0.08 + seed(i, 1) * 0.06)
            let x = s.width * CGFloat(seed(i, 2)) + CGFloat(sin(t + Double(i))) * 12
            let y = s.height * CGFloat(-0.05 + u * 1.1)
            var leaf = ctx
            leaf.translateBy(x: x, y: y)
            leaf.rotate(by: .radians(t * 1.2 + Double(i)))
            let col = i % 2 == 0 ? ozelColor("A3E635") : ozelColor("65A30D")
            leaf.fill(Path(ellipseIn: CGRect(x: -4, y: -2, width: 8, height: 4)), with: .color(col.opacity(0.85)))
        }
        for i in 0..<3 {
            let u = loop(i + 40, 0.35)
            let x = s.width * 0.36 + CGFloat(i - 1) * 6
            let y = s.height * (0.55 - 0.3 * CGFloat(u))
            var steam = Path()
            steam.move(to: CGPoint(x: x, y: y))
            steam.addQuadCurve(to: CGPoint(x: x, y: y - 18), control: CGPoint(x: x + 7, y: y - 9))
            ctx.stroke(steam, with: .color(Color.white.opacity(0.5 * (1 - u))), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }
}

// MARK: - Hareketli profil kapağı

struct OzelAnimatedProfileCoverView: View {
    var style: SparkProfileCoverStyle
    var height: CGFloat
    var animated: Bool
    var fadeToColor: Color
    var fit: Bool = false

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 20.0 : 60, paused: !animated)) { context in
            coverBody(t: animated ? context.date.timeIntervalSinceReferenceDate : 0)
        }
        .frame(height: height)
        .clipped()
        .allowsHitTesting(false)
    }

    private func coverBody(t: Double) -> some View {
        let drift: CGFloat = animated ? CGFloat(sin(t * 0.45) * 4) : 0
        return GeometryReader { geo in
            ZStack {
                Image(style.assetName)
                    .resizable()
                    .aspectRatio(contentMode: fit ? .fit : .fill)
                    .sakalLife(style.assetName)
                    .frame(width: geo.size.width + (fit ? 0 : 12), height: height + (fit ? 0 : 12))
                    .offset(x: drift, y: -drift * 0.4)
                OzelAmbientParticles(character: style.character, t: t)
                fade
            }
            .frame(width: geo.size.width, height: height)
            .clipped()
        }
    }

    private var fade: some View {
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
}

// MARK: - Arama sahnesi

struct OzelCallBackdrop: View {
    var character: SparkCharacterID
    var quiet: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 20.0, paused: quiet)) { context in
            backdrop(t: quiet ? 0 : context.date.timeIntervalSinceReferenceDate)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func backdrop(t: Double) -> some View {
        let zoom: CGFloat = quiet ? 1.04 : 1.06 + CGFloat(sin(t * 0.6)) * 0.02
        return GeometryReader { geo in
            ZStack {
                Image(character.defaultProfileCoverStyle.assetName)
                    .resizable()
                    .scaledToFill()
                    .sakalLife(character.defaultProfileCoverStyle.assetName)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(zoom)
                    .blur(radius: 6)
                Color(hex: "07080C").opacity(0.45)
                OzelAmbientParticles(character: character, t: t, count: 22)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }
}

struct OzelCallStageView: View {
    var character: SparkCharacterID
    var size: CGFloat
    var quiet: Bool
    var ringing: Bool
    var settled: Bool
    var pose: Int = 0
    var frameStyle: SparkFrameStyle? = nil

    private var animate: Bool { !quiet && ringing && !settled }

    var body: some View {
        TimelineView(.animation(minimumInterval: animate ? 1.0 / 24.0 : 10, paused: !animate)) { context in
            stage(t: animate ? context.date.timeIntervalSinceReferenceDate : 0)
        }
        .frame(width: size * 1.15, height: size * 1.15)
    }

    private func stage(t: Double) -> some View {
        let palette = OzelPalette.of(character)
        let poses = OzelSparkPose.all(for: character)
        let base = OzelSparkPose.resolved(pose, for: character)?.index ?? 0
        let idx = animate && !poses.isEmpty ? (base + Int(t / 1.6)) % poses.count : base
        let asset = poses.isEmpty ? "" : poses[idx].fullAsset
        let bob: CGFloat = animate ? CGFloat(sin(t * 3)) * size * 0.03 : 0
        return ZStack {
            Circle().fill(RadialGradient(colors: palette.background, center: .center, startRadius: 0, endRadius: size * 0.55))
                .frame(width: size * 0.86, height: size * 0.86)
            Image(asset)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .sakalLife(asset)
                .frame(width: SparkFrameMetrics.avatarSide(canvas: size), height: SparkFrameMetrics.avatarSide(canvas: size))
                .offset(y: bob)
                .shadow(color: palette.primary.opacity(0.5), radius: 10)
            SparkFrameArt(style: frameStyle ?? character.defaultFrameStyle, canvas: size)
        }
    }
}

// MARK: - Titreşim simgesi, açılış kutlaması, davet kartı

struct OzelVibrationIcon: View {
    var character: SparkCharacterID
    var side: CGFloat

    var body: some View {
        let palette = OzelPalette.of(character)
        ZStack {
            Circle().fill(LinearGradient(colors: Array(palette.background.suffix(2)), startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().stroke(LinearGradient(colors: palette.accents, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: max(1.4, side * 0.08))
            Image(systemName: OzelPalette.symbol(character))
                .font(.system(size: side * 0.44, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [palette.accent, palette.primary], startPoint: .top, endPoint: .bottom))
                .shadow(color: palette.primary.opacity(0.8), radius: 3)
        }
        .frame(width: side, height: side)
    }
}

struct OzelUnlockCelebration: View {
    var character: SparkCharacterID
    var reduceMotionSetting: Bool
    var onDismiss: () -> Void

    var body: some View {
        let palette = OzelPalette.of(character)
        ZStack {
            Color(hex: "070B13").opacity(0.92).ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(spacing: 18) {
                Label("ÖZEL SPARK AÇILDI!", systemImage: "star.fill")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Color(hex: "07080C"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(LinearGradient(colors: [palette.primary, palette.accent], startPoint: .leading, endPoint: .trailing)))
                OzelProfileBadge(character: character, size: 150, animated: !reduceMotionSetting, interactive: true, frameStyle: character.defaultFrameStyle)
                Text(character.displayName)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color(hex: "E6EDF7"))
                Text(character.tagline)
                    .font(.subheadline)
                    .foregroundStyle(Color(hex: "8A97AD"))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                Button("Harika!") { onDismiss() }
                    .buttonStyle(KODEPrimaryButtonStyle())
                    .frame(maxWidth: 220)
                    .padding(.top, 6)
            }
            .padding(24)
        }
    }
}

struct OzelInviteCardBackground: View {
    var style: SparkInviteCardStyle

    var body: some View {
        Color.clear
            .accessibilityHidden(style == .classic)
    }
}

// MARK: - Gelişim aksesuarları

struct OzelUpgradeOverlay: View {
    var character: SparkCharacterID
    var activeUpgradeIDs: Set<String>
    var size: CGFloat
    var t: TimeInterval

    var body: some View {
        let palette = OzelPalette.of(character)
        let list = SparkCharacterUpgrade.upgrades(for: character)
        ZStack {
            if list.count == 3 {
                if activeUpgradeIDs.contains(list[0].id) {
                    icon(list[0].symbolName, palette.accent, 0.18)
                        .rotationEffect(.degrees(sin(t * 2.2) * 6))
                        .offset(y: -size * 0.56)
                }
                if activeUpgradeIDs.contains(list[1].id) {
                    ForEach(0..<2, id: \.self) { i in
                        icon(list[1].symbolName, palette.secondary, 0.13)
                            .offset(x: (i == 0 ? -1 : 1) * size * 0.5, y: CGFloat(sin(t * 2.4 + Double(i) * 3)) * size * 0.16)
                    }
                }
                if activeUpgradeIDs.contains(list[2].id) {
                    icon(list[2].symbolName, palette.primary, 0.19)
                        .rotationEffect(.degrees(t * 30))
                        .offset(x: size * 0.44, y: size * 0.38)
                }
            }
        }
    }

    private func icon(_ name: String, _ color: Color, _ scale: CGFloat) -> some View {
        Image(systemName: name)
            .font(.system(size: max(10, size * scale), weight: .bold))
            .foregroundStyle(color)
            .shadow(color: color.opacity(0.7), radius: 4)
    }
}

// MARK: - Poz seçici

struct OzelPosePicker: View {
    @EnvironmentObject var model: AppModel
    var character: SparkCharacterID

    var body: some View {
        let owned = model.ownsSparkCharacter(character)
        let selected = model.profile.ozelPose(for: character)
        let frame = owned ? model.profile.frameStyle(for: character) : character.defaultFrameStyle
        VStack(alignment: .leading, spacing: 10) {
            Text("PROFİL POZU")
                .font(KODEType.micro.weight(.bold))
                .foregroundStyle(model.palette.secondary)
                .tracking(0.8)
            HStack(spacing: 8) {
                ForEach(OzelSparkPose.all(for: character)) { pose in
                    tile(pose, active: owned && selected == pose.index, owned: owned, frame: frame)
                }
            }
            if let hint = character.ozelTapEffectLabel {
                Text(hint)
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
        }
    }

    private func tile(_ pose: OzelSparkPose, active: Bool, owned: Bool, frame: SparkFrameStyle) -> some View {
        let accent = OzelPalette.of(character).primary
        return Button {
            model.setOzelPose(pose)
        } label: {
            VStack(spacing: 5) {
                SparkCharacterBadge(character: character, size: 56, animated: false, interactive: false, frameStyle: frame, ozelPose: pose.index, level: model.questState.level)
                    .allowsHitTesting(false)
                Text(pose.title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(owned ? (active ? "Seçili" : "Kullan") : "Kilitli")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(active ? model.palette.accent : model.palette.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(active ? accent.opacity(0.18) : model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(active ? accent : model.palette.hairline, lineWidth: active ? 1.6 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

// MARK: - ÖZEL Lightning şovları

struct LopNudgeShowOverlay: View {
    var burst: NudgeBurstState
    @State private var startedAt = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = max(0, context.date.timeIntervalSince(startedAt))
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let rise = min(1, t / 0.45)
                let tongue = t > 0.7 ? min(1, (t - 0.7) / 0.45) : 0
                let laugh = t > 1.35
                ZStack {
                    LinearGradient(colors: [Color(hex: "0B2230").opacity(0.2), Color(hex: "2DD4BF").opacity(0.35 * rise)], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                    Ellipse()
                        .fill(Color(hex: "2DD4BF").opacity(0.45))
                        .frame(width: w * 1.2, height: 180 + 220 * rise)
                        .offset(y: h * (0.72 - 0.28 * rise))
                    Image(laugh ? "LopFull_kahkaha" : (tongue > 0.2 ? "LopFull_selam" : "LopFull_dil"))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .rotationEffect(.degrees(laugh ? sin(t * 10) * 8 : 0))
                        .offset(y: laugh ? -20 : 40 * (1 - rise))
                    ForEach(0..<10, id: \.self) { i in
                        Circle()
                            .stroke(Color.white.opacity(0.7), lineWidth: 1.5)
                            .frame(width: 10 + CGFloat(i) * 3, height: 10 + CGFloat(i) * 3)
                            .offset(x: CGFloat(i - 5) * 18, y: -40 - CGFloat((t * 40 + Double(i) * 8).truncatingRemainder(dividingBy: 80)))
                            .opacity(tongue)
                    }
                    lightningBanner(burst.name)
                }
                .frame(width: w, height: h)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct MinderNudgeShowOverlay: View {
    var burst: NudgeBurstState
    @State private var startedAt = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = max(0, context.date.timeIntervalSince(startedAt))
            GeometryReader { geo in
                let w = geo.size.width
                let hop = t < 1.2 ? abs(sin(t * 7)) : 0
                let pose = t < 1.15 ? "MinderFull_selam" : (t < 1.7 ? "MinderFull_otur" : "MinderFull_gozkirp")
                let x = t < 1.7 ? -w * 0.35 + CGFloat(min(1, t / 1.15)) * w * 0.7 : w * 0.35 + CGFloat(min(1, (t - 1.7) / 0.5)) * w * 0.4
                ZStack {
                    Color(hex: "5A2A1E").opacity(0.28).ignoresSafeArea()
                    Image(pose)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 210, height: 210)
                        .scaleEffect(x: 1 + hop * 0.08, y: 1 - hop * 0.12)
                        .position(x: w * 0.5 + x * 0.15, y: geo.size.height * 0.48 - hop * 36)
                    lightningBanner(burst.name)
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct SakalNudgeShowOverlay: View {
    var burst: NudgeBurstState
    @State private var startedAt = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = max(0, context.date.timeIntervalSince(startedAt))
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                ZStack {
                    Color(hex: "16261A").opacity(0.32).ignoresSafeArea()
                    Image(t < 1.2 ? "SakalFull_super" : "SakalFull_kahve")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 230, height: 230)
                        .position(x: w * 0.5, y: h * 0.5)
                    ForEach(0..<6, id: \.self) { i in
                        Circle()
                            .fill(Color(hex: "FB923C"))
                            .frame(width: 22, height: 22)
                            .position(
                                x: w * 0.5 + CGFloat(cos(t * 3 + Double(i))) * 90,
                                y: h * 0.42 + CGFloat(sin(t * 4 + Double(i) * 0.7)) * 50
                            )
                    }
                    lightningBanner(burst.name)
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

private func lightningBanner(_ name: String) -> some View {
    VStack {
        Text("\(name) sana Lightning gönderdi ⚡")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color(hex: "E6EDF7"))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color(hex: "07080C").opacity(0.9)))
            .padding(.top, 64)
        Spacer()
    }
}
