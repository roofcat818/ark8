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
        "SakalProfileCover": SakalArt(eyes: [SakalEye(x: 0.5550, y: 0.3422, rx: 0.0108, ry: 0.0156, iy: 0.3422, ir: 0.0083, lid: "F3D885", white: "FDD99D", sprite: 0), SakalEye(x: 0.5833, y: 0.3244, rx: 0.0138, ry: 0.0170, iy: 0.3230, ir: 0.0100, lid: "D8CF70", white: "FDE0B0", sprite: 1)], cups: [SakalCup(x: 0.4400, y: 0.3881, w: 0.0283, h: 0.1630, alpha: 1)]),
        "SakalPose_dusun": SakalArt(eyes: [SakalEye(x: 0.455, y: 0.355, rx: 0.012, ry: 0.010, iy: 0.355, ir: 0.010, lid: "E8C98A", white: "F6D7A8", sprite: 8), SakalEye(x: 0.505, y: 0.348, rx: 0.014, ry: 0.011, iy: 0.348, ir: 0.011, lid: "E8C98A", white: "F6D7A8", sprite: 9)], cups: []),
        "SakalPose_jonglor": SakalArt(eyes: [SakalEye(x: 0.5375, y: 0.3531, rx: 0.0187, ry: 0.0187, iy: 0.3531, ir: 0.0156, lid: "DDD587", white: "FDE3B0", sprite: 10), SakalEye(x: 0.5906, y: 0.3406, rx: 0.0219, ry: 0.0187, iy: 0.3375, ir: 0.0187, lid: "BFC571", white: "F9E9C6", sprite: 11)], cups: []),
        "SakalPose_selam": SakalArt(eyes: [SakalEye(x: 0.430, y: 0.355, rx: 0.012, ry: 0.010, iy: 0.355, ir: 0.010, lid: "E8C98A", white: "F6D7A8", sprite: 14), SakalEye(x: 0.478, y: 0.348, rx: 0.014, ry: 0.011, iy: 0.348, ir: 0.011, lid: "E8C98A", white: "F6D7A8", sprite: 15)], cups: []),
        "SakalPose_kahve": SakalArt(eyes: [SakalEye(x: 0.6141, y: 0.3824, rx: 0.0241, ry: 0.0190, iy: 0.3824, ir: 0.0219, lid: "FAE299", white: "F8D1A6", sprite: 22), SakalEye(x: 0.6750, y: 0.3621, rx: 0.0305, ry: 0.0216, iy: 0.3621, ir: 0.0219, lid: "E8D882", white: "FBE3BB", sprite: 23)], cups: [SakalCup(x: 0.3652, y: 0.4408, w: 0.0609, h: 0.2031, alpha: 1)]),
        "SakalCallWallpaper": SakalArt(eyes: [SakalEye(x: 0.6216, y: 0.1822, rx: 0.0155, ry: 0.0071, iy: 0.1822, ir: 0.0122, lid: "E1CB72", white: "F3CC8F", sprite: 34), SakalEye(x: 0.6622, y: 0.1742, rx: 0.0197, ry: 0.0077, iy: 0.1735, ir: 0.0144, lid: "CCC36D", white: "F5D29C", sprite: 35)], cups: [SakalCup(x: 0.4631, y: 0.2053, w: 0.0402, h: 0.0732, alpha: 1)]),
        "SakalInviteCard_0": SakalArt(eyes: [SakalEye(x: 0.8535, y: 0.5642, rx: 0.0085, ry: 0.0134, iy: 0.5642, ir: 0.0075, lid: "615935", white: "635738", sprite: 36), SakalEye(x: 0.8750, y: 0.5499, rx: 0.0107, ry: 0.0152, iy: 0.5499, ir: 0.0088, lid: "645C35", white: "706442", sprite: 37)], cups: [SakalCup(x: 0.7659, y: 0.6053, w: 0.0215, h: 0.1431, alpha: 0.6), SakalCup(x: 0.4396, y: 0.3755, w: 0.0283, h: 0.1830, alpha: 0.35)]),
        "SakalInviteCard_1": SakalArt(eyes: [SakalEye(x: 0.8383, y: 0.5427, rx: 0.0076, ry: 0.0134, iy: 0.5409, ir: 0.0075, lid: "594139", white: "5D4B32", sprite: 38), SakalEye(x: 0.8598, y: 0.5373, rx: 0.0098, ry: 0.0143, iy: 0.5355, ir: 0.0075, lid: "54433D", white: "655239", sprite: 39)], cups: [SakalCup(x: 0.4479, y: 0.3552, w: 0.0262, h: 0.1692, alpha: 0.35)]),
        "SakalInviteCard_2": SakalArt(eyes: [SakalEye(x: 0.8303, y: 0.5284, rx: 0.0067, ry: 0.0116, iy: 0.5266, ir: 0.0063, lid: "727549", white: "706D3E", sprite: 40), SakalEye(x: 0.8482, y: 0.5230, rx: 0.0080, ry: 0.0125, iy: 0.5212, ir: 0.0075, lid: "564F3C", white: "615542", sprite: 41)], cups: [SakalCup(x: 0.4492, y: 0.3575, w: 0.0261, h: 0.1690, alpha: 0.35)]),
        "SakalPose_mandalina": SakalArt(eyes: [SakalEye(x: 0.5710, y: 0.3516, rx: 0.0210, ry: 0.0186, iy: 0.3491, ir: 0.0187, lid: "F5B094", white: "F0CC9A", sprite: 44), SakalEye(x: 0.6303, y: 0.3441, rx: 0.0272, ry: 0.0198, iy: 0.3417, ir: 0.0219, lid: "D7A3A5", white: "F9DAB2", sprite: 45)], cups: []),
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
        } else if let eyes = SparkEyeArt.of(asset) {
            overlay { SparkEyeLifeOverlay(eyes: eyes) }
        } else {
            self
        }
    }
}

