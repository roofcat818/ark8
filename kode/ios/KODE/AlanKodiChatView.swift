import SwiftUI
import KODECore

struct AlanKodiMemberRow: View {
    @EnvironmentObject var model: AppModel
    var compact: Bool

    var body: some View {
        HStack(spacing: 10) {
            KodeBotAvatar(size: compact ? 34 : 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(AlanKodi.botName)
                        .foregroundStyle(model.palette.text)
                    Text(AlanKodi.botLabel)
                        .font(KozFont.mono(8.5, weight: .semibold))
                        .foregroundStyle(Koz.apricot)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Koz.ember.opacity(0.16)))
                }
                Text("Alan yardımcısı")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
        }
        .accessibilityLabel("\(AlanKodi.botName), bot")
    }
}

struct AlanKodiChatView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alanID: String
    @State private var draft = ""

    private var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let alan, model.canUseAlanKodi(alan) {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            kodiBubble("Bu panel yalnızca sana açık. Komutların diğer üyelere görünmez. /yardim yaz.")
                            ForEach(model.alanKodiSaved[alan.id] ?? []) { item in
                                HStack(alignment: .top, spacing: 8) {
                                    kodiBubble(item.text)
                                    Button("Sil") { model.deleteAlanKodiSaved(id: item.id, alanID: alan.id) }
                                        .font(.caption.weight(.semibold))
                                }
                            }
                            ForEach(model.alanKodiLines(for: alan.id)) { line in
                                staffBubble(line.command)
                                kodiBubble(line.reply)
                            }
                        }
                        .padding(16)
                    }
                    HStack(spacing: 8) {
                        TextField("Alan Kodi'ye yaz", text: $draft)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(model.palette.elevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Button("Gönder") { send(alan) }
                            .font(.subheadline.weight(.semibold))
                            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(12)
                } else {
                    KODEEmptyState(icon: "lock", title: "Alan Kodi kapalı", detail: "Bu paneli yalnızca yönetici ve moderatör açar.")
                }
            }
            .background(KozBackdrop())
            .navigationTitle(AlanKodi.botName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { KCloseButton() }
            }
            .onAppear {
                model.loadAlanKodiLogs()
                model.loadAlanKodiSaved()
            }
        }
    }

    private func send(_ alan: KodeAlan) {
        let text = draft
        draft = ""
        Task { _ = await model.runAlanKodi(text, alan: alan) }
    }

    private func kodiBubble(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            KodeBotAvatar(size: 28)
            Text(text)
                .font(KozFont.body(15))
                .foregroundStyle(model.palette.text)
                .padding(10)
                .background(model.palette.elevated)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Spacer(minLength: 24)
        }
    }

    private func staffBubble(_ text: String) -> some View {
        HStack {
            Spacer(minLength: 40)
            Text(text)
                .font(KozFont.body(15))
                .foregroundStyle(Koz.onEmber)
                .padding(10)
                .background(Koz.ember.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
