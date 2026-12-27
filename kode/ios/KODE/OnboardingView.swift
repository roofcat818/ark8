import SwiftUI
import PhotosUI
import KODECore

struct HowKODEWorksView: View {
    @EnvironmentObject var model: AppModel
    var onFinished: () -> Void
    @State private var page = 0

    private var english: Bool {
        if model.language == .en { return true }
        return false
    }

    private var cards: [(String, String)] {
        if english {
            return [
                ("Zero signup, full privacy", "No phone number or email. Your keys stay only on this device. Every message expires within 24 hours and chats clear automatically — your contacts list stays intact."),
                ("Add a friend", "Add someone by KODENAME, invite link, or QR."),
                ("Radio, view-once & destroy", "Push-to-talk radio, photos and videos that vanish after opening, screenshot alerts, and one-tap Destroy Account."),
            ]
        }
        return [
            ("KODE ADI ve parola", "Telefon veya e-posta yok. Parola cihazından çıkmaz. Mesajlar en fazla 24 saat durur."),
            ("Arkadaş ekle", "KODE ADI, bağlantı veya QR ile ekle."),
            ("Sohbet, hikâye ve arama", "Şifreli sohbet, hikâye, grup ve Alan. İstediğin an hesabını silebilirsin."),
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
        .background(model.palette.background)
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
            AccountOnboardingView()
        }
    }

