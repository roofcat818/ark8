import SwiftUI
import UIKit

// MARK: - Keyifçi Sakal canlı katmanı: kahve buharı ve göz hareketleri

struct SakalEye {
    let x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat, iy: CGFloat, ir: CGFloat
    let lid: String, white: String
    let sprite: Int
}

struct SakalCup {
    let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
    let alpha: Double
    /// Çizimdeki sabit buhar silindi; buharın tamamını bu katman çizer.
    var solid = false
}

struct SakalArt {
    let eyes: [SakalEye]
    let cups: [SakalCup]

    static func of(_ asset: String) -> SakalArt? {
        guard asset.hasPrefix("Sakal") else { return nil }
        return table[asset]
    }

    static let table: [String: SakalArt] = [
        "SakalProfileCover": SakalArt(eyes: [SakalEye(x: 0.5550, y: 0.3422, rx: 0.0108, ry: 0.0156, iy: 0.3422, ir: 0.0083, lid: "F3D885", white: "FDD99D", sprite: 0), SakalEye(x: 0.5833, y: 0.3244, rx: 0.0138, ry: 0.0170, iy: 0.3230, ir: 0.0100, lid: "D8CF70", white: "FDE0B0", sprite: 1)], cups: [SakalCup(x: 0.4400, y: 0.3881, w: 0.0283, h: 0.1630, alpha: 1), SakalCup(x: 0.3292, y: 0.5452, w: 0.0360, h: 0.1400, alpha: 1, solid: true)]),
        "SakalFull_kahve": SakalArt(eyes: [SakalEye(x: 0.6095, y: 0.3857, rx: 0.0226, ry: 0.0179, iy: 0.3857, ir: 0.0190, lid: "FAE29D", white: "FADFBB", sprite: 2), SakalEye(x: 0.6667, y: 0.3667, rx: 0.0286, ry: 0.0202, iy: 0.3667, ir: 0.0214, lid: "E3D580", white: "FAE5C2", sprite: 3)], cups: [SakalCup(x: 0.3762, y: 0.4405, w: 0.0571, h: 0.1905, alpha: 1)]),
        "SakalFull_mandalina": SakalArt(eyes: [SakalEye(x: 0.5690, y: 0.3571, rx: 0.0202, ry: 0.0179, iy: 0.3548, ir: 0.0167, lid: "F4AE8E", white: "F3CFA4", sprite: 4), SakalEye(x: 0.6262, y: 0.3500, rx: 0.0262, ry: 0.0190, iy: 0.3476, ir: 0.0190, lid: "DDAAA6", white: "F9DDB2", sprite: 5)], cups: []),
        "SakalFull_super": SakalArt(eyes: [SakalEye(x: 0.5476, y: 0.3381, rx: 0.0179, ry: 0.0155, iy: 0.3357, ir: 0.0167, lid: "E6CF7B", white: "F5DDB4", sprite: 6), SakalEye(x: 0.5952, y: 0.3310, rx: 0.0214, ry: 0.0167, iy: 0.3286, ir: 0.0167, lid: "E4D480", white: "F9E1B9", sprite: 7)], cups: []),
        "SakalPose_dusun": SakalArt(eyes: [SakalEye(x: 0.4437, y: 0.2906, rx: 0.0187, ry: 0.0203, iy: 0.2875, ir: 0.0187, lid: "B9BC76", white: "FFEAC5", sprite: 8), SakalEye(x: 0.5281, y: 0.3063, rx: 0.0250, ry: 0.0234, iy: 0.3031, ir: 0.0219, lid: "BABA70", white: "FDEDD6", sprite: 9)], cups: []),
        "SakalPose_jonglor": SakalArt(eyes: [SakalEye(x: 0.5375, y: 0.3531, rx: 0.0187, ry: 0.0187, iy: 0.3531, ir: 0.0156, lid: "DDD587", white: "FDE3B0", sprite: 10), SakalEye(x: 0.5906, y: 0.3406, rx: 0.0219, ry: 0.0187, iy: 0.3375, ir: 0.0187, lid: "BFC571", white: "F9E9C6", sprite: 11)], cups: []),
        "SakalPose_kizgin": SakalArt(eyes: [SakalEye(x: 0.4656, y: 0.3563, rx: 0.0250, ry: 0.0141, iy: 0.3531, ir: 0.0156, lid: "7B8756", white: "FEE9CD", sprite: 12), SakalEye(x: 0.5844, y: 0.3563, rx: 0.0344, ry: 0.0156, iy: 0.3531, ir: 0.0156, lid: "C4C075", white: "FDF1D9", sprite: 13)], cups: []),
        "SakalPose_selam": SakalArt(eyes: [SakalEye(x: 0.4969, y: 0.3063, rx: 0.0219, ry: 0.0187, iy: 0.3031, ir: 0.0187, lid: "C7C476", white: "F2D8B7", sprite: 14), SakalEye(x: 0.5938, y: 0.3156, rx: 0.0281, ry: 0.0219, iy: 0.3125, ir: 0.0219, lid: "DAC77C", white: "F5DBB9", sprite: 15)], cups: []),
        "SakalPose_sok": SakalArt(eyes: [SakalEye(x: 0.4531, y: 0.3500, rx: 0.0375, ry: 0.0469, iy: 0.3531, ir: 0.0187, lid: "A1A864", white: "FFFDF5", sprite: 16), SakalEye(x: 0.5781, y: 0.3531, rx: 0.0406, ry: 0.0437, iy: 0.3594, ir: 0.0187, lid: "8A935D", white: "FEFBF1", sprite: 17)], cups: []),
        "SakalPose_uyku": SakalArt(eyes: [SakalEye(x: 0.4313, y: 0.3875, rx: 0.0250, ry: 0.0156, iy: 0.3812, ir: 0.0156, lid: "CCC575", white: "F6DEC1", sprite: 18), SakalEye(x: 0.5437, y: 0.3906, rx: 0.0344, ry: 0.0172, iy: 0.3844, ir: 0.0156, lid: "DCCD7B", white: "FDEBCF", sprite: 19)], cups: []),
        "SakalAvatar_kahve": SakalArt(eyes: [SakalEye(x: 0.6407, y: 0.4373, rx: 0.0262, ry: 0.0207, iy: 0.4373, ir: 0.0208, lid: "FAE299", white: "FADDB6", sprite: 20), SakalEye(x: 0.7069, y: 0.4152, rx: 0.0331, ry: 0.0235, iy: 0.4152, ir: 0.0255, lid: "E6D781", white: "FAE7C5", sprite: 21)], cups: [SakalCup(x: 0.3702, y: 0.5008, w: 0.0662, h: 0.2208, alpha: 1)]),
        "SakalPose_kahve": SakalArt(eyes: [SakalEye(x: 0.6141, y: 0.3824, rx: 0.0241, ry: 0.0190, iy: 0.3824, ir: 0.0219, lid: "FAE299", white: "F8D1A6", sprite: 22), SakalEye(x: 0.6750, y: 0.3621, rx: 0.0305, ry: 0.0216, iy: 0.3621, ir: 0.0219, lid: "E8D882", white: "FBE3BB", sprite: 23)], cups: [SakalCup(x: 0.3652, y: 0.4408, w: 0.0609, h: 0.2031, alpha: 1)]),
        "SakalAlanAvatar_0": SakalArt(eyes: [SakalEye(x: 0.6143, y: 0.4682, rx: 0.0210, ry: 0.0166, iy: 0.4682, ir: 0.0187, lid: "FAE49F", white: "F8D8AC", sprite: 24), SakalEye(x: 0.6674, y: 0.4506, rx: 0.0265, ry: 0.0188, iy: 0.4506, ir: 0.0219, lid: "E7D781", white: "FAE5BD", sprite: 25)], cups: [SakalCup(x: 0.3978, y: 0.5190, w: 0.0530, h: 0.1767, alpha: 1)]),
        "SakalAlanAvatar_1": SakalArt(eyes: [SakalEye(x: 0.6144, y: 0.4686, rx: 0.0215, ry: 0.0170, iy: 0.4686, ir: 0.0187, lid: "FAE196", white: "F6D8B1", sprite: 26), SakalEye(x: 0.6687, y: 0.4505, rx: 0.0272, ry: 0.0193, iy: 0.4505, ir: 0.0219, lid: "E2D583", white: "FBE7BB", sprite: 27)], cups: [SakalCup(x: 0.3923, y: 0.5207, w: 0.0544, h: 0.1812, alpha: 1)]),
        "SakalAlanAvatar_2": SakalArt(eyes: [SakalEye(x: 0.6143, y: 0.4682, rx: 0.0210, ry: 0.0166, iy: 0.4682, ir: 0.0187, lid: "FAE49F", white: "F8D8AC", sprite: 28), SakalEye(x: 0.6674, y: 0.4506, rx: 0.0265, ry: 0.0188, iy: 0.4506, ir: 0.0219, lid: "E7D781", white: "FAE5BD", sprite: 29)], cups: [SakalCup(x: 0.3978, y: 0.5190, w: 0.0530, h: 0.1767, alpha: 1)]),
        "SakalAlanAvatar_3": SakalArt(eyes: [SakalEye(x: 0.6088, y: 0.4718, rx: 0.0206, ry: 0.0162, iy: 0.4718, ir: 0.0187, lid: "FAE197", white: "F5D3A1", sprite: 30), SakalEye(x: 0.6607, y: 0.4544, rx: 0.0260, ry: 0.0184, iy: 0.4544, ir: 0.0187, lid: "E0D583", white: "FBE6B9", sprite: 31)], cups: [SakalCup(x: 0.3965, y: 0.5216, w: 0.0520, h: 0.1732, alpha: 1)]),
        "SakalAlanAvatar_static": SakalArt(eyes: [SakalEye(x: 0.6143, y: 0.4682, rx: 0.0210, ry: 0.0166, iy: 0.4682, ir: 0.0187, lid: "FAE49F", white: "F8D8AC", sprite: 32), SakalEye(x: 0.6674, y: 0.4506, rx: 0.0265, ry: 0.0188, iy: 0.4506, ir: 0.0219, lid: "E7D781", white: "FAE5BD", sprite: 33)], cups: [SakalCup(x: 0.3978, y: 0.5190, w: 0.0530, h: 0.1767, alpha: 1)]),
        "SakalCallWallpaper": SakalArt(eyes: [SakalEye(x: 0.6216, y: 0.1822, rx: 0.0155, ry: 0.0071, iy: 0.1822, ir: 0.0122, lid: "E1CB72", white: "F3CC8F", sprite: 34), SakalEye(x: 0.6622, y: 0.1742, rx: 0.0197, ry: 0.0077, iy: 0.1735, ir: 0.0144, lid: "CCC36D", white: "F5D29C", sprite: 35)], cups: [SakalCup(x: 0.4631, y: 0.2053, w: 0.0402, h: 0.0732, alpha: 1), SakalCup(x: 0.3058, y: 0.2758, w: 0.0510, h: 0.0640, alpha: 1, solid: true)]),
        "SakalInviteCard_0": SakalArt(eyes: [SakalEye(x: 0.8535, y: 0.5642, rx: 0.0085, ry: 0.0134, iy: 0.5642, ir: 0.0075, lid: "615935", white: "635738", sprite: 36), SakalEye(x: 0.8750, y: 0.5499, rx: 0.0107, ry: 0.0152, iy: 0.5499, ir: 0.0088, lid: "645C35", white: "706442", sprite: 37)], cups: [SakalCup(x: 0.7659, y: 0.6053, w: 0.0215, h: 0.1431, alpha: 0.6), SakalCup(x: 0.4396, y: 0.3755, w: 0.0283, h: 0.1830, alpha: 0.35), SakalCup(x: 0.3290, y: 0.5519, w: 0.0333, h: 0.1331, alpha: 0.7)]),
        "SakalInviteCard_1": SakalArt(eyes: [SakalEye(x: 0.8383, y: 0.5427, rx: 0.0076, ry: 0.0134, iy: 0.5409, ir: 0.0075, lid: "594139", white: "5D4B32", sprite: 38), SakalEye(x: 0.8598, y: 0.5373, rx: 0.0098, ry: 0.0143, iy: 0.5355, ir: 0.0075, lid: "54433D", white: "655239", sprite: 39)], cups: [SakalCup(x: 0.4479, y: 0.3552, w: 0.0262, h: 0.1692, alpha: 0.35), SakalCup(x: 0.3456, y: 0.5182, w: 0.0308, h: 0.1231, alpha: 0.7)]),
        "SakalInviteCard_2": SakalArt(eyes: [SakalEye(x: 0.8303, y: 0.5284, rx: 0.0067, ry: 0.0116, iy: 0.5266, ir: 0.0063, lid: "727549", white: "706D3E", sprite: 40), SakalEye(x: 0.8482, y: 0.5230, rx: 0.0080, ry: 0.0125, iy: 0.5212, ir: 0.0075, lid: "564F3C", white: "615542", sprite: 41)], cups: [SakalCup(x: 0.4492, y: 0.3575, w: 0.0261, h: 0.1690, alpha: 0.35), SakalCup(x: 0.3470, y: 0.5203, w: 0.0307, h: 0.1229, alpha: 0.7)]),
        "SakalAvatar_mandalina": SakalArt(eyes: [SakalEye(x: 0.5934, y: 0.4040, rx: 0.0235, ry: 0.0207, iy: 0.4013, ir: 0.0208, lid: "F3B08D", white: "F7D2A7", sprite: 42), SakalEye(x: 0.6596, y: 0.3957, rx: 0.0304, ry: 0.0221, iy: 0.3930, ir: 0.0231, lid: "DEACA5", white: "F9DDB2", sprite: 43)], cups: []),
        "SakalPose_mandalina": SakalArt(eyes: [SakalEye(x: 0.5710, y: 0.3516, rx: 0.0210, ry: 0.0186, iy: 0.3491, ir: 0.0187, lid: "F5B094", white: "F0CC9A", sprite: 44), SakalEye(x: 0.6303, y: 0.3441, rx: 0.0272, ry: 0.0198, iy: 0.3417, ir: 0.0219, lid: "D7A3A5", white: "F9DAB2", sprite: 45)], cups: []),
        "SakalAvatar_super": SakalArt(eyes: [SakalEye(x: 0.5686, y: 0.3819, rx: 0.0207, ry: 0.0179, iy: 0.3792, ir: 0.0185, lid: "E4D079", white: "F8E8C3", sprite: 46), SakalEye(x: 0.6238, y: 0.3737, rx: 0.0248, ry: 0.0193, iy: 0.3709, ir: 0.0208, lid: "E9D881", white: "FCEBC9", sprite: 47)], cups: []),
        "SakalPose_super": SakalArt(eyes: [SakalEye(x: 0.5487, y: 0.3318, rx: 0.0186, ry: 0.0161, iy: 0.3293, ir: 0.0187, lid: "E2CA71", white: "F1D0A6", sprite: 48), SakalEye(x: 0.5982, y: 0.3243, rx: 0.0223, ry: 0.0173, iy: 0.3219, ir: 0.0187, lid: "E4D27E", white: "F8E3BD", sprite: 49)], cups: []),
    ]
}

