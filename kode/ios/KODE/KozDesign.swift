import SwiftUI
import UIKit

/// Köz: KODE'ye özel tasarım dili. Gece mürekkebi zemin, köz–kayısı vurgu, kâğıt tonu.
/// Tek gözlenen tema. Ekranlar bunu okur; statik renk deposu kalmaz.
@MainActor
final class KODETheme: ObservableObject {
    static let shared = KODETheme()
    @Published private(set) var kind: AppThemeKind = .paper

    var tokens: KozTokens { KozTokens.make(kind) }

    func apply(_ kind: AppThemeKind) {
        KozThemeStore.kind = kind
        guard self.kind != kind else { return }
        self.kind = kind
    }
}

enum KozThemeStore {
    /// Koz renkleri görünüm gövdesinden okunur. Güncelleme KODETheme yayınından gelir.
    nonisolated(unsafe) static var kind: AppThemeKind = .paper
    static func apply(_ kind: AppThemeKind) {
        Self.kind = kind
        if Thread.isMainThread {
            MainActor.assumeIsolated { KODETheme.shared.apply(kind) }
        } else {
            DispatchQueue.main.sync { KODETheme.shared.apply(kind) }
        }
    }
}

/// Ekran, geçiş sırasında başka temayı göstermesin diye gözlenen temayı okur.
struct KODEObservedTheme: ViewModifier {
    @ObservedObject private var theme = KODETheme.shared

    func body(content: Content) -> some View {
        let _ = theme.kind
        content
    }
}

extension View {
    func kodeObservedTheme() -> some View {
        modifier(KODEObservedTheme())
    }
}

struct KozTokens {
    var ink, surface, layer, raised, line, lineStrong: Color
    var paper, muted, dim, ember, apricot, emberSoft: Color
    var water, spark, ok, teal, danger, onEmber, onPaper: Color
    var bubbleMineStart, bubbleMineEnd, bubbleMineText: Color
    var bubbleTheirsStart, bubbleTheirsEnd, bubbleTheirsLine: Color
    var cardTop, cardBottom, glowWarm, glowCool: Color

    var fill: Color { paper.opacity(0.06) }
    var fillStrong: Color { paper.opacity(0.10) }
    var separator: Color { paper.opacity(0.09) }
    var hair: Color { paper.opacity(0.08) }

