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

struct PresenceEditor: View {
    @EnvironmentObject var model: AppModel
    @State private var note = ""
    @State private var duration: PresenceDuration = .untilChanged

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(PresenceStatus.switcherCases, id: \.self) { status in
                Button {
                    model.setPresence(status, note: note, duration: duration)
                } label: {
                    HStack(spacing: 12) {
                        PresenceDot(status: status, size: 16)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(status.turkishLabel).foregroundStyle(model.palette.text)
                            Text(status.explanation).font(.caption).foregroundStyle(model.palette.secondary)
                        }
                        Spacer()
                        if model.profile.presence == status {
                            Image(systemName: "checkmark").foregroundStyle(model.palette.accent)
                        }
                    }
                    .padding(12)
                    .background(model.palette.elevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            Text("Özel not")
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
            TextField("Maçtayım", text: $note)
                .padding(12)
                .background(model.palette.elevated)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onChange(of: note) { _, value in
                    note = PresenceRules.clampNote(value)
                }
            Text("Süre")
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
            VStack(spacing: 8) {
                ForEach(PresenceDuration.allCases, id: \.self) { item in
                    Button {
                        duration = item
                        model.setPresence(model.profile.presence, note: note, duration: item)
                    } label: {
                        HStack {
                            Text(item.turkishLabel)
                                .foregroundStyle(model.palette.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            if duration == item {
                                Image(systemName: "checkmark").foregroundStyle(model.palette.accent)
                            }
                        }
                        .padding(12)
                        .background(model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
        }
        .onAppear { note = model.profile.presenceNote }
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
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle("Durum")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
    }
}
