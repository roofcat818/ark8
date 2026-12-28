import SwiftUI
import KODECore

struct ProfileCardView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showQR = false
    @State private var settingsTab = 0
    @State private var showGuide = false
    @State private var confirmDestroy = false

    private var username: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    private var statusOnline: Bool { model.profile.presence == .online }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    coverHero
                    identityPassport
                    studioLink
                    KODEInlineSettingsPanel(
                        settingsTab: $settingsTab,
                        onDestroy: { confirmDestroy = true },
                        onGuide: { showGuide = true },
                        onSignOut: { model.selectedTab = 3 }
                    )
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .background(Color(hex: "07080C"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .sheet(isPresented: $showGuide) {
                HowKODEWorksView { showGuide = false }
            }
            .sheet(isPresented: $confirmDestroy) {
                DestroyAccountSheet()
            }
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
            passportAvatar(size: 72)
                .offset(y: 28)
        }
        .padding(.bottom, 36)
        .padding(.horizontal, -16)
    }

    private var identityPassport: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                passportAvatar(size: 58)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(model.ownNickname)
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Button {
                            model.setPresence(statusOnline ? .dnd : .online)
                        } label: {
                            Text("● \(statusOnline ? "Çevrimiçi" : "Meşgul")")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(statusOnline ? Color(hex: "2DD4BF") : Color(hex: "94A3B8"))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(statusOnline ? Color(hex: "2DD4BF").opacity(0.14) : Color(hex: "181C26"))
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule().stroke(statusOnline ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: 1)
                                )
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .accessibilityLabel("Durum")
                    }
                    Text(username.isEmpty ? "Kayıt yok. İz yok." : "@\(username) · Kayıt yok. İz yok.")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: "94A3B8"))
                }
                Spacer(minLength: 0)
                Button {
                    showQR.toggle()
                } label: {
                    Text("⊞")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(showQR ? Color(hex: "042F2E") : Color(hex: "F3F4F6"))
                        .frame(width: 40, height: 40)
                        .background(showQR ? Color(hex: "2DD4BF") : Color(hex: "181C26"))
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(showQR ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: 1)
                        )
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("KODE Kimlik QR")
            }

            if showQR {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("KODE Kimlik QR")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Arkadaş eklemek için okut")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(hex: "94A3B8"))
                    }
                    Spacer()
                    if let image = QRRenderer.branded(from: model.profileShareLink) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 46, height: 46)
                            .padding(4)
                            .background(Color(hex: "F3F4F6"))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .padding(12)
                .background(Color(hex: "07080C"))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color(hex: "242938"), lineWidth: 1)
                )
            }
        }
        .padding(14)
        .background(
            ZStack {
                Color(hex: "101218")
                RadialGradient(colors: [Color(hex: "38BDF8").opacity(0.26), Color.clear], center: UnitPoint(x: 0.12, y: 0.30), startRadius: 4, endRadius: 160)
                RadialGradient(colors: [Color(hex: "F472B6").opacity(0.20), Color.clear], center: UnitPoint(x: 0.88, y: 0.20), startRadius: 4, endRadius: 150)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
        )
    }

    private func passportAvatar(size: CGFloat) -> some View {
        ZStack(alignment: .top) {
            Group {
                if let sparkChar = model.activeSparkCharacter {
                    SparkHeroProfileAvatar(
                        character: sparkChar,
                        frameStyle: model.profile.frameStyle(for: sparkChar),
                        size: size,
                        animated: model.sparkAvatarMotionEnabled
                    )
                } else {
                    ProfileAvatarView(size: size)
                        .overlay {
                            if model.usesSparkAvatar() {
                                KlasikSparkRingOverlay(size: size, animated: model.sparkAvatarMotionEnabled)
                            }
                        }
                }
            }
            .overlay(Circle().stroke(Color(hex: "38BDF8"), lineWidth: 2.5))
            .shadow(color: Color(hex: "38BDF8").opacity(0.4), radius: 9)
            if model.usesSparkAvatar() {
                Text("♛")
                    .font(.system(size: size * 0.22))
                    .offset(y: -size * 0.18)
            }
        }
    }

    private var studioLink: some View {
        Button("Spark avatar, kapak ve Sesli İmza → Stüdyom") {
            dismiss()
            model.openKODEWorld(tab: "studyo")
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(Color(hex: "2DD4BF"))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