    static func make(_ kind: AppThemeKind) -> KozTokens {
        switch kind {
        case .oled:
            return KozTokens(
                ink: Color(hex: "000000"), surface: Color(hex: "0A0A0A"), layer: Color(hex: "141414"), raised: Color(hex: "1C1C1C"),
                line: Color(hex: "2A2A2A"), lineStrong: Color(hex: "3A3A3A"), paper: Color(hex: "F4F1EA"), muted: Color(hex: "A3A3A3"), dim: Color(hex: "737373"),
                ember: Color(hex: "FF7A6B"), apricot: Color(hex: "FFB36B"), emberSoft: Color(hex: "FFC2B5"),
                water: Color(hex: "56B8EE"), spark: Color(hex: "F5B544"), ok: Color(hex: "6EE7A8"), teal: Color(hex: "2DD4BF"), danger: Color(hex: "FF5A6E"), onEmber: Color(hex: "1E1420"), onPaper: Color(hex: "1E1420"),
                bubbleMineStart: Color(hex: "FFE2C4"), bubbleMineEnd: Color(hex: "FFB59A"), bubbleMineText: Color(hex: "2A1620"),
                bubbleTheirsStart: Color(hex: "1A1A1A"), bubbleTheirsEnd: Color(hex: "121212"), bubbleTheirsLine: Color(hex: "333333"),
                cardTop: Color(hex: "141414"), cardBottom: Color(hex: "0A0A0A"), glowWarm: Color(hex: "1A1214"), glowCool: Color(hex: "0C1218")
            )
        case .slate:
            return KozTokens(
                ink: Color(hex: "10141C"), surface: Color(hex: "171C27"), layer: Color(hex: "1E2533"), raised: Color(hex: "273044"),
                line: Color(hex: "343E54"), lineStrong: Color(hex: "46536C"), paper: Color(hex: "EEF2F6"), muted: Color(hex: "A7B0C2"), dim: Color(hex: "7C879C"),
                ember: Color(hex: "FF7A6B"), apricot: Color(hex: "FFB36B"), emberSoft: Color(hex: "FFC2B5"),
                water: Color(hex: "56B8EE"), spark: Color(hex: "F5B544"), ok: Color(hex: "6EE7A8"), teal: Color(hex: "2DD4BF"), danger: Color(hex: "FF5A6E"), onEmber: Color(hex: "1E1420"), onPaper: Color(hex: "1E1420"),
                bubbleMineStart: Color(hex: "FFE2C4"), bubbleMineEnd: Color(hex: "FFB59A"), bubbleMineText: Color(hex: "2A1620"),
                bubbleTheirsStart: Color(hex: "243044"), bubbleTheirsEnd: Color(hex: "1C2636"), bubbleTheirsLine: Color(hex: "3C4A64"),
                cardTop: Color(hex: "1C2433"), cardBottom: Color(hex: "171C27"), glowWarm: Color(hex: "1C2438"), glowCool: Color(hex: "122033")
            )
        case .paper:
            return KozTokens(
                ink: Color(hex: "F3EADC"), surface: Color(hex: "FFF8EE"), layer: Color(hex: "EFE4D4"), raised: Color(hex: "E2D4C2"),
                line: Color(hex: "E2D4C2"), lineStrong: Color(hex: "D4C4B0"), paper: Color(hex: "1C1612"), muted: Color(hex: "6F6258"), dim: Color(hex: "8A7B70"),
                ember: Color(hex: "C4513F"), apricot: Color(hex: "A67C2D"), emberSoft: Color(hex: "F0C2B4"),
                water: Color(hex: "2F7EAE"), spark: Color(hex: "A67C2D"), ok: Color(hex: "2F8A5B"), teal: Color(hex: "1F5C52"), danger: Color(hex: "C4513F"), onEmber: Color(hex: "FFF8EE"), onPaper: Color(hex: "FFF8EE"),
                bubbleMineStart: Color(hex: "F0C2B4"), bubbleMineEnd: Color(hex: "F0C2B4"), bubbleMineText: Color(hex: "1C1612"),
                bubbleTheirsStart: Color(hex: "FFF8EE"), bubbleTheirsEnd: Color(hex: "FFF8EE"), bubbleTheirsLine: Color(hex: "E2D4C2"),
                cardTop: Color(hex: "FFF8EE"), cardBottom: Color(hex: "F3EADC"), glowWarm: Color(hex: "F3EADC"), glowCool: Color(hex: "F3EADC")
            )
        case .surprise:
            return KozTokens.surprise
        case .graphite:
            return KozTokens.koz
        }
    }

    static let koz = KozTokens(
        ink: Color(hex: "0C0F1B"), surface: Color(hex: "151A2C"), layer: Color(hex: "1D2338"), raised: Color(hex: "272E47"),
        line: Color(hex: "343C5C"), lineStrong: Color(hex: "46507A"), paper: Color(hex: "F5EDE1"), muted: Color(hex: "A9AFC8"), dim: Color(hex: "7D84A3"),
        ember: Color(hex: "FF7A6B"), apricot: Color(hex: "FFB36B"), emberSoft: Color(hex: "FFC2B5"),
        water: Color(hex: "56B8EE"), spark: Color(hex: "F5B544"), ok: Color(hex: "6EE7A8"), teal: Color(hex: "2DD4BF"), danger: Color(hex: "FF5A6E"), onEmber: Color(hex: "1E1420"), onPaper: Color(hex: "1E1420"),
        bubbleMineStart: Color(hex: "FFE2C4"), bubbleMineEnd: Color(hex: "FFB59A"), bubbleMineText: Color(hex: "2A1620"),
        bubbleTheirsStart: Color(hex: "2A3150"), bubbleTheirsEnd: Color(hex: "222841"), bubbleTheirsLine: Color(hex: "47517C"),
        cardTop: Color(hex: "1A2034"), cardBottom: Color(hex: "151A2B"), glowWarm: Color(hex: "2A1D33"), glowCool: Color(hex: "12263A")
    )

