import SwiftUI
import UIKit
import KODECore

struct IdentityView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                KimligimCard()
                    .padding(20)
            }
            .background(model.palette.background)
            .foregroundStyle(model.palette.text)
            .navigationTitle("Kimliğim")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton { model.showIdentity = false }
                }
            }
            .task { await model.refreshKodePoints() }
        }
    }
}

struct KimligimCard: View {
    @EnvironmentObject var model: AppModel

    private var kodeAdi: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    var body: some View {
        VStack(spacing: 16) {
            ProfileAvatarView(size: 84)
            Text(model.ownNickname)
                .font(KODEType.title)
            Text(FeedScore.badgeTitle(for: model.kodePoints))
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
            PresenceEditor()
            Button("Ayarlar") { model.showSettings = true }
                .buttonStyle(KODESecondaryButtonStyle())
            if !kodeAdi.isEmpty, !model.settings.hideUsername {
                Text("@\(kodeAdi)")
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            OwnNowPlayingCard()
            if let image = QRRenderer.branded(from: model.profileShareLink) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 196, height: 196)
                    .padding(16)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(model.palette.hairline, lineWidth: 1)
                    )
            }
            HStack(spacing: 12) {
                ShareLink(item: model.profileShareLink) {
                    Text("Paylaş")
                }
                .buttonStyle(KODEPrimaryButtonStyle())
                Button("Bağlantıyı kopyala") {
                    UIPasteboard.general.string = model.profileShareLink
                    model.toast = "Kopyalandı"
                }
                .buttonStyle(KODESecondaryButtonStyle())
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(model.palette.hairline, lineWidth: 1)
        )
    }
}
