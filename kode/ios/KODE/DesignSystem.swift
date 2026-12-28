import SwiftUI
import UIKit
import KODECore

enum KODESpace {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    /// Vertical padding inside list rows on every tab and list screen.
    static let listRow: CGFloat = 14
    /// Gap between search, actions, and grouped sections.
    static let listSection: CGFloat = 18
    static let listMinRow: CGFloat = 72
}

enum KODERadius {
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 22
    static let pill: CGFloat = 999
}

enum KODEType {
    static let display = Font.system(.largeTitle, design: .rounded).weight(.bold)
    static let title = Font.system(.title2, design: .rounded).weight(.semibold)
    static let headline = Font.system(.headline)
    static let body = Font.system(.body)
    static let caption = Font.system(.subheadline)
    static let micro = Font.system(.caption2).weight(.medium)
}

struct KODEBubbleShape: Shape {
    var outgoing: Bool

    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: 20)
    }
}

struct KODEAurora: View {
    var body: some View {
        LinearGradient(
            colors: [Color(hex: "2DD4BF").opacity(0.16), Color(hex: "14B8A6").opacity(0.08), Color.clear],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .blur(radius: 28)
        .allowsHitTesting(false)
    }
}

/// App-icon brand mark: navy rounded square with the emerald gradient K.
struct KODELogo: View {
    var size: CGFloat = 28

    var body: some View {
        Image("KODELogo")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.223, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.223, style: .continuous)
                    .stroke(Color(hex: "2DD4BF").opacity(0.55), lineWidth: max(0.8, size * 0.035))
            )
            .shadow(color: Color(hex: "2DD4BF").opacity(0.28), radius: size * 0.16, y: 0)
            .accessibilityHidden(true)
    }
}

struct KODEMark: View {
    var size: CGFloat = 28

    var body: some View {
        KODELogo(size: size)
    }
}

struct KODEWordmark: View {
    @EnvironmentObject var model: AppModel
    var markSize: CGFloat = 28

    var body: some View {
        HStack(spacing: 8) {
            KODELogo(size: markSize)
            Text("KODE")
                .font(.system(size: markSize * 0.62, weight: .bold, design: .rounded))
                .foregroundStyle(model.palette.text)
                .tracking(0.6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("KODE")
    }
}

enum KODEVersion {
    static var short: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
}

struct KODEEmptyState: View {
    @EnvironmentObject var model: AppModel
    let icon: String
    let title: String
    let detail: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: KODESpace.sm) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(model.palette.accent)
                .frame(width: 72, height: 72)
                .background(model.palette.accent.opacity(0.12))
                .clipShape(Circle())
            Text(title)
                .font(KODEType.headline)
                .foregroundStyle(model.palette.text)
            Text(detail)
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(KODEPrimaryButtonStyle())
                    .frame(maxWidth: 240)
                    .padding(.top, 4)
            }
        }
        .padding(KODESpace.lg)
        .frame(maxWidth: .infinity)
    }
}

struct KODESectionHeader: View {
    @EnvironmentObject var model: AppModel
    let title: String

    var body: some View {
        Text(title)
            .font(KODEType.micro.weight(.semibold))
            .foregroundStyle(model.palette.secondary)
            .textCase(.uppercase)
            .tracking(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

struct KODEGroupedCard<Content: View>: View {
    @EnvironmentObject var model: AppModel
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            KODESectionHeader(title: title)
            VStack(spacing: 0) {
                content
            }
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(model.palette.hairline, lineWidth: 1)
            )
        }
        .padding(.horizontal, 16)
        .padding(.bottom, KODESpace.listSection)
    }
}

struct KODEHairline: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Rectangle().fill(model.palette.hairline).frame(height: 1).padding(.leading, 16)
    }
}

struct KODEChip: View {
    @EnvironmentObject var model: AppModel
    let title: String
    var selected = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
        }
        .buttonStyle(KODEPillButtonStyle(role: selected ? .primary : .secondary))
    }
}

struct KODEPersonRow: View {
    @EnvironmentObject var model: AppModel
    let name: String
    var personID: String? = nil
    var subtitle: String? = nil
    var unread: Int = 0
    var online: Bool? = nil

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(unread > 0 ? model.palette.accent : Color.clear)
                .frame(width: 3)
            HStack(spacing: 12) {
                KAvatar(name: name, personID: personID, size: 44, online: online)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name)
                        .font(unread > 0 ? .body.weight(.semibold) : .body)
                        .foregroundStyle(model.palette.text)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(model.palette.accent)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .contentShape(Rectangle())
    }
}

struct KODEScreenBackground: ViewModifier {
    @EnvironmentObject var model: AppModel
    func body(content: Content) -> some View {
        content
            .background(model.palette.background.ignoresSafeArea())
    }
}

