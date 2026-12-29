import SwiftUI
import KODECore

private struct PresenceGlow: ViewModifier {
    var online: Bool
    var color: Color
    var size: CGFloat
    @Environment(\.kodePauseMotion) private var pauseMotion

    func body(content: Content) -> some View {
        content.shadow(
            color: online && !pauseMotion ? color.opacity(0.9) : .clear,
            radius: online && !pauseMotion ? max(3, size * 0.45) : 0
        )
    }
}

/// Köz tarzı durum simgeleri.
struct PresenceDot: View {
    let status: PresenceStatus
    var size: CGFloat = 12

    var body: some View {
        let color = status.semanticColor
        Canvas { ctx, canvas in
            let s = min(canvas.width, canvas.height)
            let full = CGRect(x: 0, y: 0, width: s, height: s)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: (x - r) * s, y: (y - r) * s, width: r * 2 * s, height: r * 2 * s))
            }
            let ink = Koz.ink
            switch status {
            case .online:
                ctx.fill(Path(ellipseIn: full), with: .color(color))
                ctx.fill(dot(0.5, 0.5, 0.2), with: .color(ink.opacity(0.85)))
            case .away:
                ctx.fill(Path(ellipseIn: full), with: .color(color))
                var moon = ctx
                moon.clip(to: dot(0.48, 0.52, 0.28))
                moon.fill(dot(0.48, 0.52, 0.28), with: .color(ink))
                moon.fill(dot(0.62, 0.4, 0.24), with: .color(color))
            case .dnd:
                ctx.fill(Path(ellipseIn: full), with: .color(color))
                var bar = Path()
                bar.move(to: p(0.3, 0.5))
                bar.addLine(to: p(0.7, 0.5))
                ctx.stroke(bar, with: .color(ink), style: StrokeStyle(lineWidth: max(1.2, s * 0.16), lineCap: .round))
            case .invisible:
                ctx.fill(Path(ellipseIn: full), with: .color(color))
                var slash = Path()
                slash.move(to: p(0.32, 0.68))
                slash.addLine(to: p(0.68, 0.32))
                ctx.stroke(slash, with: .color(ink), style: StrokeStyle(lineWidth: max(1.2, s * 0.14), lineCap: .round))
            case .offline:
                ctx.fill(Path(ellipseIn: full), with: .color(color))
                ctx.fill(dot(0.5, 0.5, 0.24), with: .color(ink))
                ctx.stroke(dot(0.5, 0.5, 0.24), with: .color(color.opacity(0.5)), lineWidth: max(0.6, s * 0.06))
            }
        }
        .frame(width: size, height: size)
        .modifier(PresenceGlow(online: status == .online, color: color, size: size))
        .accessibilityLabel(status.turkishLabel)
    }
}

enum KODEStatusGlyphKind {
    case sending, sent, delivered, read, lastSeen
}

/// Köz teslim ve son görülme simgeleri. Çift tik kullanmaz.
struct KODEStatusGlyph: View {
    let kind: KODEStatusGlyphKind
    var size: CGFloat = 12
    var lit: Bool = false