/// Occasional blink and glance for Spark avatars other than Sakal.
/// Coordinates are fractions of the drawn image, same overlay slot as Sakal.
struct SparkEye {
    var x: CGFloat
    var y: CGFloat
    var rx: CGFloat
    var ry: CGFloat
    var lid: String
    var white: String
    var pupil: String
}

enum SparkEyeArt {
    static func of(_ asset: String) -> [SparkEye]? { table[asset] }

    private static func pair(_ a: SparkEye, _ b: SparkEye) -> [SparkEye] { [a, b] }

    static let table: [String: [SparkEye]] = [
        "MistikAvatar_static": pair(
            SparkEye(x: 0.348, y: 0.318, rx: 0.058, ry: 0.056, lid: "1C4E5C", white: "FFEDE0", pupil: "1A120E"),
            SparkEye(x: 0.652, y: 0.352, rx: 0.058, ry: 0.052, lid: "1C4E5C", white: "FEEBDD", pupil: "1A120E")
        ),
        "DumanAvatar_static": pair(
            SparkEye(x: 0.397, y: 0.302, rx: 0.036, ry: 0.028, lid: "F0B48A", white: "FFF6EA", pupil: "2A1030"),
            SparkEye(x: 0.544, y: 0.306, rx: 0.036, ry: 0.028, lid: "E8A878", white: "FFF6EA", pupil: "2A1030")
        ),
        "DumanAvatar_0": pair(
            SparkEye(x: 0.397, y: 0.302, rx: 0.036, ry: 0.028, lid: "F0B48A", white: "FFF6EA", pupil: "2A1030"),
            SparkEye(x: 0.544, y: 0.306, rx: 0.036, ry: 0.028, lid: "E8A878", white: "FFF6EA", pupil: "2A1030")
        ),
        "PeraAvatar_static": [
            SparkEye(x: 0.422, y: 0.354, rx: 0.036, ry: 0.044, lid: "F3C2B4", white: "FFF8F2", pupil: "1A1210"),
            SparkEye(x: 0.567, y: 0.352, rx: 0.036, ry: 0.044, lid: "F3C2B4", white: "FFF8F2", pupil: "1A1210"),
            SparkEye(x: 0.423, y: 0.540, rx: 0.028, ry: 0.030, lid: "F3C2B4", white: "FFF8F2", pupil: "1A1210"),
            SparkEye(x: 0.566, y: 0.538, rx: 0.028, ry: 0.030, lid: "F3C2B4", white: "FFF8F2", pupil: "1A1210")
        ],
        "PeraAvatar_0": [
            SparkEye(x: 0.422, y: 0.354, rx: 0.036, ry: 0.044, lid: "F3C2B4", white: "FFF8F2", pupil: "1A1210"),
            SparkEye(x: 0.567, y: 0.352, rx: 0.036, ry: 0.044, lid: "F3C2B4", white: "FFF8F2", pupil: "1A1210"),
            SparkEye(x: 0.423, y: 0.540, rx: 0.028, ry: 0.030, lid: "F3C2B4", white: "FFF8F2", pupil: "1A1210"),
            SparkEye(x: 0.566, y: 0.538, rx: 0.028, ry: 0.030, lid: "F3C2B4", white: "FFF8F2", pupil: "1A1210")
        ],
        "KaptanAvatar_static": pair(
            SparkEye(x: 0.405, y: 0.600, rx: 0.068, ry: 0.064, lid: "E7C2A4", white: "F4FFFC", pupil: "1C1814"),
            SparkEye(x: 0.601, y: 0.567, rx: 0.060, ry: 0.058, lid: "E7C2A4", white: "F4FFFC", pupil: "1C1814")
        ),
        "KaptanFrameAvatar_0": pair(
            SparkEye(x: 0.405, y: 0.600, rx: 0.068, ry: 0.064, lid: "E7C2A4", white: "F4FFFC", pupil: "1C1814"),
            SparkEye(x: 0.601, y: 0.567, rx: 0.060, ry: 0.058, lid: "E7C2A4", white: "F4FFFC", pupil: "1C1814")
        ),
        "LopAvatar_dil": [
            SparkEye(x: 0.378, y: 0.458, rx: 0.040, ry: 0.040, lid: "149E98", white: "F7FFFE", pupil: "1A120C"),
            SparkEye(x: 0.560, y: 0.302, rx: 0.030, ry: 0.026, lid: "149E98", white: "FDFEFC", pupil: "1A120C"),
            SparkEye(x: 0.634, y: 0.601, rx: 0.022, ry: 0.026, lid: "149E98", white: "F6E8D7", pupil: "1A120C")
        ],
        "LopAvatar_selam": [
            SparkEye(x: 0.355, y: 0.300, rx: 0.052, ry: 0.046, lid: "149E98", white: "F4FBFF", pupil: "1A120C"),
            SparkEye(x: 0.318, y: 0.545, rx: 0.036, ry: 0.034, lid: "149E98", white: "FFF8F0", pupil: "1A120C"),
            SparkEye(x: 0.588, y: 0.418, rx: 0.030, ry: 0.030, lid: "149E98", white: "FFFFFF", pupil: "1A120C")
        ],
        "MinderAvatar_otur": pair(
            SparkEye(x: 0.291, y: 0.475, rx: 0.024, ry: 0.024, lid: "F0C27A", white: "F4FBFF", pupil: "1A2830"),
            SparkEye(x: 0.602, y: 0.373, rx: 0.028, ry: 0.026, lid: "F0C27A", white: "F4F9FD", pupil: "1A2830")
        ),
        "MinderAvatar_selam": pair(
            SparkEye(x: 0.250, y: 0.556, rx: 0.024, ry: 0.022, lid: "F0C27A", white: "FFFFFF", pupil: "1A2830"),
            SparkEye(x: 0.537, y: 0.430, rx: 0.028, ry: 0.024, lid: "F0C27A", white: "F4FBFF", pupil: "1A2830")
        )
    ]
}

