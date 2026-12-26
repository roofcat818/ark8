import SwiftUI
import PhotosUI

struct HowKODEWorksView: View {
    @EnvironmentObject var model: AppModel
    var onFinished: () -> Void
    @State private var page = 0

    private var english: Bool {
        if model.language == .en { return true }
        if model.language == .tr { return false }
        return Locale.current.language.languageCode?.identifier != "tr"
    }

    private var cards: [(String, String)] {
        if english {
            return [
                ("Zero signup, full privacy", "No phone number or email. Your keys stay only on this device. Every message expires within 24 hours and chats clear automatically — your contacts list stays intact."),
                ("Meet password & QR", "Open a direct encrypted line with a single-use 10-minute password or QR code."),
                ("Radio, view-once & destroy", "Push-to-talk radio, photos and videos that vanish after opening, screenshot alerts, and one-tap Destroy Account."),
            ]
        }
        return [
            ("Sıfır Kayıt, Tam Gizlilik", "Telefon numarası veya e-posta yok; anahtarların sadece cihazında durur. Her mesaj en fazla 24 saat saklanır ve sohbet otomatik temizlenir; kişi listen silinmez."),
            ("Buluşma Parolası & QR", "Karşı tarafla 10 dakikalık tek kullanımlık parola veya QR kodla doğrudan şifreli hat kur."),
            ("Telsiz, Tek Kullanımlık & İmha", "Bas-konuş telsiz, açılınca imha olan fotoğraf/video, ekran görüntüsü uyarısı ve tek tuşla Hesabı İmha Et."),
        ]
    }

    var body: some View {
        VStack(spacing: 22) {
            HStack {
                Spacer()
                Button(english ? "Skip" : "Atla", action: onFinished)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
            Text(cards[page].0)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(model.palette.accent)
                .multilineTextAlignment(.center)
            Text(cards[page].1)
                .font(.body)
                .foregroundStyle(model.palette.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
            HStack(spacing: 8) {
                ForEach(0..<cards.count, id: \.self) { index in
                    Circle()
                        .fill(index == page ? model.palette.accent : model.palette.elevated)
                        .frame(width: 8, height: 8)
                }
            }
            Spacer()
            Button(page == cards.count - 1 ? (english ? "Get Started" : "Başla") : (english ? "Next" : "İleri")) {
                if page == cards.count - 1 {
                    onFinished()
                } else {
                    page += 1
                }
            }
            .buttonStyle(KODEPrimaryButton())
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.024, green: 0.024, blue: 0.031))
    }
}

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showGuide = !UserDefaults.standard.bool(forKey: "kode.guide.seen")

    var body: some View {
        if showGuide {
            HowKODEWorksView {
                UserDefaults.standard.set(true, forKey: "kode.guide.seen")
                showGuide = false
            }
        } else {
            profileSetup
        }
    }

    private var profileSetup: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("KODE")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(model.palette.accent)
                Text(model.t("onboard.tagline"))
                    .foregroundStyle(model.palette.secondary)

                TextField("Görünen Ad", text: $model.profile.displayName)
                    .padding(12)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                ProfileAvatarView(size: 88)
                HStack(spacing: 12) {
                    ForEach(AvatarPreset.allCases) { preset in
                        Button {
                            model.profile.avatarPreset = preset
                            model.profile.avatarSymbol = preset.symbol
                        } label: {
                            VStack(spacing: 6) {
                                KODEMascotAvatar(
                                    style: KODEAvatarStyle.from(preset: preset),
                                    size: 54,
                                    accent: model.palette.accent
                                )
                                Text(preset.turkishLabel).font(.caption2)
                            }
                            .padding(8)
                            .background(model.profile.avatarPreset == preset ? model.palette.accent.opacity(0.25) : model.palette.elevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Text(model.t("profile.pick"))
                    }
                    Button(model.t("profile.camera")) { showCamera = true }
                }

                Button("Başla") {
                    model.completeOnboarding()
                }
                .buttonStyle(KODEPrimaryButton())
            }
            .padding(24)
        }
        .foregroundStyle(model.palette.text)
        .onAppear {
            model.profile.presence = .available
            if model.profile.bio.isEmpty {
                model.profile.bio = "Güvenlik için KODE"
            }
        }
        .onChange(of: pickerItem) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self) {
                    model.setProfilePhoto(data)
                }
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { data in model.setProfilePhoto(data) }
        }
    }
}

struct KODEPrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.accentColor.opacity(configuration.isPressed ? 0.75 : 1))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