    // Surprise palette lives only here so the rest of the app can stay theme-driven.
    static let surprise = KozTokens(
        ink: Color(hex: "1B1714"), surface: Color(hex: "241F1B"), layer: Color(hex: "2C2621"), raised: Color(hex: "38302A"),
        line: Color(hex: "4A4038"), lineStrong: Color(hex: "5C5046"), paper: Color(hex: "F3EBE1"), muted: Color(hex: "C2B4A6"), dim: Color(hex: "8E8176"),
        ember: Color(hex: "C46A4A"), apricot: Color(hex: "C9A27A"), emberSoft: Color(hex: "E2C2B0"),
        water: Color(hex: "6E8B86"), spark: Color(hex: "C4A46A"), ok: Color(hex: "7D9A78"), teal: Color(hex: "6E8B86"), danger: Color(hex: "B85A52"), onEmber: Color(hex: "F7F1E8"), onPaper: Color(hex: "1B1714"),
        bubbleMineStart: Color(hex: "E7D3BE"), bubbleMineEnd: Color(hex: "D7B89A"), bubbleMineText: Color(hex: "2A211C"),
        bubbleTheirsStart: Color(hex: "322C27"), bubbleTheirsEnd: Color(hex: "2A2521"), bubbleTheirsLine: Color(hex: "4A4038"),
        cardTop: Color(hex: "2C2621"), cardBottom: Color(hex: "241F1B"), glowWarm: Color(hex: "2A221C"), glowCool: Color(hex: "1C2220")
    )
}

/// Profile level chrome. Flip `isVisible` to restore frame badges, level
/// numbers, titles, and XP bars. Quest data and unlock rules stay in place.
enum KODELevelDisplay {
    static let isVisible = true

    static func badgeLevel(_ level: Int?) -> Int? {
        isVisible ? level : nil
    }

    static func badgeLevel(_ level: Int) -> Int? {
        isVisible ? level : nil
    }

    /// Store and frame blurbs keep their source strings. The UI drops level wording while the flag is off.
    static func visibleCopy(_ text: String) -> String {
        guard !isVisible else { return text }
        return text
            .replacingOccurrences(of: "seviye rozetli ", with: "")
            .replacingOccurrences(of: ", seviye rozetli yuva", with: "")
            .replacingOccurrences(of: " ve seviye rozetli yuva", with: "")
            .replacingOccurrences(of: ", seviye yuvası", with: "")
            .replacingOccurrences(of: " ve seviye yuvası", with: "")
    }

    static func showsAlanCommand(_ name: String) -> Bool {
        isVisible || (name != "seviye" && name != "level")
    }
}

enum Koz {
    private static var t: KozTokens { KozTokens.make(KozThemeStore.kind) }
    static var ink: Color { t.ink }
    static var surface: Color { t.surface }
    static var layer: Color { t.layer }
    static var raised: Color { t.raised }
    static var line: Color { t.line }
    static var lineStrong: Color { t.lineStrong }
    static var paper: Color { t.paper }
    static var muted: Color { t.muted }
    static var dim: Color { t.dim }
    static var ember: Color { t.ember }
    static var apricot: Color { t.apricot }
    static var emberSoft: Color { t.emberSoft }
    static var water: Color { t.water }
    static var spark: Color { t.spark }
    static var ok: Color { t.ok }
    static var teal: Color { t.teal }
    static var danger: Color { t.danger }
    static var onEmber: Color { t.onEmber }
    static var onPaper: Color { t.onPaper }
    /// Painted level wells stay dark in every theme, so the digits stay cream.
    static var levelInk: Color { Color(hex: "FFF6DE") }
    /// Soft error red used on failed sends, spend rows, and wishlist marks.
    static var alert: Color { Color(hex: "F87171") }
    static var alertDeep: Color { Color(hex: "DC4C4C") }
    /// Always-dark stage behind World, calls, and screen share.
    static var stageInk: Color { Color(hex: "05080F") }
    static var callAccept: Color { Color(hex: "2FBF71") }
    /// Link ink on the sender's peach bubble.
    static var linkOnMine: Color { Color(hex: "8A2E2A") }
    static var sky: Color { Color(hex: "38BDF8") }
    static var hubViolet: Color { Color(hex: "A78BFA") }
    static var hubSlate: Color { Color(hex: "94A3B8") }
    static var onlineMint: Color { Color(hex: "3DDC97") }
    static var bubbleMineStart: Color { t.bubbleMineStart }
    static var bubbleMineEnd: Color { t.bubbleMineEnd }
    static var bubbleMineText: Color { t.bubbleMineText }
    static var bubbleTheirsStart: Color { t.bubbleTheirsStart }
    static var bubbleTheirsEnd: Color { t.bubbleTheirsEnd }
    static var bubbleTheirsLine: Color { t.bubbleTheirsLine }

