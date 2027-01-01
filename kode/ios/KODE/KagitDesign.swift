import SwiftUI
import UIKit

// MARK: - Sıcak kâğıt tokenları (ui-01 / TASARIM-SISTEMI)

enum Kagit {
    static let paper = Color(hex: "F3EADC")
    static let sheet = Color(hex: "FFF8EE")
    static let ink = Color(hex: "1C1612")
    static let muted = Color(hex: "6F6258")
    static let line = Color(hex: "E2D4C2")
    static let clay = Color(hex: "C4513F")
    static let pine = Color(hex: "1F5C52")
    static let gold = Color(hex: "A67C2D")
    static let night = Color(hex: "161310")
    static let tabIdle = Color(hex: "8A7B70")
    static let well = Color(hex: "EFE4D4")
    static let meBubble = Color(hex: "F0C2B4")
    static let online = Color(hex: "2F8A5B")
    static let liveWash = Color(hex: "E5F2EF")
    static let levelInk = Color(hex: "F4EFE6")
    static let callStage = Color(hex: "221C18")
    static let callControl = Color(hex: "2A241F")
    static let callMuted = Color(hex: "CBBFB2")
    static let stageGold = Color(hex: "E0B15A")
    static let alanDeep = Color(hex: "163F39")
    static let profileTop = Color(hex: "3A2A24")
}

enum KagitFont {
    static let display = Font.system(size: 30, weight: .heavy)
    static let title = Font.system(size: 22, weight: .heavy)
    static let row = Font.system(size: 16, weight: .bold)
    static let body = Font.system(size: 14, weight: .medium)
    static let caption = Font.system(size: 13, weight: .medium)
    static let micro = Font.system(size: 11, weight: .bold)
    static let section = Font.system(size: 12, weight: .bold)
    static let tab = Font.system(size: 10, weight: .bold)
    static let status = Font.system(size: 15, weight: .semibold)
    static let brand = Font.system(size: 12, weight: .heavy)
    static let lead = Font.system(size: 14, weight: .medium)
    static let doorTitle = Font.system(size: 16, weight: .bold)
    static let doorDetail = Font.system(size: 12, weight: .medium)
    static let button = Font.system(size: 16, weight: .heavy)
    static let chip = Font.system(size: 13, weight: .bold)
    static let unread = Font.system(size: 11, weight: .heavy)
    static let time = Font.system(size: 11, weight: .medium)
    static let preview = Font.system(size: 13, weight: .medium)
}

enum KagitSpace {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 6
    static let sm: CGFloat = 8
    static let smd: CGFloat = 10
    static let md: CGFloat = 12
    static let mdg: CGFloat = 14
    static let lg: CGFloat = 16
    static let xlg: CGFloat = 18
    static let xl: CGFloat = 22
    static let gutter: CGFloat = 16
}

enum KagitRadius {
    static let smallButton: CGFloat = 10
    static let back: CGFloat = 12
    static let search: CGFloat = 14
    static let chip: CGFloat = 14
    static let card: CGFloat = 16
    static let rowCard: CGFloat = 18
    static let hero: CGFloat = 22
    static let tabBar: CGFloat = 22
    static let sheet: CGFloat = 28
    static let pill: CGFloat = 99
}

enum KagitStroke {
    static let line: CGFloat = 1
}

enum KagitTab: Int, CaseIterable, Identifiable {
    case sohbet = 0
    case sahne = 2
    case alan = 3
    case sen = 4

    /// ui-01 sırası: Sohbet, Alan, Sahne, Sen. Ham değerler mevcut selectedTab bağını korur.
    static var allCases: [KagitTab] { [.sohbet, .alan, .sahne, .sen] }

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .sohbet: return "Sohbet"
        case .alan: return "Alan"
        case .sahne: return "Sahne"
        case .sen: return "Sen"
        }
    }
}

// MARK: - Çizgi ikonlar (20×20, stroke 1.8)

struct KagitStrokeIcon: View {
    enum Kind { case sohbet, alan, alanBack, sahne, sen }

    var kind: Kind
    var size: CGFloat = 20

