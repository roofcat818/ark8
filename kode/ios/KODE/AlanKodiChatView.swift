import SwiftUI
import KODECore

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
            .onAppear { model.loadAlanKodiLogs() }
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