    static var emberGradient: LinearGradient {
        LinearGradient(colors: [apricot, ember], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var fill: Color { t.fill }
    static var fillStrong: Color { t.fillStrong }
    static var separator: Color { t.separator }
    static var hair: Color { t.hair }
    static var cardTop: Color { t.cardTop }
    static var cardBottom: Color { t.cardBottom }

    static var cardGradient: LinearGradient {
        LinearGradient(colors: [Koz.cardTop, Koz.cardBottom], startPoint: .top, endPoint: .bottom)
    }

    static var mineGradient: LinearGradient {
        LinearGradient(colors: [bubbleMineStart, bubbleMineEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var theirsGradient: LinearGradient {
        LinearGradient(colors: [bubbleTheirsStart, bubbleTheirsEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var sparkGradient: RadialGradient {
        RadialGradient(
            colors: [Color(hex: "FFE7A8"), spark, Color(hex: "FF6F91"), Color(hex: "8B5CF6")],
            center: UnitPoint(x: 0.35, y: 0.3),
            startRadius: 0,
            endRadius: 34
        )
    }

    /// Kat izi: sol alt köşe diğerlerinden daha keskin.
    static func fold(_ radius: CGFloat = 20, sharp: CGFloat = 6) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: radius,
            bottomLeadingRadius: sharp,
            bottomTrailingRadius: radius,
            topTrailingRadius: radius,
            style: .continuous
        )
    }
}

enum KozFont {
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("BricolageGrotesque-Bold", size: size, relativeTo: style)
    }

    static func heading(_ size: CGFloat, relativeTo style: Font.TextStyle = .headline) -> Font {
        .custom("BricolageGrotesque-SemiBold", size: size, relativeTo: style)
    }

    static func body(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "Onest-Bold"
        case .semibold: name = "Onest-SemiBold"
        case .medium: name = "Onest-Medium"
        default: name = "Onest-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .caption) -> Font {
        let name: String
        switch weight {
        case .semibold, .bold, .heavy, .black: name = "GeistMono-SemiBold"
        case .medium: name = "GeistMono-Medium"
        default: name = "GeistMono-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }
}

/// Mürekkep zemin ve köşelerde hafif köz / su ışıması.
/// Işıma ekran koordinatlarına bağlıdır; iç içe sayfalar tek parça zemin gibi görünür.
struct KozBackdrop: View {
    @ObservedObject private var theme = KODETheme.shared

    var body: some View {
        let tokens = theme.tokens
        GeometryReader { geo in
            let frame = geo.frame(in: .global)
            let screen = UIScreen.main.bounds.size
            ZStack(alignment: .topLeading) {
                tokens.ink
                ZStack {
                    RadialGradient(
                        colors: [tokens.glowWarm, tokens.glowWarm.opacity(0)],
                        center: UnitPoint(x: 0.85, y: -0.05),
                        startRadius: 0,
                        endRadius: 420
                    )
                    RadialGradient(
                        colors: [tokens.glowCool, tokens.glowCool.opacity(0)],
                        center: UnitPoint(x: 0, y: 1),
                        startRadius: 0,
                        endRadius: 320
                    )
                }
                .frame(width: screen.width, height: screen.height)
                .offset(x: -frame.minX, y: -frame.minY)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
        }
        .background(theme.tokens.ink)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .drawingGroup()
    }
}

struct KozCardModifier: ViewModifier {
    var radius: CGFloat = 20
    var folded: Bool = false
    var stroke: Color = Koz.line

    func body(content: Content) -> some View {
        let shape = Koz.fold(radius, sharp: folded ? 6 : radius)
        content
            .background(Koz.cardGradient)
            .clipShape(shape)
            .overlay(shape.stroke(stroke, lineWidth: 1))
    }
}

extension View {
    func kozCard(radius: CGFloat = 20, folded: Bool = false, stroke: Color = Koz.line) -> some View {
        modifier(KozCardModifier(radius: radius, folded: folded, stroke: stroke))
    }

    func kozListRowFrame() -> some View {
        background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Koz.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Koz.line, lineWidth: 1)
                )
        )
    }
}

struct KozLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased(with: Locale(identifier: "tr_TR")))
            .font(KozFont.mono(10.5, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(Koz.dim)
    }
}

struct KozCount: View {
    let count: Int
    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(KozFont.body(10, weight: .bold, relativeTo: .caption2))
            .foregroundStyle(Koz.onEmber)
            .padding(.horizontal, 5)
            .frame(minWidth: 16, minHeight: 16)
            .background(Capsule().fill(Koz.ember))
    }
}

struct KozSegmentItem<ID: Hashable>: Identifiable {
    let id: ID
    let title: String
    let icon: String
    var badge: Int = 0
    var isNew = false
    var usesSparkGlyph = false
}

struct KozNewBadge: View {
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "sparkle").font(.system(size: 7, weight: .heavy))
            Text("Yeni").font(KozFont.body(9, weight: .bold, relativeTo: .caption2))
        }
        .foregroundStyle(Koz.onEmber)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(Capsule().fill(Koz.emberGradient))
        .fixedSize()
        .accessibilityLabel("Yeni")
    }
}

