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
                Button(english ? "Skip" : "Atla", action: onFinished)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                Spacer()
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
                AvatarPresetPicker { preset in
                    model.chooseAvatarPreset(preset)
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
    @State private var invitedBy = ""
    @State private var busy = false
    @State private var availability = ""
    @State private var availabilityTask: Task<Void, Never>?
    @State private var regStep = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var aurora = false

    var body: some View {
        ZStack {
            Color(hex: "07080C").ignoresSafeArea()
            Circle()
                .fill(Color(hex: "2DD4BF").opacity(0.16))
                .frame(width: 260, height: 260)
                .blur(radius: 40)
                .offset(x: 120, y: -220)
            VStack(spacing: 16) {
                HStack {
                    KODELogo(size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("KODE").font(.headline.weight(.heavy)).foregroundStyle(.white)
                        Text("Parola cihazından çıkmaz").font(.caption2).foregroundStyle(Color(hex: "94A3B8"))
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        modeChip("Giriş", 0)
                        modeChip("Kayıt", 1)
                    }
                    .padding(3)
                    .background(Color(hex: "101218"))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                if mode == 1 {
                    HStack(spacing: 8) {
                        Capsule().fill(Color(hex: "2DD4BF")).frame(height: 4)
                        Capsule().fill(regStep == 2 ? Color(hex: "2DD4BF") : Color(hex: "242938")).frame(height: 4)
                        Text("Adım \(regStep)/2").font(.caption2.weight(.bold)).foregroundStyle(Color(hex: "94A3B8"))
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    if mode == 0 {
                        Text("Tekrar hoş geldin").font(.headline.weight(.heavy)).foregroundStyle(.white)
                        authField("KODE ADI", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        passwordRow
                    } else if regStep == 1 {
                        Text("Kimliğini ve parolanı belirle").font(.headline.weight(.heavy)).foregroundStyle(.white)
                        HStack {
                            Text("KODE ADI").font(.caption.weight(.bold)).foregroundStyle(Color(hex: "94A3B8"))
                            Spacer()
                            Text(availability.isEmpty ? "3–20 karakter" : availability)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(availability == "Kullanılabilir" ? Color(hex: "2DD4BF") : Color(hex: "94A3B8"))
                        }
                        authField("KODE ADI", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        passwordRow
                        confirmRow
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ruleChip("8+ karakter", password.count >= 8)
                            ruleChip("En az 1 harf", password.contains(where: \.isLetter))
                            ruleChip("En az 1 rakam", password.contains(where: \.isNumber))
                            ruleChip("Eşleşiyor", !confirm.isEmpty && confirm == password)
                        }
                    } else {
                        Text("Son dokunuş").font(.headline.weight(.heavy)).foregroundStyle(.white)
                        authField("Takma ad", text: $nick)
                        AvatarPresetPicker(includeSpark: false) { preset in
                            model.chooseAvatarPreset(preset)
                        }
                        authField("Davet eden KODE ADI (isteğe bağlı)", text: $invitedBy)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                .padding(16)
                .background(Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: "242938"), lineWidth: 1))
                Spacer()
                HStack(spacing: 8) {
                    if mode == 1 && regStep == 2 {
                        Button("Geri") { regStep = 1 }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .background(Color(hex: "101218"))
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    Button(primaryTitle) { submit() }
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Color(hex: "042F2E"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(primaryEnabled ? Color(hex: "2DD4BF") : Color(hex: "181C26"))
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .disabled(!primaryEnabled || busy)
                }
            }
            .padding(18)
        }
        .foregroundStyle(model.palette.text)
        .onChange(of: username) { _, _ in scheduleAvailability() }
        .onChange(of: mode) { _, _ in
            regStep = 1
            scheduleAvailability()
        }
    }

    private var passwordRow: some View {
        HStack {
            Group {
                if showPassword { TextField("Parola", text: $password) }
                else { SecureField("Parola", text: $password) }
            }
            Button(showPassword ? "Gizle" : "Göster") { showPassword.toggle() }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(hex: "2DD4BF"))
        }
        .padding(12)
        .background(Color(hex: "181C26"))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var confirmRow: some View {
        Group {
            if showPassword { TextField("Parolayı doğrula", text: $confirm) }
            else { SecureField("Parolayı doğrula", text: $confirm) }
        }
        .padding(12)
        .background(Color(hex: "181C26"))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func modeChip(_ title: String, _ value: Int) -> some View {
        Button(title) { mode = value }
            .font(.caption.weight(.heavy))
            .foregroundStyle(mode == value ? Color(hex: "042F2E") : Color(hex: "94A3B8"))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(mode == value ? Color(hex: "2DD4BF") : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func ruleChip(_ title: String, _ ok: Bool) -> some View {
        Text("\(ok ? "✓" : "○") \(title)")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(ok ? Color(hex: "2DD4BF") : Color(hex: "64748B"))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(ok ? Color(hex: "2DD4BF").opacity(0.14) : Color(hex: "07080C"))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private var step1Ready: Bool {
        passwordReady && availability != "Alınmış" && AccountUsername.normalize(username) != nil
    }

    private var primaryEnabled: Bool {
        if mode == 0 { return !username.isEmpty && !password.isEmpty }
        if regStep == 1 { return step1Ready }
        return passwordReady && availability != "Alınmış"
    }

    private var primaryTitle: String {
        if busy { return "Bekleyin" }
        if mode == 0 { return "Giriş Yap" }
        return regStep == 1 ? "Devam Et" : "Hesap Oluştur"
    }

    private func submit() {
        if mode == 1 && regStep == 1 {
            regStep = 2
            return
        }
        busy = true
        Task {
            if mode == 0 {
                _ = await model.loginAccount(username: username, password: password)
            } else {
                _ = await model.registerAccount(username: username, password: password, displayName: nick, invitedBy: invitedBy)
            }
            busy = false
        }
    }

    private var authBackground: some View {
        ZStack {
            model.palette.background
            Circle()
                .fill(Color(hex: "2DD4BF").opacity(0.28))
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
            .font(KODEType.headline)
            .foregroundStyle(Color(hex: "07120C"))
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 18)
            .background(
                LinearGradient(
                    colors: [Color(hex: "34D399"), Color(hex: "2DD4BF")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous)
                    .stroke(Color(hex: "6EE7A8").opacity(0.42), lineWidth: 1)
            )
            .shadow(color: Color(hex: "2DD4BF").opacity(0.24), radius: 10, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
