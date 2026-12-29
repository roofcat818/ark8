import SwiftUI

/// Gizlilik, kilit ve geçiş ekranlarının ortak Köz zemini.
struct KozTransitionBackdrop: View {
    var quiet: Bool = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let still = quiet || systemReduceMotion
        TimelineView(.animation(minimumInterval: still ? 60 : 1.0 / 20.0, paused: still)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                draw(&ctx, size, t)
            }
        }
        .background(Koz.ink)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        func glow(_ c: CGPoint, _ r: CGFloat, _ color: Color, _ a: Double) {
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(colors: [color.opacity(a), color.opacity(0)]), center: c, startRadius: 0, endRadius: r))
        }
        let drift = CGFloat(sin(t * 0.5))
        glow(CGPoint(x: w * 0.9 + drift * 12, y: h * 0.08), w * 0.95, Koz.ember, 0.20)
        glow(CGPoint(x: w * 0.05 - drift * 10, y: h * 0.95), w * 0.85, Koz.water, 0.10)
        glow(CGPoint(x: w * 0.5, y: h * 0.46), w * 0.62, Koz.apricot, 0.10 + 0.03 * sin(t * 1.1))
        // Kat izi çerçeveleri
        for i in 0..<3 {
            let side = w * (0.62 + CGFloat(i) * 0.26)
            let rect = CGRect(x: (w - side) / 2, y: h * 0.46 - side / 2, width: side, height: side)
            let path = Koz.fold(side * 0.24, sharp: side * 0.03).path(in: rect)
            ctx.stroke(path, with: .color(Koz.ember.opacity(0.13 - Double(i) * 0.035)), lineWidth: 1)
        }
        // Yükselen köz parçacıkları
        for i in 0..<14 {
            let fi = Double(i)
            let x = CGFloat((fi * 0.618).truncatingRemainder(dividingBy: 1)) * w
            let p = (t * (0.03 + 0.01 * (fi.truncatingRemainder(dividingBy: 3))) + fi * 0.37).truncatingRemainder(dividingBy: 1)
            let y = h * (1 - CGFloat(p))
            let r: CGFloat = 1.2 + CGFloat(i % 3) * 0.6
            let a = sin(p * .pi) * 0.55
            ctx.fill(Path(ellipseIn: CGRect(x: x + CGFloat(sin(t + fi)) * 6, y: y, width: r * 2, height: r * 2)),
                     with: .color((i % 2 == 0 ? Koz.apricot : Koz.ember).opacity(a)))
        }
    }
}

/// Yeni KODE simgesi, Köz yazı tipiyle KODE ve "Uçtan uca şifreli".
struct KozBrandLockup: View {
    var quiet: Bool = false
    var logoSize: CGFloat = 96
    var caption: String? = nil
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let still = quiet || systemReduceMotion
        TimelineView(.animation(minimumInterval: still ? 60 : 1.0 / 20.0, paused: still)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            let pulse = still ? 0.5 : 0.5 + 0.5 * sin(t * 1.2)
            VStack(spacing: 18) {
                ZStack {
                    Koz.fold(logoSize * 0.3, sharp: logoSize * 0.05)
                        .stroke(Koz.emberGradient, lineWidth: 1.2)
                        .frame(width: logoSize * 1.3, height: logoSize * 1.3)
                        .opacity(0.25 + 0.25 * pulse)
                        .scaleEffect(1 + 0.03 * pulse)
                    Image("KODEDefaultPhoto")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: logoSize, height: logoSize)
                        .clipShape(RoundedRectangle(cornerRadius: logoSize * 0.223, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: logoSize * 0.223, style: .continuous).stroke(Koz.lineStrong, lineWidth: 1))
                        .shadow(color: Koz.ember.opacity(0.25 + 0.2 * pulse), radius: 18 + 8 * pulse)
                        .padding(logoSize * 0.15)
                }
                VStack(spacing: 8) {
                    Text("KODE")
                        .font(KozFont.display(30))
                        .tracking(6)
                        .foregroundStyle(Koz.paper)
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Koz.apricot)
                        Text("Uçtan uca şifreli")
                            .font(KozFont.body(12.5, weight: .medium, relativeTo: .caption))
                            .foregroundStyle(Koz.muted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Koz.surface.opacity(0.85)))
                    .overlay(Capsule().stroke(Koz.line, lineWidth: 1))
                    if let caption {
                        Text(caption)
                            .font(KozFont.body(12, relativeTo: .caption))
                            .foregroundStyle(Koz.dim)
                            .padding(.top, 4)
                    }
                }
            }
        }
        .fixedSize()
    }
}