struct KozSegmented<ID: Hashable>: View {
    let items: [KozSegmentItem<ID>]
    @Binding var selection: ID
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                segment(item)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Koz.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Koz.line, lineWidth: 1))
    }

    private func segment(_ item: KozSegmentItem<ID>) -> some View {
        let on = item.id == selection
        return Button {
            guard !on else { return }
            KODEHaptics.selection()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) { selection = item.id }
        } label: {
            HStack(spacing: 5) {
                if item.usesSparkGlyph {
                    SparkEmblemView(size: 16, animated: false, showHalo: false)
                } else {
                    Image(systemName: item.icon)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(item.title)
                    .font(KozFont.body(13, weight: .semibold, relativeTo: .subheadline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if item.badge > 0 { KozCount(count: item.badge) }
                if item.isNew { KozNewBadge() }
            }
            .foregroundStyle(on ? Koz.onPaper : Koz.muted)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Koz.paper)
                        .matchedGeometryEffect(id: "koz-seg", in: pill)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct KozChip: View {
    let title: String
    var icon: String? = nil
    var selected = false
    var badge: Int = 0
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .font(KozFont.body(12.5, weight: .semibold, relativeTo: .footnote))
                    .lineLimit(1)
                if badge > 0 { KozCount(count: badge) }
            }
            .foregroundStyle(selected ? Kagit.sheet : Kagit.muted)
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .background(Capsule().fill(selected ? Kagit.ink : Color.clear))
            .overlay(Capsule().stroke(selected ? Color.clear : Kagit.line, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct KozIconButton: View {
    let icon: String
    let label: String
    var side: CGFloat = 40
    var filled = false
    var tint: Color = Koz.paper
    var badge: Int = 0
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            KozIconTile(icon: icon, side: side, filled: filled, tint: tint)
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        KozCount(count: badge).offset(x: 4, y: -4)
                    }
                }
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(label)
    }
}

struct KozIconTile: View {
    let icon: String
    var side: CGFloat = 40
    var filled = false
    var tint: Color = Koz.paper

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.35, style: .continuous)
        Image(systemName: icon)
            .font(.system(size: side * 0.4, weight: .semibold))
            .foregroundStyle(filled ? Koz.onEmber : tint)
            .frame(width: side, height: side)
            .background {
                if filled {
                    shape.fill(Koz.emberGradient)
                } else {
                    shape.fill(Koz.layer)
                }
            }
            .overlay(shape.stroke(filled ? Color.clear : Koz.line, lineWidth: 1))
            .contentShape(shape)
    }
}

struct KozButton: View {
    let title: String
    var icon: String? = nil
    var ghost = false
    var compact = false
    var expand = false
    var action: () -> Void

