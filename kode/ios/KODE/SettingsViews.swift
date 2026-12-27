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
                NavigationLink(model.t("settings.profile")) { IdentityProfileSettings() }
                NavigationLink(model.t("tab.identity")) { IdentityView() }
                NavigationLink(model.t("settings.privacy")) { PrivacySettings() }
                NavigationLink(model.t("settings.destruct")) { DestructSettings() }
                NavigationLink(model.t("settings.network")) { NetworkSettings() }
                NavigationLink(model.t("settings.haptics")) { HapticSettings() }
                NavigationLink(model.t("settings.chat")) { ChatSettings() }
                NavigationLink(model.t("settings.media")) { MediaSettings() }
                NavigationLink(model.t("settings.notifications")) { NotificationSettings() }
                NavigationLink(model.t("settings.appearance")) { AppearanceSettings() }
                NavigationLink(model.t("settings.nowplaying")) { NowPlayingSettings() }
                NavigationLink(model.t("settings.language")) { LanguageSettings() }
                Button(model.settings.language == "en" ? "How KODE Works" : "KODE Nasıl Çalışır?") {
                    showGuide = true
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
            .navigationTitle(model.t("tab.settings"))
            .sheet(isPresented: $showGuide) {
                HowKODEWorksView { showGuide = false }
            }
            .alert(model.t("settings.destroy"), isPresented: $confirmDestroy) {
                Button(model.t("settings.destroy.action"), role: .destructive) {
                    model.destroyAccount()
                }
                Button(model.t("settings.destroy.cancel"), role: .cancel) {}
            } message: {
                Text(model.t("settings.destroy.confirm"))
            }
        }
    }
}