struct KCloseButton: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var action: (() -> Void)? = nil

    var body: some View {
        Button {
            if let action { action() } else { dismiss() }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: "0B111C"))
                .frame(width: 32, height: 32)
                .background(
                    LinearGradient(
                        colors: [Color(hex: "6EE7A8"), Color(hex: "2DD4BF")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                .shadow(color: Color(hex: "2DD4BF").opacity(0.45), radius: 6)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Kapat")
    }
}

struct KODESheetClose: View {
    var action: (() -> Void)? = nil
    var body: some View { KCloseButton(action: action) }
}

struct KODESaveButton: View {
    @EnvironmentObject var model: AppModel
    var saved: Bool
    var action: () -> Void

    var body: some View {
        Button(saved ? "Kaydedildi ✓" : "Kaydet", action: action)
            .buttonStyle(KODEPillButtonStyle(role: saved ? .accentTint : .primary))
            .disabled(saved)
    }
}

struct KODELoadingState: View {
    @EnvironmentObject var model: AppModel
    let label: String

    var body: some View {
        VStack(spacing: KODESpace.sm) {
            ProgressView()
            Text(label)
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
    }
}

struct KODEPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

enum KODEPillRole {
    case primary
    case secondary
    case accentTint
    case destructive
    case destructiveFilled
}

struct KODEPillButtonStyle: ButtonStyle {
    @EnvironmentObject var model: AppModel
    var role: KODEPillRole = .secondary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KODEType.caption.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(background)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(borderColor, lineWidth: 1))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch role {
        case .primary: return Color(hex: "07120C")
        case .secondary: return model.palette.text
        case .accentTint: return Color(hex: "6EE7A8")
        case .destructive: return model.palette.danger
        case .destructiveFilled: return .white
        }
    }

    @ViewBuilder
    private var background: some View {
        switch role {
        case .primary:
            LinearGradient(
                colors: [Color(hex: "34D399"), model.palette.accent],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .secondary:
            model.palette.elevated
        case .accentTint:
            model.palette.accent.opacity(0.16)
        case .destructive:
            ZStack {
                model.palette.surface
                model.palette.danger.opacity(0.16)
            }
        case .destructiveFilled:
            LinearGradient(
                colors: [Color(hex: "F87171"), Color(hex: "DC4C4C")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var borderColor: Color {
        switch role {
        case .primary: return Color(hex: "6EE7A8").opacity(0.45)
        case .secondary: return model.palette.hairline
        case .accentTint: return model.palette.accent.opacity(0.4)
        case .destructive: return model.palette.danger.opacity(0.45)
        case .destructiveFilled: return Color.white.opacity(0.22)
        }
    }
}

struct KODEPrimaryButtonStyle: ButtonStyle {
    @EnvironmentObject var model: AppModel
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KODEType.headline)
            .foregroundStyle(Color(hex: "07120C"))
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 18)
            .background(
                LinearGradient(
                    colors: [Color(hex: "34D399"), model.palette.accent],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous)
                    .stroke(Color(hex: "6EE7A8").opacity(0.42), lineWidth: 1)
            )
            .shadow(color: model.palette.accent.opacity(0.24), radius: 10, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct KODESecondaryButtonStyle: ButtonStyle {
    @EnvironmentObject var model: AppModel
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KODEType.headline)
            .foregroundStyle(model.palette.text)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 18)
            .background(model.palette.elevated)
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous)
                    .stroke(model.palette.hairline, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct KODEDestructiveButtonStyle: ButtonStyle {
    @EnvironmentObject var model: AppModel
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KODEType.headline)
            .foregroundStyle(model.palette.danger)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 18)
            .background(
                ZStack {
                    model.palette.surface
                    model.palette.danger.opacity(0.14)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous)
                    .stroke(model.palette.danger.opacity(0.45), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct KODERolePill: View {
    @EnvironmentObject var model: AppModel
    let text: String

    var body: some View {
        Text(text)
            .font(KODEType.micro.weight(.semibold))
            .foregroundStyle(model.palette.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(model.palette.elevated)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(model.palette.hairline, lineWidth: 1))
            .fixedSize()
    }
}

struct KODEIconButton: View {
    @EnvironmentObject var model: AppModel
    let systemName: String
    var filled = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(filled ? Color(hex: "07120C") : model.palette.text)
                .frame(width: 44, height: 44)
                .background(
                    Group {
                        if filled {
                            LinearGradient(
                                colors: [Color(hex: "34D399"), model.palette.accent],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        } else {
                            model.palette.elevated
                        }
                    }
                )
                .clipShape(Circle())
                .overlay(
                    Circle().stroke(
                        filled ? Color(hex: "6EE7A8").opacity(0.42) : model.palette.hairline,
                        lineWidth: 1
                    )
                )
                .contentShape(Circle())
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct KODECallControlVisual: View {
    @EnvironmentObject var model: AppModel
    let title: String
    let icon: String
    var active: Bool = false
    var badgeCount: Int = 0

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(active ? Color(hex: "6EE7A8") : model.palette.text)
                    .frame(width: 52, height: 52)
                    .background(
                        active
                            ? model.palette.accent.opacity(0.24)
                            : model.palette.elevated.opacity(0.92)
                    )
                    .clipShape(Circle())
                    .overlay(
                        Circle().stroke(
                            active ? model.palette.accent.opacity(0.55) : model.palette.hairline,
                            lineWidth: 1
                        )
                    )
                if badgeCount > 0 {
                    Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(hex: "07120C"))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(model.palette.accent)
                        .clipShape(Capsule())
                        .offset(x: 6, y: -4)
                }
            }
            Text(title)
                .font(KODEType.micro)
                .foregroundStyle(active ? Color(hex: "6EE7A8") : model.palette.text.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .frame(minWidth: 56)
        .contentShape(Rectangle())
    }
}

struct KODECallControlButton: View {
    let title: String
    let icon: String
    var active: Bool = false
    var badgeCount: Int = 0
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            KODECallControlVisual(title: title, icon: icon, active: active, badgeCount: badgeCount)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(title)
    }
}

struct KODECallHangupButton: View {
    var title: String = "Kapat"
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "phone.down.fill")
                    .font(.system(size: 17, weight: .semibold))
                Text(title)
                    .font(KODEType.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 230, minHeight: 54)
            .padding(.horizontal, 24)
            .background(
                LinearGradient(
                    colors: [Color(hex: "F87171"), Color(hex: "DC4C4C")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(Capsule())
            .overlay(
                Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: Color(hex: "F87171").opacity(0.32), radius: 14, y: 6)
            .contentShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(title)
    }
}

struct KODEBadge: View {
    @EnvironmentObject var model: AppModel
    let text: String

    var body: some View {
        Text(text)
            .font(KODEType.micro.weight(.bold))
            .foregroundStyle(model.palette.onAccent)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(model.palette.accent)
            .clipShape(Capsule())
    }
}

struct KODEScreenTitle: View {
    @EnvironmentObject var model: AppModel
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(KODEType.display)
                .foregroundStyle(model.palette.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct KODEScrollTopReader: ViewModifier {
    @EnvironmentObject var model: AppModel
    let proxy: ScrollViewProxy
    let anchor: String

    func body(content: Content) -> some View {
        content.onChange(of: model.scrollToTopTick) { _, _ in
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(anchor, anchor: .top)
            }
        }
    }
}

enum KButtonKind { case primary, secondary, destructive }

struct KButton: View {
    @EnvironmentObject var model: AppModel
    let title: String
    var kind: KButtonKind = .primary
    var busy = false
    var disabled = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: KODESpace.sm) {
                if busy { ProgressView().tint(foreground) }
                Text(title).font(KODEType.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 18)
            .foregroundStyle(foreground)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous)
                    .stroke(borderColor, lineWidth: 1)
            )
            .shadow(color: kind == .primary ? model.palette.accent.opacity(0.24) : .clear, radius: 10, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
        }
        .disabled(disabled || busy)
        .opacity(disabled ? 0.45 : 1)
        .buttonStyle(KODEPressButtonStyle())
    }

    private var foreground: Color {
        switch kind {
        case .primary: return Color(hex: "07120C")
        case .secondary: return model.palette.text
        case .destructive: return model.palette.danger
        }
    }

    @ViewBuilder
    private var background: some View {
        switch kind {
        case .primary:
            LinearGradient(
                colors: [Color(hex: "34D399"), model.palette.accent],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .secondary:
            model.palette.elevated
        case .destructive:
            ZStack {
                model.palette.surface
                model.palette.danger.opacity(0.14)
            }
        }
    }

    private var borderColor: Color {
        switch kind {
        case .primary: return Color(hex: "6EE7A8").opacity(0.42)
        case .secondary: return model.palette.hairline
        case .destructive: return model.palette.danger.opacity(0.45)
        }
    }
}

struct KTopBar: View {
    @EnvironmentObject var model: AppModel
    let title: String
    var subtitle: String? = nil
    var leading: KTopBarLeading = .back
    var onLeading: () -> Void

    var body: some View {
        HStack(spacing: KODESpace.md) {
            Button(action: onLeading) {
                Image(systemName: leading == .back ? "chevron.left" : "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(model.palette.text)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(leading == .back ? "Geri" : "Kapat")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(KODEType.headline).foregroundStyle(model.palette.text).lineLimit(1)
                if let subtitle {
                    Text(subtitle).font(KODEType.micro).foregroundStyle(model.palette.secondary).lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, KODESpace.lg)
        .padding(.vertical, KODESpace.sm)
        .background(model.palette.surface)
    }
}

enum KTopBarLeading { case back, close }

struct KODEPulseDot: View {
    @EnvironmentObject var model: AppModel
    var active: Bool
    var size: CGFloat = 8
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(active ? model.palette.accent : model.palette.secondary)
            .frame(width: size, height: size)
            .overlay(Circle().stroke(model.palette.background, lineWidth: 2))
            .opacity(active && pulse ? 0.55 : 1)
            .onAppear {
                guard active else { return }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse = true }
            }
    }
}

struct KAvatar: View {
    @EnvironmentObject var model: AppModel
    let name: String
    var personID: String? = nil
    var callIdentity: String? = nil
    var size: CGFloat = 40
    var speaking = false
    var online: Bool? = nil
    var animated = false
    var staticRender = false
    @State private var glow = false

    var body: some View {
        let presetRaw = model.avatarPreset(personID: personID, name: name, callIdentity: callIdentity)
        let avatarMotionAllowed = model.avatarAnimated(personID: personID, name: name, callIdentity: callIdentity)
        let sparkChar = SparkStoreCatalog.character(forPreset: presetRaw)
        let shouldAnimateAvatar = !staticRender && avatarMotionAllowed && model.sparkAvatarMotionEnabled && (animated || presetRaw == AvatarPreset.spark.rawValue || sparkChar != nil)
        let shouldAnimateFrame = !staticRender && avatarMotionAllowed && model.sparkAvatarMotionEnabled && (animated || sparkChar != nil)
        let avatarImage = model.avatarImage(personID: personID, name: name, callIdentity: callIdentity)
        // Spark characters (Mıstık, Kibritçi Duman, Tersyüz Pera) render as circular
        // badges inside the exact same avatar footprint everywhere (chats, feed, world, Alanlar).
        let showsSparkCharacterBadge = avatarImage == nil
            && sparkChar != nil
            && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let sparkCharAnimated = avatarMotionAllowed && model.sparkAvatarMotionEnabled
        ZStack {
            if showsSparkCharacterBadge, let sparkChar {
                let rawFrame = model.avatarFrame(personID: personID, name: name, callIdentity: callIdentity)
                SparkCharacterBadge(
                    character: sparkChar,
                    size: size,
                    animated: sparkCharAnimated,
                    frameStyle: SparkFrameStyle.resolved(rawFrame, for: sparkChar)
                )
                .overlay {
                    if speaking {
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [Color(hex: "6EE7A8"), Color(hex: "2DD4BF")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: max(2.8, size * 0.085)
                            )
                            .padding(-max(2, size * 0.05))
                    }
                }
                .shadow(color: speaking ? Color(hex: "2DD4BF").opacity(glow ? 0.92 : 0.62) : .clear, radius: speaking ? max(8, size * 0.24) : 0)
            } else {
            if !staticRender {
                AvatarFrameRing(frameID: model.avatarFrame(personID: personID, name: name, callIdentity: callIdentity), size: size, animated: shouldAnimateFrame)
            }
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(model.palette.elevated)
                .frame(width: size, height: size)
                .overlay {
                    if let image = avatarImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        KODEMascotAvatar(
                            style: KODEAvatarStyle.from(preset: presetRaw),
                            size: size,
                            accent: model.palette.accent,
                            animated: shouldAnimateAvatar
                        )
                    } else {
                        Text("?")
                            .font(KODEType.headline)
                            .foregroundStyle(model.palette.text)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                        .stroke(
                            speaking
                                ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "6EE7A8"), Color(hex: "2DD4BF")], startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(model.palette.accent.opacity(0.35)),
                            lineWidth: speaking ? max(2.8, size * 0.08) : 1.5
                        )
                )
                .shadow(color: speaking ? Color(hex: "2DD4BF").opacity(glow ? 0.9 : 0.55) : .clear, radius: speaking ? max(10, size * 0.24) : 0)
            }
            if let online {
                KODEPulseDot(active: online, size: max(8, size * 0.28))
                    .frame(width: size, height: size, alignment: .bottomTrailing)
            }
        }
        .onAppear {
            if speaking {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = true }
            }
        }
        .onChange(of: speaking) { _, isNowSpeaking in
            if isNowSpeaking {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = true }
            } else {
                glow = false
            }
        }
    }
}

struct KListRow<Trailing: View>: View {
    @EnvironmentObject var model: AppModel
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: KODESpace.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(KODEType.body).foregroundStyle(model.palette.text).lineLimit(1)
                if let subtitle {
                    Text(subtitle).font(KODEType.caption).foregroundStyle(model.palette.secondary).lineLimit(1)
                }
            }
            Spacer()
            trailing
        }
        .padding(.vertical, KODESpace.xs)
    }
}