    var body: some View {
        let shape = Koz.fold(compact ? 11 : 15, sharp: compact ? 4 : 5)
        Button(action: action) {
            HStack(spacing: compact ? 5 : 8) {
                if let icon {
                    Image(systemName: icon).font(.system(size: compact ? 11 : 14, weight: .bold))
                }
                Text(title)
                    .font(KozFont.body(compact ? 12.5 : 14.5, weight: .bold, relativeTo: .subheadline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(ghost ? Koz.paper : Koz.onEmber)
            .padding(.horizontal, compact ? 12 : 16)
            .frame(maxWidth: expand ? .infinity : nil, minHeight: compact ? 32 : 44)
            .background {
                if ghost {
                    shape.fill(Koz.layer)
                } else {
                    shape.fill(Koz.emberGradient)
                }
            }
            .overlay(shape.stroke(ghost ? Koz.lineStrong : Color.clear, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct KozSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Koz.dim)
            TextField(placeholder, text: $text)
                .font(KozFont.body(14))
                .foregroundStyle(Koz.paper)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Koz.dim)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Aramayı temizle")
            }
        }
        .padding(.horizontal, 13)
        .frame(minHeight: 42)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Koz.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Koz.line, lineWidth: 1))
    }
}

/// Kısa alt çizgili metin sekmeleri. Çerçeve yok.
struct KODETextTabs: View {
    let titles: [String]
    var badges: [Int] = []
    var quietBadges: Set<Int> = []
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 24) {
            ForEach(titles.indices, id: \.self) { index in
                Button {
                    selection = index
                } label: {
                    HStack(spacing: 6) {
                        Text(titles[index])
                            .font(KozFont.body(15, weight: .semibold))
                        if badges.indices.contains(index), badges[index] > 0 {
                            KODECountBadge(count: badges[index], quiet: quietBadges.contains(index))
                        }
                    }
                    .foregroundStyle(selection == index ? Koz.paper : Koz.dim)
                    .frame(height: 40)
                    .overlay(alignment: .bottom) {
                        if selection == index {
                            Capsule()
                                .fill(Koz.emberGradient)
                                .frame(height: 2.5)
                        }
                    }
                }
                .buttonStyle(.plain)
                .frame(minHeight: 44)
            }
            Spacer(minLength: 0)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Koz.separator).frame(height: 1)
        }
    }
}

/// Çerçevesiz metin süzgeçleri.
struct KODETextFilters: View {
    let titles: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 20) {
            ForEach(titles.indices, id: \.self) { index in
                Button {
                    selection = index
                } label: {
                    Text(titles[index])
                        .font(KozFont.body(13.5, weight: .semibold))
                        .foregroundStyle(selection == index ? Koz.apricot : Koz.dim)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }
}

struct KODECountBadge: View {
    let count: Int
    var quiet = false

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(KozFont.body(10.5, weight: .bold))
            .foregroundStyle(quiet ? Koz.muted : Koz.onEmber)
            .padding(.horizontal, 4)
            .frame(minWidth: 17, minHeight: 17)
            .background(Capsule().fill(quiet ? Koz.fillStrong : Koz.ember))
    }
}

/// Başlık simgesinin üstüne binmeyen rozet.
struct KODEHeaderBadge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(KozFont.body(10, weight: .bold))
            .foregroundStyle(Koz.onEmber)
            .padding(.horizontal, 4)
            .frame(minWidth: 17, minHeight: 17)
            .background(Capsule().fill(Koz.ember))
            .overlay(Capsule().stroke(Koz.ink, lineWidth: 2))
            .offset(x: 10, y: -10)
    }
}

struct KODEListSeparator: View {
    var leading: CGFloat = 86

    var body: some View {
        Rectangle()
            .fill(Koz.separator)
            .frame(height: 1)
            .padding(.leading, leading)
            .padding(.trailing, 20)
    }
}

struct KODEFoldCard<Content: View>: View {
    var radius: CGFloat = 20
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background(Koz.cardGradient)
            .clipShape(Koz.fold(radius, sharp: 6))
    }
}

struct KODEHeaderButton: View {
    let systemName: String
    var badge: Int = 0
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Koz.paper)
                .frame(width: 44, height: 44)
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        KODEHeaderBadge(count: badge)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Özel Spark düğmesi: yalnızca simge, yazı yok.
struct KozSparkOrb: View {
    var side: CGFloat = 48
    var count: Int? = nil
    var active = false

