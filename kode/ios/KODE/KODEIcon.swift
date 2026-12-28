import SwiftUI
import UIKit

enum KODEIconKind: String {
    case sohbetler
    case kisiler
    case akis
    case alanlar
    case profil
    case plus
    case phone
    case bell
    case bolt
    case invite
    case settings
    case voiceWave
    case mic
    case micOff
    case speaker
    case speakerOff
    case camera
    case cameraOff
    case sit
    case leave
    case chevronDown
    case music
    case lightning
    case world
    case sparkla
    case search
}

enum KODEIconStyle {
    case line
    case chrome
}

struct KODEIcon: View {
    var kind: KODEIconKind
    var size: CGFloat = 20
    var stroke: CGFloat = 1.85
    var style: KODEIconStyle = .line

    var body: some View {
        Canvas { context, canvasSize in
            let rect = CGRect(origin: .zero, size: canvasSize)
            let drawing = KODEIconDrawing.make(kind: kind, in: rect)
            let line = StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round)
            if style == .chrome {
                let silver = Gradient(colors: [
                    Color(hex: "F8FAFC"),
                    Color(hex: "C7D2FE"),
                    Color(hex: "93C5FD"),
                    Color(hex: "E0E7FF")
                ])
                let fill = Gradient(colors: [
                    Color(hex: "A5B4FC").opacity(0.55),
                    Color(hex: "818CF8").opacity(0.28),
                    Color(hex: "C4B5FD").opacity(0.18)
                ])
                for path in drawing.fills {
                    context.fill(path, with: .linearGradient(fill, startPoint: .zero, endPoint: CGPoint(x: canvasSize.width, y: canvasSize.height)))
                }
                for path in drawing.strokes {
                    context.stroke(path, with: .linearGradient(silver, startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: canvasSize.width, y: canvasSize.height)), style: line)
                }
            } else {
                for path in drawing.fills {
                    context.fill(path, with: .foreground)
                }
                for path in drawing.strokes {
                    context.stroke(path, with: .foreground, style: line)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct KODEIconDrawing {
    var strokes: [Path] = []
    var fills: [Path] = []

    static func make(kind: KODEIconKind, in rect: CGRect) -> KODEIconDrawing {
        let s = min(rect.width, rect.height)
        let o = CGPoint(x: rect.midX - s / 2, y: rect.midY - s / 2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: o.x + x * s, y: o.y + y * s)
        }
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: o.x + x * s, y: o.y + y * s, width: w * s, height: h * s)
        }
        func hexagon(cx: CGFloat, cy: CGFloat, radius: CGFloat) -> Path {
            var path = Path()
            for i in 0..<6 {
                let angle = CGFloat(i) * .pi / 3 - .pi / 6
                let point = CGPoint(x: o.x + (cx + cos(angle) * radius) * s, y: o.y + (cy + sin(angle) * radius) * s)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            return path
        }
        func diamond(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat) -> Path {
            var path = Path()
            path.move(to: p(cx, cy - ry))
            path.addLine(to: p(cx + rx, cy))
            path.addLine(to: p(cx, cy + ry))
            path.addLine(to: p(cx - rx, cy))
            path.closeSubpath()
            return path
        }

        var drawing = KODEIconDrawing()
        switch kind {
        case .sohbetler, .kisiler:
            var bubble = Path()
            bubble.addRoundedRect(in: r(0.12, 0.16, 0.62, 0.50), cornerSize: CGSize(width: s * 0.16, height: s * 0.16))
            drawing.strokes.append(bubble)
            var tail = Path()
            tail.move(to: p(0.28, 0.64))
            tail.addLine(to: p(0.22, 0.84))
            tail.addLine(to: p(0.46, 0.64))
            drawing.strokes.append(tail)
            var rays = Path()
            rays.move(to: p(0.78, 0.10)); rays.addLine(to: p(0.78, 0.22))
            rays.move(to: p(0.70, 0.16)); rays.addLine(to: p(0.86, 0.16))
            rays.move(to: p(0.72, 0.08)); rays.addLine(to: p(0.84, 0.24))
            rays.move(to: p(0.84, 0.08)); rays.addLine(to: p(0.72, 0.24))
            drawing.strokes.append(rays)
        case .alanlar:
            drawing.strokes.append(hexagon(cx: 0.50, cy: 0.50, radius: 0.40))
            drawing.strokes.append(diamond(cx: 0.50, cy: 0.34, rx: 0.13, ry: 0.13))
            drawing.strokes.append(diamond(cx: 0.38, cy: 0.56, rx: 0.13, ry: 0.13))
            drawing.strokes.append(diamond(cx: 0.62, cy: 0.56, rx: 0.13, ry: 0.13))
            drawing.fills.append(diamond(cx: 0.50, cy: 0.50, rx: 0.08, ry: 0.08))
        case .akis:
            for (index, y) in [0.22, 0.42, 0.62].enumerated() {
                var layer = Path()
                let inset = CGFloat(index) * 0.04
                layer.move(to: p(0.18 + inset, y + 0.10))
                layer.addLine(to: p(0.50, y))
                layer.addLine(to: p(0.82 - inset, y + 0.10))
                layer.addLine(to: p(0.50, y + 0.20))
                layer.closeSubpath()
                drawing.strokes.append(layer)
                if index == 1 { drawing.fills.append(layer) }
            }
        case .world:
            var planet = Path()
            planet.addEllipse(in: r(0.24, 0.22, 0.52, 0.52))
            drawing.strokes.append(planet)
            drawing.fills.append(Path(ellipseIn: r(0.30, 0.28, 0.22, 0.16)))
            var orbit = Path()
            orbit.addEllipse(in: r(0.08, 0.38, 0.84, 0.28))
            drawing.strokes.append(orbit)
        case .sparkla, .lightning:
            drawing.strokes.append(diamond(cx: 0.50, cy: 0.50, rx: 0.28, ry: 0.34))
            var bolt = Path()
            bolt.move(to: p(0.54, 0.28))
            bolt.addLine(to: p(0.40, 0.50))
            bolt.addLine(to: p(0.50, 0.50))
            bolt.addLine(to: p(0.44, 0.72))
            bolt.move(to: p(0.58, 0.34))
            bolt.addLine(to: p(0.66, 0.50))
            bolt.addLine(to: p(0.56, 0.50))
            bolt.addLine(to: p(0.62, 0.68))
            drawing.strokes.append(bolt)
            var rays = Path()
            rays.move(to: p(0.18, 0.28)); rays.addLine(to: p(0.26, 0.34))
            rays.move(to: p(0.82, 0.28)); rays.addLine(to: p(0.74, 0.34))
            rays.move(to: p(0.18, 0.72)); rays.addLine(to: p(0.26, 0.66))
            rays.move(to: p(0.82, 0.72)); rays.addLine(to: p(0.74, 0.66))
            drawing.strokes.append(rays)
        case .voiceWave:
            let bars: [(CGFloat, CGFloat, CGFloat)] = [
                (0.22, 0.34, 0.66),
                (0.36, 0.22, 0.58),
                (0.50, 0.16, 0.52),
                (0.64, 0.28, 0.46)
            ]
            for bar in bars {
                var path = Path()
                path.move(to: p(bar.0, bar.1))
                path.addLine(to: p(bar.0, bar.2))
                drawing.strokes.append(path)
            }
            drawing.fills.append(Path(ellipseIn: r(0.74, 0.30, 0.07, 0.07)))
            drawing.fills.append(Path(ellipseIn: r(0.80, 0.46, 0.06, 0.06)))
            drawing.fills.append(Path(ellipseIn: r(0.74, 0.62, 0.05, 0.05)))
        case .phone:
            for (radius, start, end) in [(0.18, 210.0, 330.0), (0.30, 205.0, 335.0), (0.42, 200.0, 340.0)] {
                var arc = Path()
                arc.addArc(center: p(0.50, 0.72), radius: s * radius, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
                drawing.strokes.append(arc)
            }
        case .profil:
            drawing.strokes.append(hexagon(cx: 0.50, cy: 0.50, radius: 0.40))
            var k = Path()
            k.move(to: p(0.38, 0.30))
            k.addLine(to: p(0.38, 0.70))
            k.move(to: p(0.40, 0.50))
            k.addLine(to: p(0.64, 0.30))
            k.move(to: p(0.40, 0.50))
            k.addLine(to: p(0.64, 0.70))
            drawing.strokes.append(k)
        case .settings:
            drawing.strokes.append(hexagon(cx: 0.50, cy: 0.50, radius: 0.40))
            var gear = Path()
            gear.addEllipse(in: r(0.38, 0.38, 0.24, 0.24))
            drawing.strokes.append(gear)
            var teeth = Path()
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3
                teeth.move(to: p(0.50 + cos(a) * 0.16, 0.50 + sin(a) * 0.16))
                teeth.addLine(to: p(0.50 + cos(a) * 0.26, 0.50 + sin(a) * 0.26))
            }
            drawing.strokes.append(teeth)
        case .plus:
            var path = Path()
            path.move(to: p(0.50, 0.18)); path.addLine(to: p(0.50, 0.82))
            path.move(to: p(0.18, 0.50)); path.addLine(to: p(0.82, 0.50))
            drawing.strokes.append(path)
        case .bell:
            var path = Path()
            path.move(to: p(0.50, 0.14))
            path.addLine(to: p(0.50, 0.22))
            path.addArc(center: p(0.50, 0.46), radius: s * 0.26, startAngle: .degrees(200), endAngle: .degrees(-20), clockwise: false)
            path.addLine(to: p(0.78, 0.68))
            path.addLine(to: p(0.22, 0.68))
            path.closeSubpath()
            drawing.strokes.append(path)
            var clapper = Path()
            clapper.addArc(center: p(0.50, 0.78), radius: s * 0.08, startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
            drawing.strokes.append(clapper)
        case .bolt:
            var path = Path()
            path.move(to: p(0.56, 0.12))
            path.addLine(to: p(0.28, 0.52))
            path.addLine(to: p(0.48, 0.52))
            path.addLine(to: p(0.42, 0.88))
            path.addLine(to: p(0.74, 0.44))
            path.addLine(to: p(0.52, 0.44))
            path.closeSubpath()
            drawing.strokes.append(path)
        case .invite:
            var path = Path()
            path.addRoundedRect(in: r(0.14, 0.28, 0.72, 0.48), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            path.move(to: p(0.14, 0.32))
            path.addLine(to: p(0.50, 0.56))
            path.addLine(to: p(0.86, 0.32))
            drawing.strokes.append(path)
        case .mic:
            var path = Path()
            path.addRoundedRect(in: r(0.36, 0.12, 0.28, 0.46), cornerSize: CGSize(width: s * 0.14, height: s * 0.14))
            path.addArc(center: p(0.50, 0.50), radius: s * 0.24, startAngle: .degrees(10), endAngle: .degrees(170), clockwise: false)
            path.move(to: p(0.50, 0.74)); path.addLine(to: p(0.50, 0.86))
            path.move(to: p(0.36, 0.86)); path.addLine(to: p(0.64, 0.86))
            drawing.strokes.append(path)
        case .micOff:
            drawing = make(kind: .mic, in: rect)
            var slash = Path()
            slash.move(to: p(0.22, 0.22)); slash.addLine(to: p(0.78, 0.78))
            drawing.strokes.append(slash)
        case .speaker:
            var path = Path()
            path.move(to: p(0.16, 0.38))
            path.addLine(to: p(0.32, 0.38))
            path.addLine(to: p(0.50, 0.22))
            path.addLine(to: p(0.50, 0.78))
            path.addLine(to: p(0.32, 0.62))
            path.addLine(to: p(0.16, 0.62))
            path.closeSubpath()
            drawing.strokes.append(path)
            var waves = Path()
            waves.addArc(center: p(0.50, 0.50), radius: s * 0.18, startAngle: .degrees(-50), endAngle: .degrees(50), clockwise: false)
            waves.addArc(center: p(0.50, 0.50), radius: s * 0.30, startAngle: .degrees(-50), endAngle: .degrees(50), clockwise: false)
            drawing.strokes.append(waves)
        case .speakerOff:
            drawing = make(kind: .speaker, in: rect)
            var slash = Path()
            slash.move(to: p(0.22, 0.22)); slash.addLine(to: p(0.78, 0.78))
            drawing.strokes.append(slash)
        case .camera:
            var path = Path()
            path.addRoundedRect(in: r(0.12, 0.30, 0.56, 0.42), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            path.move(to: p(0.68, 0.42))
            path.addLine(to: p(0.88, 0.32))
            path.addLine(to: p(0.88, 0.70))
            path.addLine(to: p(0.68, 0.60))
            path.closeSubpath()
            drawing.strokes.append(path)
        case .cameraOff:
            drawing = make(kind: .camera, in: rect)
            var slash = Path()
            slash.move(to: p(0.20, 0.22)); slash.addLine(to: p(0.80, 0.78))
            drawing.strokes.append(slash)
        case .sit:
            var path = Path()
            path.addRoundedRect(in: r(0.18, 0.42, 0.64, 0.16), cornerSize: CGSize(width: s * 0.06, height: s * 0.06))
            path.move(to: p(0.28, 0.58)); path.addLine(to: p(0.28, 0.82))
            path.move(to: p(0.72, 0.58)); path.addLine(to: p(0.72, 0.82))
            path.move(to: p(0.50, 0.18)); path.addLine(to: p(0.50, 0.42))
            path.move(to: p(0.38, 0.30)); path.addLine(to: p(0.50, 0.42)); path.addLine(to: p(0.62, 0.30))
            drawing.strokes.append(path)
        case .leave:
            var path = Path()
            path.addRoundedRect(in: r(0.16, 0.38, 0.42, 0.24), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            path.move(to: p(0.50, 0.50)); path.addLine(to: p(0.84, 0.50))
            path.move(to: p(0.70, 0.36)); path.addLine(to: p(0.84, 0.50)); path.addLine(to: p(0.70, 0.64))
            drawing.strokes.append(path)
        case .chevronDown:
            var path = Path()
            path.move(to: p(0.22, 0.38)); path.addLine(to: p(0.50, 0.66)); path.addLine(to: p(0.78, 0.38))
            drawing.strokes.append(path)
        case .music:
            var path = Path()
            path.addEllipse(in: r(0.16, 0.58, 0.28, 0.24))
            path.addEllipse(in: r(0.56, 0.50, 0.28, 0.24))
            path.move(to: p(0.42, 0.68)); path.addLine(to: p(0.42, 0.22)); path.addLine(to: p(0.82, 0.14)); path.addLine(to: p(0.82, 0.60))
            drawing.strokes.append(path)
        case .search:
            var path = Path()
            path.addEllipse(in: r(0.16, 0.16, 0.50, 0.50))
            path.move(to: p(0.58, 0.58)); path.addLine(to: p(0.82, 0.82))
            drawing.strokes.append(path)
        }
        return drawing
    }
}

struct KODEHeaderHexMark: View {
    var size: CGFloat = 34

    var body: some View {
        KODEIcon(kind: .profil, size: size * 0.72, stroke: 1.7, style: .chrome)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [Color(hex: "161B26"), Color(hex: "0D1017")], startPoint: .top, endPoint: .bottom)
            )
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(Color(hex: "242938"), lineWidth: 1)
            )
            .accessibilityHidden(true)
    }
}

enum KODEKeyboard {
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

struct KODEKeyboardDismissButton: View {
    var visible: Bool
    var action: () -> Void

    var body: some View {
        if visible {
            Button(action: action) {
                HStack(spacing: 4) {
                    KODEIcon(kind: .chevronDown, size: 14, stroke: 1.8)
                    Text("Bitti")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color(hex: "2DD4BF"))
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color(hex: "181C26"))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color(hex: "242938"), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Klavyeyi kapat")
        }
    }
}