struct KEmptyState: View {
    let icon: String
    let title: String
    let detail: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        KODEEmptyState(icon: icon, title: title, detail: detail, actionTitle: actionTitle, action: action)
    }
}

struct KTextField: View {
    @EnvironmentObject var model: AppModel
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            .font(KODEType.body)
            .foregroundStyle(model.palette.text)
            .padding(.horizontal, KODESpace.md)
            .padding(.vertical, KODESpace.listRow)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.sm, style: .continuous))
    }
}

struct KBadge: View {
    let text: String
    var body: some View { KODEBadge(text: text) }
}

struct KSheet<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
        .presentationDragIndicator(.visible)
    }
}

struct KODEReadableWidth: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(maxWidth: 720).frame(maxWidth: .infinity)
    }
}

struct KODESwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController { Controller() }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.isEnabled = true
            navigationController?.interactivePopGestureRecognizer?.delegate = self
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}

extension View {
    func kodeReadableWidth() -> some View { modifier(KODEReadableWidth()) }
}

/// Bespoke KODE Spark 4-point hyperbolic diamond star geometry.
struct SparkEmblemShape: Shape {
    var pinch: CGFloat = 0.14

    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let rx = rect.width * 0.5
        let ry = rect.height * 0.5

        let top = CGPoint(x: cx, y: cy - ry)
        let right = CGPoint(x: cx + rx, y: cy)
        let bottom = CGPoint(x: cx, y: cy + ry)
        let left = CGPoint(x: cx - rx, y: cy)