enum SakalIrisSprites {
    static let all: [Image] = {
        guard let sheet = UIImage(named: "SakalIrisSheet")?.cgImage else { return [] }
        let side = sheet.width / 8
        guard side > 0 else { return [] }
        return (0..<64).map { i in
            let rect = CGRect(x: (i % 8) * side, y: (i / 8) * side, width: side, height: side)
            if let cg = sheet.cropping(to: rect) { return Image(decorative: cg, scale: 1) }
            return Image(uiImage: UIImage())
        }
    }()
}

extension View {
    /// Görselin hemen ardından (scaledToFit/scaledToFill sonrası) eklenir; Sakal dışı görsellerde etkisizdir.
    @ViewBuilder
    func sakalLife(_ asset: String) -> some View {
        if let art = SakalArt.of(asset) {
            overlay { SakalLifeOverlay(art: art) }
        } else {
            self
        }
    }
}

private struct SakalReduceMotionKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var sakalReduceMotion: Bool {
        get { self[SakalReduceMotionKey.self] }
        set { self[SakalReduceMotionKey.self] = newValue }
    }
}

struct SakalLifeOverlay: View {
    let art: SakalArt
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.sakalReduceMotion) private var appReduceMotion
    @Environment(\.kodePauseMotion) private var pauseMotion
    @State private var seed = Double.random(in: 0..<1000)

    var body: some View {
        if systemReduceMotion || appReduceMotion || pauseMotion {
            Canvas { ctx, size in
                drawSteam(&ctx, size, 0.6, onlySolid: true)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    drawEyes(&ctx, size, t)
                    drawSteam(&ctx, size, t)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func hash(_ n: Double) -> Double {
        let v = sin(n * 12.9898 + seed * 78.233) * 43758.5453
        return v - floor(v)
    }

    /// Her 3,4 saniyelik dilimde rastgele bir anda bakış veya göz kırpma.
    private func eyeState(_ t: Double) -> (gaze: CGFloat, blink: CGFloat) {
        let slot = 3.4
        let shifted = t + seed
        let index = floor(shifted / slot)
        let local = shifted - index * slot
        let start = 0.2 + hash(index) * 1.2
        let p = local - start
        guard p >= 0 else { return (0, 0) }
        let kind = hash(index + 0.37)
        if kind < 0.4 {
            let d = 0.28
            if p < d { return (0, CGFloat(sin(p / d * .pi))) }
            if kind < 0.15, p > 0.36, p < 0.36 + d { return (0, CGFloat(sin((p - 0.36) / d * .pi))) }
            return (0, 0)
        }
        let dir: Double = kind < 0.7 ? -1 : 1
        let total = 1.7
        guard p < total else { return (0, 0) }
        let ramp = min(1, min(p / 0.18, (total - p) / 0.22))
        let eased = ramp * ramp * (3 - 2 * ramp)
        return (CGFloat(dir * eased), 0)
    }

    private func drawEyes(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let state = eyeState(t)
        guard state.gaze != 0 || state.blink > 0.02 else { return }
        let sprites = SakalIrisSprites.all
        for eye in art.eyes {
            let c = CGPoint(x: eye.x * size.width, y: eye.y * size.height)
            let rx = eye.rx * size.width, ry = eye.ry * size.height
            guard rx > 0.6 else { continue }
            let rect = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
            if state.gaze != 0 {
                var inner = ctx
                inner.clip(to: Path(ellipseIn: rect))
                inner.opacity = Double(min(1, abs(state.gaze) * 2.5))
                let white = Color(hex: eye.white)
                inner.fill(Path(rect), with: .linearGradient(Gradient(colors: [white.opacity(0.82), white]), startPoint: CGPoint(x: c.x, y: rect.minY), endPoint: CGPoint(x: c.x, y: c.y)))
                let ir = eye.ir * size.width
                let travel = max(rx - ir * 0.75, rx * 0.2)
                let ix = c.x + state.gaze * travel
                let iy = eye.iy * size.height
                if sprites.indices.contains(eye.sprite) {
                    inner.draw(sprites[eye.sprite], in: CGRect(x: ix - ir, y: iy - ir, width: ir * 2, height: ir * 2))
                }
                inner.stroke(Path(ellipseIn: rect), with: .color(Color.black.opacity(0.28)), lineWidth: max(0.5, ry * 0.22))
            }
            if state.blink > 0.02 {
                let lidRect = rect.insetBy(dx: -rx * 0.1, dy: -ry * 0.14)
                var lid = ctx
                lid.clip(to: Path(ellipseIn: lidRect))
                let h = lidRect.height * min(1, state.blink * 1.15)
                let color = Color(hex: eye.lid)
                lid.fill(Path(CGRect(x: lidRect.minX, y: lidRect.minY, width: lidRect.width, height: h)),
                         with: .linearGradient(Gradient(colors: [color, color.opacity(0.9)]), startPoint: CGPoint(x: c.x, y: lidRect.minY), endPoint: CGPoint(x: c.x, y: lidRect.maxY)))
                let edgeY = min(lidRect.minY + h, c.y + ry * 0.15)
                var lash = Path()
                lash.move(to: CGPoint(x: c.x - rx * 0.85, y: edgeY - ry * 0.1))
                lash.addQuadCurve(to: CGPoint(x: c.x + rx * 0.85, y: edgeY - ry * 0.1), control: CGPoint(x: c.x, y: edgeY + ry * 0.45))
                lid.stroke(lash, with: .color(Color(hex: "2E2018").opacity(0.85)), style: StrokeStyle(lineWidth: max(0.6, ry * 0.2), lineCap: .round))
            }
        }
    }

    private func drawSteam(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, onlySolid: Bool = false) {
        for (index, cup) in art.cups.enumerated() where !onlySolid || cup.solid {
            let boost = cup.solid ? 1.9 : 1.0
            let base = CGPoint(x: cup.x * size.width, y: cup.y * size.height)
            let w = max(2, cup.w * size.width)
            let h = max(6, cup.h * size.height)
            let phase = t * 1.6 + Double(index) * 1.9 + seed
            // Yükselen yumuşak buhar bulutları
            for i in 0..<6 {
                let p = (t * 0.32 + Double(i) / 6 + Double(index) * 0.23).truncatingRemainder(dividingBy: 1)
                let q = CGFloat(p)
                let sway = CGFloat(sin(p * 5.2 + phase)) * w * (0.12 + 0.3 * q)
                let center = CGPoint(x: base.x + sway, y: base.y - h * q)
                let r = w * (0.16 + 0.3 * q)
                let a = min(1, sin(p * .pi) * 0.32 * cup.alpha * boost)
                ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [Color.white.opacity(a), Color.white.opacity(0)]), center: center, startRadius: 0, endRadius: r))
            }
            // Kıvrılarak yükselen ince buhar şeritleri
            for j in 0..<(cup.solid ? 3 : 2) {
                var path = Path()
                let steps = 14
                for s in 0...steps {
                    let q = CGFloat(s) / CGFloat(steps)
                    let wave = CGFloat(sin(Double(q) * 6.0 - phase * 1.4 + Double(j) * 2.4)) * w * (0.06 + 0.32 * q)
                    let pt = CGPoint(x: base.x + wave + (j == 0 ? -1 : 1) * w * 0.08 * q, y: base.y - h * q)
                    if s == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                let grad = Gradient(stops: [
                    .init(color: Color.white.opacity(0), location: 0),
                    .init(color: Color.white.opacity(min(1, 0.42 * cup.alpha * boost)), location: 0.18),
                    .init(color: Color.white.opacity(min(1, 0.22 * cup.alpha * boost)), location: 0.6),
                    .init(color: Color.white.opacity(0), location: 1)
                ])
                let shading = GraphicsContext.Shading.linearGradient(grad, startPoint: base, endPoint: CGPoint(x: base.x, y: base.y - h))
                ctx.stroke(path, with: shading, style: StrokeStyle(lineWidth: max(0.8, w * (j == 0 ? (cup.solid ? 0.2 : 0.16) : 0.1)), lineCap: .round, lineJoin: .round))
            }
        }
    }
}
