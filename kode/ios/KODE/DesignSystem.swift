import SwiftUI
import UIKit
import AVFoundation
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
    static let display = KozFont.display(28, relativeTo: .largeTitle)
    static let title = KozFont.display(22, relativeTo: .title2)
    static let headline = KozFont.body(16, weight: .semibold, relativeTo: .headline)
    static let body = KozFont.body(15, relativeTo: .body)
    static let caption = KozFont.body(13.5, relativeTo: .subheadline)
    static let micro = KozFont.body(11, weight: .medium, relativeTo: .caption2)
    static let mono = KozFont.mono(11)
}

/// Kat izli sohbet balonu: gönderen tarafın alt köşesi keskin.
struct KODEBubbleShape: Shape {
    var outgoing: Bool

    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(
            topLeadingRadius: 20,
            bottomLeadingRadius: outgoing ? 20 : 5,
            bottomTrailingRadius: outgoing ? 5 : 20,
            topTrailingRadius: 20,
            style: .continuous
        ).path(in: rect)
    }
}

struct KODEAurora: View {
    var body: some View {
        LinearGradient(
            colors: [Koz.ember.opacity(0.14), Koz.apricot.opacity(0.06), Color.clear],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .blur(radius: 28)
        .allowsHitTesting(false)
    }
}

/// App-icon brand mark: Köz mürekkep zemin üzerinde köz–kayısı K.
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
                    .stroke(Koz.lineStrong.opacity(0.8), lineWidth: max(0.8, size * 0.035))
            )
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
                .font(KozFont.display(markSize * 0.62))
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
            .font(KozFont.mono(10.5, weight: .semibold))
            .foregroundStyle(Koz.dim)
            .textCase(.uppercase)
            .tracking(1.2)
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
            .kozCard(radius: 20)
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
        KozChip(title: title, selected: selected, action: action)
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
            .kozScreen()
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
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Koz.paper)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Koz.layer.opacity(0.94)))
                .overlay(Circle().stroke(Koz.lineStrong, lineWidth: 1))
                .contentShape(Circle())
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
            KODELogo(size: 36)
            ProgressView().tint(Koz.apricot)
            Text(label)
                .font(KozFont.body(12.5, relativeTo: .caption))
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
        case .primary: return Koz.onEmber
        case .secondary: return model.palette.text
        case .accentTint: return Koz.emberSoft
        case .destructive: return model.palette.danger
        case .destructiveFilled: return .white
        }
    }

    @ViewBuilder
    private var background: some View {
        switch role {
        case .primary:
            LinearGradient(
                colors: [Color(hex: "FFB36B"), model.palette.accent],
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
        case .primary: return Color(hex: "FFB36B").opacity(0.45)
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
            .foregroundStyle(Koz.onEmber)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 18)
            .background(
                LinearGradient(
                    colors: [Color(hex: "FFB36B"), model.palette.accent],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(Koz.fold(15, sharp: 5))
            .overlay(
                Koz.fold(15, sharp: 5)
                    .stroke(Color(hex: "FFB36B").opacity(0.42), lineWidth: 1)
            )
            .shadow(color: model.palette.accent.opacity(0.24), radius: 10, y: 4)
            .contentShape(Koz.fold(15, sharp: 5))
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
            .clipShape(Koz.fold(15, sharp: 5))
            .overlay(
                Koz.fold(15, sharp: 5)
                    .stroke(model.palette.hairline, lineWidth: 1)
            )
            .contentShape(Koz.fold(15, sharp: 5))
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
            .clipShape(Koz.fold(15, sharp: 5))
            .overlay(
                Koz.fold(15, sharp: 5)
                    .stroke(model.palette.danger.opacity(0.45), lineWidth: 1)
            )
            .contentShape(Koz.fold(15, sharp: 5))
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
            KozIconTile(icon: systemName, side: 42, filled: filled)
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
    var iconColor: Color? = nil

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(iconColor ?? (active ? Koz.onPaper : model.palette.text))
                    .frame(width: 52, height: 52)
                    .background(
                        active
                            ? Koz.paper
                            : model.palette.elevated.opacity(0.92)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(
                            active ? Koz.paper : Koz.lineStrong,
                            lineWidth: 1
                        )
                    )
                if badgeCount > 0 {
                    Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Koz.onEmber)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(model.palette.accent)
                        .clipShape(Capsule())
                        .offset(x: 6, y: -4)
                }
            }
            Text(title)
                .font(KODEType.micro)
                .foregroundStyle(active ? Koz.paper : model.palette.text.opacity(0.9))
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
    var iconColor: Color? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            KODECallControlVisual(title: title, icon: icon, active: active, badgeCount: badgeCount, iconColor: iconColor)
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
            .clipShape(Koz.fold(15, sharp: 5))
            .overlay(
                Koz.fold(15, sharp: 5)
                    .stroke(borderColor, lineWidth: 1)
            )
            .shadow(color: kind == .primary ? model.palette.accent.opacity(0.24) : .clear, radius: 10, y: 4)
            .contentShape(Koz.fold(15, sharp: 5))
        }
        .disabled(disabled || busy)
        .opacity(disabled ? 0.45 : 1)
        .buttonStyle(KODEPressButtonStyle())
    }

    private var foreground: Color {
        switch kind {
        case .primary: return Koz.onEmber
        case .secondary: return model.palette.text
        case .destructive: return model.palette.danger
        }
    }

    @ViewBuilder
    private var background: some View {
        switch kind {
        case .primary:
            LinearGradient(
                colors: [Color(hex: "FFB36B"), model.palette.accent],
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
        case .primary: return Color(hex: "FFB36B").opacity(0.42)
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
        .kozChrome(.top)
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
            .fill(active ? Koz.ok : model.palette.secondary)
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
    var face: ProfileFace? = nil
    @State private var glow = false

    var body: some View {
        let presetRaw = model.avatarPreset(personID: personID, name: name, callIdentity: callIdentity)
        let avatarMotionAllowed = model.avatarAnimated(personID: personID, name: name, callIdentity: callIdentity)
        let sparkChar = SparkStoreCatalog.character(forPreset: presetRaw)
        let shouldAnimateAvatar = !staticRender && avatarMotionAllowed && !model.pausesAmbientMotion && (animated || presetRaw == AvatarPreset.spark.rawValue || sparkChar != nil)
        let shouldAnimateFrame = !staticRender && avatarMotionAllowed && !model.pausesAmbientMotion && (animated || presetRaw == AvatarPreset.spark.rawValue || sparkChar != nil)
        let shownFace = face ?? model.profileFace(personID: personID, name: name, callIdentity: callIdentity)
        let avatarImage = shownFace == .photo ? model.avatarImage(personID: personID, name: name, callIdentity: callIdentity) : nil
        // Spark characters (Mıstık, Kibritçi Duman, Tersyüz Pera) render as circular
        // badges inside the exact same avatar footprint everywhere (chats, feed, world, Alanlar).
        let showsSparkCharacterBadge = shownFace == .avatar
            && sparkChar != nil
            && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let sparkCharAnimated = avatarMotionAllowed && !model.pausesAmbientMotion
        ZStack {
            if showsSparkCharacterBadge, let sparkChar {
                let rawFrame = model.avatarFrame(personID: personID, name: name, callIdentity: callIdentity)
                SparkCharacterBadge(
                    character: sparkChar,
                    size: size,
                    animated: sparkCharAnimated,
                    frameStyle: SparkFrameStyle.resolved(rawFrame, for: sparkChar),
                    showsSavedScene: personID == model.kodeID || (personID == nil && callIdentity != nil && callIdentity == model.localCallIdentity),
                    ozelPose: SparkProfilePose.all(for: sparkChar).isEmpty ? nil : model.avatarPose(for: sparkChar, personID: personID, name: name, callIdentity: callIdentity),
                    level: (personID == nil || personID == model.kodeID) ? model.questState.level : nil
                )
                .overlay {
                    if speaking {
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [Color(hex: "FFB36B"), Color(hex: "FF7A6B")],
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
            if !staticRender, shownFace == .avatar {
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
                    } else if shownFace == .photo, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || personID != nil {
                        KODEDefaultProfilePhoto(seed: model.profilePhotoSeed(personID: personID, name: name, callIdentity: callIdentity))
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
                                ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "FFB36B"), Color(hex: "FF7A6B")], startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(model.palette.accent.opacity(0.35)),
                            lineWidth: speaking ? max(2.8, size * 0.08) : 1.5
                        )
                )
                .shadow(color: speaking ? Color(hex: "2DD4BF").opacity(glow ? 0.9 : 0.55) : .clear, radius: speaking ? max(10, size * 0.24) : 0)
            }
            if let online {
                PresenceDot(status: online ? .online : .offline, size: max(9, size * 0.26))
                    .padding(1.5)
                    .background(Circle().fill(model.palette.background))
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

/// Small story-card spark tucked on an avatar corner. Not a ring, so it stays
/// clear of avatar frames, the presence dot, and the level badge.
struct OwnStorySparkMark: View {
    var side: CGFloat = 16

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
                .fill(Color(hex: "141018"))
            RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
                .stroke(KODESparkPalette.prismGradient, lineWidth: max(1, side * 0.08))
            SparkEmblemShape(pinch: 0.16)
                .fill(KODESparkPalette.prismGradient)
                .frame(width: side * 0.58, height: side * 0.58)
        }
        .frame(width: side * 0.86, height: side)
        .shadow(color: KODESparkPalette.pink.opacity(0.55), radius: 2.5, y: 0.5)
        .accessibilityHidden(true)
    }
}

/// Tappable own-story mark. Place it outside the avatar's own button so the
/// avatar can keep opening the profile.
struct OwnStorySparkButton: View {
    @EnvironmentObject var model: AppModel
    var side: CGFloat = 16

    var body: some View {
        if model.ownActiveStory != nil {
            Button {
                KODEHaptics.tap()
                model.openOwnActiveStory()
            } label: {
                OwnStorySparkMark(side: side)
                    .frame(width: max(28, side + 12), height: max(28, side + 12))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hikâyeni aç")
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

/// Re-enables the system edge swipe after a screen hides the navigation bar.
struct KODESwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController { Controller() }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        (uiViewController as? Controller)?.enablePop()
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private static let edgeName = "kode.edgeSwipeBack"

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            enablePop()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            enablePop()
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            enablePop()
        }

        func enablePop() {
            guard let nav = navigationController ?? parent?.navigationController ?? Self.visibleNavigationController(from: view.window) else { return }
            nav.interactivePopGestureRecognizer?.isEnabled = true
            nav.interactivePopGestureRecognizer?.delegate = self
            if nav.isNavigationBarHidden {
                nav.additionalSafeAreaInsets = .zero
            }
            // SwiftUI pushed screens own the interactive edge strip. A second UIKit
            // edge pan on the same touch pops twice and steals the composer.
            if let existing = nav.view.gestureRecognizers?.first(where: { $0.name == Self.edgeName }) {
                nav.view.removeGestureRecognizer(existing)
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let nav = gestureRecognizer.view?.next as? UINavigationController
                    ?? navigationController
                    ?? Self.visibleNavigationController(from: view.window)
            else { return false }
            guard nav.transitionCoordinator == nil else { return false }
            let pushed = nav.viewControllers.count > 1
                || (navigationController != nil && nav.topViewController !== nav.viewControllers.first)
            guard pushed else { return false }
            // Only the leading edge may start a pop. A full-width begin steals the composer tap and the keyboard never opens.
            let x = gestureRecognizer.location(in: nav.view).x
            return x <= 36
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        private func installEdgeFallback(on nav: UINavigationController) {
            if nav.view.gestureRecognizers?.contains(where: { $0.name == Self.edgeName }) == true { return }
            let edge = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(handleEdge(_:)))
            edge.edges = .left
            edge.name = Self.edgeName
            edge.delegate = self
            nav.view.addGestureRecognizer(edge)
        }

        @objc private func handleEdge(_ gesture: UIScreenEdgePanGestureRecognizer) {
            guard let nav = gesture.view?.next as? UINavigationController ?? navigationController ?? Self.visibleNavigationController(from: view.window) else { return }
            guard nav.viewControllers.count > 1, let page = nav.topViewController?.view else { return }
            let translation = gesture.translation(in: nav.view)
            let width = max(nav.view.bounds.width, 1)
            switch gesture.state {
            case .changed:
                let x = max(0, translation.x)
                page.transform = CGAffineTransform(translationX: x, y: 0)
                nav.viewControllers.dropLast().last?.view.transform = CGAffineTransform(translationX: (x - width) * 0.28, y: 0)
            case .ended, .cancelled, .failed:
                let velocity = gesture.velocity(in: nav.view).x
                let shouldPop = gesture.state == .ended && (translation.x > width * 0.28 || velocity > 650) && abs(translation.y) < 160
                if shouldPop {
                    UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseOut) {
                        page.transform = CGAffineTransform(translationX: width, y: 0)
                        nav.viewControllers.dropLast().last?.view.transform = .identity
                    } completion: { _ in
                        page.transform = .identity
                        nav.viewControllers.dropLast().last?.view.transform = .identity
                        nav.popViewController(animated: false)
                    }
                } else {
                    UIView.animate(withDuration: 0.22, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0.4) {
                        page.transform = .identity
                        nav.viewControllers.dropLast().last?.view.transform = .identity
                    }
                }
            default:
                break
            }
        }

        private static func visibleNavigationController(from root: UIView?) -> UINavigationController? {
            guard let controller = root?.window?.rootViewController ?? root?.next as? UIViewController else { return nil }
            return deepestNavigation(from: controller)
        }

        private static func deepestNavigation(from controller: UIViewController) -> UINavigationController? {
            if let presented = controller.presentedViewController, let nav = deepestNavigation(from: presented) {
                return nav
            }
            for child in controller.children.reversed() {
                if let nav = deepestNavigation(from: child) { return nav }
            }
            return controller as? UINavigationController ?? controller.navigationController
        }
    }
}

/// Leading-edge strip used by chats that hide the navigation bar. Reply swipes start farther in, so they stay separate.
struct KODEEdgeSwipeBackStrip: View {
    var action: () -> Void
    var onDrag: ((CGFloat) -> Void)? = nil

    var body: some View {
        Color.clear
            .frame(width: 28)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .local)
                    .onChanged { value in
                        guard value.translation.width > 0, abs(value.translation.height) < 140 else { return }
                        onDrag?(value.translation.width)
                    }
                    .onEnded { value in
                        let width = value.translation.width
                        let flung = value.predictedEndTranslation.width > 140
                        if (width > 72 || flung), abs(value.translation.height) < 140 {
                            onDrag?(max(width, 120))
                            action()
                        } else {
                            onDrag?(0)
                        }
                    }
            )
            .accessibilityHidden(true)
    }
}

private struct KODEInteractiveSwipeBackModifier: ViewModifier {
    var action: () -> Void
    @State private var offset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .overlay(alignment: .leading) {
                KODEEdgeSwipeBackStrip(action: action) { value in
                    withAnimation(value == 0 ? .spring(response: 0.28, dampingFraction: 0.86) : nil) {
                        offset = value
                    }
                }
            }
    }
}

extension View {
    func kodeInteractiveSwipeBack(action: @escaping () -> Void) -> some View {
        modifier(KODEInteractiveSwipeBackModifier(action: action))
    }
}

/// Yatay yanıt kaydırması. Sol kenar geri kaydırmaya ayrılır; dikey kaydırma yanıt başlatmaz.
struct KODESwipeToReply: ViewModifier {
    var onReply: () -> Void
    @State private var offset: CGFloat = 0
    @State private var armed = false

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .overlay(alignment: .leading) {
                Image(systemName: "arrowshape.turn.up.left.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Koz.apricot)
                    .opacity(min(1, Double(offset / 36)))
                    .scaleEffect(armed ? 1.15 : 0.7 + min(0.3, offset / 180))
                    .offset(x: -22)
                    .allowsHitTesting(false)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 18, coordinateSpace: .local)
                    .onChanged { value in
                        guard value.startLocation.x > 36 else { return }
                        let dx = value.translation.width
                        let dy = value.translation.height
                        guard dx > 0, abs(dx) > abs(dy) * 1.35 else {
                            if offset != 0 { offset = 0 }
                            return
                        }
                        offset = min(72, dx * 0.55)
                        if offset > 42, !armed {
                            armed = true
                            KODEHaptics.soft()
                        } else if offset <= 42 {
                            armed = false
                        }
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        let fire = value.startLocation.x > 36 && dx > 64 && abs(dx) > abs(dy) * 1.35
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            offset = 0
                            armed = false
                        }
                        if fire { onReply() }
                    }
            )
    }
}

