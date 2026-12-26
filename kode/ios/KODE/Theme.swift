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
        let accent = Color(hex: accentHex)
        let pressedHex = AccentChoice(rawValue: accentHex)?.pressedHex ?? accentHex
        let accentPressed = Color(hex: pressedHex)
        let onAccent = AccentChoice(rawValue: accentHex)?.prefersDarkLabel == true ? Color.black : Color.white
        switch theme {
        case .oled:
            return KODEPalette(
                background: .black,
                surface: Color(white: 0.055),
                elevated: Color(white: 0.10),
                text: Color(white: 0.96),
                secondary: Color(white: 0.60),
                hairline: Color(white: 0.16),
                danger: Color(red: 0.95, green: 0.28, blue: 0.28),
                bubbleMine: accent,
                bubbleTheirs: Color(white: 0.12),
                accent: accent,
                accentPressed: accentPressed,
                onAccent: onAccent
            )
        case .graphite:
            return KODEPalette(
                background: Color(red: 0.12, green: 0.12, blue: 0.13),
                surface: Color(red: 0.17, green: 0.17, blue: 0.18),
                elevated: Color(red: 0.22, green: 0.22, blue: 0.23),
                text: Color(white: 0.95),
                secondary: Color(white: 0.64),
                hairline: Color(white: 0.26),
                danger: Color(red: 0.95, green: 0.32, blue: 0.30),
                bubbleMine: accent,
                bubbleTheirs: Color(red: 0.24, green: 0.24, blue: 0.26),
                accent: accent,
                accentPressed: accentPressed,
                onAccent: onAccent
            )
        case .slate:
            return KODEPalette(
                background: Color(red: 0.10, green: 0.13, blue: 0.17),
                surface: Color(red: 0.15, green: 0.18, blue: 0.23),
                elevated: Color(red: 0.19, green: 0.23, blue: 0.29),
                text: Color(red: 0.93, green: 0.94, blue: 0.96),
                secondary: Color(red: 0.62, green: 0.67, blue: 0.74),
                hairline: Color(red: 0.28, green: 0.33, blue: 0.40),
                danger: Color(red: 0.93, green: 0.36, blue: 0.34),
                bubbleMine: accent,
                bubbleTheirs: Color(red: 0.18, green: 0.22, blue: 0.28),
                accent: accent,
                accentPressed: accentPressed,
                onAccent: onAccent
            )
        case .paper:
            return KODEPalette(
                background: Color(red: 0.96, green: 0.94, blue: 0.90),
                surface: Color(red: 0.99, green: 0.98, blue: 0.95),
                elevated: .white,
                text: Color(red: 0.12, green: 0.12, blue: 0.11),
                secondary: Color(red: 0.38, green: 0.37, blue: 0.34),
                hairline: Color(red: 0.82, green: 0.80, blue: 0.75),
                danger: Color(red: 0.75, green: 0.18, blue: 0.16),
                bubbleMine: accent,
                bubbleTheirs: Color(red: 0.93, green: 0.91, blue: 0.86),
                accent: accent,
                accentPressed: accentPressed,
                onAccent: onAccent
            )
        }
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

enum AccentChoice: String, CaseIterable, Identifiable {
    case crimson = "C81E32"
    case amber = "E5A03B"
    case titanium = "D4D8E0"
    case amethyst = "9B72F2"
    case champagne = "D4B483"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .crimson: return "KODE Kızıl"
        case .amber: return "Kehribar"
        case .titanium: return "Titanyum Gümüş"
        case .amethyst: return "Ametist Mor"
        case .champagne: return "Şampanya"
        }
    }

    var pressedHex: String {
        switch self {
        case .crimson: return "A81628"
        case .amber: return "C4842A"
        case .titanium: return "B7BCC6"
        case .amethyst: return "7E56D6"
        case .champagne: return "B89568"
        }
    }

    var prefersDarkLabel: Bool {
        switch self {
        case .amber, .titanium, .champagne: return true
        case .crimson, .amethyst: return false
        }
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
