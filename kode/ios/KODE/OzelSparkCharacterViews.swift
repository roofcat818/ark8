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
        switch style {
        case .lopLagoon: return [Color(hex: "2DD4BF"), Color(hex: "67E8F9"), Color(hex: "D946EF")]
        case .lopTongue: return [Color(hex: "E879F9"), Color(hex: "D946EF"), Color(hex: "2DD4BF")]
        case .lopZigzag: return [Color(hex: "FDE68A"), Color(hex: "C4B5FD"), Color(hex: "67E8F9")]
        case .minderCushion: return [Color(hex: "F5B544"), Color(hex: "FDE68A"), Color(hex: "E5484D")]
        case .minderLips: return [Color(hex: "F87171"), Color(hex: "E5484D"), Color(hex: "F5B544")]
        case .minderDusk: return [Color(hex: "FB923C"), Color(hex: "F5B544"), Color(hex: "C084FC")]
        case .sakalGrove: return [Color(hex: "FB923C"), Color(hex: "A3E635"), Color(hex: "FDE68A")]
        case .sakalCoffee: return [Color(hex: "FDE68A"), Color(hex: "D6A77A"), Color(hex: "FB923C")]
        case .sakalPurple: return [Color(hex: "C084FC"), Color(hex: "FB923C"), Color(hex: "A3E635")]
        default: return [Color(hex: "2DD4BF"), Color(hex: "F5B544")]
        }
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

    var body: some View {
        let inset = max(3.0, size * 0.085)
        let index = pose ?? model.profile.ozelPose(for: character)
        ZStack {
            OzelCharacterAvatar(
                character: character,
                pose: index,
                size: max(12, size - inset * 2),
                animated: animated,
                interactive: interactive
            )
            OzelFrameRing(style: frameStyle, size: size, animated: animated)
        }
        .frame(width: size, height: size)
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
        let asset = OzelSparkPose.resolved(pose, for: character)?.avatarAsset ?? ""
        let idle = animated ? CGFloat(sin(t * 2.0)) * size * 0.012 : 0
        let hop: CGFloat = (character == .minder && p != nil) ? -abs(CGFloat(sin((p ?? 0) * .pi * 2))) * size * 0.12 : 0
        let wobble: Double = (character == .lop && p != nil) ? sin((p ?? 0) * .pi * 4) * 5 : 0
        let pop: CGFloat = p.map { 1 + 0.08 * CGFloat(sin($0 * .pi)) } ?? 1
        return ZStack {
            Circle().fill(RadialGradient(colors: palette.background, center: .center, startRadius: 0, endRadius: size * 0.6))
            Image(asset)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .sakalLife(asset)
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

    var body: some View {
        let pad = size * 0.16
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 24.0 : 10, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, canvas in
                let painter = OzelFramePainter(center: CGPoint(x: canvas.width / 2, y: canvas.height / 2), size: size, t: t)
                painter.draw(style, in: &ctx)
            }
            .frame(width: size + pad * 2, height: size + pad * 2)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

private struct OzelFramePainter {
    let center: CGPoint
    let size: CGFloat
    let t: Double

    var lineW: CGFloat { max(2.2, size * 0.068) }
    var radius: CGFloat { max(2, (size - lineW * 1.5) / 2) }

    func draw(_ style: SparkFrameStyle, in ctx: inout GraphicsContext) {
        switch style {
        case .lopTentacle: lopTentacle(&ctx)
        case .lopBubble: lopBubble(&ctx)
        case .lopZigzag: lopZigzag(&ctx)
        case .minderLips: minderLips(&ctx)
        case .minderKnit: minderKnit(&ctx)
        case .minderInk: minderInk(&ctx)
        case .sakalMandarin: sakalMandarin(&ctx)
        case .sakalCoffee: sakalCoffee(&ctx)
        case .sakalBeard: sakalBeard(&ctx)
        default: ring(&ctx, radius, ozelColor("2DD4BF"), lineW)
        }
    }

    // MARK: helpers

    func circle(_ r: CGFloat, at c: CGPoint? = nil) -> Path {
        let o = c ?? center
        return Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: r * 2, height: r * 2))
    }

    func ellipse(_ c: CGPoint, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h))
    }

    func ring(_ ctx: inout GraphicsContext, _ r: CGFloat, _ color: Color, _ w: CGFloat) {
        ctx.stroke(circle(r), with: .color(color), lineWidth: w)
    }

    func angular(_ ctx: inout GraphicsContext, _ r: CGFloat, _ hexes: [String], _ w: CGFloat, spin: Double) {
        let gradient = Gradient(colors: hexes.map(ozelColor))
        let shading = GraphicsContext.Shading.conicGradient(gradient, center: center, angle: .degrees(spin))
        ctx.stroke(circle(r), with: shading, lineWidth: w)
    }

    func dashed(_ ctx: inout GraphicsContext, _ r: CGFloat, _ color: Color, _ w: CGFloat, dash: [CGFloat], phase: CGFloat, cap: CGLineCap = .butt) {
        ctx.stroke(circle(r), with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: cap, dash: dash, dashPhase: phase))
    }

    /// 0° sağda, saat yönünde.
    func point(_ deg: Double, _ r: CGFloat) -> CGPoint {
        let a = deg * .pi / 180
        return CGPoint(x: center.x + CGFloat(cos(a)) * r, y: center.y + CGFloat(sin(a)) * r)
    }

    func spin(_ speed: Double) -> Double { (t * speed).truncatingRemainder(dividingBy: 360) }

    func waveRing(_ r: CGFloat, waves: Int, amp: CGFloat, phase: Double, zigzag: Bool = false) -> Path {
        var path = Path()
        let steps = zigzag ? waves * 2 : 160
        for i in 0...steps {
            let u = Double(i) / Double(steps)
            let a = u * .pi * 2
            let off: Double = zigzag ? (i % 2 == 0 ? 1 : -1) : sin(a * Double(waves) + phase)
            let rr = r + amp * CGFloat(off)
            let rot = zigzag ? phase : 0
            let pt = CGPoint(x: center.x + CGFloat(cos(a + rot)) * rr, y: center.y + CGFloat(sin(a + rot)) * rr)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    func arc(_ r: CGFloat, from: Double, to: Double) -> Path {
        var path = Path()
        path.addArc(center: center, radius: r, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        return path
    }

    func rotated(_ ctx: GraphicsContext, at p: CGPoint, deg: Double) -> GraphicsContext {
        var c = ctx
        c.translateBy(x: p.x, y: p.y)
        c.rotate(by: .degrees(deg))
        return c
    }

    // MARK: Dilbaz Löp

    func lopTentacle(_ ctx: inout GraphicsContext) {
        angular(&ctx, radius, ["2DD4BF", "0E7490", "C026D3", "2DD4BF"], lineW, spin: spin(40))
        ring(&ctx, radius - lineW * 0.3, ozelColor("E879F9").opacity(0.8), lineW * 0.25)
        for i in 0..<4 {
            let deg = 45 + Double(i) * 90
            let sway = sin(t * 2 + Double(i)) * 8
            let c = rotated(ctx, at: point(deg, radius), deg: deg + sway)
            let u = size * 0.07
            var curl = Path()
            curl.move(to: CGPoint(x: -u * 0.4, y: 0))
            curl.addCurve(to: CGPoint(x: u * 0.9, y: -u * 0.2), control1: CGPoint(x: u * 0.4, y: u * 0.9), control2: CGPoint(x: u * 1.2, y: u * 0.6))
            curl.addQuadCurve(to: CGPoint(x: u * 0.45, y: -u * 0.1), control: CGPoint(x: u * 0.5, y: -u * 0.7))
            c.stroke(curl, with: .color(ozelColor("0B2230")), style: StrokeStyle(lineWidth: lineW * 1.1, lineCap: .round))
            c.stroke(curl, with: .color(ozelColor("2DD4BF")), style: StrokeStyle(lineWidth: lineW * 0.75, lineCap: .round))
            c.stroke(curl, with: .color(ozelColor("D946EF")), style: StrokeStyle(lineWidth: max(0.6, lineW * 0.2), lineCap: .round))
        }
    }

    func lopBubble(_ ctx: inout GraphicsContext) {
        angular(&ctx, radius, ["67E8F9", "22D3EE", "A855F7", "67E8F9"], lineW * 0.7, spin: 0)
        dashed(&ctx, radius + lineW * 0.55, ozelColor("A5F3FC"), max(1, lineW * 0.35), dash: [size * 0.02, size * 0.05], phase: CGFloat(t * Double(size) * 0.08), cap: .round)
        for i in 0..<12 {
            let deg = Double(i) * 30 + spin(30)
            let d = size * (0.04 + 0.04 * CGFloat(i % 4) / 3)
            let p = point(deg, radius)
            let col = i % 3 == 0 ? ozelColor("E9D5FF") : ozelColor("67E8F9")
            ctx.fill(circle(d / 2, at: p), with: .color(col.opacity(0.25)))
            ctx.stroke(circle(d / 2, at: p), with: .color(col), lineWidth: min(2, max(1, size * 0.012)))
            let h = CGPoint(x: p.x - d * 0.18, y: p.y - d * 0.18)
            ctx.fill(circle(max(0.5, d * 0.12), at: h), with: .color(.white))
        }
    }

    func lopZigzag(_ ctx: inout GraphicsContext) {
        angular(&ctx, radius, ["FDE68A", "C4B5FD", "67E8F9", "F0ABFC", "FDE68A"], lineW * 1.15, spin: spin(30))
        let zig = waveRing(radius, waves: 36, amp: lineW * 0.38, phase: spin(30) * .pi / 180, zigzag: true)
        ctx.stroke(zig, with: .color(ozelColor("111827")), lineWidth: max(0.8, lineW * 0.25))
        let cycle = t.truncatingRemainder(dividingBy: 4)
        let open: CGFloat = cycle > 3.8 ? 0.15 : 1
        var eye = ctx
        let top = point(-90, radius)
        eye.translateBy(x: top.x, y: top.y)
        eye.scaleBy(x: 1, y: open)
        let w = size * 0.2
        let h = size * 0.12
        eye.fill(ellipse(.zero, w, h), with: .color(ozelColor("FDE68A")))
        eye.stroke(ellipse(.zero, w, h), with: .color(ozelColor("111827")), lineWidth: max(0.8, size * 0.012))
        eye.fill(circle(h * 0.38, at: .zero), with: .color(ozelColor("A78BFA")))
        var pupil = Path()
        pupil.move(to: CGPoint(x: -h * 0.1, y: -h * 0.28))
        pupil.addLine(to: CGPoint(x: h * 0.1, y: -h * 0.1))
        pupil.addLine(to: CGPoint(x: -h * 0.1, y: h * 0.1))
        pupil.addLine(to: CGPoint(x: h * 0.1, y: h * 0.28))
        eye.stroke(pupil, with: .color(.black), lineWidth: max(0.8, size * 0.014))
    }

    // MARK: Minder Bey

    func minderLips(_ ctx: inout GraphicsContext) {
        ring(&ctx, radius, ozelColor("3B0D0D"), lineW * 1.45)
        angular(&ctx, radius, ["F87171", "DC2626", "991B1B", "F87171"], lineW * 1.1, spin: 0)
        ring(&ctx, radius, ozelColor("5B1010"), max(0.6, lineW * 0.15))
        let start = spin(25)
        ctx.stroke(arc(radius - lineW * 0.25, from: start, to: start + 36), with: .color(ozelColor("FECACA")), style: StrokeStyle(lineWidth: max(0.8, lineW * 0.25), lineCap: .round))
        var lip = ctx
        let bottom = point(90, radius)
        lip.translateBy(x: bottom.x, y: bottom.y)
        let squish = 1 + 0.18 * CGFloat(max(0, sin(t * 3)))
        lip.scaleBy(x: squish, y: 1)
        let w = size * 0.13
        var shape = Path()
        shape.move(to: CGPoint(x: -w, y: 0))
        shape.addQuadCurve(to: CGPoint(x: 0, y: -w * 0.2), control: CGPoint(x: -w * 0.5, y: -w * 0.7))
        shape.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w * 0.5, y: -w * 0.7))
        shape.addQuadCurve(to: CGPoint(x: -w, y: 0), control: CGPoint(x: 0, y: w * 0.8))
        lip.fill(shape, with: .color(ozelColor("DC2626")))
        lip.stroke(shape, with: .color(ozelColor("3B0D0D")), lineWidth: max(0.8, size * 0.012))
    }

    func minderKnit(_ ctx: inout GraphicsContext) {
        ring(&ctx, radius, ozelColor("7C4A03"), lineW * 1.4)
        ring(&ctx, radius, ozelColor("FBBF24"), lineW * 1.1)
        dashed(&ctx, radius, ozelColor("D97706"), lineW * 1.0, dash: [size * 0.015, size * 0.025], phase: 0)
        ring(&ctx, radius + lineW * 0.6, ozelColor("B91C1C"), max(0.7, lineW * 0.18))
        ring(&ctx, radius - lineW * 0.6, ozelColor("B91C1C"), max(0.7, lineW * 0.18))
        for i in 0..<4 {
            let deg = Double(i) * 90 + spin(12)
            let c = rotated(ctx, at: point(deg, radius), deg: deg)
            let rect = CGRect(x: -lineW * 0.9, y: -lineW * 0.45, width: lineW * 1.8, height: lineW * 0.9)
            let toggle = Path(roundedRect: rect, cornerRadius: lineW * 0.4)
            c.fill(toggle, with: .color(ozelColor("DC2626")))
            c.stroke(toggle, with: .color(ozelColor("7F1D1D")), lineWidth: max(0.6, lineW * 0.15))
        }
    }

    func minderInk(_ ctx: inout GraphicsContext) {
        ring(&ctx, radius, ozelColor("FEF3C7"), lineW * 0.8)
        let ink = ozelColor("3F2A1D")
        let w = max(0.8, lineW * 0.22)
        ctx.stroke(waveRing(radius + lineW * 0.45, waves: 7, amp: lineW * 0.12, phase: 0.4), with: .color(ink), lineWidth: w)
        ctx.stroke(waveRing(radius - lineW * 0.45, waves: 9, amp: lineW * 0.1, phase: 1.7), with: .color(ink), lineWidth: w)
        for i in 0..<11 {
            let deg = -140 + Double(i) * 10
            let sway = sin(t * 2 + Double(i) * 0.6) * 4
            var spike = Path()
            spike.move(to: point(deg, radius + lineW * 0.3))
            spike.addLine(to: point(deg + sway, radius + size * 0.09))
            ctx.stroke(spike, with: .color(ozelColor("FDE68A")), style: StrokeStyle(lineWidth: max(0.8, lineW * 0.3), lineCap: .round))
        }
        for deg in [30.0, 90.0, 150.0] {
            let p = point(deg, radius)
            let r = max(1.5, lineW * 0.6)
            ctx.fill(circle(r, at: p), with: .color(ozelColor("FDE047")))
            ctx.stroke(circle(r, at: p), with: .color(ink), lineWidth: max(0.5, lineW * 0.12))
            ctx.fill(circle(r * 0.45, at: p), with: .color(ozelColor("3B82F6")))
        }
    }

    // MARK: Keyifçi Sakal

    func sakalMandarin(_ ctx: inout GraphicsContext) {
        ring(&ctx, radius, ozelColor("9A3412"), lineW * 1.45)
        ring(&ctx, radius, ozelColor("FFF7ED"), lineW * 1.15)
        let step = 360.0 / 14
        for i in 0..<14 {
            let a = Double(i) * step + spin(15)
            ctx.stroke(arc(radius, from: a, to: a + 22), with: .color(ozelColor("FB923C")), lineWidth: lineW * 0.85)
        }
        let leaf = rotated(ctx, at: point(-90, radius + lineW * 0.4), deg: -30)
        let w = size * 0.14
        var shape = Path()
        shape.move(to: CGPoint(x: -w / 2, y: 0))
        shape.addQuadCurve(to: CGPoint(x: w / 2, y: 0), control: CGPoint(x: 0, y: -w * 0.5))
        shape.addQuadCurve(to: CGPoint(x: -w / 2, y: 0), control: CGPoint(x: 0, y: w * 0.5))
        leaf.fill(shape, with: .color(ozelColor("65A30D")))
        leaf.stroke(shape, with: .color(ozelColor("365314")), lineWidth: max(0.6, size * 0.01))
    }

    func sakalCoffee(_ ctx: inout GraphicsContext) {
        ring(&ctx, radius, ozelColor("451A03"), lineW * 1.25)
        angular(&ctx, radius, ["FEF3C7", "D6A77A", "78350F", "FEF3C7"], lineW * 0.9, spin: 0)
        ctx.stroke(waveRing(radius, waves: 12, amp: lineW * 0.25, phase: t), with: .color(ozelColor("FFFBEB")), lineWidth: max(0.7, lineW * 0.2))
        for i in 0..<3 {
            let u = (t * 0.6 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1)
            let x = center.x + size * (CGFloat(i) - 1) * 0.08
            let y = center.y - radius - lineW * 0.5 - size * 0.04 * CGFloat(u)
            var steam = Path()
            steam.move(to: CGPoint(x: x, y: y))
            steam.addQuadCurve(to: CGPoint(x: x, y: y - size * 0.08), control: CGPoint(x: x + size * 0.03, y: y - size * 0.04))
            ctx.stroke(steam, with: .color(Color.white.opacity(0.75 * (1 - u))), style: StrokeStyle(lineWidth: max(0.8, lineW * 0.25), lineCap: .round))
        }
        for i in 0..<4 {
            let deg = Double(i) * 90 + spin(20)
            let c = rotated(ctx, at: point(deg, radius), deg: deg)
            c.fill(ellipse(.zero, lineW * 1.3, lineW * 0.9), with: .color(ozelColor("5C2E0E")))
            var seam = Path()
            seam.move(to: CGPoint(x: -lineW * 0.5, y: 0))
            seam.addLine(to: CGPoint(x: lineW * 0.5, y: 0))
            c.stroke(seam, with: .color(ozelColor("D6A77A")), lineWidth: max(0.5, lineW * 0.12))
        }
    }

    func sakalBeard(_ ctx: inout GraphicsContext) {
        angular(&ctx, radius, ["C084FC", "7E22CE", "A3E635", "C084FC"], lineW * 0.6, spin: 0)
        let w = max(1, lineW * 0.45)
        ctx.stroke(waveRing(radius, waves: 16, amp: lineW * 0.45, phase: t * 2), with: .color(ozelColor("EA580C")), lineWidth: w)
        ctx.stroke(waveRing(radius, waves: 16, amp: lineW * 0.45, phase: .pi - t * 2), with: .color(ozelColor("FDBA74")), lineWidth: w)
        for side in [-1.0, 1.0] {
            let bob = size * 0.015 * CGFloat(sin(t * 2.4 + side))
            let base = point(-90 + side * 28, radius + size * 0.07)
            let c = rotated(ctx, at: CGPoint(x: base.x, y: base.y + bob), deg: side * 28)
            let u = size * 0.06
            var tuft = Path()
            tuft.move(to: CGPoint(x: -u, y: u * 0.3))
            tuft.addQuadCurve(to: CGPoint(x: u, y: u * 0.3), control: CGPoint(x: 0, y: -u * 1.4))
            tuft.addQuadCurve(to: CGPoint(x: -u, y: u * 0.3), control: CGPoint(x: 0, y: -u * 0.3))
            c.fill(tuft, with: .color(ozelColor("EA580C")))
        }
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
                Image(character.defaultCallWallpaperStyle.assetName)
                    .resizable()
                    .scaledToFill()
                    .sakalLife(character.defaultCallWallpaperStyle.assetName)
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
            OzelFrameRing(style: frameStyle ?? character.defaultFrameStyle, size: size, animated: animate)
            Image(asset)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .sakalLife(asset)
                .frame(width: size * 0.78, height: size * 0.78)
                .offset(y: bob)
                .shadow(color: palette.primary.opacity(0.5), radius: 10)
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
        GeometryReader { geo in
            Image(style.ozelBackgroundAsset ?? "")
                .resizable()
                .scaledToFill()
                .sakalLife(style.ozelBackgroundAsset ?? "")
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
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
                OzelProfileBadge(character: character, size: 56, animated: false, frameStyle: frame, pose: pose.index)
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