extension View {
    func kodeSwipeToReply(_ action: @escaping () -> Void) -> some View {
        modifier(KODESwipeToReply(onReply: action))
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
                        Capsule().fill(Koz.surface.opacity(0.88))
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
    var size: CGFloat = 28
    var animated: Bool = true
    var showHalo: Bool = false
    @State private var pulse = false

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
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 1.45).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .accessibilityHidden(true)
    }
}

struct SparkGlowMark: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat = 28

    var body: some View {
        SparkEmblemView(
            size: size,
            animated: !model.pausesAmbientMotion,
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
        Button { model.showSpark = true } label: {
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
                        .background(Koz.ink.opacity(0.94))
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


struct KozReplyPreview: View {
    let message: ChatMessage
    var sender: String
    var onJump: () -> Void
    var onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Koz.emberGradient)
                .frame(width: 3, height: 28)
            previewGlyph
            VStack(alignment: .leading, spacing: 2) {
                Text(sender)
                    .font(KozFont.body(12, weight: .bold, relativeTo: .caption))
                    .foregroundStyle(Koz.apricot)
                    .lineLimit(1)
                Text(ChatPreview.label(for: message))
                    .font(KozFont.body(13, weight: .medium, relativeTo: .footnote))
                    .foregroundStyle(Koz.paper)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Koz.paper)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Koz.raised))
                    .overlay(Circle().stroke(Koz.lineStrong, lineWidth: 1))
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Yanıtı kapat")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxHeight: 52)
        .background(Koz.fold(14, sharp: 5).fill(Koz.layer))
        .overlay(Koz.fold(14, sharp: 5).stroke(Koz.lineStrong, lineWidth: 1))
        .contentShape(Rectangle())
        .fixedSize(horizontal: false, vertical: true)
        .onTapGesture(perform: onJump)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var previewGlyph: some View {
        if let sticker = KODEStickerWire.parseAny(message.text) {
            Image(sticker.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: 36, height: 36)
        } else {
            Image(systemName: ChatPreview.symbol(for: message))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Koz.apricot)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Koz.raised))
        }
    }
}

