import SwiftUI
import KODECore

struct WelcomeGateView: View {
    @EnvironmentObject var model: AppModel
    @State private var showGuide = !UserDefaults.standard.bool(forKey: "kode.guide.seen")

    var body: some View {
        if showGuide {
            HowKODEWorksView {
                UserDefaults.standard.set(true, forKey: "kode.guide.seen")
                showGuide = false
            }
        } else {
            WelcomeAuthView()
        }
    }
}

struct WelcomeAuthView: View {
    @EnvironmentObject var model: AppModel
    @State private var mode = 0
    @State private var username = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var nick = ""
    @State private var invitedBy = ""
    @State private var busy = false
    @State private var availability = ""
    @State private var regStep = 1
    @State private var availabilityTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("KODE")
                    .font(.system(size: 32, weight: .heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Text("Parola cihazından çıkmaz")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "A1A7B5"))
                HStack(spacing: 8) {
                    modeButton("Giriş", 0)
                    modeButton("Kayıt", 1)
                }
                if mode == 0 {
                    field("KODE ADI", text: $username)
                    SecureField("Parola", text: $password)
                        .padding(12)
                        .background(Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else if regStep == 1 {
                    Text("Kimliğini ve parolanı belirle")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(.white)
                    field("KODE ADI", text: $username)
                        .onChange(of: username) { _, _ in scheduleAvailability() }
                    Text(availability.isEmpty ? "3–20 karakter" : availability)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(availability == "Kullanılabilir" ? Color(hex: "2DD4BF") : Color(hex: "A1A7B5"))
                    SecureField("Parola", text: $password)
                        .padding(12)
                        .background(Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    SecureField("Parola tekrar", text: $confirm)
                        .padding(12)
                        .background(Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Button("Geri") { regStep = 1 }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                    Text("Son dokunuş")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(.white)
                    field("Takma ad", text: $nick)
                    field("Davet eden KODE ADI", text: $invitedBy)
                    AvatarPresetPicker(includeSpark: false) { preset in
                        model.chooseAvatarPreset(preset)
                    }
                }
                Button(primaryTitle) { submit() }
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Color(hex: "042423"))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(primaryEnabled ? Color(hex: "2DD4BF") : Color(hex: "242938"))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .disabled(!primaryEnabled || busy)
            }
            .padding(20)
        }
        .background(Color(hex: "07080C").ignoresSafeArea())
    }

    private func modeButton(_ title: String, _ value: Int) -> some View {
        Button(title) {
            mode = value
            regStep = 1
        }
        .font(.caption.weight(.heavy))
        .foregroundStyle(mode == value ? Color(hex: "042423") : Color(hex: "F3F4F6"))
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(mode == value ? Color(hex: "2DD4BF") : Color(hex: "101218"))
        .clipShape(Capsule())
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(12)
            .background(Color(hex: "101218"))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundStyle(.white)
    }

    private var passwordReady: Bool {
        password.count >= 8 && password.contains(where: \.isLetter) && password.contains(where: \.isNumber) && confirm == password
    }

    private var primaryEnabled: Bool {
        if mode == 0 { return !username.isEmpty && !password.isEmpty }
        if regStep == 1 { return passwordReady && availability != "Alınmış" && AccountUsername.normalize(username) != nil }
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
}
