import SwiftUI

enum KODEAvatarStyle {
    case feminine
    case masculine
    case anonim

    static func from(preset: String) -> KODEAvatarStyle {
        switch preset {
        case AvatarPreset.woman.rawValue, "kadın", "kadin": return .feminine
        case AvatarPreset.man.rawValue, "erkek": return .masculine
        default: return .anonim
        }
    }

    static func from(preset: AvatarPreset) -> KODEAvatarStyle {
        switch preset {
        case .woman: return .feminine
        case .man: return .masculine
        case .anonim: return .anonim
        }
    }
}

struct KODEMascotAvatar: View {
    var style: KODEAvatarStyle
    var size: CGFloat
    var accent: Color
    var animated: Bool = true

    var body: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 30.0 : 10, paused: !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let breath = animated ? 1 + 0.025 * sin(t * 1.6) : 1
            let blink = animated && blinkAmount(at: t) > 0.55
            let glance = animated ? glanceOffset(at: t) : 0
            ZStack {
                Circle()
                    .fill(Color(red: 0.07, green: 0.07, blue: 0.08))
                mascot(blink: blink, glance: glance)
                    .scaleEffect(breath)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private func mascot(blink: Bool, glance: CGFloat) -> some View {
        switch style {
        case .feminine:
            feminine(blink: blink, glance: glance)
        case .masculine:
            masculine(blink: blink, glance: glance)
        case .anonim:
            anonim(blink: blink, glance: glance)
        }
    }

    private func feminine(blink: Bool, glance: CGFloat) -> some View {
        ZStack {
            Ellipse()
                .fill(accent.opacity(0.22))
                .frame(width: size * 0.78, height: size * 0.86)
                .offset(y: size * 0.04)
            Circle()
                .fill(Color(red: 0.16, green: 0.12, blue: 0.13))
                .frame(width: size * 0.62, height: size * 0.62)
            HStack(spacing: size * 0.12) {
                eye(blink: blink, glance: glance, lash: true)
                eye(blink: blink, glance: glance, lash: true)
            }
            .offset(y: -size * 0.04)
            Capsule()
                .fill(accent.opacity(0.85))
                .frame(width: size * 0.16, height: size * 0.035)
                .offset(y: size * 0.14)
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.12, weight: .bold))
                .foregroundStyle(accent)
                .offset(x: size * 0.24, y: -size * 0.24)
        }
    }

    private func masculine(blink: Bool, glance: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                .fill(Color(red: 0.13, green: 0.13, blue: 0.15))
                .frame(width: size * 0.66, height: size * 0.70)
            Capsule()
                .fill(accent.opacity(0.9))
                .frame(width: size * 0.52, height: size * 0.08)
                .offset(y: -size * 0.16)
            HStack(spacing: size * 0.12) {
                eye(blink: blink, glance: glance, lash: false)
                eye(blink: blink, glance: glance, lash: false)
            }
            Capsule()
                .fill(Color.white.opacity(0.55))
                .frame(width: size * 0.14, height: size * 0.03)
                .offset(y: size * 0.16)
        }
    }

    private func anonim(blink: Bool, glance: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(accent.opacity(0.8), lineWidth: max(1.5, size * 0.04))
                .frame(width: size * 0.62, height: size * 0.62)
            HStack(spacing: size * 0.12) {
                eye(blink: blink, glance: glance, lash: false)
                eye(blink: blink, glance: glance, lash: false)
            }
        }
    }

    private func eye(blink: Bool, glance: CGFloat, lash: Bool) -> some View {
        ZStack(alignment: .top) {
            Capsule()
                .fill(Color.white.opacity(0.95))
                .frame(width: size * 0.13, height: blink ? size * 0.025 : size * 0.13)
            if !blink {
                Circle()
                    .fill(Color(red: 0.08, green: 0.08, blue: 0.09))
                    .frame(width: size * 0.06, height: size * 0.06)
                    .offset(x: glance * size * 0.025, y: size * 0.01)
            }
            if lash && !blink {
                Capsule()
                    .fill(accent)
                    .frame(width: size * 0.14, height: size * 0.018)
                    .offset(y: -size * 0.02)
            }
        }
        .frame(width: size * 0.16, height: size * 0.16)
    }

    private func blinkAmount(at t: TimeInterval) -> Double {
        let cycle = t.truncatingRemainder(dividingBy: 3.4)
        if cycle > 3.18 && cycle < 3.32 { return 1 }
        return 0
    }

    private func glanceOffset(at t: TimeInterval) -> CGFloat {
        let cycle = t.truncatingRemainder(dividingBy: 5.6)
        if cycle < 1.6 { return 0 }
        if cycle < 2.8 { return -1 }
        if cycle < 4.2 { return 1 }
        return 0
    }
}

struct ContactAvatarView: View {
    @EnvironmentObject var model: AppModel
    let contact: Contact
    var size: CGFloat = 44
    var isAnimated: Bool = false
    var showsOnlineDot: Bool = false

    private var shownPresence: PresenceStatus {
        _ = model.presenceClock
        return contact.displayedPresence
    }

    private var showsPresenceDot: Bool {
        showsOnlineDot && !contact.aboutHidden
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let image = model.contactImage(contact) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else if contact.avatarHidden {
                    ZStack {
                        Circle().fill(model.palette.elevated)
                        Text("K")
                            .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                            .foregroundStyle(model.palette.accent)
                    }
                } else {
                    KODEMascotAvatar(
                        style: KODEAvatarStyle.from(preset: contact.avatarPreset),
                        size: size,
                        accent: model.palette.accent,
                        animated: isAnimated
                    )
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().stroke(model.palette.accent.opacity(0.55), lineWidth: 1.5))

            if showsPresenceDot {
                Circle()
                    .fill(shownPresence.semanticColor)
                    .frame(width: max(10, size * 0.28), height: max(10, size * 0.28))
                    .overlay(Circle().stroke(model.palette.background, lineWidth: 2))
                    .shadow(color: shownPresence.semanticColor.opacity(shownPresence == .online ? 0.85 : 0.35), radius: 4)
                    .offset(x: 1, y: 1)
            }
        }
        .frame(width: size, height: size)
    }
}
