import SwiftUI
import KODECore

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
        .accessibilityLabel(status.turkishLabel)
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
