import SwiftUI
import UIKit
import PhotosUI
import KODECore

struct SettingsRootView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmDestroy = false
    @State private var showGuide = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { model.showSettings = true } label: {
                        HStack(spacing: 14) {
                            ZStack(alignment: .bottomTrailing) {
                                ProfileAvatarView(size: 64)
                                PresenceDot(status: model.profile.presence, size: 14)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(model.ownNickname)
                                    .font(KODEType.title)
                                    .foregroundStyle(model.palette.text)
                                Text(model.profile.bio.isEmpty ? model.profile.presence.pillLabel : model.profile.bio)
                                    .font(KODEType.caption)
                                    .foregroundStyle(model.palette.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(model.palette.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
                .listRowBackground(model.palette.surface)

                Section("Hesap") {
                    NavigationLink(model.t("settings.profile")) { IdentityProfileSettings() }
                    NavigationLink(model.t("tab.identity")) { IdentityView() }
                    NavigationLink(model.t("settings.privacy")) { PrivacySettings() }
                    NavigationLink(model.t("settings.destruct")) { DestructSettings() }
                }
                Section("Uygulama") {
                    NavigationLink(model.t("settings.network")) { NetworkSettings() }
                    NavigationLink(model.t("settings.haptics")) { HapticSettings() }
                    NavigationLink(model.t("settings.chat")) { ChatSettings() }
                    NavigationLink(model.t("settings.media")) { MediaSettings() }
                    NavigationLink(model.t("settings.notifications")) { NotificationSettings() }
                    NavigationLink(model.t("settings.appearance")) { AppearanceSettings() }
                    Button(model.settings.language == "en" ? "How KODE Works" : "KODE Nasıl Çalışır?") {
                        showGuide = true
                    }
                }

                Section {
                    Button(role: .destructive) {
                        confirmDestroy = true
                    } label: {
                        Text(model.t("settings.destroy"))
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle("Profil")
            .navigationBarTitleDisplayMode(.large)
            .kodeScrollChrome()
            .sheet(isPresented: $showGuide) {
                HowKODEWorksView { showGuide = false }
            }
            .sheet(isPresented: $confirmDestroy) {
                DestroyAccountSheet()
            }
        }
    }
}

struct IdentityProfileSettings: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var nickDraft = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OwnNowPlayingCard()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                KODEGroupedCard(title: "Profil Fotoğrafı") {
                    VStack(spacing: 14) {
                        ProfileAvatarView(size: 96)
                        Text(model.profile.photoFile != nil ? "Profil fotoğrafı kullanılıyor" : "Avatar kullanılıyor")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                        HStack(spacing: 10) {
                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Label(
                                    model.profile.photoFile != nil ? "Fotoğrafı değiştir" : "Profil fotoğrafı ekle",
                                    systemImage: "photo.badge.plus"
                                )
                                .font(KODEType.caption.weight(.semibold))
                                .foregroundStyle(model.palette.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(model.palette.accent)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            Button {
                                showCamera = true
                            } label: {
                                Label("Kamera", systemImage: "camera")
                                    .font(KODEType.caption.weight(.semibold))
                                    .foregroundStyle(model.palette.text)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(model.palette.elevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(model.palette.hairline, lineWidth: 1))
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                        if model.profile.photoFile != nil {
                            Button(role: .destructive) {
                                model.removeProfilePhoto()
                            } label: {
                                Label("Profil fotoğrafını sil", systemImage: "trash")
                                    .font(KODEType.caption.weight(.semibold))
                                    .foregroundStyle(model.palette.danger)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(model.palette.danger.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity)
                }
                settingsFooter("Profil fotoğrafı eklediğinde konum ve cihaz bilgileri (EXIF) otomatik silinir. İstediğin zaman değiştirebilir veya silebilirsin.")

                KODEGroupedCard(title: "Avatar Seç") {
                    VStack(spacing: 12) {
                        AvatarPresetPicker { preset in
                            model.chooseAvatarPreset(preset)
                        }
                        if model.profile.avatarPreset == .mistik && model.profile.photoFile == nil {
                            VStack(alignment: .leading, spacing: 6) {
                                Picker("Profil avatarı", selection: Binding(
                                    get: { model.profile.avatarAnimated },
                                    set: { model.setAvatarAnimated($0) }
                                )) {
                                    Text("Animasyonlu").tag(true)
                                    Text("Hareketsiz").tag(false)
                                }
                                .pickerStyle(.segmented)
                                Text("Yalnızca profil avatarının hareketini açar veya kapatır; arama, titreşim ve çıkartmalar her zaman çalışır.")
                                    .font(KODEType.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity)
                }
                settingsFooter("Fotoğraf yerine avatar kullanmak istersen buradan seçebilirsin.")

                SparkleMistikProfileSection()
                settingsFooter(
                    model.ownsSparkleMistik
                        ? "Seçtiğin çerçeve profil avatarında, davet kartı tasarımın ise gönderdiğin Alan davetlerinde ve paylaştığın davet bağlantılarında görünür."
                        : "Özel çerçeveler ve Alan davet kartları Sparkle Mıstık paketini alınca açılır."
                )

                KODEGroupedCard(title: "Kimlik") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let username = UserDefaults.standard.string(forKey: "kode.username") {
                            Text("@\(username)").foregroundStyle(model.palette.secondary)
                        }
                        Toggle("KODE ADImı gizle", isOn: Binding(
                            get: { model.settings.hideUsername },
                            set: { value in
                                model.updateSettings { $0.hideUsername = value }
                                Task { _ = await AccountClient.setDiscoverable(!value) }
                            }
                        ))
                        TextField("Nick", text: $nickDraft)
                            .onAppear { if nickDraft.isEmpty { nickDraft = model.ownNickname } }
                            .submitLabel(.done)
                            .onSubmit { model.saveOwnNickname(nickDraft) }
                        KODESaveButton(saved: nickDraft == model.ownNickname) { model.saveOwnNickname(nickDraft) }
                        Text(model.ownNote)
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                        Button("Kimliğim kartını aç") { model.showIdentity = true }
                    }
                    .padding(14)
                    .foregroundStyle(model.palette.text)
                    .tint(model.palette.accent)
                }
                settingsFooter("Paylaşım kartı, QR ve bağlantı Kimliğim’de durur. Anahtar ve cihaz kimliği burada gösterilmez.")
            }
            .padding(.vertical, 12)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Profil")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(model.palette.text)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Geri")
            }
        }
        .onAppear {
            model.ensureProfileIdentity()
            nickDraft = model.ownNickname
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
        .background(SwipeBackEnabler())
    }
}

private struct SwipeBackEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        DispatchQueue.main.async {
            controller.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
            controller.navigationController?.interactivePopGestureRecognizer?.delegate = nil
        }
    }
}

struct LanguageSettings: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            ForEach(AppLanguage.allCases) { language in
                Button {
                    model.updateSettings { $0.language = language.rawValue }
                } label: {
                    HStack {
                        Text(language == .system ? model.t("lang.system") : language.nativeName)
                            .foregroundStyle(model.palette.text)
                        Spacer()
                        if model.settings.language == language.rawValue {
                            Image(systemName: "checkmark").foregroundStyle(model.palette.accent)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle(model.t("settings.language"))
    }
}

struct PrivacySettings: View {
    @EnvironmentObject var model: AppModel
    @State private var pin = ""
    @State private var duress = ""
    @State private var confirmPanic = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Kilit") {
                    Toggle("Face ID / Touch ID kilidi", isOn: Binding(
                        get: { model.settings.biometricLock },
                        set: { model.setBiometricLock($0) }
                    )).padding(14)
                    KODEHairline()
                    Toggle("Uygulama PIN kilidi", isOn: bind(\.pinLock)).padding(14)
                    KODEHairline()
                    Picker("Kilit süresi", selection: bind(\.lockTimeout)) {
                        ForEach(LockTimeout.allCases, id: \.self) { Text($0.turkishName).tag($0) }
                    }
                    .padding(14)
                    SecureField("Yeni PIN", text: $pin).padding(.horizontal, 14)
                    Button("PIN kaydet") { if pin.count >= 4 { model.setPIN(pin, duress: false); pin = "" } }
                        .padding(14)
                    SecureField("Tuzak PIN", text: $duress).padding(.horizontal, 14)
                    Button("Tuzak PIN kaydet") { if duress.count >= 4 { model.setPIN(duress, duress: true); duress = "" } }
                        .padding(14)
                }
                settingsFooter("Tuzak PIN girilirse anahtarlar, sohbetler ve arama kaydı sessizce silinir.")
                KODEGroupedCard(title: "Görünürlük") {
                    Toggle("App Switcher gizleme", isOn: bind(\.hideAppSwitcher)).padding(14)
                    KODEHairline()
                    Toggle("Ekran görüntüsü uyarısı", isOn: bind(\.screenshotAlerts)).padding(14)
                    KODEHairline()
                    Toggle("Okundu bilgisi", isOn: bind(\.readReceipts)).padding(14)
                    KODEHairline()
                    Toggle("Son görülmeyi gizle", isOn: bind(\.hideLastSeen)).padding(14)
                    KODEHairline()
                    Toggle("Yazıyor göstergesi", isOn: bind(\.typingIndicator)).padding(14)
                    KODEHairline()
                    Toggle("Profil fotoğrafını göster", isOn: bind(\.shareAvatar)).padding(14)
                    KODEHairline()
                    Toggle("Hakkında ve durumu göster", isOn: bind(\.shareAbout)).padding(14)
                    KODEHairline()
                    Toggle(model.t("nowplaying.hide"), isOn: bind(\.hideNowPlaying)).padding(14)
                    KODEHairline()
                    Toggle("Bilinmeyen davetleri engelle", isOn: bind(\.blockUnknownInvites)).padding(14)
                }
                settingsFooter("Kapattığın bilgi arkadaşlarına gitmez. Engel listesi ayrı satırdadır.")
                KODEGroupedCard(title: "Acil") {
                    Button(model.t("privacy.panic"), role: .destructive) { confirmPanic = true }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                settingsFooter("Acil sıfırlama bu cihazdaki anahtarları ve sohbetleri siler.")
            }
            .padding(.vertical, 12)
            .tint(model.palette.accent)
            .foregroundStyle(model.palette.text)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Gizlilik")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Tüm anahtarlar, mesajlar ve arama kaydı silinsin mi?", isPresented: $confirmPanic, titleVisibility: .visible) {
            Button("Acil sıfırla", role: .destructive) { model.panicWipe() }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private func bind<T>(_ keyPath: WritableKeyPath<KODESettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct DestructSettings: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Süre") {
                    Picker("Varsayılan imha", selection: bind(\.defaultDestruct)) {
                        ForEach(DestructInterval.allCases, id: \.self) { Text($0.turkishLabel).tag($0) }
                    }
                    .padding(14)
                }
                settingsFooter("Doğrudan sohbetlerde üst sınır 24 saattir.")
                KODEGroupedCard(title: "Kurallar") {
                    Toggle("Doğrulanmamış davetleri alma", isOn: bind(\.blockUnknownInvites)).padding(14)
                    KODEHairline()
                    Picker("Sesli mesaj", selection: bind(\.voiceRule)) {
                        ForEach(VoiceDestructRule.allCases, id: \.self) { Text($0.turkishLabel).tag($0) }
                    }
                    .padding(14)
                    KODEHairline()
                    Picker("Arama geçmişi", selection: bind(\.callLogRule)) {
                        ForEach(CallLogDestructRule.allCases, id: \.self) { Text($0.turkishLabel).tag($0) }
                    }
                    .padding(14)
                }
                settingsFooter("Süre dolunca içerik bu cihazdan kalkar. Karşı tarafın kopyası kendi süresine bağlıdır.")
            }
            .padding(.vertical, 12)
            .tint(model.palette.accent)
            .foregroundStyle(model.palette.text)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Davetler ve imha")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bind<T>(_ keyPath: WritableKeyPath<KODESettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct NetworkSettings: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Form {
            Toggle("Doğrudan bağlantı başarısızsa relay kullan", isOn: bind(\.forceTURN))
            Toggle("Düşük veri modu", isOn: bind(\.lowData))
            Toggle("Sahte Trafik / Gürültü Koruması", isOn: bind(\.coverTraffic))
            Text("Açıkken uygulama, gerçek zarflarla aynı boyutta sahte şifreli paketleri rastgele aralıklarla gönderir.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if !model.blockedContacts.isEmpty {
                Section("Engellenenler") {
                    ForEach(model.blockedContacts) { contact in
                        HStack {
                            Text(contact.shownName)
                            Spacer()
                            Button("Engeli kaldır") { model.setBlocked(contact, false) }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle(model.t("settings.network"))
    }

    private func bind<T>(_ keyPath: WritableKeyPath<KODESettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct HapticSettings: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Titreşim") {
                    Toggle("Titreşim izni", isOn: bind(\.nudgeEnabled)).padding(14)
                    KODEHairline()
                    Toggle("1/dk spam koruması", isOn: bind(\.nudgeSpamGuard)).padding(14)
                    KODEHairline()
                    Toggle("Haptik desen", isOn: bind(\.hapticPattern)).padding(14)
                    KODEHairline()
                    Toggle("Ekran sallama", isOn: bind(\.shakeAnimation)).padding(14)
                }
                settingsFooter("Dürtme kapalıyken karşı taraf seni titretemez.")
                KODEGroupedCard(title: "Telsiz") {
                    Toggle("Telsiz klik haptiği", isOn: bind(\.radioClickHaptic)).padding(14)
                    KODEHairline()
                    Toggle("Telsiz bip sesi", isOn: bind(\.radioChirp)).padding(14)
                }
                settingsFooter("Bip, bas-konuş başlarken kısa bir onay sesi verir.")
            }
            .padding(.vertical, 12)
            .tint(model.palette.accent)
            .foregroundStyle(model.palette.text)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Sesler ve titreşim")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bind<T>(_ keyPath: WritableKeyPath<KODESettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct ChatSettings: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Yazma") {
                    Picker("Giriş çubuğu", selection: bind(\.defaultComposer)) {
                        Text("Klavye").tag(ComposerMode.keyboard)
                        Text("Telsiz").tag(ComposerMode.radio)
                    }
                    .padding(14)
                    KODEHairline()
                    Toggle("Canlı telsiz", isOn: bind(\.liveRadio)).padding(14)
                    KODEHairline()
                    Toggle("Enter ile gönder", isOn: bind(\.enterToSend)).padding(14)
                    KODEHairline()
                    Toggle("Tahmini klavyeyi kapat", isOn: bind(\.disablePredictiveKeyboard)).padding(14)
                }
                settingsFooter("Yazı boyutu ve balon aralığı Görünüm’dedir.")
                KODEGroupedCard(title: "Dinleme") {
                    Toggle("Yakınlık sensörüyle ahize", isOn: bind(\.proximityEarpiece)).padding(14)
                    KODEHairline()
                    Picker("Balon stili", selection: bind(\.bubbleStyle)) {
                        Text("Yuvarlak").tag(BubbleStyle.rounded)
                        Text("Sıkı").tag(BubbleStyle.compact)
                    }
                    .padding(14)
                }
                settingsFooter("Telefonu kulağa götürünce sesli not ahizeden çalar.")
            }
            .padding(.vertical, 12)
            .tint(model.palette.accent)
            .foregroundStyle(model.palette.text)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Sohbet")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bind<T>(_ keyPath: WritableKeyPath<KODESettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct MediaSettings: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Gönderim") {
                    Toggle("Tek kullanımlık medya", isOn: bind(\.viewOnceDefault)).padding(14)
                    KODEHairline()
                    Toggle("EXIF temizleme", isOn: bind(\.stripEXIF)).padding(14)
                    KODEHairline()
                    Toggle("Bağlantı önizlemesi", isOn: bind(\.linkPreviews)).padding(14)
                    KODEHairline()
                    Toggle("Medyayı otomatik indir", isOn: bind(\.mediaAutoDownload)).padding(14)
                }
                settingsFooter("EXIF temizliği fotoğraftaki konum ve cihaz bilgisini göndermeden siler.")
                KODEGroupedCard(title: "Yer") {
                    HStack {
                        Text("Önbellek")
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: model.vault.cacheBytes(), countStyle: .file))
                            .foregroundStyle(model.palette.secondary)
                    }
                    .padding(14)
                    Button("Önbelleği temizle") { model.clearCache() }
                        .padding(14)
                }
                settingsFooter("Temizlik geçici dosyaları siler. Sohbetler durur.")
            }
            .padding(.vertical, 12)
            .tint(model.palette.accent)
            .foregroundStyle(model.palette.text)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Medya")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bind<T>(_ keyPath: WritableKeyPath<KODESettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct NotificationSettings: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Mesajlar") {
                    Toggle("Önizlemeyi gizle", isOn: bind(\.hideNotificationPreview)).padding(14)
                    KODEHairline()
                    Toggle("Sessiz saatler", isOn: bind(\.quietHours)).padding(14)
                }
                settingsFooter("Önizleme kapalıyken bildirimde yalnızca “Yeni şifreli mesaj” yazar.")
                KODEGroupedCard(title: "Arama ve akış") {
                    Toggle("Arama bildirimleri", isOn: bind(\.callNotifications)).padding(14)
                    KODEHairline()
                    Toggle("Beğeni bildirimleri", isOn: bind(\.notifyLikes)).padding(14)
                    KODEHairline()
                    Toggle("Bahsetme bildirimleri", isOn: bind(\.notifyMentions)).padding(14)
                }
                settingsFooter("Beğeniler Bildirimler kutusuna düşer. Yanıtlar özel mesaj olarak gelir.")
            }
            .padding(.vertical, 12)
            .tint(model.palette.accent)
            .foregroundStyle(model.palette.text)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Bildirimler")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bind<T>(_ keyPath: WritableKeyPath<KODESettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct AppearanceSettings: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Önizleme") {
                    AppearanceChatPreview()
                        .padding(12)
                }
                settingsFooter("Yazı, balon ve arka plan değişince bu sohbet hemen güncellenir.")

                KODEGroupedCard(title: "Yazı") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            Text("A").font(.system(size: 13, weight: .semibold))
                            Slider(value: bind(\.fontSize), in: 13...22, step: 1)
                                .tint(model.palette.accent)
                            Text("A").font(.system(size: 22, weight: .semibold))
                        }
                        .foregroundStyle(model.palette.secondary)
                        KODEHairline()
                        Toggle("Kalın metin", isOn: bind(\.boldText))
                            .tint(model.palette.accent)
                    }
                    .padding(14)
                    .foregroundStyle(model.palette.text)
                }
                settingsFooter("Boyut sohbet balonlarına uygulanır. Kalın metin okumayı kolaylaştırır.")

                KODEGroupedCard(title: "Sohbet") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Sohbet arka planı")
                            .font(KODEType.caption.weight(.semibold))
                            .foregroundStyle(model.palette.secondary)
                        HStack(spacing: 10) {
                            backgroundChoice("plain", "Düz")
                            backgroundChoice("pattern", "Hafif desen")
                            backgroundChoice("aurora", "Aurora")
                        }
                        KODEHairline()
                        Text("Balon yoğunluğu")
                            .font(KODEType.caption.weight(.semibold))
                            .foregroundStyle(model.palette.secondary)
                        Picker("Balon yoğunluğu", selection: bind(\.bubbleDensity)) {
                            Text("Rahat").tag("comfortable")
                            Text("Kompakt").tag("compact")
                        }
                        .pickerStyle(.segmented)
                        KODEHairline()
                        Toggle("Mesaj gruplama", isOn: bind(\.groupMessages))
                            .tint(model.palette.accent)
                    }
                    .padding(14)
                    .foregroundStyle(model.palette.text)
                }
                settingsFooter("Rahat aralık daha ferah durur. Gruplama aynı kişiden gelen ardışık mesajları yaklaştırır.")

                KODEGroupedCard(title: "Hareket") {
                    VStack(spacing: 0) {
                        Toggle("Animasyonları azalt", isOn: bind(\.reduceMotion))
                            .padding(14)
                        KODEHairline()
                        Toggle("Dokunsal geri bildirim", isOn: bind(\.hapticPattern))
                            .padding(14)
                    }
                    .tint(model.palette.accent)
                    .foregroundStyle(model.palette.text)
                }
                settingsFooter("Hareket azaltılınca geçişler sakinleşir. Dokunsal geri bildirim gönderim ve tepkilerde kısa bir titreşim verir.")
            }
            .padding(.vertical, 12)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Görünüm")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func backgroundChoice(_ id: String, _ title: String) -> some View {
        Button {
            model.updateSettings { $0.chatBackground = id }
        } label: {
            VStack(spacing: 6) {
                ChatBackdrop(kind: id)
                    .frame(height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(model.settings.chatBackground == id ? model.palette.accent : model.palette.hairline, lineWidth: model.settings.chatBackground == id ? 2 : 1)
                    )
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.settings.chatBackground == id ? model.palette.accent : model.palette.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func bind<T>(_ keyPath: WritableKeyPath<KODESettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct AppearanceChatPreview: View {
    @EnvironmentObject var model: AppModel

    private var size: CGFloat { model.settings.fontSize }
    private var weight: Font.Weight { model.settings.boldText ? .semibold : .regular }
    private var pad: CGFloat { model.settings.bubbleDensity == "compact" ? 8 : 12 }
    private var gap: CGFloat { model.settings.groupMessages ? 4 : 10 }

    var body: some View {
        ZStack {
            ChatBackdrop(kind: model.settings.chatBackground)
            VStack(alignment: .leading, spacing: gap) {
                HStack(alignment: .bottom, spacing: 8) {
                    KAvatar(name: "Deniz", size: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Akşam 8 gibi orada olurum.")
                            .font(.system(size: size, weight: weight))
                            .foregroundStyle(model.palette.text)
                            .padding(pad)
                            .background(model.palette.elevated)
                            .clipShape(KODEBubbleShape(outgoing: false))
                            .overlay(KODEBubbleShape(outgoing: false).stroke(model.palette.hairline, lineWidth: 1))
                        HStack(spacing: 6) {
                            Text("20:14").font(.caption2).foregroundStyle(model.palette.secondary)
                            Text("❤️")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(model.palette.surface)
                                .clipShape(Capsule())
                        }
                    }
                    Spacer(minLength: 24)
                }
                HStack {
                    Spacer(minLength: 36)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Tamam, kapıdayım.")
                            .font(.system(size: size, weight: weight))
                            .foregroundStyle(model.palette.onAccent)
                            .padding(pad)
                            .background(
                                LinearGradient(colors: [Color(hex: "22C55E"), Color(hex: "14B8A6")], startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                            .clipShape(KODEBubbleShape(outgoing: true))
                        HStack(spacing: 4) {
                            Text("20:15").font(.caption2)
                            Image(systemName: "checkmark.circle.fill").font(.caption2)
                        }
                        .foregroundStyle(model.palette.secondary)
                    }
                }
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 168)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct ChatBackdrop: View {
    @EnvironmentObject var model: AppModel
    var kind: String

    var body: some View {
        ZStack {
            model.palette.background
            if kind == "aurora" {
                KODEAurora()
            } else if kind == "pattern" {
                Canvas { context, size in
                    let step: CGFloat = 18
                    for x in stride(from: 0, through: size.width, by: step) {
                        for y in stride(from: 0, through: size.height, by: step) {
                            let rect = CGRect(x: x, y: y, width: 1.4, height: 1.4)
                            context.fill(Path(ellipseIn: rect), with: .color(Color(hex: "8A97AD").opacity(0.22)))
                        }
                    }
                }
            }
        }
    }
}

func settingsFooter(_ text: String) -> some View {
    SettingsFooterText(text: text)
}

struct SettingsFooterText: View {
    @EnvironmentObject var model: AppModel
    let text: String
    var body: some View {
        Text(text)
            .font(KODEType.caption)
            .foregroundStyle(model.palette.secondary)
            .padding(.horizontal, 22)
            .padding(.bottom, KODESpace.listSection)
            .padding(.top, -6)
    }
}

struct NowPlayingSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var title = ""
    @State private var artist = ""
    @State private var link = ""

    var body: some View {
        Form {
            Toggle(model.t("nowplaying.hide"), isOn: Binding(
                get: { model.settings.hideNowPlaying },
                set: { value in model.updateSettings { $0.hideNowPlaying = value } }
            ))
            Picker(model.t("nowplaying.source"), selection: Binding(
                get: { model.settings.nowPlayingSource },
                set: { value in
                    model.updateSettings { $0.nowPlayingSource = value }
                    Task { await model.nowPlayingManager.refresh() }
                }
            )) {
                Text(model.t("nowplaying.off")).tag("off")
                Text(model.t("nowplaying.apple")).tag("appleMusic")
                if KodeSpotifyConfig.isConfigured {
                    Text("Spotify").tag("spotify")
                }
                Text(model.t("nowplaying.manual")).tag("manual")
            }
            if KodeSpotifyConfig.isConfigured {
                if SpotifyAuth.shared.isLinked {
                    Button("Bağlantıyı kes") {
                        SpotifyAuth.shared.disconnect()
                        model.updateSettings { $0.nowPlayingSource = "off" }
                        model.applyLocalNowPlaying(nil)
                    }
                } else {
                    Button("Spotify'ı bağla") {
                        Task {
                            do {
                                try await SpotifyAuth.shared.connect()
                                model.updateSettings { $0.nowPlayingSource = "spotify" }
                                await model.nowPlayingManager.refresh()
                            } catch {
                                model.toast = "Spotify bağlanamadı"
                            }
                        }
                    }
                }
            }
            Section(model.t("nowplaying.manual")) {
                TextField(model.t("nowplaying.manual.title"), text: $title)
                TextField(model.t("nowplaying.manual.artist"), text: $artist)
                TextField(model.t("nowplaying.manual.url"), text: $link)
                Button(model.t("nowplaying.manual.share")) {
                    model.updateSettings { $0.nowPlayingSource = "manual" }
                    model.nowPlayingManager.shareManual(title: title, artist: artist, url: link)
                }
                Button(model.t("nowplaying.link.share")) {
                    Task { await model.nowPlayingManager.shareLink(link) }
                }
            }
            if let track = model.profile.nowPlaying {
                Text(track.line)
            }
        }
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle("Müzik")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                KCloseButton { model.showNowPlaying = false }
            }
        }
    }
}

struct SparkleMistikProfileSection: View {
    @EnvironmentObject var model: AppModel

    private var owned: Bool { model.ownsSparkleMistik }
    private var selectedFrame: MistikFrameStyle {
        MistikFrameStyle.resolved(model.profile.mistikFrameStyle)
    }
    private var selectedCard: MistikInviteCardStyle {
        owned ? MistikInviteCardStyle.resolved(model.profile.mistikInviteCardStyle) : .classic
    }

    var body: some View {
        KODEGroupedCard(title: "Sparkle Mıstık") {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    MistikProfileBadge(
                        size: 64,
                        animated: !model.settings.reduceMotion && model.profile.avatarAnimated,
                        frameStyle: selectedFrame
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("Sparkle Mıstık Özel")
                                .font(KODEType.headline)
                                .foregroundStyle(model.palette.text)
                            if !owned {
                                Image(systemName: "lock.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color(hex: "F5B544"))
                            }
                        }
                        Text(
                            owned
                                ? "Çerçeve: \(selectedFrame.title) · Kart: \(selectedCard.title)\nHareketli avatar, özel Alan avatarı, özel titreşim simgesi, 10 çıkartma, arama animasyonu ve zil sesi aktif."
                                : "Hareketli avatar, seçilebilir çerçeveler, özel Alan avatarı, özel Alan davet kartları, özel titreşim simgesi, 10 çıkartma, arama animasyonu ve zil sesi bu pakette."
                        )
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }

                // Live invitation card preview
                VStack(alignment: .leading, spacing: 8) {
                    Text("Canlı Davet Kartı Önizlemesi")
                        .font(KODEType.micro.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                    InviteCard(
                        title: "KODE Alanı",
                        detail: "12/\(KodeLimits.alanMembersMax) üye",
                        initial: "K",
                        mistikAvatar: true,
                        mistikFrameStyle: selectedFrame,
                        cardStyle: selectedCard,
                        statusText: "Yanıt bekleniyor",
                        showsActions: false
                    )
                }

                // Circular avatar frame picker
                VStack(alignment: .leading, spacing: 8) {
                    Text("Avatar Çerçevesi")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.text)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(MistikFrameStyle.allCases) { frame in
                            let active = owned && selectedFrame == frame
                            Button {
                                model.setMistikFrameStyle(frame)
                            } label: {
                                HStack(spacing: 10) {
                                    MistikProfileBadge(
                                        size: 34,
                                        animated: false,
                                        frameStyle: frame
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(frame.title)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(model.palette.text)
                                            .lineLimit(1)
                                        Text(owned ? (active ? "Seçili" : "Kullan") : "Kilitli")
                                            .font(.caption2)
                                            .foregroundStyle(active ? model.palette.accent : model.palette.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    if !owned {
                                        Image(systemName: "lock.fill")
                                            .font(.caption2)
                                            .foregroundStyle(Color(hex: "F5B544"))
                                    } else if active {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.subheadline)
                                            .foregroundStyle(model.palette.accent)
                                    }
                                }
                                .padding(10)
                                .background(model.palette.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(active ? model.palette.accent : model.palette.hairline, lineWidth: active ? 1.5 : 0.8)
                                )
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                }

                // Invitation card style picker
                VStack(alignment: .leading, spacing: 8) {
                    Text("Alan Davet Kartı Tasarımı")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.text)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(MistikInviteCardStyle.allCases) { style in
                            let locked = style.isPremium && !owned
                            let active = selectedCard == style
                            Button {
                                model.setMistikInviteCardStyle(style)
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(swatch(for: style))
                                        .frame(width: 18, height: 18)
                                        .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(style.title)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(model.palette.text)
                                            .lineLimit(1)
                                        Text(locked ? "Kilitli" : (active ? "Seçili" : "Kullan"))
                                            .font(.caption2)
                                            .foregroundStyle(active ? model.palette.accent : model.palette.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    if locked {
                                        Image(systemName: "lock.fill")
                                            .font(.caption2)
                                            .foregroundStyle(Color(hex: "F5B544"))
                                    } else if active {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.subheadline)
                                            .foregroundStyle(model.palette.accent)
                                    }
                                }
                                .padding(10)
                                .background(model.palette.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(active ? model.palette.accent : model.palette.hairline, lineWidth: active ? 1.5 : 0.8)
                                )
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                }

                if !owned {
                    Button {
                        model.showSpark = true
                    } label: {
                        Label("Spark Mağazası’nda Sparkle Mıstık’ı Aç", systemImage: "sparkles")
                            .font(KODEType.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: "0B111C"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                LinearGradient(
                                    colors: [MistikPalette.turquoise, MistikPalette.gold],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
            .padding(14)
        }
    }

    private func swatch(for style: MistikInviteCardStyle) -> LinearGradient {
        switch style {
        case .classic:
            return LinearGradient(colors: [Color(hex: "243047"), Color(hex: "131B29")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .prism:
            return LinearGradient(colors: [MistikPalette.turquoise, MistikPalette.hotPink, MistikPalette.gold], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .aurora:
            return LinearGradient(colors: [Color(hex: "22C55E"), Color(hex: "6EE7A8"), Color(hex: "38BDF8")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .stardust:
            return LinearGradient(colors: [Color(hex: "F5B544"), Color(hex: "FDE68A"), Color(hex: "FB923C")], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
