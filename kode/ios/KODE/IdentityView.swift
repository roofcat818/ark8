import SwiftUI
import KODECore

struct IdentityView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ProfileAvatarView(size: 96)
                    if let image = QRRenderer.image(from: model.sessionInvitePayload) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 220, height: 220)
                            .padding(16)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                    }
                    Text(model.maskedKodeID)
                        .font(.system(.title2, design: .monospaced).weight(.semibold))
                        .onTapGesture { model.identityRevealed.toggle() }
                    Text("Buluşma Parolası")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                    Text(model.sessionInviteCode.isEmpty ? "—" : model.sessionInviteCode)
                        .font(.system(.title3, design: .monospaced).weight(.semibold))
                    if !model.sessionInviteCode.isEmpty {
                        ShareLink(item: model.meetShareLink) {
                            Label("Buluşma bağlantısını paylaş", systemImage: "square.and.arrow.up")
                        }
                    }
                    ShareLink(item: model.profileShareLink) {
                        Label("Beni ekle bağlantısı", systemImage: "person.badge.plus")
                    }
                    Button("Yeni buluşma parolası") { model.startMeetCode() }
                        .font(.caption)
                        .onAppear {
                            if model.sessionInviteCode.isEmpty { model.startMeetCode() }
                        }
                    Text(model.profile.displayName)
                        .foregroundStyle(model.palette.secondary)
                    Text(model.profile.presence.turkishLabel)
                        .font(.footnote)
                        .foregroundStyle(model.profile.presence.semanticColor)

                    Text("Kod 10 dakika geçerlidir. Karşı taraf kodu girince veya QR’ı tarayınca kişi eklenir.")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
            }
            .background(model.palette.background)
            .foregroundStyle(model.palette.text)
            .navigationTitle(model.t("tab.identity"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.t("common.close")) { model.showIdentity = false }
                }
            }
        }
    }
}