    var body: some View {
        KagitIconShape(kind: kind)
            .stroke(style: StrokeStyle(lineWidth: 1.8 * (size / 24), lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct KagitIconShape: Shape {
    var kind: KagitStrokeIcon.Kind

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * s, y: rect.minY + y * s)
        }
        var path = Path()
        switch kind {
        case .sohbet:
            path.move(to: p(5, 6))
            path.addLine(to: p(19, 6))
            path.addLine(to: p(19, 15))
            path.addLine(to: p(8, 15))
            path.addLine(to: p(5, 18))
            path.closeSubpath()
        case .alan:
            path.move(to: p(12, 3))
            path.addLine(to: p(20, 7.5))
            path.addLine(to: p(20, 16.5))
            path.addLine(to: p(12, 21))
            path.addLine(to: p(4, 16.5))
            path.addLine(to: p(4, 7.5))
            path.closeSubpath()
        case .alanBack:
            path.move(to: p(12, 3))
            path.addLine(to: p(20, 7.5))
            path.addLine(to: p(20, 16.5))
            path.addLine(to: p(12, 21))
            path.addLine(to: p(4, 16.5))
            path.addLine(to: p(4, 7.5))
            path.closeSubpath()
            path.move(to: p(14.2, 9.2))
            path.addLine(to: p(9.4, 12))
            path.addLine(to: p(14.2, 14.8))
            path.move(to: p(9.6, 12))
            path.addLine(to: p(16.2, 12))
        case .sahne:
            path.addEllipse(in: CGRect(x: rect.minX + 5 * s, y: rect.minY + 5 * s, width: 14 * s, height: 14 * s))
            path.move(to: p(12, 8))
            path.addLine(to: p(12, 12))
            path.addLine(to: p(15, 14))
        case .sen:
            path.addEllipse(in: CGRect(x: rect.minX + 9 * s, y: rect.minY + 5 * s, width: 6 * s, height: 6 * s))
            path.move(to: p(5, 19))
            path.addCurve(to: p(12, 14.5), control1: p(6.5, 16), control2: p(9, 14.5))
            path.addCurve(to: p(19, 19), control1: p(15, 14.5), control2: p(17.5, 16))
        }
        return path
    }
}

// MARK: - Sekme çubuğu

struct KagitTabBar: View {
    var selectedTab: Int
    var sohbetBadge: Int = 0
    var alanBadge: Int = 0
    var alanReturnsToList: Bool = false
    var onSelect: (KagitTab) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(KagitTab.allCases) { tab in
                tabButton(tab)
            }
        }
        .padding(6)
        .frame(height: 68)
        .background(Kagit.sheet)
        .overlay(
            RoundedRectangle(cornerRadius: KagitRadius.tabBar, style: .continuous)
                .stroke(Kagit.line, lineWidth: KagitStroke.line)
        )
        .clipShape(RoundedRectangle(cornerRadius: KagitRadius.tabBar, style: .continuous))
        .padding(.horizontal, 14)
        .padding(.bottom, 22)
        .accessibilityElement(children: .contain)
    }

    private func tabButton(_ tab: KagitTab) -> some View {
        let on = selectedTab == tab.rawValue
        let badge = tab == .sohbet ? sohbetBadge : (tab == .alan ? alanBadge : 0)
        return Button {
            onSelect(tab)
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    KagitStrokeIcon(kind: iconKind(tab))
                        .foregroundStyle(on ? Kagit.clay : Kagit.tabIdle)
                    if badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)")
                            .font(KagitFont.unread)
                            .foregroundStyle(Kagit.sheet)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Capsule().fill(Kagit.clay))
                            .offset(x: 10, y: -6)
                    }
                }
                .frame(height: 20)
                Text(tab.title)
                    .font(KagitFont.tab)
                    .foregroundStyle(on ? Kagit.clay : Kagit.tabIdle)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tab-\(tab.title)")
        .accessibilityLabel(tab == .alan && alanReturnsToList ? "Alan listesine dön" : tab.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func iconKind(_ tab: KagitTab) -> KagitStrokeIcon.Kind {
        switch tab {
        case .sohbet: return .sohbet
        case .alan: return alanReturnsToList ? .alanBack : .alan
        case .sahne: return .sahne
        case .sen: return .sen
        }
    }
}

// MARK: - Satır, kart, düğme, çip, sayfa

/// TASARIM-SISTEMI Satır: yüz yuvası 52, dikey pay 12, sabit yükseklik 76.
/// Çerçeveli yüz Üyeler rayı deliğini kullanır; tuval 52 yuvasının biraz dışına taşabilir, satır yüksekliği değişmez.
enum KagitListRow {
    static let height: CGFloat = 76
    static let faceSlot: CGFloat = 52
    static let framedHole: CGFloat = 36
    static let verticalPadding: CGFloat = 12
    static let gutter: CGFloat = 18
}

