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
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.t("common.close")) { model.showIdentity = false }
                }
            }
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
            KAvatar(name: model.profile.displayName.isEmpty ? "K" : model.profile.displayName, size: 84)
            Text(model.profile.displayName.isEmpty ? "KODE" : model.profile.displayName)
                .font(KODEType.title)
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
                        .font(KODEType.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(model.palette.accent)
                        .foregroundStyle(model.palette.onAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                Button("Bağlantıyı kopyala") {
                    UIPasteboard.general.string = model.profileShareLink
                    model.toast = "Kopyalandı"
                }
                .font(KODEType.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(model.palette.elevated)
                .foregroundStyle(model.palette.text)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
