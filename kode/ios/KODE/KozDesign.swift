import SwiftUI
import UIKit

/// Köz: KODE'ye özel tasarım dili. Gece mürekkebi zemin, köz–kayısı vurgu, kâğıt tonu.
enum Koz {
    static let ink = Color(hex: "0C0F1B")
    static let surface = Color(hex: "151A2C")
    static let layer = Color(hex: "1D2338")
    static let raised = Color(hex: "272E47")
    static let line = Color(hex: "343C5C")
    static let lineStrong = Color(hex: "46507A")
    static let paper = Color(hex: "F5EDE1")
    static let muted = Color(hex: "A9AFC8")
    static let dim = Color(hex: "7D84A3")
    static let ember = Color(hex: "FF7A6B")
    static let apricot = Color(hex: "FFB36B")
    static let emberSoft = Color(hex: "FFC2B5")
    static let water = Color(hex: "56B8EE")
    static let spark = Color(hex: "F5B544")
    static let ok = Color(hex: "6EE7A8")
    static let teal = Color(hex: "2DD4BF")
    static let danger = Color(hex: "FF5A6E")
    static let onEmber = Color(hex: "1E1420")
    static let bubbleMineStart = Color(hex: "FFE2C4")
    static let bubbleMineEnd = Color(hex: "FFB59A")
    static let bubbleMineText = Color(hex: "2A1620")
    static let bubbleTheirsStart = Color(hex: "2A3150")
    static let bubbleTheirsEnd = Color(hex: "222841")
    static let bubbleTheirsLine = Color(hex: "47517C")

    static var emberGradient: LinearGradient {
        LinearGradient(colors: [apricot, ember], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var cardGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: "1A2034"), Color(hex: "151A2B")], startPoint: .top, endPoint: .bottom)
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
    var body: some View {
        GeometryReader { geo in
            let frame = geo.frame(in: .global)
            let screen = UIScreen.main.bounds.size
            ZStack(alignment: .topLeading) {
                Koz.ink
                ZStack {
                    RadialGradient(
                        colors: [Color(hex: "2A1D33"), Color(hex: "2A1D33").opacity(0)],
                        center: UnitPoint(x: 0.85, y: -0.05),
                        startRadius: 0,
                        endRadius: 420
                    )
                    RadialGradient(
                        colors: [Color(hex: "12263A"), Color(hex: "12263A").opacity(0)],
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
        .background(Koz.ink)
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
            .foregroundStyle(on ? Koz.onEmber : Koz.muted)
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
            .foregroundStyle(selected ? Koz.emberSoft : Koz.muted)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(Capsule().fill(selected ? Koz.ember.opacity(0.16) : Koz.layer))
            .overlay(Capsule().stroke(selected ? Koz.ember.opacity(0.6) : Koz.line, lineWidth: 1))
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
            .shadow(color: outgoing ? Koz.ember.opacity(0.16) : Color.black.opacity(0.22), radius: 6, y: 3)
    }
}