struct KagitRow: View {
    var title: String
    var preview: String
    var time: String? = nil
    var unread: Int = 0
    var online: Bool = false
    var previewColor: Color = Kagit.muted
    var showsDivider: Bool = true
    var face: AnyView? = nil
    var trailing: AnyView? = nil

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let face {
                        face
                    } else {
                        Circle().fill(Kagit.well)
                            .frame(width: KagitListRow.faceSlot, height: KagitListRow.faceSlot)
                    }
                }
                if online {
                    Circle()
                        .fill(Kagit.online)
                        .frame(width: 12, height: 12)
                        .overlay(Circle().stroke(Kagit.paper, lineWidth: 2))
                }
            }
            .frame(width: KagitListRow.faceSlot, height: KagitListRow.faceSlot)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KagitFont.row)
                    .foregroundStyle(Kagit.ink)
                    .lineLimit(1)
                Text(preview)
                    .font(KagitFont.preview)
                    .foregroundStyle(previewColor)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                if let time, !time.isEmpty {
                    Text(time)
                        .font(KagitFont.time)
                        .foregroundStyle(Kagit.muted)
                }
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(KagitFont.unread)
                        .foregroundStyle(Kagit.sheet)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(Kagit.clay))
                }
            }
            if let trailing {
                trailing
            }
        }
        .padding(.horizontal, KagitListRow.gutter)
        .frame(height: KagitListRow.height)
        .overlay(alignment: .bottom) {
            if showsDivider {
                Rectangle()
                    .fill(Kagit.line)
                    .frame(height: 1)
                    .padding(.leading, KagitListRow.gutter + KagitListRow.faceSlot + 12)
            }
        }
        .contentShape(Rectangle())
    }
}

struct KagitCard<Content: View>: View {
    var radius: CGFloat = KagitRadius.card
    var padding: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(Kagit.sheet)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Kagit.line, lineWidth: KagitStroke.line)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct KagitDoorRow: View {
    var index: String
    var title: String
    var detail: String
    var tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Text(index)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Kagit.sheet)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KagitFont.doorTitle)
                    .foregroundStyle(Kagit.ink)
                Text(detail)
                    .font(KagitFont.doorDetail)
                    .foregroundStyle(Kagit.muted)
                    .lineSpacing(1.2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Kagit.sheet)
        .overlay(
            RoundedRectangle(cornerRadius: KagitRadius.rowCard, style: .continuous)
                .stroke(Kagit.line, lineWidth: KagitStroke.line)
        )
        .clipShape(RoundedRectangle(cornerRadius: KagitRadius.rowCard, style: .continuous))
    }
}

enum KagitButtonKind {
    case primaryClay
    case primaryInk
    case secondary
}

struct KagitButtonStyle: ButtonStyle {
    var kind: KagitButtonKind = .primaryClay
    var height: CGFloat = 48
    var radius: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KagitFont.button)
            .foregroundStyle(kind == .secondary ? Kagit.ink : Kagit.sheet)
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, 16)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(kind == .secondary ? Kagit.line : Color.clear, lineWidth: KagitStroke.line)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .opacity(configuration.isPressed ? 0.88 : 1)
    }

    private var background: Color {
        switch kind {
        case .primaryClay: return Kagit.clay
        case .primaryInk: return Kagit.ink
        case .secondary: return Kagit.sheet
        }
    }
}

struct KagitChip: View {
    let title: String
    var selected = false
    var rounded: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(KagitFont.chip)
                .foregroundStyle(selected ? Kagit.sheet : Kagit.muted)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(selected ? Kagit.ink : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: rounded ? KagitRadius.pill : KagitRadius.smallButton, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct KagitSheetHandle: View {
    var body: some View {
        Capsule()
            .fill(Kagit.line)
            .frame(width: 42, height: 5)
            .padding(.top, 8)
            .padding(.bottom, 6)
            .accessibilityHidden(true)
    }
}

struct KagitSheetChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(KagitRadius.sheet)
            .presentationBackground(Kagit.paper)
            .overlay(alignment: .top) { KagitSheetHandle() }
            .background(Kagit.paper)
    }
}

extension View {
    func kagitSheet() -> some View {
        modifier(KagitSheetChrome())
    }
}

struct KagitBackdrop: View {
    var body: some View {
        Kagit.paper.ignoresSafeArea()
    }
}