    var body: some View {
        let color: Color = {
            switch kind {
            case .read: return Koz.spark
            case .lastSeen: return Koz.apricot
            case .delivered: return Koz.teal
            case .sent, .sending: return Koz.muted
            }
        }()
        Canvas { ctx, canvas in
            let s = min(canvas.width, canvas.height)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            func spark(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
                var path = Path()
                path.move(to: p(cx, cy - r))
                path.addLine(to: p(cx + r * 0.72, cy))
                path.addLine(to: p(cx, cy + r))
                path.addLine(to: p(cx - r * 0.72, cy))
                path.closeSubpath()
                return path
            }
            switch kind {
            case .sending:
                ctx.stroke(Path(ellipseIn: CGRect(x: s * 0.18, y: s * 0.18, width: s * 0.64, height: s * 0.64)), with: .color(color), lineWidth: max(1, s * 0.12))
            case .sent:
                ctx.fill(spark(0.5, 0.5, 0.34), with: .color(color))
            case .delivered:
                ctx.fill(spark(0.38, 0.52, 0.28), with: .color(color.opacity(0.7)))
                ctx.fill(spark(0.62, 0.46, 0.3), with: .color(color))
            case .read:
                ctx.fill(spark(0.38, 0.52, 0.28), with: .color(color.opacity(0.85)))
                ctx.fill(spark(0.62, 0.46, 0.32), with: .color(color))
            case .lastSeen:
                let ring = Path(ellipseIn: CGRect(x: s * 0.12, y: s * 0.12, width: s * 0.76, height: s * 0.76))
                ctx.stroke(ring, with: .color(color), lineWidth: max(1, s * 0.12))
                var hand = Path()
                hand.move(to: p(0.5, 0.5))
                hand.addLine(to: p(0.5, 0.28))
                hand.move(to: p(0.5, 0.5))
                hand.addLine(to: p(0.68, 0.58))
                ctx.stroke(hand, with: .color(color), style: StrokeStyle(lineWidth: max(1, s * 0.1), lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .shadow(color: (kind == .read || lit) ? color.opacity(0.75) : .clear, radius: (kind == .read || lit) ? 3 : 0)
        .accessibilityLabel(label)
    }

    private var label: String {
        switch kind {
        case .sending: return "Gönderiliyor"
        case .sent: return "Gönderildi"
        case .delivered: return "İletildi"
        case .read: return "Okundu"
        case .lastSeen: return "Son görülme"
        }
    }
}

extension DeliveryStatus {
    var kodeGlyph: KODEStatusGlyphKind {
        switch self {
        case .sending: return .sending
        case .sent: return .sent
        case .delivered: return .delivered
        case .read: return .read
        case .failed: return .sending
        }
    }
}

struct PresenceEditor: View {
    @EnvironmentObject var model: AppModel
    @State private var note = ""
    @State private var duration: PresenceDuration = .untilChanged
    @FocusState private var noteFocused: Bool

    private let emojis = ["🎮", "🎧", "📚", "💼", "⚽️", "☕️", "😴", "🔥"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(PresenceStatus.switcherCases, id: \.self) { status in
                        statusTile(status)
                    }
                }
                Text(model.profile.presence.explanation)
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                    .padding(.horizontal, 4)
            }

            VStack(alignment: .leading, spacing: 8) {
                KozLabel(text: "Özel not")
                HStack(spacing: 8) {
                    TextField("Maçtayım", text: $note)
                        .font(KozFont.body(14.5))
                        .foregroundStyle(Koz.paper)
                        .focused($noteFocused)
                        .submitLabel(.done)
                        .onSubmit { saveNote() }
                        .onChange(of: note) { _, value in
                            if value.count > PresenceRules.noteLimit { note = String(value.prefix(PresenceRules.noteLimit)) }
                        }
                    if !note.isEmpty {
                        Button {
                            note = ""
                            saveNote()
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Koz.dim)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Notu temizle")
                    }
                    if PresenceRules.clampNote(note) != model.profile.presenceNote {
                        Button { saveNote(); noteFocused = false } label: {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Koz.onEmber)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(Koz.emberGradient))
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .accessibilityLabel("Notu kaydet")
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(Koz.fold(14, sharp: 5).fill(Koz.layer))
                .overlay(Koz.fold(14, sharp: 5).stroke(noteFocused ? Koz.ember : Koz.line, lineWidth: 1))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(emojis, id: \.self) { emoji in
                            Button {
                                KODEHaptics.selection()
                                note = String((note.isEmpty ? emoji : "\(emoji) \(note)").prefix(PresenceRules.noteLimit))
                                saveNote()
                            } label: {
                                KODEEmojiGlyph(emoji: emoji, size: 22)
                                    .frame(width: 38, height: 34)
                                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Koz.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Koz.line, lineWidth: 1))
                            }
                            .buttonStyle(KODEPressButtonStyle())
                            .accessibilityLabel("\(emoji) ekle")
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                KozLabel(text: "Süre")
                HStack(spacing: 6) {
                    ForEach(PresenceDuration.allCases, id: \.self) { item in
                        let on = duration == item
                        Button {
                            KODEHaptics.selection()
                            duration = item
                            model.setPresence(model.profile.presence, note: note, duration: item)
                        } label: {
                            Text(item == .untilChanged ? "Süresiz" : item.turkishLabel)
                                .font(KozFont.body(12.5, weight: .semibold, relativeTo: .caption))
                                .foregroundStyle(on ? Koz.onEmber : Koz.paper)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background {
                                    if on { Capsule().fill(Koz.emberGradient) } else { Capsule().fill(Koz.layer) }
                                }
                                .overlay(Capsule().stroke(on ? Color.clear : Koz.line, lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .accessibilityLabel(item.turkishLabel)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
        .onAppear { note = model.profile.presenceNote }
        .onChange(of: noteFocused) { _, focused in if !focused { saveNote() } }
        .onDisappear { saveNote() }
    }

    private func saveNote() {
        guard PresenceRules.clampNote(note) != model.profile.presenceNote else { return }
        model.setPresence(model.profile.presence, note: note, duration: duration)
    }

    private func statusTile(_ status: PresenceStatus) -> some View {
        let on = model.profile.presence == status
        let color = status.semanticColor
        let shape = Koz.fold(16, sharp: 5)
        return Button {
            KODEHaptics.selection()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                model.setPresence(status, note: note, duration: duration)
            }
        } label: {
            HStack(spacing: 8) {
                PresenceDot(status: status, size: 20)
                Text(status.turkishLabel)
                    .font(KozFont.body(13, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(on ? color : Koz.paper)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .frame(height: 48)
            .background(shape.fill(on ? color.opacity(0.18) : Koz.layer))
            .overlay(shape.stroke(on ? color : Koz.line, lineWidth: on ? 1.6 : 1))
            .contentShape(shape)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(status.turkishLabel)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct PresencePickerSheet: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                PresenceEditor()
                    .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(KozBackdrop())
            .navigationTitle("Durum")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
        .presentationDetents([.height(470), .large])
        .presentationDragIndicator(.visible)
    }
}