    private var profileSetup: some View {
        ScrollView {
            VStack(spacing: 18) {
                KODELogo(size: 72)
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
                        .buttonStyle(KODEPressButtonStyle())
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
            model.profile.presence = .online
            if model.profile.bio.isEmpty || model.profile.bio == ProfileNotes.legacyBio {
                model.profile.bio = ProfileNotes.slogan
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

struct AccountOnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var mode = 0
    @State private var username = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var showPassword = false
    @State private var nick = ""
    @State private var busy = false
    @State private var availability = ""
    @State private var availabilityTask: Task<Void, Never>?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var aurora = false

    var body: some View {
        ZStack {
            authBackground
            ScrollView {
                VStack(spacing: 16) {
                    KODELogo(size: 76)
                        .shadow(color: Color(hex: "34D399").opacity(aurora ? 0.7 : 0.28), radius: aurora ? 18 : 8)
                    Text("KODE")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(model.palette.accent)
                    Text("KODE ADI ve parolayla gir. Parola cihazından çıkmaz.")
                        .font(.subheadline)
                        .foregroundStyle(model.palette.secondary)
                        .multilineTextAlignment(.center)
                    VStack(spacing: 12) {
                        Picker("Hesap", selection: $mode) {
                            Text("Giriş").tag(0)
                            Text("Kayıt").tag(1)
                        }
                        .pickerStyle(.segmented)
                        if mode == 1 {
                            authField("Takma ad", text: $nick)
                            ProfileAvatarView(size: 72)
                            HStack(spacing: 12) {
                                ForEach(AvatarPreset.allCases) { preset in
                                    Button {
                                        model.profile.avatarPreset = preset
                                        model.profile.avatarSymbol = preset.symbol
                                    } label: {
                                        KODEMascotAvatar(style: KODEAvatarStyle.from(preset: preset), size: 44, accent: model.palette.accent)
                                    }
                                    .buttonStyle(KODEPressButtonStyle())
                                }
                            }
                        }
                        authField("KODE ADI", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        HStack {
                            Group {
                                if showPassword {
                                    TextField("Parola", text: $password)
                                } else {
                                    SecureField("Parola", text: $password)
                                }
                            }
                            Button(showPassword ? "Gizle" : "Göster") { showPassword.toggle() }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(model.palette.accent)
                        }
                        .padding(14)
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(model.palette.accent.opacity(0.28), lineWidth: 1))
                        if mode == 1 {
                            SecureField("Parolayı doğrula", text: $confirm)
                                .padding(14)
                                .background(.ultraThinMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(model.palette.accent.opacity(0.28), lineWidth: 1))
                            passwordRule("En az 8 karakter", password.count >= 8)
                            passwordRule("En az 1 harf", password.contains(where: \.isLetter))
                            passwordRule("En az 1 rakam", password.contains(where: \.isNumber))
                            passwordRule("Parolalar eşleşiyor", !confirm.isEmpty && confirm == password)
                            if !password.isEmpty, password.allSatisfy(\.isNumber) {
                                Text("Parola yalnızca rakamlardan oluşamaz. Bir harf ekleyin.")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(model.palette.danger)
                            } else if !password.isEmpty, !passwordReady {
                                Text(passwordHint)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(model.palette.danger)
                            }
                            Text("KODE ADI: 3–20 karakter, a–z, 0–9, _ ve .")
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                            if !availability.isEmpty {
                                Text(availability)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(availability == "Kullanılabilir" ? model.palette.accent : model.palette.danger)
                            }
                        }
                        Button(busy ? "Bekleyin" : (mode == 0 ? "Giriş yap" : "Hesap oluştur")) {
                            busy = true
                            Task {
                                if mode == 0 {
                                    _ = await model.loginAccount(username: username, password: password)
                                } else {
                                    _ = await model.registerAccount(username: username, password: password, displayName: nick)
                                }
                                busy = false
                            }
                        }
                        .font(.headline)
                        .foregroundStyle(Color(hex: "0B111C"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "6EE7A8"), Color(hex: "22C55E"), Color(hex: "14B8A6")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Color(hex: "22C55E").opacity(0.45), radius: 12, y: 4)
                        .disabled(busy || (mode == 1 && (!passwordReady || availability == "Alınmış")))
                    }
                    .padding(18)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                }
                .padding(24)
            }
        }
        .foregroundStyle(model.palette.text)
        .onAppear {
            guard !reduceMotion, !model.settings.reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { aurora = true }
        }
        .onChange(of: username) { _, _ in scheduleAvailability() }
        .onChange(of: mode) { _, _ in scheduleAvailability() }
    }

    private var authBackground: some View {
        ZStack {
            model.palette.background
            Circle()
                .fill(Color(hex: "22C55E").opacity(0.28))
                .frame(width: 280, height: 280)
                .blur(radius: 50)
                .offset(x: aurora ? 70 : -40, y: aurora ? -180 : -120)
            Circle()
                .fill(Color(hex: "14B8A6").opacity(0.22))
                .frame(width: 240, height: 240)
                .blur(radius: 46)
                .offset(x: aurora ? -80 : 50, y: aurora ? 220 : 160)
        }
        .ignoresSafeArea()
    }

    private func authField(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .padding(14)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(model.palette.accent.opacity(0.28), lineWidth: 1))
    }

    private var passwordReady: Bool {
        password.count >= 8 && password.contains(where: \.isLetter) && password.contains(where: \.isNumber) && confirm == password
    }

    private var passwordHint: String {
        if password.count < 8 { return "Parola en az 8 karakter olmalı." }
        if !password.contains(where: \.isLetter) { return "Parolada en az 1 harf olmalı." }
        if !password.contains(where: \.isNumber) { return "Parolada en az 1 rakam olmalı." }
        if confirm != password { return "Parolalar eşleşmiyor." }
        return "Parola kuralları tamamlanmadı."
    }

    private func scheduleAvailability() {
        availabilityTask?.cancel()
        availability = ""
        guard mode == 1, let normalized = AccountUsername.normalize(username) else { return }
        availabilityTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            let free = await AccountClient.available(username: normalized)
            await MainActor.run {
                if free == true { availability = "Kullanılabilir" }
                else if free == false { availability = "Alınmış" }
                else { availability = "Kontrol edilemedi" }
            }
        }
    }

    private func passwordRule(_ title: String, _ ok: Bool) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ok ? model.palette.accent : model.palette.secondary)
            Text(title).font(.caption).foregroundStyle(model.palette.secondary)
            Spacer()
        }
    }
}

struct KODEPrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.vertical, 14)
            .background(Color(hex: "22C55E").opacity(configuration.isPressed ? 0.86 : 1))
            .foregroundStyle(.black)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}