        let px = rx * pinch
        let py = ry * pinch

        var path = Path()
        path.move(to: top)
        path.addQuadCurve(to: right, control: CGPoint(x: cx + px, y: cy - py))
        path.addQuadCurve(to: bottom, control: CGPoint(x: cx + px, y: cy + py))
        path.addQuadCurve(to: left, control: CGPoint(x: cx - px, y: cy + py))
        path.addQuadCurve(to: top, control: CGPoint(x: cx - px, y: cy - py))
        path.closeSubpath()
        return path
    }
}

/// Signature vibrant multicolor Spark palette — intentionally distinct from KODE's emerald-green UI.
enum KODESparkPalette {
    static let violet = Color(hex: "A855F7")
    static let pink = Color(hex: "EC4899")
    static let gold = Color(hex: "F59E0B")
    static let cyan = Color(hex: "38BDF8")

    static let gradient = LinearGradient(
        colors: [violet, pink, gold],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let prismGradient = LinearGradient(
        colors: [violet, pink, gold, cyan],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let softTintGradient = LinearGradient(
        colors: [
            violet.opacity(0.28),
            pink.opacity(0.24),
            gold.opacity(0.20),
            cyan.opacity(0.20)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let borderGradient = LinearGradient(
        colors: [pink.opacity(0.85), gold.opacity(0.85), cyan.opacity(0.80), violet.opacity(0.85)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// Consistent pill button style for all Spark actions (Feed, Stories, World, Spark Store).
/// Keeps KODE's exact capsule shape and height while standing out with a vibrant multicolor Spark identity.
struct KODESparkPillButtonStyle: ButtonStyle {
    var active: Bool = false
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KODEType.caption.weight(.bold))
            .foregroundStyle(.white)
            .shadow(color: active ? Color.black.opacity(0.28) : .clear, radius: 2, y: 1)
            .padding(.horizontal, compact ? 10 : 14)
            .frame(minHeight: 36)
            .background {
                if active {
                    Capsule().fill(KODESparkPalette.gradient)
                } else {
                    ZStack {
                        Capsule().fill(Color(hex: "131B29").opacity(0.88))
                        Capsule().fill(KODESparkPalette.softTintGradient)
                    }
                }
            }
            .clipShape(Capsule())
            .overlay(
                Capsule().stroke(
                    active ? AnyShapeStyle(Color.white.opacity(0.35)) : AnyShapeStyle(KODESparkPalette.borderGradient),
                    lineWidth: active ? 1.0 : 1.25
                )
            )
            .shadow(
                color: (active ? KODESparkPalette.pink : KODESparkPalette.violet).opacity(active ? 0.36 : 0.20),
                radius: active ? 8 : 5,
                y: 1
            )
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.90 : 1)
            .animation(KODEMotion.press, value: configuration.isPressed)
    }
}

/// Full-width primary button style for Spark Store entry CTAs, matching KODEPrimaryButtonStyle geometry.
struct KODESparkPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KODEType.headline)
            .foregroundStyle(.white)
            .shadow(color: Color.black.opacity(0.22), radius: 2, y: 1)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .background(KODESparkPalette.gradient)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.28), lineWidth: 1)
            )
            .shadow(color: KODESparkPalette.pink.opacity(0.32), radius: 10, y: 3)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.90 : 1)
            .animation(KODEMotion.press, value: configuration.isPressed)
    }
}

