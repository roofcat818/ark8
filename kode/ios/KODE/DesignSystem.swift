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
    static let title = Font.system(size: 28, weight: .semibold, design: .rounded)
    static let headline = Font.system(size: 17, weight: .semibold)
    static let body = Font.system(size: 16)
    static let caption = Font.system(size: 13)
    static let micro = Font.system(size: 11, weight: .medium)
}

struct KODEEmptyState: View {
    @EnvironmentObject var model: AppModel
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: KODESpace.sm) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(model.palette.accent)
            Text(title)
                .font(KODEType.headline)
                .foregroundStyle(model.palette.text)
            Text(detail)
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(KODESpace.lg)
        .frame(maxWidth: .infinity)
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