struct SparkEyeLifeOverlay: View {
    let eyes: [SparkEye]
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.sakalReduceMotion) private var appReduceMotion
    @Environment(\.kodePauseMotion) private var pauseMotion
    @State private var seed = Double.random(in: 0..<1000)

    var body: some View {
        if systemReduceMotion || appReduceMotion || pauseMotion {
            Color.clear.allowsHitTesting(false).accessibilityHidden(true)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 10.0)) { context in
                let state = eyeState(context.date.timeIntervalSinceReferenceDate)
                Canvas { ctx, size in
                    guard state.gaze != 0 || state.blink > 0.02 else { return }
                    draw(&ctx, size, state)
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

    private func eyeState(_ t: Double) -> (gaze: CGFloat, blink: CGFloat) {
        let slot = 3.6
        let shifted = t + seed
        let index = floor(shifted / slot)
        let local = shifted - index * slot
        let start = 0.25 + hash(index) * 1.1
        let p = local - start
        guard p >= 0 else { return (0, 0) }
        let kind = hash(index + 0.37)
        if kind < 0.45 {
            let d = 0.26
            if p < d { return (0, CGFloat(sin(p / d * .pi))) }
            return (0, 0)
        }
        let dir: Double = kind < 0.72 ? -1 : 1
        let total = 1.5
        guard p < total else { return (0, 0) }
        let ramp = min(1, min(p / 0.16, (total - p) / 0.2))
        let eased = ramp * ramp * (3 - 2 * ramp)
        return (CGFloat(dir * eased), 0)
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ state: (gaze: CGFloat, blink: CGFloat)) {
        for eye in eyes {
            let c = CGPoint(x: eye.x * size.width, y: eye.y * size.height)
            let rx = eye.rx * size.width
            let ry = eye.ry * size.height
            guard rx > 0.8, ry > 0.8 else { continue }
            let rect = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
            if state.gaze != 0 {
                var inner = ctx
                inner.clip(to: Path(ellipseIn: rect))
                inner.fill(Path(ellipseIn: rect), with: .color(Color(hex: eye.white)))
                let pr = min(rx, ry) * 0.42
                let travel = max(rx - pr * 1.15, rx * 0.18)
                let pupil = CGRect(x: c.x + state.gaze * travel - pr, y: c.y - pr, width: pr * 2, height: pr * 2)
                inner.fill(Path(ellipseIn: pupil), with: .color(Color(hex: eye.pupil)))
            }
            if state.blink > 0.02 {
                var lid = ctx
                lid.clip(to: Path(ellipseIn: rect.insetBy(dx: -rx * 0.06, dy: -ry * 0.08)))
                let h = rect.height * min(1, state.blink * 1.12)
                lid.fill(
                    Path(CGRect(x: rect.minX - 1, y: rect.minY - 1, width: rect.width + 2, height: h)),
                    with: .color(Color(hex: eye.lid))
                )
            }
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