/// Faceted prismatic violet-pink-gold-cyan KODE Spark emblem with luminous core and satellite micro-sparks.
struct SparkEmblemView: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat = 28
    var animated: Bool = true
    var showHalo: Bool = false
    @State private var pulse = false

    private var motionOn: Bool { animated && model.sparkAvatarMotionEnabled }

    var body: some View {
        let mainSide = size * 0.86
        let bevelSide = size * 0.49
        let coreSide = size * 0.24

        ZStack {
            // Soft radial magenta-violet-gold ambient aura
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            KODESparkPalette.pink.opacity(pulse ? 0.40 : 0.24),
                            KODESparkPalette.violet.opacity(pulse ? 0.22 : 0.10),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: size * 0.05,
                        endRadius: size * 0.58
                    )
                )
                .frame(width: size * 1.12, height: size * 1.12)

            if showHalo {
                Circle()
                    .strokeBorder(
                        KODESparkPalette.borderGradient,
                        lineWidth: max(1.0, size * 0.025)
                    )
                    .frame(width: size * 0.96, height: size * 0.96)
                    .scaleEffect(pulse ? 1.03 : 0.98)
            }

            // Primary faceted 4-point prismatic star
            SparkEmblemShape(pinch: 0.14)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "FDE047"),
                            KODESparkPalette.pink,
                            KODESparkPalette.violet,
                            KODESparkPalette.cyan
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: mainSide, height: mainSide)
                .overlay(
                    SparkEmblemShape(pinch: 0.14)
                        .stroke(Color.white.opacity(0.65), lineWidth: max(0.55, size * 0.022))
                )
                .shadow(color: KODESparkPalette.pink.opacity(pulse ? 0.72 : 0.42), radius: max(3, size * 0.22))
                .scaleEffect(pulse ? 1.05 : 0.96)

            // Inner crystalline bevel facet
            SparkEmblemShape(pinch: 0.16)
                .fill(Color.white.opacity(0.46))
                .frame(width: bevelSide, height: bevelSide)
                .scaleEffect(pulse ? 1.06 : 0.95)

            // Warm luminous center core
            SparkEmblemShape(pinch: 0.18)
                .fill(Color(hex: "FFFBEB").opacity(0.96))
                .frame(width: coreSide, height: coreSide)

            // Top-right warm gold satellite spark
            SparkEmblemShape(pinch: 0.15)
                .fill(KODESparkPalette.gold)
                .frame(width: max(4, size * 0.22), height: max(4, size * 0.22))
                .offset(x: size * 0.31, y: -size * 0.29)
                .scaleEffect(pulse ? 1.12 : 0.85)
                .opacity(pulse ? 1.0 : 0.84)

            // Bottom-left cyan satellite spark
            SparkEmblemShape(pinch: 0.15)
                .fill(KODESparkPalette.cyan)
                .frame(width: max(3.2, size * 0.16), height: max(3.2, size * 0.16))
                .offset(x: -size * 0.32, y: size * 0.28)
                .scaleEffect(pulse ? 0.88 : 1.12)
                .opacity(pulse ? 0.84 : 1.0)
        }
        .frame(width: size, height: size)
        .onAppear { startPulseIfNeeded() }
        .onChange(of: motionOn) { _, on in
            if on {
                startPulseIfNeeded()
            } else {
                pulse = false
            }
        }
        .accessibilityHidden(true)
    }

    private func startPulseIfNeeded() {
        guard motionOn else {
            pulse = false
            return
        }
        withAnimation(.easeInOut(duration: 1.45).repeatForever(autoreverses: true)) {
            pulse = true
        }
    }
}

