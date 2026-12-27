import SwiftUI

enum KODESpace {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

struct KODESheetClose: View {
    @Environment(\.dismiss) private var dismiss
    var title = "Kapat"

    var body: some View {
        Button(title) { dismiss() }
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

struct KODEPrimaryButtonStyle: ButtonStyle {
    @EnvironmentObject var model: AppModel
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KODEType.headline)
            .foregroundStyle(model.palette.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(model.palette.accent.opacity(configuration.isPressed ? 0.78 : 1))
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
    }
}

struct KODESecondaryButtonStyle: ButtonStyle {
    @EnvironmentObject var model: AppModel
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KODEType.headline)
            .foregroundStyle(model.palette.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(model.palette.elevated.opacity(configuration.isPressed ? 0.7 : 1))
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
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
                .foregroundStyle(filled ? model.palette.onAccent : model.palette.text)
                .frame(width: 40, height: 40)
                .background(filled ? model.palette.accent : model.palette.elevated)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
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