enum ChatPreview {
    static func symbol(for message: ChatMessage) -> String {
        if message.kind == .nudge || ChatTimeline.isLightning(message) { return "bolt.fill" }
        if message.kind == .voice || message.kind == .destructedVoice || ChatRenderRules.isVoiceMedia(message.text) { return "waveform" }
        if message.kind == .videoNote || message.kind == .feedVideo { return "video.fill" }
        if MediaCard.parse(message.text) != nil || message.kind == .viewOncePhoto { return "photo" }
        if ChatKodeLink.isRemoteMediaMessage(message.text) { return "photo.on.rectangle" }
        return "text.quote"
    }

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
            return message.outgoing ? "Lightning gönderdin ⚡" : "Lightning gönderdi ⚡"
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
        if let sticker = KODEStickerWire.parseAny(text) { return sticker.caption }
        if let stickerPreview = KODEStickerWire.previewText(for: text) { return stickerPreview }
        if text.contains("[[kode:sticker:") { return "Çıkartma" }
        if ChatKodeLink.isRemoteMediaMessage(text) { return "GIF" }
        if MediaCard.parse(text) != nil { return "Fotoğraf" }
        if text.contains("[[kode:") { return "Mesaj" }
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
                if !reduceMotion && !model.pausesAmbientMotion {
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
        let quiet = reduceMotion || model.pausesAmbientMotion
        withAnimation(quiet ? .easeOut(duration: 0.2) : .easeIn(duration: 0.9)) {
            fly = true
            glow = true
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
            Image(systemName: "bolt.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(Koz.spark)
            Text(nudgeCaption)
                .font(KozFont.body(12, weight: .semibold, relativeTo: .caption))
                .foregroundStyle(Koz.spark)
            if let reaction = message.reaction, !reaction.isEmpty {
                KODEEmojiReaction(reaction: reaction, id: message.id)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(Koz.spark.opacity(0.12)))
        .overlay(Capsule().stroke(Koz.spark.opacity(0.35), lineWidth: 1))
        .frame(maxWidth: .infinity)
    }

    private var nudgeCaption: String {
        let base = message.outgoing ? "Lightning gönderdin" : "Lightning gönderdi"
        let count = ChatTimeline.lightningCount(message)
        return count > 1 ? "\(base) ×\(count)" : base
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

    /// Lightning always plays, including during Güç tasarrufu and Reduce Motion.
    private var quiet: Bool { false }

    var body: some View {
        if let ch = burst.effectiveCharacter {
            SparkNudgeFloodOverlay(character: ch, burst: burst, reduceMotionSetting: false)
        } else {
            sparkNudgeBody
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
                        Image(systemName: "bolt.fill")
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

/// Karakter animasyonunun üstündeki fırtına: çatallı yıldırımlar, flaş, sarsıntı.
struct LightningStormOverlay: View {
    @EnvironmentObject var model: AppModel
    let burst: NudgeBurstState
    var calmParticles: Bool
    @State private var started = Date()
    @State private var shake: CGFloat = 0

    private var boltColors: [Color] {
        if let character = burst.effectiveCharacter {
            return [character.primaryColor, character.secondaryColor, character.accentColors.first ?? character.primaryColor]
        }
        return [Color(hex: "FFE7A8"), Color(hex: "F5B544"), Color(hex: "C4B5FD")]
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSince(started)
            let strike = strikeStrength(t)
            GeometryReader { geo in
                ZStack {
                    LinearGradient(
                        colors: [Color.black.opacity(0.55), Color.black.opacity(0.08), Color.clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                    Canvas { canvas, size in
                        drawBolts(canvas: &canvas, size: size, time: t)
                        if !calmParticles {
                            drawRain(canvas: &canvas, size: size, time: t)
                        }
                    }
                    Color.white.opacity(strike * 0.72)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .offset(x: shake)
            }
        }
        .onAppear {
            started = Date()
            runShake()
            if burst.received { LightningTorch.blink() }
        }
        .onDisappear { LightningTorch.off() }
    }

    private func strikeStrength(_ t: Double) -> Double {
        var best = 0.0
        for mark in [0.12, 0.82, 1.52] {
            let d = t - mark
            if d >= 0 && d < 0.16 { best = max(best, 1 - d / 0.16) }
        }
        return best
    }

    private func runShake() {
        for delay in [0.12, 0.82, 1.52] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.linear(duration: 0.05)) { shake = 7 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    withAnimation(.linear(duration: 0.06)) { shake = -5 }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    withAnimation(.easeOut(duration: 0.08)) { shake = 0 }
                }
            }
        }
    }

    private func drawBolts(canvas: inout GraphicsContext, size: CGSize, time: Double) {
        let marks = [0.12, 0.82, 1.52]
        for (index, mark) in marks.enumerated() {
            let age = time - mark
            guard age >= 0, age < 0.28 else { continue }
            let fade = 1 - age / 0.28
            var rng = BoltRNG(seed: UInt64(burst.trigger * 17 + index * 91 + 3))
            let start = CGPoint(x: size.width * (0.22 + CGFloat(index) * 0.26), y: -8)
            let path = boltPath(from: start, height: size.height * 0.78, rng: &rng)
            let glow = boltColors[index % boltColors.count]
            let core = boltColors[(index + 1) % boltColors.count]
            canvas.stroke(path, with: .color(glow.opacity(0.42 * fade)), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            canvas.stroke(path, with: .color(core.opacity(0.96 * fade)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
        }
    }

    private func boltPath(from start: CGPoint, height: CGFloat, rng: inout BoltRNG) -> Path {
        var path = Path()
        var point = start
        path.move(to: point)
        let steps = 9
        for step in 0..<steps {
            point.x += rng.signed() * 28
            point.y += height / CGFloat(steps)
            path.addLine(to: point)
            if step == 3 || step == 6 {
                var branch = point
                var twig = Path()
                twig.move(to: branch)
                for _ in 0..<3 {
                    branch.x += rng.signed() * 22
                    branch.y += 16
                    twig.addLine(to: branch)
                }
                path.addPath(twig)
                path.move(to: point)
            }
        }
        return path
    }

    private func drawRain(canvas: inout GraphicsContext, size: CGSize, time: Double) {
        for i in 0..<28 {
            let x = CGFloat((i * 47) % 100) / 100 * size.width
            let y = CGFloat((time * 420 + Double(i * 31)).truncatingRemainder(dividingBy: Double(size.height)))
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: y))
            drop.addLine(to: CGPoint(x: x - 3, y: y + 12))
            canvas.stroke(drop, with: .color(Color.white.opacity(0.28)), lineWidth: 1)
        }
    }
}

private struct BoltRNG {
    var seed: UInt64
    mutating func signed() -> CGFloat {
        seed = seed &* 6364136223846793005 &+ 1
        let unit = Double(seed % 1000) / 1000
        return CGFloat(unit * 2 - 1)
    }
}

enum LightningTorch {
    private static var generation = 0

    static func blink() {
        guard UIApplication.shared.applicationState == .active else { return }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch, device.isTorchAvailable else { return }
        generation += 1
        let token = generation
        for (index, delay) in [0.12, 0.82, 1.52].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard token == generation else { return }
                set(device, on: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    guard token == generation else { return }
                    set(device, on: false)
                    if index == 2 { off() }
                }
            }
        }
    }

    static func off() {
        generation += 1
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        set(device, on: false)
    }

    private static func set(_ device: AVCaptureDevice, on: Bool) {
        guard device.isTorchAvailable || !on else { return }
        do {
            try device.lockForConfiguration()
            if on, device.isTorchModeSupported(.on) {
                try device.setTorchModeOn(level: 1)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
        } catch {
            device.unlockForConfiguration()
        }
    }
}

struct KODECard<Content: View>: View {
    @EnvironmentObject var model: AppModel
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(KODESpace.md)
            .kozCard(radius: 20, folded: true)
    }
}