struct IdentityProfileSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false

    var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    ProfileAvatarView(size: 108)
                    Spacer()
                }
                HStack(spacing: 12) {
                    ForEach(AvatarPreset.allCases) { preset in
                        Button {
                            model.updateProfile {
                                $0.avatarPreset = preset
                                $0.avatarSymbol = preset.symbol
                            }
                        } label: {
                            KODEMascotAvatar(
                                style: KODEAvatarStyle.from(preset: preset),
                                size: 48,
                                accent: model.palette.accent
                            )
                            .overlay(
                                Circle().stroke(model.profile.avatarPreset == preset ? model.palette.accent : Color.clear, lineWidth: 2)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text(model.t("profile.pick"))
                }
                Button(model.t("profile.camera")) { showCamera = true }
                if model.profile.photoFile != nil {
                    Button(model.t("profile.remove"), role: .destructive) {
                        model.removeProfilePhoto()
                    }
                }
            } header: {
                Text(model.t("profile.photo"))
            }

            Section {
                TextField(model.t("profile.name"), text: Binding(
                    get: { model.profile.displayName },
                    set: { value in model.updateProfile { $0.displayName = value } }
                ))
                Picker(model.t("profile.status"), selection: Binding(
                    get: { model.profile.presence },
                    set: { value in model.updateProfile { $0.presence = value } }
                )) {
                    ForEach(PresenceStatus.switcherCases, id: \.self) { status in
                        Text(status.turkishLabel).tag(status)
                    }
                }
                TextField("Hakkında", text: Binding(
                    get: { model.profile.bio },
                    set: { value in model.updateProfile { $0.bio = value } }
                ), axis: .vertical)
                LabeledContent(model.t("profile.code"), value: model.kodeID)
            }

            Section(model.t("profile.qr")) {
                if let image = QRRenderer.image(from: model.qrPayload) {
                    HStack {
                        Spacer()
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 160, height: 160)
                            .padding(10)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        Spacer()
                    }
                }
            }

            Section {
                Text(model.t("profile.privacy"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(model.t("settings.profile"))
        .onChange(of: pickerItem) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self) {
                    model.setProfilePhoto(data)
                }
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { data in
                model.setProfilePhoto(data)
            }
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
        .navigationTitle(model.t("settings.language"))
    }
}

struct PrivacySettings: View {
    @EnvironmentObject var model: AppModel
    @State private var pin = ""
    @State private var duress = ""
    @State private var confirmPanic = false

    var body: some View {
        Form {
            Toggle("Face ID / Touch ID kilidi", isOn: Binding(
                get: { model.settings.biometricLock },
                set: { model.setBiometricLock($0) }
            ))
            Toggle("Uygulama PIN kilidi", isOn: bind(\.pinLock))
            Picker("Kilit süresi", selection: bind(\.lockTimeout)) {
                ForEach(LockTimeout.allCases, id: \.self) { Text($0.turkishName).tag($0) }
            }
            SecureField("Yeni PIN", text: $pin)
            Button("PIN kaydet") { if pin.count >= 4 { model.setPIN(pin, duress: false); pin = "" } }
            SecureField("Tuzak PIN", text: $duress)
            Button("Tuzak PIN kaydet") { if duress.count >= 4 { model.setPIN(duress, duress: true); duress = "" } }
            Text("Tuzak PIN girilirse anahtarlar, sohbetler ve arama kaydı sessizce silinir; uygulama boş bir KODE olarak açılır.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Toggle("App Switcher gizleme", isOn: bind(\.hideAppSwitcher))
            Toggle("Ekran görüntüsü uyarısı", isOn: bind(\.screenshotAlerts))
            Toggle("Okundu bilgisi", isOn: bind(\.readReceipts))
            Toggle("Yazıyor / Kaydediyor Göstergesi", isOn: bind(\.typingIndicator))
            Toggle("Profil Fotoğrafı / Avatarı Göster", isOn: bind(\.shareAvatar))
            Toggle("Hakkında ve Durumu Göster", isOn: bind(\.shareAbout))
            Toggle(model.t("nowplaying.hide"), isOn: bind(\.hideNowPlaying))
            Toggle("Bilinmeyen davetleri engelle", isOn: bind(\.blockUnknownInvites))
            Button(model.t("privacy.panic"), role: .destructive) { confirmPanic = true }
        }
        .navigationTitle(model.t("settings.privacy"))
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
        Form {
            Picker("Varsayılan imha süresi", selection: bind(\.defaultDestruct)) {
                ForEach(DestructInterval.allCases, id: \.self) { Text($0.turkishLabel).tag($0) }
            }
            Picker("Sesli Mesaj İmha Kuralı", selection: bind(\.voiceRule)) {
                ForEach(VoiceDestructRule.allCases, id: \.self) { Text($0.turkishLabel).tag($0) }
            }
            Picker("Arama geçmişi imha", selection: bind(\.callLogRule)) {
                ForEach(CallLogDestructRule.allCases, id: \.self) { Text($0.turkishLabel).tag($0) }
            }
        }
        .navigationTitle(model.t("settings.destruct"))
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
        Form {
            Toggle("Titreşim izni", isOn: bind(\.nudgeEnabled))
            Toggle("1/dk spam koruması", isOn: bind(\.nudgeSpamGuard))
            Toggle("Ekran sallama animasyonu", isOn: bind(\.shakeAnimation))
            Toggle("Haptik desen", isOn: bind(\.hapticPattern))
            Toggle("Telsiz klik haptiği", isOn: bind(\.radioClickHaptic))
            Toggle("Telsiz bip sesi", isOn: bind(\.radioChirp))
        }
        .navigationTitle(model.t("settings.haptics"))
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
        Form {
            Picker("Varsayılan giriş çubuğu", selection: bind(\.defaultComposer)) {
                Text("Klavye").tag(ComposerMode.keyboard)
                Text("Telsiz").tag(ComposerMode.radio)
            }
            Toggle("Canlı Telsiz izni", isOn: bind(\.liveRadio))
            Toggle("Yakınlık sensörüyle ahizeden çal", isOn: bind(\.proximityEarpiece))
            Picker("Balon stili", selection: bind(\.bubbleStyle)) {
                Text("Yuvarlak").tag(BubbleStyle.rounded)
                Text("Sıkı").tag(BubbleStyle.compact)
            }
            Slider(value: bind(\.fontSize), in: 13...22, step: 1) {
                Text("Yazı boyutu")
            }
            Toggle("Enter ile gönder", isOn: bind(\.enterToSend))
            Toggle("Hassas alanlarda tahmini klavyeyi kapat", isOn: bind(\.disablePredictiveKeyboard))
        }
        .navigationTitle(model.t("settings.chat"))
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
        Form {
            Toggle("Tek kullanımlık medya varsayılanı", isOn: bind(\.viewOnceDefault))
            Toggle("EXIF temizleme", isOn: bind(\.stripEXIF))
            LabeledContent("Depolama", value: ByteCountFormatter.string(fromByteCount: model.vault.cacheBytes(), countStyle: .file))
            Button("Önbelleği temizle") { model.clearCache() }
        }
        .navigationTitle(model.t("settings.media"))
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
        Form {
            Toggle("Önizlemeyi gizle — yalnızca “Yeni şifreli mesaj”", isOn: bind(\.hideNotificationPreview))
            Toggle("Sessiz saatler", isOn: bind(\.quietHours))
            Toggle("Arama bildirimleri", isOn: bind(\.callNotifications))
        }
        .navigationTitle(model.t("settings.notifications"))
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
            VStack(alignment: .leading, spacing: 18) {
                Text(model.t("appearance.surface"))
                    .font(.headline)
                    .foregroundStyle(model.palette.text)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(AppThemeKind.allCases, id: \.self) { theme in
                        Button {
                            model.updateSettings {
                                $0.theme = theme
                                $0.alternateIcon = theme.iconName
                            }
                        } label: {
                            ThemePreviewCard(
                                theme: theme,
                                accentHex: model.settings.accentHex,
                                selected: model.settings.theme == theme
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(model.t("appearance.accent"))
                    .font(.headline)
                    .foregroundStyle(model.palette.text)
                ForEach(AccentChoice.allCases) { accent in
                    Button {
                        model.updateSettings { $0.accentHex = accent.rawValue }
                    } label: {
                        HStack {
                            Circle().fill(Color(hex: accent.rawValue)).frame(width: 22, height: 22)
                            Text(model.t("accent.\(accent == .crimson ? "crimson" : accent == .amber ? "amber" : accent == .titanium ? "titanium" : accent == .amethyst ? "amethyst" : "champagne")")).foregroundStyle(model.palette.text)
                            Spacer()
                            Text("#\(accent.rawValue)")
                                .font(.caption.monospaced())
                                .foregroundStyle(model.palette.secondary)
                            if model.settings.accentHex == accent.rawValue {
                                Image(systemName: "checkmark").foregroundStyle(model.palette.accent)
                            }
                        }
                        .padding(12)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }

                Text(model.t("appearance.preview"))
                    .font(.headline)
                    .foregroundStyle(model.palette.text)
                ThemePreviewCard(
                    theme: model.settings.theme,
                    accentHex: model.settings.accentHex,
                    selected: true
                )

                Text("Tema seçilince Gizli Mühür ikonu aynı palete geçer.")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            .padding(16)
        }
        .background(model.palette.background)
        .navigationTitle(model.t("settings.appearance"))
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
                    Button("Spotify bağlantıyı kes") {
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
        .navigationTitle(model.t("settings.nowplaying"))
    }
}