    var body: some View {
        ZStack {
            Circle().fill(
                RadialGradient(
                    colors: [Color(hex: "FFE7A8"), Koz.spark, Color(hex: "FF6F91"), Color(hex: "8B5CF6")],
                    center: UnitPoint(x: 0.35, y: 0.3),
                    startRadius: 0,
                    endRadius: side * 0.75
                )
            )
            SparkEmblemView(size: side * 0.62, animated: false, showHalo: false)
        }
        .frame(width: side, height: side)
        .overlay(Circle().stroke(Koz.ink.opacity(0.9), lineWidth: 2))
        .overlay(Circle().stroke(Color(hex: "FFD28C").opacity(active ? 1 : 0.7), lineWidth: active ? 2.5 : 1.5).padding(-2))
        .shadow(color: Color(hex: "FF8C78").opacity(active ? 0.8 : 0.55), radius: active ? 14 : 10)
        .overlay(alignment: .topTrailing) {
            if let count, count > 0 {
                Text("\(count)")
                    .font(KozFont.mono(10, weight: .semibold))
                    .foregroundStyle(Koz.spark)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(Capsule().fill(Koz.ink))
                    .overlay(Capsule().stroke(Koz.spark.opacity(0.7), lineWidth: 1))
                    .offset(x: 5, y: -5)
            }
        }
        .contentShape(Circle())
    }
}

struct KozBubble: ViewModifier {
    let outgoing: Bool
    var compact = false
    var highlighted = false

    func body(content: Content) -> some View {
        let shape = KODEBubbleShape(outgoing: outgoing)
        content
            .padding(.horizontal, compact ? 10 : 13)
            .padding(.vertical, compact ? 7 : 10)
            .background(outgoing ? Koz.mineGradient : Koz.theirsGradient)
            .clipShape(shape)
            .overlay(shape.stroke(highlighted ? Koz.spark : (outgoing ? Color.clear : Koz.bubbleTheirsLine), lineWidth: highlighted ? 2 : 1))
            .shadow(color: KODETheme.shared.kind.isLight ? .clear : (outgoing ? Koz.ember.opacity(0.16) : Color.black.opacity(0.22)), radius: 6, y: 3)
    }
}

/// Sohbet başlığı: geri, kimlik ve tek seferlik eylemler.
struct KODEChatHeader<Trailing: View>: View {
    var title: String
    var subtitle: String
    var online = false
    var onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 2) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Geri")
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(KozFont.display(17))
                    .foregroundStyle(Koz.paper)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    if online {
                        Circle().fill(Koz.ok).frame(width: 7, height: 7)
                    }
                    Text(subtitle)
                        .font(KozFont.body(12.5, weight: .medium))
                        .foregroundStyle(Koz.muted)
                        .lineLimit(1)
                }
            }
            .padding(.leading, 8)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 4)
        .frame(height: 58)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Koz.separator).frame(height: 1)
        }
    }
}

/// Çıkartma simgesi dişliye benzemez: katlanmış köşeli kare.
struct KODEStickerGlyph: View {
    var body: some View {
        Image(systemName: "seal")
            .font(.system(size: 18, weight: .medium))
            .accessibilityHidden(true)
    }
}

struct KODEComposerBar<Field: View>: View {
    var placeholder: String
    var canSend: Bool
    var onPlus: () -> Void
    var onEmoji: () -> Void
    var onSticker: () -> Void
    var onGIF: () -> Void
    var onSend: () -> Void
    @ViewBuilder var field: Field

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            HStack(alignment: .center, spacing: 0) {
                composerIcon("plus", label: "Ekle", action: onPlus)
                composerIcon("face.smiling", label: "Emoji", action: onEmoji)
                Button(action: onSticker) {
                    KODEStickerGlyph()
                        .foregroundStyle(Koz.muted)
                        .frame(width: 36, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Çıkartma")
                field
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onGIF) {
                    Text("GIF")
                        .font(KozFont.mono(10.5, weight: .semibold))
                        .foregroundStyle(Koz.muted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Koz.fillStrong))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("GIF")
                .padding(.trailing, 8)
            }
            .padding(.leading, 4)
            .frame(minHeight: 48)
            .background(Koz.fold(20, sharp: 6).fill(Koz.surface))

            Button(action: onSend) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Koz.onEmber)
                    .frame(width: 48, height: 48)
                    .background(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 17,
                            bottomLeadingRadius: 17,
                            bottomTrailingRadius: 6,
                            topTrailingRadius: 17,
                            style: .continuous
                        )
                        .fill(Koz.emberGradient)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.45)
            .accessibilityLabel("Gönder")
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityHint(placeholder)
    }

    private func composerIcon(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Koz.muted)
                .frame(width: 36, height: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