struct SparkGlowMark: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat = 28

    var body: some View {
        SparkEmblemView(
            size: size,
            animated: model.sparkAvatarMotionEnabled,
            showHalo: size >= 34
        )
    }
}

/// Thin bar showing how far the next whole Spark point has filled (KODE World Sparks fill it 1/5 at a time).
struct SparkPointProgressBar: View {
    @EnvironmentObject var model: AppModel
    var fifths: Int
    var width: CGFloat = 120
    var height: CGFloat = 6

    var body: some View {
        let fraction = CGFloat(SparkPoints.progressFraction(fifths: fifths))
        ZStack(alignment: .leading) {
            Capsule().fill(model.palette.hairline)
            Capsule()
                .fill(KODESparkPalette.prismGradient)
                .frame(width: max(0, width * fraction))
        }
        .frame(width: width, height: height)
        .animation(.easeInOut(duration: 0.35), value: fifths)
        .accessibilityHidden(true)
    }
}

struct SparkCountBadge: View {
    @EnvironmentObject var model: AppModel
    var count: Int

    private var fifths: Int {
        // The badge shows the signed-in user's balance; fall back to whole points if fifths are unknown.
        model.sparkBalanceFifths > 0 ? model.sparkBalanceFifths : FeedScore.sparkCount(from: count) * SparkPoints.fifthsPerPoint
    }

    var body: some View {
        let remainder = SparkPoints.remainderFifths(fifths: fifths)
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                SparkGlowMark(size: 26)
                Text("Spark \(SparkPoints.displayText(fifths: fifths))")
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .monospacedDigit()
            }
            if remainder > 0 {
                SparkPointProgressBar(fifths: fifths, width: 84, height: 4)
                Text("Sonraki puana \(remainder)/5")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(model.palette.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(
            ZStack {
                Capsule().fill(model.palette.elevated.opacity(0.95))
                Capsule().fill(KODESparkPalette.softTintGradient)
            }
        )
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(KODESparkPalette.borderGradient, lineWidth: 1.2)
        )
        .shadow(color: KODESparkPalette.pink.opacity(0.28), radius: 10, y: 2)
        .accessibilityLabel("Spark \(SparkPoints.displayText(fifths: fifths))")
    }
}

struct SparkTopButton: View {
    @EnvironmentObject var model: AppModel
    var side: CGFloat = 32

