import SwiftUI
import UIKit
import PhotosUI
import KODECore

/// All account settings live inside the four Ayarlar tabs. No legacy push screens.
struct KODEInlineSettingsPanel: View {
    @EnvironmentObject var model: AppModel
    @Binding var settingsTab: Int
    var onDestroy: () -> Void
    var onGuide: () -> Void
    var onSignOut: () -> Void

    @State private var pin = ""
    @State private var duress = ""
    @State private var confirmPanic = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var nickDraft = ""
    @State private var clearedCache = false
    @State private var manualTitle = ""
    @State private var manualArtist = ""
    @State private var manualLink = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switcher
            switch settingsTab {
            case 0: quickTab
            case 1: privacyTab
            case 2: chatTab
            default: deviceTab
            }
        }
        .tint(Color(hex: "2DD4BF"))
        .onAppear {
            if nickDraft.isEmpty { nickDraft = model.ownNickname }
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
        .confirmationDialog("Tüm anahtarlar, mesajlar ve arama kaydı silinsin mi?", isPresented: $confirmPanic, titleVisibility: .visible) {
            Button("Acil sıfırla", role: .destructive) { model.panicWipe() }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private var switcher: some View {
        HStack(spacing: 6) {
            ForEach(Array(["Hızlı", "Gizlilik", "Sohbet", "Cihaz"].enumerated()), id: \.offset) { index, title in
                Button(title) { settingsTab = index }
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(settingsTab == index ? Color(hex: "042F2E") : Color(hex: "94A3B8"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(settingsTab == index ? Color(hex: "2DD4BF") : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(4)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: "242938"), lineWidth: 1))
    }

    private var quickTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                tile("Bildirimler", model.settings.hideNotificationPreview ? "Gizli" : "Açık", on: !model.settings.hideNotificationPreview) {
                    model.updateSettings { $0.hideNotificationPreview.toggle() }
                }
                tile("Face ID Kilit", model.settings.biometricLock ? "Koruma aktif" : "Kapalı", on: model.settings.biometricLock) {
                    model.setBiometricLock(!model.settings.biometricLock)
                }
                tile("SS Uyarısı", model.settings.screenshotAlerts ? "Bildir" : "Kapalı", on: model.settings.screenshotAlerts) {
                    model.updateSettings { $0.screenshotAlerts.toggle() }
                }
                tile("Relay Ağı", model.relayConnected ? "Bağlı" : "Bekliyor", on: model.relayConnected) {
                    model.updateSettings { $0.forceTURN.toggle() }
                }
            }
            card("Bildirimler") {
                toggle("Önizlemeyi gizle", \.hideNotificationPreview)
                toggle("Sessiz saatler", \.quietHours)
                toggle("Arama bildirimleri", \.callNotifications)
                toggle("Beğeni bildirimleri", \.notifyLikes)
                toggle("Bahsetme bildirimleri", \.notifyMentions)
            }
            footer("Önizleme kapalıyken bildirimde yalnızca “Yeni şifreli mesaj” yazar.")
        }
    }

    private var privacyTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            card("Kendini İmha Süresi") {
                Text("Mesajlar seçilen sürede silinir, özet tutulmaz.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: "94A3B8"))
                HStack(spacing: 6) {
                    ForEach([DestructInterval.oneHour, .twelveHours, .twentyFourHours], id: \.self) { item in
                        let on = model.settings.defaultDestruct == item
                        Button(item.turkishLabel) { model.updateSettings { $0.defaultDestruct = item } }
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(on ? Color(hex: "2DD4BF") : Color(hex: "94A3B8"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(on ? Color(hex: "2DD4BF").opacity(0.14) : Color(hex: "181C26"))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }
                pickerRow("Sesli mesaj", selection: bind(\.voiceRule)) {
                    ForEach(VoiceDestructRule.allCases, id: \.self) { Text($0.turkishLabel).tag($0) }
                }
                pickerRow("Arama geçmişi", selection: bind(\.callLogRule)) {
                    ForEach(CallLogDestructRule.allCases, id: \.self) { Text($0.turkishLabel).tag($0) }
                }
            }
            card("Kilit") {
                Toggle("Face ID / Touch ID kilidi", isOn: Binding(
                    get: { model.settings.biometricLock },
                    set: { model.setBiometricLock($0) }
                ))
                toggle("Uygulama PIN kilidi", \.pinLock)
                pickerRow("Kilit süresi", selection: bind(\.lockTimeout)) {
                    ForEach(LockTimeout.allCases, id: \.self) { Text($0.turkishName).tag($0) }
                }
                pinRow("Yeni PIN", text: $pin) {
                    if pin.count >= 4 { model.setPIN(pin, duress: false); pin = "" }
                }
                pinRow("Tuzak PIN", text: $duress) {
                    if duress.count >= 4 { model.setPIN(duress, duress: true); duress = "" }
                }
            }
            footer("Tuzak PIN girilirse anahtarlar, sohbetler ve arama kaydı sessizce silinir.")
            card("Görünürlük") {
                toggle("App Switcher gizleme", \.hideAppSwitcher)
                toggle("Ekran görüntüsü uyarısı", \.screenshotAlerts)
                toggle("Okundu bilgisi", \.readReceipts)
                toggle("Son görülmeyi gizle", \.hideLastSeen)
                toggle("Yazıyor göstergesi", \.typingIndicator)
                toggle("Profil fotoğrafını göster", \.shareAvatar)
                toggle("Hakkında ve durumu göster", \.shareAbout)
                toggle(model.t("nowplaying.hide"), \.hideNowPlaying)
                toggle("Bilinmeyen davetleri engelle", \.blockUnknownInvites)
                toggle("KODE ADImı gizle", Binding(
                    get: { model.settings.hideUsername },
                    set: { value in
                        model.updateSettings { $0.hideUsername = value }
                        Task { _ = await AccountClient.setDiscoverable(!value) }
                    }
                ))
            }
            card("Engellenenler") {
                if model.blockedContacts.isEmpty {
                    Text("Engellenen yok")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "94A3B8"))
                } else {
                    ForEach(model.blockedContacts) { contact in
                        HStack {
                            Text(contact.shownName).foregroundStyle(.white)
                            Spacer()
                            Button("Engeli kaldır") { model.setBlocked(contact, false) }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color(hex: "2DD4BF"))
                        }
                    }
                }
            }
            Button("Acil sıfırla") { confirmPanic = true }
                .font(.caption.weight(.bold))
                .foregroundStyle(Color(hex: "F87171"))
            Button(action: onDestroy) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hesabı imha et")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(Color(hex: "F87171"))
                        Text("Cihaz anahtarlarını siler")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(hex: "94A3B8"))
                    }
                    Spacer()
                    Text("İmha ›")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Color(hex: "F87171"))
                }
                .padding(12)
                .background(Color(hex: "F87171").opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "F87171").opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(KODEPressButtonStyle())
        }
    }

    private var chatTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            card("Canlı Yazı Boyutu Önizleme") {
                AppearanceChatPreview()
                HStack(spacing: 6) {
                    fontChip("Küçük", 14)
                    fontChip("Orta", 16)
                    fontChip("Büyük", 20)
                }
                Button(model.settings.bubbleDensity == "compact" ? "Yoğunluk: Sıkı" : "Yoğunluk: Ferah") {
                    model.updateSettings { $0.bubbleDensity = $0.bubbleDensity == "compact" ? "comfortable" : "compact" }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                toggle("Kalın metin", \.boldText)
                toggle("Mesaj gruplama", \.groupMessages)
                HStack(spacing: 8) {
                    backgroundChoice("plain", "Düz")
                    backgroundChoice("pattern", "Hafif desen")
                    backgroundChoice("aurora", "Aurora")
                }
            }
            card("Yazma") {
                pickerRow("Giriş çubuğu", selection: bind(\.defaultComposer)) {
                    Text("Klavye").tag(ComposerMode.keyboard)
                    Text("Ses İzi").tag(ComposerMode.radio)
                }
                toggle("Canlı Ses İzi", \.liveRadio)
                toggle("Enter ile gönder", \.enterToSend)
                toggle("Tahmini klavyeyi kapat", \.disablePredictiveKeyboard)
                toggle("Yakınlık sensörüyle ahize", \.proximityEarpiece)
                pickerRow("Balon stili", selection: bind(\.bubbleStyle)) {
                    Text("Yuvarlak").tag(BubbleStyle.rounded)
                    Text("Sıkı").tag(BubbleStyle.compact)
                }
            }
            card("Ses ve titreşim") {
                toggle("Lightning izni", \.nudgeEnabled)
                toggle("1/dk spam koruması", \.nudgeSpamGuard)
                toggle("Haptik desen", \.hapticPattern)
                toggle("Ekran sallama", \.shakeAnimation)
                toggle("Ses İzi klik haptiği", \.radioClickHaptic)
                toggle("Ses İzi bip sesi", \.radioChirp)
                toggle("Klipleri sırayla oynat", \.radioAutoPlay)
                toggle("Animasyonları azalt", \.reduceMotion)
            }
            card("Medya") {
                toggle("Tek kullanımlık medya", \.viewOnceDefault)
                toggle("EXIF temizleme", \.stripEXIF)
                toggle("Bağlantı önizlemesi", \.linkPreviews)
                toggle("Medyayı otomatik indir", \.mediaAutoDownload)
            }
            card("Arama") {
                toggle("Hoparlörü varsayılan yap", \.preferSpeaker)
                toggle("Görüntülü aramada kamerayı aç", \.cameraDefaultOn)
            }
        }
    }

    private var deviceTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            card("Profil Fotoğrafı & Biyografi") {
                HStack(spacing: 10) {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Text(model.profile.photoFile != nil ? "Fotoğrafı değiştir" : "Profil fotoğrafı ekle")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color(hex: "042F2E"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color(hex: "2DD4BF"))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    Button("Kamera") { showCamera = true }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(hex: "181C26"))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                if model.profile.photoFile != nil {
                    Button("Profil fotoğrafını sil") { model.removeProfilePhoto() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(hex: "F87171"))
                }
                AvatarPresetPicker(includeSpark: false) { preset in
                    model.chooseAvatarPreset(preset)
                }
                HStack(spacing: 8) {
                    TextField("Nick", text: $nickDraft)
                        .padding(10)
                        .background(Color(hex: "181C26"))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Button("Kaydet") { model.saveOwnNickname(nickDraft) }
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Color(hex: "042F2E"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color(hex: "2DD4BF"))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Button("Kimliğim kartını aç") { model.showIdentity = true }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
            }
            card("Dil") {
                ForEach(AppLanguage.allCases) { language in
                    Button {
                        model.updateSettings { $0.language = language.rawValue }
                    } label: {
                        HStack {
                            Text(language == .system ? model.t("lang.system") : language.nativeName)
                                .foregroundStyle(.white)
                            Spacer()
                            if model.settings.language == language.rawValue {
                                KODEIcon(kind: .settings, size: 14, stroke: 1.6, style: .chrome)
                                    .foregroundStyle(Color(hex: "2DD4BF"))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            card("Ağ") {
                toggle("Doğrudan bağlantı başarısızsa relay kullan", \.forceTURN)
                toggle("Düşük veri modu", \.lowData)
                toggle("Sahte Trafik / Gürültü Koruması", \.coverTraffic)
            }
            card("Müzik") {
                toggle(model.t("nowplaying.hide"), \.hideNowPlaying)
                pickerRow(model.t("nowplaying.source"), selection: Binding(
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
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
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
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                    }
                }
                TextField(model.t("nowplaying.manual.title"), text: $manualTitle)
                TextField(model.t("nowplaying.manual.artist"), text: $manualArtist)
                TextField(model.t("nowplaying.manual.url"), text: $manualLink)
                Button(model.t("nowplaying.manual.share")) {
                    model.updateSettings { $0.nowPlayingSource = "manual" }
                    model.nowPlayingManager.shareManual(title: manualTitle, artist: manualArtist, url: manualLink)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(Color(hex: "2DD4BF"))
            }
            card("Depolama") {
                HStack {
                    Text("Önbellek").foregroundStyle(.white)
                    Spacer()
                    Text(ByteCountFormatter.string(fromByteCount: model.vault.cacheBytes(), countStyle: .file))
                        .foregroundStyle(Color(hex: "94A3B8"))
                }
                Button(clearedCache ? "Önbellek temizlendi" : "Önbelleği temizle") {
                    model.clearCache()
                    clearedCache = true
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(Color(hex: "2DD4BF"))
                Button("Tüm sohbetleri sil", role: .destructive) { model.deleteAllChats() }
                    .font(.caption.weight(.bold))
            }
            card("Hakkında") {
                aboutRow("KODE", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                aboutRow("Yapı", Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1")
                aboutRow("WebRTC", "BSD")
                aboutRow("swift-crypto", "Apache 2.0")
                Button("KODE Nasıl Çalışır?") { onGuide() }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                Button(model.signingOut ? "Yedekleniyor…" : "Oturumu kapat") { onSignOut() }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "F87171"))
                    .disabled(model.signingOut)
            }
        }
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: "242938"), lineWidth: 1))
        .foregroundStyle(.white)
    }

    private func tile(_ title: String, _ value: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                Text(value).font(.system(size: 10)).foregroundStyle(on ? Color(hex: "2DD4BF") : Color(hex: "64748B"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(hex: "101218"))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: 1))
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func toggle(_ title: String, _ keyPath: WritableKeyPath<KODESettings, Bool>) -> some View {
        Toggle(title, isOn: bind(keyPath))
            .font(.system(size: 13))
    }

    private func toggle(_ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(title, isOn: binding)
            .font(.system(size: 13))
    }

    private func pinRow(_ placeholder: String, text: Binding<String>, save: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            SecureField(placeholder, text: text)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .padding(.horizontal, 10)
                .frame(height: 40)
                .background(Color(hex: "181C26"))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Button("Kaydet", action: save)
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color(hex: "042F2E"))
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(Color(hex: "2DD4BF"))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func pickerRow<Selection: Hashable, Content: View>(_ title: String, selection: Binding<Selection>, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title).font(.system(size: 13)).foregroundStyle(.white)
            Spacer()
            Picker(title, selection: selection, content: content)
                .labelsHidden()
                .tint(Color(hex: "2DD4BF"))
        }
    }

    private func fontChip(_ title: String, _ size: Double) -> some View {
        let on = abs(model.settings.fontSize - size) < 0.5
        return Button(title) { model.updateSettings { $0.fontSize = size } }
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(on ? Color(hex: "2DD4BF") : Color(hex: "94A3B8"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(on ? Color(hex: "2DD4BF").opacity(0.14) : Color(hex: "181C26"))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func backgroundChoice(_ id: String, _ title: String) -> some View {
        Button {
            model.updateSettings { $0.chatBackground = id }
        } label: {
            VStack(spacing: 4) {
                ChatBackdrop(kind: id)
                    .frame(height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(model.settings.chatBackground == id ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: 1))
                Text(title).font(.caption2.weight(.semibold)).foregroundStyle(model.settings.chatBackground == id ? Color(hex: "2DD4BF") : Color(hex: "94A3B8"))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func aboutRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.white)
            Spacer()
            Text(value).foregroundStyle(Color(hex: "94A3B8"))
        }
        .font(.system(size: 12))
    }

    private func footer(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Color(hex: "94A3B8"))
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
                                LinearGradient(colors: [Color(hex: "2DD4BF"), Color(hex: "14B8A6")], startPoint: .topLeading, endPoint: .bottomTrailing)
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

    private var activeChar: SparkCharacterID? {
        model.activeSparkCharacter ?? SparkCharacterID.allCases.first(where: { model.ownsSparkCharacter($0) })
    }

    var body: some View {
        KODEGroupedCard(title: "Spark Mağazası ve Stüdyo") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    if let ch = activeChar {
                        SparkCharacterBadge(
                            character: ch,
                            size: 56,
                            animated: model.sparkAvatarMotionEnabled,
                            interactive: false,
                            frameStyle: model.profile.frameStyle(for: ch)
                        )
                    } else {
                        ZStack {
                            Circle()
                                .fill(Color(hex: "F5B544").opacity(0.16))
                                .frame(width: 56, height: 56)
                            SparkEmblemView(size: 32, animated: model.sparkAvatarMotionEnabled)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(activeChar != nil ? "\(activeChar!.displayName) · Stüdyom" : "Spark Karakterleri")
                            .font(KODEType.headline)
                            .foregroundStyle(model.palette.text)
                        Text(
                            activeChar != nil
                                ? "Büyük profil avatarı, özel profil kapağı, 6 çerçeve, ek özel Alan arması, Alan davet kartı, arama duvar kâğıdı, zil sesi ve 10 çıkartma ayarları Spark menüsünde."
                                : "Nadir Kaptan Tuş ve Mavi Yankı dahil Spark karakter paketleriyle etkileşimli profil avatarları, kapaklar ve tüm özellikleri keşfet."
                        )
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }

                Button {
                    model.openKODEWorld(tab: "magaza")
                } label: {
                    Label(
                        model.ownsAnySparkCharacter ? "Spark Mağazası ve Stüdyom’u Aç" : "Spark Mağazası’nı Aç",
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(KODESparkPrimaryButtonStyle())
            }
            .padding(14)
        }
    }
}
