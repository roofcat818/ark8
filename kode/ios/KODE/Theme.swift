import SwiftUI
import UIKit

struct KODEPalette {
    var background: Color
    var surface: Color
    var elevated: Color
    var text: Color
    var secondary: Color
    var hairline: Color
    var danger: Color
    var bubbleMine: Color
    var bubbleTheirs: Color
    var accent: Color
    var accentPressed: Color
    var onAccent: Color

    static func make(theme: AppThemeKind, accentHex: String) -> KODEPalette {
        let tokens = KozTokens.make(theme)
        _ = accentHex
        return KODEPalette(
            background: tokens.ink,
            surface: tokens.surface,
            elevated: tokens.layer,
            text: tokens.paper,
            secondary: tokens.muted,
            hairline: tokens.line,
            danger: tokens.danger,
            bubbleMine: tokens.bubbleMineEnd,
            bubbleTheirs: tokens.bubbleTheirsEnd,
            accent: tokens.ember,
            accentPressed: tokens.apricot,
            onAccent: tokens.onEmber
        )
    }
}

extension PresenceStatus {
    var semanticColor: Color { Color(hex: semanticHex) }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

struct ThemePreviewCard: View {
    let theme: AppThemeKind
    let accentHex: String
    let selected: Bool

    var body: some View {
        let palette = KODEPalette.make(theme: theme, accentHex: accentHex)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(uiImage: UIImage(named: theme.iconName) ?? UIImage())
                    .resizable()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                Text(theme.turkishName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.text)
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(palette.accent)
                }
            }
            HStack(alignment: .bottom, spacing: 6) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(palette.bubbleTheirs)
                    .frame(width: 54, height: 22)
                Spacer()
                RoundedRectangle(cornerRadius: 8)
                    .fill(palette.bubbleMine)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(palette.accent.opacity(0.7), lineWidth: 1)
                    )
                    .frame(width: 62, height: 22)
            }
            HStack(spacing: 6) {
                Capsule().fill(palette.accent).frame(width: 36, height: 8)
                Circle()
                    .stroke(palette.accent, lineWidth: 2)
                    .frame(width: 16, height: 16)
                Spacer()
                RoundedRectangle(cornerRadius: 4)
                    .fill(palette.elevated)
                    .frame(width: 28, height: 10)
            }
        }
        .padding(12)
        .background(palette.background)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(selected ? palette.accent : palette.hairline, lineWidth: selected ? 2 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