    var body: some View {
        let discSide = max(26, side - 4)
        Button { model.openKODEWorld(tab: "magaza") } label: {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    Circle()
                        .fill(KODESparkPalette.gradient)
                        .frame(width: discSide, height: discSide)
                        .overlay(
                            Circle().stroke(Color.white.opacity(0.42), lineWidth: 1)
                        )
                        .shadow(color: KODESparkPalette.pink.opacity(0.38), radius: 4, y: 1)
                    SparkGlowMark(size: discSide - 6)
                }
                .frame(width: side, height: side)

                if model.sparkCount > 0 || model.sparkBalanceFifths > 0 {
                    Text(model.sparkCount > 99 ? "99+" : (model.sparkCount == 0 ? SparkPoints.displayText(fifths: model.sparkBalanceFifths) : "\(model.sparkCount)"))
                        .font(.system(size: 7.5, weight: .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 1)
                        .background(Color(hex: "0B111C").opacity(0.94))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(KODESparkPalette.borderGradient, lineWidth: 0.85))
                        .padding(1)
                }
            }
            .frame(width: side, height: side)
            .contentShape(Circle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Spark")
    }
}


enum ChatPreview {
    static func label(for message: ChatMessage) -> String {
        if message.payloadJSON?.contains("\"deleted\":true") == true { return "Bu mesaj silindi" }
        if let quote = message.payloadJSON.flatMap({ FeedQuoteWire.unpack(Data($0.utf8)) }) {
            if quote.spark { return "Spark ✨" }
            if quote.story, JumboEmoji.isJumbo(quote.body) { return "Hikâye \(quote.body)" }
            if quote.story { return quote.body.isEmpty ? "Hikâye" : quote.body }
            return quote.caption.isEmpty ? "Gönderi" : quote.caption
        }
        switch message.kind {
        case .voice, .destructedVoice: return "Sesli not"
        case .videoNote: return "Video not"
        case .viewOncePhoto, .viewOnceVideo: return "Tek seferlik fotoğraf"
        case .feedVideo: return message.text.isEmpty ? "Video" : message.text
        case .invite: return message.text.localizedCaseInsensitiveContains("grup") ? "Grup daveti" : "Alan daveti"
        case .nudge:
            return message.outgoing ? "⚡ Lightning gönderdin" : "⚡ Lightning geldi"
        default: break
        }
        let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        if lower.contains("/l/group/") || lower.contains("kode://group/") { return "Grup daveti" }
        if ChatKodeLink.alanCode(in: text) != nil { return "Alan daveti" }
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.contains("workers.dev/") {
            if lower.contains(".jpg") || lower.contains(".png") || lower.contains("photo") { return "Fotoğraf" }
            return "Bağlantı"
        }
        if ChatRenderRules.isVoiceMedia(text) { return "Ses İzi" }
        if let stickerPreview = KODEStickerWire.previewText(for: text) { return stickerPreview }
        if MediaCard.parse(text) != nil { return "Fotoğraf" }
        return text
    }
}

struct SparkCollectOverlay: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Int
    @State private var fly = false
    @State private var glow = false

    var body: some View {
        GeometryReader { geo in
            let target = CGPoint(x: 36, y: 28)
            ZStack {
                if !reduceMotion && !model.settings.reduceMotion {
                    ForEach(0..<7, id: \.self) { index in
                        Image(systemName: index.isMultiple(of: 2) ? "sparkle" : "circle.fill")
                            .font(.system(size: index.isMultiple(of: 2) ? 12 : 7))
                            .foregroundStyle(model.palette.accent)
                            .position(
                                x: fly ? target.x : geo.size.width * 0.5 + CGFloat(index - 3) * 16,
                                y: fly ? target.y : geo.size.height * 0.62
                            )
                            .opacity(fly ? 0.15 : 1)
                    }
                }
                SparkGlowMark(size: 28)
                    .scaleEffect(glow ? 1.18 : 1)
                    .shadow(color: model.palette.accent.opacity(glow ? 0.9 : 0.2), radius: glow ? 14 : 4)
                    .position(target)
            }
            .onAppear { start() }
            .onChange(of: trigger) { _, _ in
                fly = false
                glow = false
                start()
            }
        }
        .allowsHitTesting(false)
    }

    private func start() {
        let quiet = reduceMotion || model.settings.reduceMotion
        withAnimation(quiet ? .easeOut(duration: 0.2) : .easeIn(duration: 0.9)) {
            fly = true
            glow = true
        }
    }
}

struct ChatEmojiFXHost: ViewModifier {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    @Binding var effect: EmojiEffect?
    @Binding var trigger: Int

    func body(content: Content) -> some View {
        content
            .onAppear { play() }
            .onChange(of: message.reaction) { _, _ in play() }
    }

    private func play() {
        if ChatRenderRules.isLegacyNudge(kind: message.kind.rawValue, text: message.text) { return }
        guard let next = model.takeEmojiEffect(for: message) else { return }
        effect = next
        trigger += 1
    }
}

struct ChatEmojiFXLayer: View {
    let effect: EmojiEffect?
    let trigger: Int

    var body: some View {
        if let effect {
            EmojiFXOverlay(effect: effect, trigger: trigger)
        }
    }
}

