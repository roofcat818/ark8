import SwiftUI
import KODECore

struct PresenceDot: View {
    let status: PresenceStatus
    var size: CGFloat = 12

    var body: some View {
        ZStack {
            Circle()
                .fill(status == .invisible || status == .offline ? Color.clear : status.semanticColor)
                .overlay(Circle().stroke(status.semanticColor, lineWidth: status == .invisible || status == .offline ? 2 : 0))
            if status == .away {
                Image(systemName: "moon.fill")
                    .font(.system(size: size * 0.55))
                    .foregroundStyle(.white)
            }
            if status == .dnd {
                Image(systemName: "minus")
                    .font(.system(size: size * 0.55, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
    }
}

struct PresencePickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var duration: PresenceDuration = .untilChanged

    var body: some View {
        NavigationStack {
            List {
                ForEach(PresenceStatus.switcherCases, id: \.self) { status in
                    Button {
                        model.setPresence(status, note: note, duration: duration)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            PresenceDot(status: status, size: 16)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(status.turkishLabel).foregroundStyle(model.palette.text)
                                Text(status.explanation).font(.caption).foregroundStyle(model.palette.secondary)
                            }
                        }
                    }
                }
                Section("Özel not") {
                    TextField("Maçtayım", text: $note)
                        .onChange(of: note) { _, value in
                            note = PresenceRules.clampNote(value)
                        }
                }
                Section("Süre") {
                    Picker("Süre", selection: $duration) {
                        ForEach(PresenceDuration.allCases, id: \.self) { item in
                            Text(item.turkishLabel).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("Durum")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
            .onAppear { note = model.profile.presenceNote }
        }
    }
}
