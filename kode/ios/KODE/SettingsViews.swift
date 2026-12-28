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
                        if model.profile.avatarPreset.sparkCharacter != nil && model.profile.photoFile == nil {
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
                    model.ownsAnySparkCharacter
                        ? "Seçtiğin çerçeve profil avatarında, davet kartı tasarımın ise gönderdiğin Alan davetlerinde ve paylaştığın davet bağlantılarında görünür."
                        : "Özel çerçeveler, Alan davet kartları, zil sesleri ve çıkartmalar Spark karakter paketleriyle açılır."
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
    @State private var selectedCharacter: SparkCharacterID = .mistik
    @State private var syncedInitial = false

    private var owned: Bool { model.ownsSparkCharacter(selectedCharacter) }
    private var using: Bool {
        owned && model.profile.avatarPreset.sparkCharacter == selectedCharacter && model.profile.photoFile == nil
    }
    private var selectedFrame: SparkFrameStyle {
        model.profile.frameStyle(for: selectedCharacter)
    }
    private var selectedCard: SparkInviteCardStyle {
        owned ? model.profile.inviteCardStyle(for: selectedCharacter) : .classic
    }

    var body: some View {
        KODEGroupedCard(title: "Spark Stüdyosu") {
            VStack(alignment: .leading, spacing: 16) {
                // Character selector pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SparkCharacterID.allCases) { ch in
                            let chOwned = model.ownsSparkCharacter(ch)
                            let active = selectedCharacter == ch
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    selectedCharacter = ch
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    SparkCharacterBadge(
                                        character: ch,
                                        size: 28,
                                        animated: !model.settings.reduceMotion,
                                        frameStyle: model.profile.frameStyle(for: ch)
                                    )
                                    Text(ch.displayName)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(active ? Color(hex: "0B111C") : model.palette.text)
                                    if !chOwned {
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(active ? Color(hex: "0B111C").opacity(0.7) : model.palette.secondary)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    active
                                    ? AnyShapeStyle(LinearGradient(colors: [ch.primaryColor, ch.secondaryColor], startPoint: .leading, endPoint: .trailing))
                                    : AnyShapeStyle(model.palette.elevated)
                                )
                                .clipShape(Capsule())
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                    .padding(.vertical, 2)
                }

                // Live interactive character stage
                HStack(spacing: 14) {
                    SparkCharacterBadge(
                        character: selectedCharacter,
                        size: 86,
                        animated: !model.settings.reduceMotion,
                        interactive: true,
                        frameStyle: selectedFrame
                    )
                    VStack(alignment: .leading, spacing: 5) {
                        Text(selectedCharacter.displayName)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(model.palette.text)
                        Text(selectedCharacter.tagline)
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            if owned {
                                Button {
                                    model.equipSparkAvatar(itemID: selectedCharacter.storeItemID)
                                } label: {
                                    Text(using ? "Profilde Aktif" : "Profilde Kullan")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(using ? model.palette.secondary : Color(hex: "0B111C"))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(using ? model.palette.elevated : selectedCharacter.primaryColor)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(KODEPressButtonStyle())
                                .disabled(using)
                            } else {
                                Text("\(selectedCharacter.price) Spark · Kilitli")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(selectedCharacter.primaryColor)
                            }
                        }
                        .padding(.top, 2)
                    }
                    Spacer()
                }

                // Signature Ringtone & Vibration Sound test bar
                HStack(spacing: 8) {
                    Button {
                        model.haptics.playSparkCharacterRingtonePreview(selectedCharacter)
                    } label: {
                        Label("Zil Sesini Dene", systemImage: "music.note")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(model.palette.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(model.palette.elevated)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(KODEPressButtonStyle())

                    Button {
                        model.haptics.sparkCharacterNudgeBurst(selectedCharacter)
                        model.haptics.playSparkCharacterNudgeSound(selectedCharacter)
                    } label: {
                        HStack(spacing: 5) {
                            SparkVibrationIcon(character: selectedCharacter, side: 16)
                            Text("Titreşimi Dene")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(model.palette.text)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }

                KODEHairline()

                // 4 Exclusive Circular Frames
                VStack(alignment: .leading, spacing: 8) {
                    Text("Özel Profil & Alan Çerçevesi")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(SparkFrameStyle.styles(for: selectedCharacter)) { frame in
                            let active = selectedFrame == frame
                            Button {
                                model.setSparkFrameStyle(frame, for: selectedCharacter)
                            } label: {
                                HStack(spacing: 8) {
                                    SparkCharacterBadge(
                                        character: selectedCharacter,
                                        size: 42,
                                        animated: !model.settings.reduceMotion,
                                        frameStyle: frame
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(frame.title)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(model.palette.text)
                                            .lineLimit(1)
                                        Text(active ? "Seçili" : (owned ? "Seç" : "Kilitli"))
                                            .font(.caption2)
                                            .foregroundStyle(active ? selectedCharacter.primaryColor : model.palette.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(8)
                                .background(model.palette.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(active ? selectedCharacter.primaryColor : model.palette.hairline, lineWidth: active ? 1.5 : 0.8)
                                )
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                }

                KODEHairline()

                // Live Alan Invite Card Preview + 3 Character Card Styles
                VStack(alignment: .leading, spacing: 8) {
                    Text("Alan Davet Kartı Tasarımı")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)

                    InviteCard(
                        title: "\(selectedCharacter.displayName) Alanı",
                        detail: "12/50 üye",
                        initial: String(selectedCharacter.displayName.prefix(1)),
                        sparkAvatarCharacter: selectedCharacter,
                        sparkFrameStyle: selectedFrame,
                        sparkCardStyle: selectedCard
                    )

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(SparkInviteCardStyle.styles(for: selectedCharacter)) { style in
                            let active = selectedCard == style
                            Button {
                                model.setSparkInviteCardStyle(style, for: selectedCharacter)
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(swatch(for: style))
                                        .frame(width: 22, height: 22)
                                    Text(style.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                    if active {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(selectedCharacter.primaryColor)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 9)
                                .background(model.palette.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(active ? selectedCharacter.primaryColor : model.palette.hairline, lineWidth: active ? 1.5 : 0.8)
                                )
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                }

                KODEHairline()

                // 10-Sticker Gallery Preview
                VStack(alignment: .leading, spacing: 8) {
                    Text("Çıkartma Koleksiyonu (10)")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(SparkSticker.all(for: selectedCharacter)) { st in
                                VStack(spacing: 4) {
                                    Image(st.assetName)
                                        .resizable()
                                        .interpolation(.high)
                                        .scaledToFit()
                                        .frame(width: 54, height: 54)
                                    Text(st.caption)
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                }
                                .frame(width: 72)
                                .padding(.vertical, 6)
                                .background(model.palette.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                }

                if !owned {
                    Button {
                        model.showSpark = true
                    } label: {
                        Label("Spark Mağazası’nda \(selectedCharacter.displayName)’ı Aç (\(selectedCharacter.price) Spark)", systemImage: "sparkles")
                            .font(KODEType.caption.weight(.bold))
                            .foregroundStyle(Color(hex: "0B111C"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(
                                LinearGradient(
                                    colors: [selectedCharacter.primaryColor, selectedCharacter.secondaryColor],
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
        .onAppear {
            if !syncedInitial {
                syncedInitial = true
                if let active = model.activeSparkCharacter {
                    selectedCharacter = active
                } else if let firstOwned = SparkCharacterID.allCases.first(where: { model.ownsSparkCharacter($0) }) {
                    selectedCharacter = firstOwned
                }
            }
        }
    }

    private func swatch(for style: SparkInviteCardStyle) -> LinearGradient {
        switch style {
        case .classic:
            return LinearGradient(colors: [Color(hex: "243047"), Color(hex: "131B29")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .mistikPrism:
            return LinearGradient(colors: [MistikPalette.turquoise, MistikPalette.hotPink, MistikPalette.gold], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .mistikAurora:
            return LinearGradient(colors: [Color(hex: "22C55E"), Color(hex: "6EE7A8"), Color(hex: "38BDF8")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .mistikStardust:
            return LinearGradient(colors: [Color(hex: "F5B544"), Color(hex: "FDE68A"), Color(hex: "FB923C")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dumanEmber:
            return LinearGradient(colors: [DumanPalette.amber, DumanPalette.flame, DumanPalette.violet], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dumanCabaret:
            return LinearGradient(colors: [DumanPalette.burgundy, DumanPalette.amber, DumanPalette.lime], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dumanVelvet:
            return LinearGradient(colors: [DumanPalette.violet, DumanPalette.teal, DumanPalette.amber], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .peraRibbon:
            return LinearGradient(colors: [PeraPalette.pink, PeraPalette.crimson, PeraPalette.pastelPink], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .peraMirror:
            return LinearGradient(colors: [PeraPalette.sky, PeraPalette.amber, PeraPalette.pink], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .peraPorcelain:
            return LinearGradient(colors: [PeraPalette.porcelain, PeraPalette.pink, PeraPalette.teal], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