struct NudgeSystemLine: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    var personID: String?
    var name: String

    var body: some View {
        HStack(spacing: 8) {
            KODEIcon(kind: .lightning, size: 14, stroke: 1.8, style: .chrome)
                .foregroundStyle(Color(hex: "2DD4BF"))
            Text(nudgeCaption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(model.palette.surface))
        .frame(maxWidth: .infinity)
    }

    private var nudgeCaption: String {
        message.outgoing ? "Lightning gönderdin" : "Lightning geldi"
    }
}

struct NudgeBurstOverlay: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let burst: NudgeBurstState
    @State private var popped = false
    @State private var flying = false
    @State private var ripple = false
    @State private var sparks = false

    private var quiet: Bool { reduceMotion || model.settings.reduceMotion }

    var body: some View {
        if let ch = burst.effectiveCharacter {
            SparkNudgeFloodOverlay(character: ch, burst: burst, reduceMotionSetting: model.settings.reduceMotion)
        } else {
            LightningFlashOverlay(quiet: quiet || model.powerModeEnabled)
        }
    }

    private var sparkNudgeBody: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.42)
            ZStack {
                LinearGradient(
                    colors: [Color(hex: "1A1208").opacity(0.72), Color(hex: "3B2410").opacity(0.55), Color(hex: "F5B544").opacity(0.28)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                if !quiet {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .stroke(Color(hex: "F5B544").opacity(ripple ? 0 : 0.75), lineWidth: 3)
                            .frame(width: ripple ? 280 + CGFloat(index) * 36 : 70, height: ripple ? 280 + CGFloat(index) * 36 : 70)
                            .position(center)
                    }
                    ForEach(0..<14, id: \.self) { index in
                        Image(systemName: "sparkle")
                            .font(.system(size: index.isMultiple(of: 2) ? 16 : 11, weight: .bold))
                            .foregroundStyle(Color(hex: "FFF4C2"))
                            .position(
                                x: center.x + CGFloat(cos(Double(index) / 14 * .pi * 2)) * (sparks ? 150 : 28),
                                y: center.y + CGFloat(sin(Double(index) / 14 * .pi * 2)) * (sparks ? 150 : 28)
                            )
                            .opacity(sparks ? 0.15 : 1)
                    }
                }
                ZStack {
                    AvatarFrameRing(frameID: "spark", size: flying ? 36 : 132, animated: !quiet)
                    KAvatar(name: burst.name, personID: burst.contactID, size: flying ? 36 : 132, animated: !quiet)
                }
                .shadow(color: Color(hex: "F5B544").opacity(0.9), radius: quiet ? 8 : 28)
                .scaleEffect(popped ? 1 : 0.2)
                .opacity(popped ? (flying ? 0.15 : 1) : 0)
                .position(center)
            }
            .onAppear { start() }
        }
        .allowsHitTesting(false)
    }

    private func start() {
        if quiet {
            withAnimation(.easeOut(duration: 0.25)) { popped = true }
            return
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.62)) { popped = true }
        withAnimation(.easeOut(duration: 0.9)) { ripple = true }
        withAnimation(.easeOut(duration: 1.05)) { sparks = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
            withAnimation(.easeIn(duration: 0.45)) { flying = true }
        }
    }
}

struct LightningFlashOverlay: View {
    var quiet: Bool
    @State private var flash = false

    var body: some View {
        TimelineView(.animation(minimumInterval: quiet ? 1 : 1.0 / 20.0, paused: quiet)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { canvas, size in
                if quiet {
                    canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "2DD4BF").opacity(flash ? 0.18 : 0)))
                    return
                }
                let strikes = 4
                for i in 0..<strikes {
                    let phase = (t * 6 + Double(i) * 0.7).truncatingRemainder(dividingBy: 1)
                    guard phase < 0.28 else { continue }
                    var bolt = Path()
                    let x = size.width * (0.18 + CGFloat(i) * 0.2)
                    bolt.move(to: CGPoint(x: x, y: 0))
                    bolt.addLine(to: CGPoint(x: x - 18, y: size.height * 0.28))
                    bolt.addLine(to: CGPoint(x: x + 10, y: size.height * 0.30))
                    bolt.addLine(to: CGPoint(x: x - 8, y: size.height * 0.62))
                    bolt.addLine(to: CGPoint(x: x + 16, y: size.height * 0.64))
                    bolt.addLine(to: CGPoint(x: x - 4, y: size.height))
                    canvas.stroke(bolt, with: .color(Color(hex: "2DD4BF").opacity(0.95)), lineWidth: 3)
                    canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.white.opacity(0.10)))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            flash = true
            if quiet {
                withAnimation(.easeOut(duration: 0.35)) { flash = false }
            }
        }
    }
}

struct KODECard<Content: View>: View {
    @EnvironmentObject var model: AppModel
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(KODESpace.md)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous)
                    .stroke(model.palette.hairline.opacity(0.7), lineWidth: 0.6)
            )
    }
}
