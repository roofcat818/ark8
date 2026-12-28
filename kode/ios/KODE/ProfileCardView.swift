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
                VStack(spacing: 0) {
                    coverHero
                    VStack(alignment: .leading, spacing: 14) {
                        identityBlock
                        if showQR {
                            IdentityView()
                                .frame(minHeight: 280)
                        }
                        Button("Spark avatar, kapak ve Sesli İmza") {
                            dismiss()
                            model.selectedTab = 1
                            model.worldHubOpenStudio = true
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                        Button("Ayarlar") {
                            dismiss()
                            model.selectedTab = 3
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(hex: "A1A7B5"))
                    }
                    .padding(16)
                }
            }
            .background(Color(hex: "07080C"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
        .presentationDetents([.large])
        .onAppear {
            if model.usesSparkAvatar() {
                SparkSignatureEngine.shared.playSparkla(character: model.activeSparkCharacter)
            }
        }
    }

    private var coverHero: some View {
        ZStack(alignment: .bottom) {
            if let cover = model.activeProfileCover {
                SparkProfileCoverView(
                    style: cover,
                    height: 168,
                    animated: model.sparkAvatarMotionEnabled,
                    fadeToColor: Color(hex: "07080C")
                )
                .frame(maxWidth: .infinity)
                .frame(height: 168)
                .clipped()
            } else {
                LinearGradient(
                    colors: [Color(hex: "161B26"), Color(hex: "07080C")],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 132)
            }
            Group {
                if let sparkChar = model.activeSparkCharacter {
                    SparkHeroProfileAvatar(
                        character: sparkChar,
                        frameStyle: model.profile.frameStyle(for: sparkChar),
                        size: 96,
                        animated: model.sparkAvatarMotionEnabled
                    )
                } else {
                    ProfileAvatarView(size: 88)
                        .overlay {
                            if model.profile.avatarPreset == .spark && model.profile.photoFile == nil {
                                KlasikSparkRingOverlay(size: 88, animated: model.sparkAvatarMotionEnabled)
                            }
                        }
                }
            }
            .offset(y: 36)
        }
        .padding(.bottom, 44)
    }

    private var identityBlock: some View {
        HStack(spacing: 12) {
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
                if !model.profile.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(model.profile.bio)
                        .font(.caption)
                        .foregroundStyle(Color(hex: "A1A7B5"))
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
        .padding(14)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
        )
    }
}
