import SwiftUI
import KODECore

struct ProfileCardView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showQR = false

    private var username: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    identityCard
                    if showQR {
                        IdentityView()
                            .frame(minHeight: 280)
                    }
                    Button("Spark avatar, kapak ve Sesli İmza") {
                        dismiss()
                        model.selectedTab = 2
                        model.worldHubOpenStudio = true
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                    Button("Ayarlar") {
                        dismiss()
                        model.showSettings = true
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(hex: "A1A7B5"))
                }
                .padding(16)
            }
            .background(Color(hex: "07080C"))
            .navigationTitle("Profil Kartı")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
        .presentationDetents([.medium, .large])
    }

    private var identityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let cover = model.activeProfileCover, model.activeSparkCharacter != nil {
                SparkProfileCoverView(
                    style: cover,
                    height: 110,
                    animated: model.sparkAvatarMotionEnabled,
                    fadeToColor: Color(hex: "101218")
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            HStack(spacing: 12) {
                ProfileAvatarView(size: 58)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.ownNickname)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(.white)
                    Text(username.isEmpty ? "KODE" : "@\(username)")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "94A3B8"))
                    Menu {
                        Button("Çevrimiçi") { model.setPresence(.online) }
                        Button("Rahatsız etme") { model.setPresence(.dnd) }
                        Button("Uzakta") { model.setPresence(.away) }
                    } label: {
                        Text("● \(model.profile.presence.pillLabel)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color(hex: "2DD4BF"))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color(hex: "2DD4BF").opacity(0.14))
                            .clipShape(Capsule())
                    }
                }
                Spacer()
                Button {
                    showQR.toggle()
                } label: {
                    Image(systemName: "qrcode")
                        .font(.headline)
                        .foregroundStyle(showQR ? Color(hex: "042F2E") : .white)
                        .frame(width: 40, height: 40)
                        .background(showQR ? Color(hex: "2DD4BF") : Color(hex: "181C26"))
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
            }
        }
        .padding(14)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
        )
    }
}
