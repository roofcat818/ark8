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
}

struct KODEIcon: View {
    var kind: KODEIconKind
    var size: CGFloat = 20
    var stroke: CGFloat = 1.85

    var body: some View {
        KODEIconShape(kind: kind)
            .stroke(style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct KODEIconShape: Shape {
    var kind: KODEIconKind

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let o = CGPoint(x: rect.midX - s / 2, y: rect.midY - s / 2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: o.x + x * s, y: o.y + y * s)
        }
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: o.x + x * s, y: o.y + y * s, width: w * s, height: h * s)
        }

        var path = Path()
        switch kind {
        case .sohbetler:
            path.addRoundedRect(in: r(0.10, 0.16, 0.52, 0.40), cornerSize: CGSize(width: s * 0.14, height: s * 0.14))
            path.move(to: p(0.22, 0.56))
            path.addLine(to: p(0.16, 0.74))
            path.addLine(to: p(0.36, 0.56))
            path.addRoundedRect(in: r(0.38, 0.34, 0.52, 0.40), cornerSize: CGSize(width: s * 0.14, height: s * 0.14))
            path.move(to: p(0.70, 0.74))
            path.addLine(to: p(0.84, 0.86))
            path.addLine(to: p(0.78, 0.74))
        case .kisiler:
            path.addEllipse(in: r(0.18, 0.16, 0.28, 0.28))
            path.addEllipse(in: r(0.54, 0.16, 0.28, 0.28))
            path.addArc(center: p(0.32, 0.78), radius: s * 0.22, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
            path.addArc(center: p(0.68, 0.78), radius: s * 0.22, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
        case .akis:
            path.move(to: p(0.14, 0.62))
            path.addQuadCurve(to: p(0.38, 0.38), control: p(0.22, 0.34))
            path.addQuadCurve(to: p(0.62, 0.58), control: p(0.50, 0.42))
            path.addQuadCurve(to: p(0.86, 0.34), control: p(0.74, 0.70))
            path.move(to: p(0.18, 0.78))
            path.addLine(to: p(0.82, 0.78))
        case .alanlar:
            let tiles: [(CGFloat, CGFloat)] = [(0.14, 0.14), (0.54, 0.14), (0.14, 0.54), (0.54, 0.54)]
            for tile in tiles {
                path.addRoundedRect(in: r(tile.0, tile.1, 0.32, 0.32), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            }
            path.addEllipse(in: r(0.45, 0.45, 0.10, 0.10))
        case .profil:
            path.addEllipse(in: r(0.34, 0.14, 0.32, 0.32))
            path.addArc(center: p(0.50, 0.86), radius: s * 0.30, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
            path.addEllipse(in: r(0.18, 0.10, 0.64, 0.64))
        case .plus:
            path.move(to: p(0.50, 0.18))
            path.addLine(to: p(0.50, 0.82))
            path.move(to: p(0.18, 0.50))
            path.addLine(to: p(0.82, 0.50))
        case .phone:
            path.move(to: p(0.28, 0.18))
            path.addQuadCurve(to: p(0.18, 0.34), control: p(0.16, 0.20))
            path.addQuadCurve(to: p(0.66, 0.82), control: p(0.22, 0.70))
            path.addQuadCurve(to: p(0.82, 0.72), control: p(0.80, 0.84))
            path.addLine(to: p(0.70, 0.58))
            path.addQuadCurve(to: p(0.58, 0.62), control: p(0.66, 0.66))
            path.addQuadCurve(to: p(0.38, 0.42), control: p(0.46, 0.54))
            path.addQuadCurve(to: p(0.42, 0.30), control: p(0.34, 0.34))
            path.closeSubpath()
        case .bell:
            path.move(to: p(0.50, 0.14))
            path.addLine(to: p(0.50, 0.22))
            path.addArc(center: p(0.50, 0.46), radius: s * 0.26, startAngle: .degrees(200), endAngle: .degrees(-20), clockwise: false)
            path.addLine(to: p(0.78, 0.68))
            path.addLine(to: p(0.22, 0.68))
            path.closeSubpath()
            path.addArc(center: p(0.50, 0.78), radius: s * 0.08, startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
        case .bolt:
            path.move(to: p(0.56, 0.12))
            path.addLine(to: p(0.28, 0.52))
            path.addLine(to: p(0.48, 0.52))
            path.addLine(to: p(0.42, 0.88))
            path.addLine(to: p(0.74, 0.44))
            path.addLine(to: p(0.52, 0.44))
            path.closeSubpath()
        case .invite:
            path.addRoundedRect(in: r(0.14, 0.28, 0.72, 0.48), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            path.move(to: p(0.14, 0.32))
            path.addLine(to: p(0.50, 0.56))
            path.addLine(to: p(0.86, 0.32))
        case .settings:
            path.addEllipse(in: r(0.34, 0.34, 0.32, 0.32))
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3
                let cx = 0.50 + cos(a) * 0.34
                let cy = 0.50 + sin(a) * 0.34
                path.addRoundedRect(in: r(cx - 0.07, cy - 0.07, 0.14, 0.14), cornerSize: CGSize(width: s * 0.04, height: s * 0.04))
            }
        case .voiceWave:
            path.move(to: p(0.18, 0.50))
            path.addLine(to: p(0.18, 0.50))
            path.addArc(center: p(0.30, 0.50), radius: s * 0.12, startAngle: .degrees(-70), endAngle: .degrees(70), clockwise: false)
            path.addArc(center: p(0.30, 0.50), radius: s * 0.24, startAngle: .degrees(-70), endAngle: .degrees(70), clockwise: false)
            path.addArc(center: p(0.30, 0.50), radius: s * 0.36, startAngle: .degrees(-70), endAngle: .degrees(70), clockwise: false)
        case .mic:
            path.addRoundedRect(in: r(0.36, 0.12, 0.28, 0.46), cornerSize: CGSize(width: s * 0.14, height: s * 0.14))
            path.addArc(center: p(0.50, 0.50), radius: s * 0.24, startAngle: .degrees(10), endAngle: .degrees(170), clockwise: false)
            path.move(to: p(0.50, 0.74))
            path.addLine(to: p(0.50, 0.86))
            path.move(to: p(0.36, 0.86))
            path.addLine(to: p(0.64, 0.86))
        case .micOff:
            path.addPath(KODEIconShape(kind: .mic).path(in: rect))
            path.move(to: p(0.22, 0.22))
            path.addLine(to: p(0.78, 0.78))
        case .speaker:
            path.move(to: p(0.16, 0.38))
            path.addLine(to: p(0.32, 0.38))
            path.addLine(to: p(0.50, 0.22))
            path.addLine(to: p(0.50, 0.78))
            path.addLine(to: p(0.32, 0.62))
            path.addLine(to: p(0.16, 0.62))
            path.closeSubpath()
            path.addArc(center: p(0.50, 0.50), radius: s * 0.18, startAngle: .degrees(-50), endAngle: .degrees(50), clockwise: false)
            path.addArc(center: p(0.50, 0.50), radius: s * 0.30, startAngle: .degrees(-50), endAngle: .degrees(50), clockwise: false)
        case .speakerOff:
            path.addPath(KODEIconShape(kind: .speaker).path(in: rect))
            path.move(to: p(0.22, 0.22))
            path.addLine(to: p(0.78, 0.78))
        case .camera:
            path.addRoundedRect(in: r(0.12, 0.30, 0.56, 0.42), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            path.move(to: p(0.68, 0.42))
            path.addLine(to: p(0.88, 0.32))
            path.addLine(to: p(0.88, 0.70))
            path.addLine(to: p(0.68, 0.60))
            path.closeSubpath()
        case .cameraOff:
            path.addPath(KODEIconShape(kind: .camera).path(in: rect))
            path.move(to: p(0.20, 0.22))
            path.addLine(to: p(0.80, 0.78))
        case .sit:
            path.addRoundedRect(in: r(0.18, 0.42, 0.64, 0.16), cornerSize: CGSize(width: s * 0.06, height: s * 0.06))
            path.move(to: p(0.28, 0.58))
            path.addLine(to: p(0.28, 0.82))
            path.move(to: p(0.72, 0.58))
            path.addLine(to: p(0.72, 0.82))
            path.move(to: p(0.50, 0.18))
            path.addLine(to: p(0.50, 0.42))
            path.move(to: p(0.38, 0.30))
            path.addLine(to: p(0.50, 0.42))
            path.addLine(to: p(0.62, 0.30))
        case .leave:
            path.addRoundedRect(in: r(0.16, 0.38, 0.42, 0.24), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            path.move(to: p(0.50, 0.50))
            path.addLine(to: p(0.84, 0.50))
            path.move(to: p(0.70, 0.36))
            path.addLine(to: p(0.84, 0.50))
            path.addLine(to: p(0.70, 0.64))
        case .chevronDown:
            path.move(to: p(0.22, 0.38))
            path.addLine(to: p(0.50, 0.66))
            path.addLine(to: p(0.78, 0.38))
        }
        return path
    }
}

enum KODEKeyboard {
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// Keyboard visibility derived from the current keyboard frame, not a sticky show/hide toggle.
@MainActor
final class KODEKeyboardGate: ObservableObject {
    static let shared = KODEKeyboardGate()
    @Published private(set) var isOpen = false
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            UIResponder.keyboardWillShowNotification,
            UIResponder.keyboardDidShowNotification,
            UIResponder.keyboardWillHideNotification,
            UIResponder.keyboardDidHideNotification,
            UIResponder.keyboardWillChangeFrameNotification,
            UIApplication.didBecomeActiveNotification,
        ]
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                Task { @MainActor in
                    self?.apply(note)
                }
            }
        }
    }

    func reconcile() {
        apply(nil)
    }

    private func apply(_ note: Notification?) {
        let next = Self.keyboardIsOpen(note)
        if isOpen != next { isOpen = next }
    }

    private static func keyboardIsOpen(_ note: Notification?) -> Bool {
        if note?.name == UIResponder.keyboardWillHideNotification || note?.name == UIResponder.keyboardDidHideNotification {
            return false
        }
        let frame = (note?.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)
            ?? currentKeyboardFrame()
        guard let frame else { return false }
        let screen = UIScreen.main.bounds
        let visible = frame.intersection(screen)
        return visible.height > 120 && frame.minY < screen.maxY - 40
    }

    private static func currentKeyboardFrame() -> CGRect? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            for window in scene.windows where !window.isHidden {
                if let keyboard = window.subviews.first(where: { String(describing: type(of: $0)).contains("Keyboard") }) {
                    return keyboard.convert(keyboard.bounds, to: nil)
                }
            }
        }
        return nil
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
                .foregroundStyle(Color(hex: "FF7A6B"))
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color(hex: "1D2338"))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color(hex: "343C5C"), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Klavyeyi kapat")
        }
    }
}
