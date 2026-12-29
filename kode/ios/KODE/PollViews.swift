import KODECore
import SwiftUI

struct PinnedMessageBanner: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    let onTap: () -> Void
    let onUnpin: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onTap) {
                HStack(spacing: 10) {
                    Image(systemName: "pin.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "FFB36B"))
                        .frame(width: 24, height: 24)
                        .background(Color(hex: "FF7A6B").opacity(0.16))
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sabitlenmiş mesaj")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(hex: "FFB36B"))
                        KODEEmojiText(PinnedMessageRules.preview(text: ChatPreview.label(for: message)), size: 12, relativeTo: .caption)
                            .font(.caption)
                            .foregroundStyle(model.palette.text)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onUnpin) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(model.palette.secondary)
                    .frame(width: 28, height: 28)
                    .background(model.palette.elevated)
                    .clipShape(Circle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Sabitlemeyi kaldır")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Koz.fold(14, sharp: 5).fill(Koz.ember.opacity(0.10)))
        .overlay(Koz.fold(14, sharp: 5).stroke(Koz.ember.opacity(0.28), lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 8)
    }
}

struct PollBubbleCard: View {
    @EnvironmentObject var model: AppModel
    let state: KodePollState

    var body: some View {
        let tallies = state.tallies(selfID: model.kodeID)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "FFB36B"))
                Text(state.poll.closed ? "ANKET KAPANDI" : (state.poll.allowsMultiple ? "ÇOKLU ANKET" : "ANKET"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(state.poll.closed ? model.palette.secondary : Color(hex: "FFB36B"))
                Spacer()
                Text("\(state.totalVoters) oy")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(model.palette.secondary)
            }

            KODEEmojiText(state.poll.question, size: 15, relativeTo: .subheadline)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(model.palette.text)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 7) {
                ForEach(state.poll.options) { option in
                    let tally = tallies.first(where: { $0.optionID == option.id })
                    let votes = tally?.votes ?? 0
                    let fraction = tally?.fraction ?? 0
                    let selected = tally?.selectedByMe ?? false
                    let pct = Int((fraction * 100).rounded())

                    Button {
                        model.votePoll(pollID: state.poll.id, optionID: option.id)
                    } label: {
                        ZStack(alignment: .leading) {
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(selected ? Color(hex: "FF7A6B").opacity(0.24) : Color(hex: "1D2338"))
                                    .frame(width: max(0, geo.size.width * fraction))
                                    .animation(KODEMotion.snap, value: fraction)
                            }
                            HStack(spacing: 8) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(selected ? Color(hex: "FF7A6B") : model.palette.secondary)
                                KODEEmojiText(option.text, size: 15, relativeTo: .subheadline)
                                    .font(.subheadline.weight(selected ? .semibold : .regular))
                                    .foregroundStyle(model.palette.text)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 6)
                                if state.totalVoters > 0 {
                                    Text("\(pct)% (\(votes))")
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(selected ? Color(hex: "FFB36B") : model.palette.secondary)
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                        }
                        .background(model.palette.background.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(selected ? Color(hex: "FF7A6B").opacity(0.7) : model.palette.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    .disabled(state.poll.closed)
                }
            }

            if !state.poll.closed && model.canClosePoll(state) {
                HStack {
                    Spacer()
                    Button("Anketi kapat") {
                        model.closePoll(pollID: state.poll.id)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: "F5B544"))
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: 290, alignment: .leading)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(model.palette.hairline, lineWidth: 1)
        )
    }
}

struct PollComposerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let threadID: String

    @State private var question = ""
    @State private var options: [String] = ["", ""]
    @State private var allowsMultiple = false

    private var canSubmit: Bool {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let validOptions = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return !q.isEmpty && validOptions.count >= KodePollWire.minOptions
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Soru") {
                    TextField("Anket sorusunu yaz...", text: $question, axis: .vertical)
                        .lineLimit(1...3)
                        .foregroundStyle(model.palette.text)
                        .listRowBackground(model.palette.surface)
                }

                Section("Seçenekler") {
                    ForEach(options.indices, id: \.self) { idx in
                        HStack(spacing: 8) {
                            TextField("Seçenek \(idx + 1)", text: $options[idx])
                                .foregroundStyle(model.palette.text)
                            if options.count > KodePollWire.minOptions {
                                Button {
                                    options.remove(at: idx)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(Color(hex: "F87171"))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .listRowBackground(model.palette.surface)
                    }
                    if options.count < KodePollWire.maxOptions {
                        Button {
                            options.append("")
                        } label: {
                            Label("Seçenek ekle", systemImage: "plus.circle.fill")
                                .foregroundStyle(Color(hex: "FFB36B"))
                        }
                        .listRowBackground(model.palette.surface)
                    }
                }

                Section {
                    Toggle("Birden fazla seçime izin ver", isOn: $allowsMultiple)
                        .tint(Color(hex: "FF7A6B"))
                        .listRowBackground(model.palette.surface)
                }

                Section {
                    Button {
                        model.sendThreadPoll(
                            question: question,
                            optionTexts: options,
                            allowsMultiple: allowsMultiple,
                            threadID: threadID
                        )
                        dismiss()
                    } label: {
                        Text("Anketi gönder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(KODEPrimaryButtonStyle())
                    .disabled(!canSubmit)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
            }
            .scrollContentBackground(.hidden)
            .background(KozBackdrop())
            .navigationTitle("Yeni Anket")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton { dismiss() }
                }
            }
        }
    }
}
