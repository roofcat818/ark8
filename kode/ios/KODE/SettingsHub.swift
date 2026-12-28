import SwiftUI
import KODECore

struct AccountAvatarButton: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat = 32

    var body: some View {
        Button { model.showSettings = true } label: {
            ZStack(alignment: .bottomTrailing) {
                ProfileAvatarView(size: size)
                PresenceDot(status: model.profile.presence, size: max(8, size * 0.28))
                    .offset(x: 1, y: 1)
            }
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Hesap ve ayarlar")
    }
}

struct SettingsHubView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showGuide = false
    @State private var confirmDestroy = false
    @State private var confirmSignOut = false
    @State private var showPassword = false
    @State private var route: String?
    @State private var showPresence = false
    @State private var editingName = false
    @State private var nameDraft = ""
    @State private var showNotePicker = false
    @State private var settingsTab = 0
    @FocusState private var nameFocused: Bool

    var embedded = false

    private var kodeAdi: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    pureSettingsTabs
                    pureSettingsBody
                    destroyAccountSection
                    Text("KODE · uçtan uca şifreli")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .padding(.bottom, 28)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, embedded ? 88 : 12)
            }
            .background(model.palette.background)
            .navigationTitle(embedded ? "" : "Ayarlar")
            .navigationBarTitleDisplayMode(.inline)
            .kodeScrollChrome()
            .modifier(EmbeddedTabRootChrome(embedded: embedded))
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: embedded ? 12 : 0)
            }
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .topBarTrailing) {
                        KCloseButton()
                    }
                }
            }
            .navigationDestination(isPresented: Binding(get: { route != nil }, set: { if !$0 { route = nil } })) {
                settingsDestination
            }
            .onAppear {
                if let pending = model.pendingSettingsRoute {
                    route = pending
                    model.pendingSettingsRoute = nil
                }
            }
            .sheet(isPresented: $showGuide) {
                HowKODEWorksView { showGuide = false }
            }
            .sheet(isPresented: $confirmDestroy) {
                DestroyAccountSheet()
            }
            .confirmationDialog("Oturumu kapat", isPresented: $confirmSignOut, titleVisibility: .visible) {
                if model.backupPendingRestore {
                    Button("Yedeği koruyarak oturumu kapat", role: .destructive) {
                        Task { _ = await model.signOut(allowSkipWhenRestorePending: true) }
                    }
                    Button("Önce yedeği tekrar indir") {
                        Task { _ = await model.retryPendingBackupRestore(showToast: true) }
                    }
                } else {
                    Button("Oturumu kapat", role: .destructive) {
                        Task { _ = await model.signOut() }
                    }
                }
                Button("Vazgeç", role: .cancel) {}
            } message: {
                Text(model.backupPendingRestore
                     ? "Önceki şifreli yedeğin henüz indirilemedi. Çıkış yaparsan sunucudaki mevcut yedeğine dokunulmaz, bu cihazdaki oturum kapanır."
                     : "Verilerin şifreli olarak yedeklendikten sonra bu cihazdaki oturum kapanır. Yedekleme tamamlanmazsa oturum açık kalır.")
            }
            .sheet(isPresented: $showPassword) {
                ChangePasswordSheet()
            }
            .sheet(isPresented: $showPresence) {
                PresencePickerSheet()
            }
            .sheet(isPresented: $showNotePicker) {
                ProfileNotePickerSheet()
            }
            .task {
                model.ensureProfileIdentity()
                await model.refreshSparkCount()
                await model.refreshQuestState()
            }
        }
    }

    private var profileHero: some View {
        let activeSpark = model.activeSparkCharacter
        let activeCover = model.activeProfileCover
        let motionAllowed = model.sparkAvatarMotionEnabled

        return VStack(spacing: 0) {
            if let sparkChar = activeSpark {
                // Full-bleed header banner — fully visible by default without pulling down.
                ZStack(alignment: .top) {
                    if let cover = activeCover {
                        SparkProfileCoverView(
                            style: cover,
                            height: 176,
                            animated: motionAllowed,
                            fadeToColor: model.palette.surface
                        )
                    } else {
                        LinearGradient(
                            colors: [
                                sparkChar.primaryColor.opacity(0.22),
                                sparkChar.secondaryColor.opacity(0.10),
                                model.palette.surface
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 112)
                    }

                    // Top bar inside cover: character tag (left) + Cover On/Off toggle button (right)
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            SparkEmblemView(size: 14, animated: false)
                            Text(sparkChar.displayName)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: "E6EDF7"))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(hex: "0B111C").opacity(0.68))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(sparkChar.primaryColor.opacity(0.45), lineWidth: 1))

                        Spacer(minLength: 8)

                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                model.setProfileCoverEnabled(!model.profile.profileCoverEnabled)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: activeCover != nil ? "photo.fill" : "eye.slash")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(activeCover != nil ? "Kapak Açık" : "Kapak Kapalı")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(activeCover != nil ? Color(hex: "E6EDF7") : model.palette.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(hex: "0B111C").opacity(0.72))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(
                                    activeCover != nil ? sparkChar.primaryColor.opacity(0.55) : model.palette.hairline,
                                    lineWidth: 1
                                )
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .accessibilityLabel(activeCover != nil ? "Profil kapağını kapat" : "Profil kapağını aç")
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                }

                // Larger, magnificent Spark hero avatar overlapping the cover; tapping opens Profil settings directly.
                NavigationLink {
                    IdentityProfileSettings()
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        SparkHeroProfileAvatar(
                            character: sparkChar,
                            frameStyle: model.profile.frameStyle(for: sparkChar),
                            size: 124,
                            animated: motionAllowed,
                            unlockedUpgradeIDs: model.activeUpgradeIDs(for: sparkChar)
                        )
                        Image(systemName: "pencil")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(hex: "081018"))
                            .frame(width: 28, height: 28)
                            .background(sparkChar.primaryColor)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(model.palette.surface, lineWidth: 2.5))
                            .offset(x: -14, y: -14)
                    }
                    .contentShape(Circle())
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Profili düzenle")
                .padding(.top, activeCover != nil ? -72 : -58)
            } else {
                // Normal (non-Spark) avatar or photo user: clean KODE Gece header, NO profile cover.
                ZStack {
                    KODEAurora().frame(width: 180, height: 112)
                    NavigationLink {
                        IdentityProfileSettings()
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            ProfileAvatarView(size: 88)
                                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                            Image(systemName: "pencil")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(model.palette.onAccent)
                                .frame(width: 24, height: 24)
                                .background(model.palette.accent)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(model.palette.surface, lineWidth: 2))
                                .offset(x: 4, y: 4)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    .accessibilityLabel("Profili düzenle")
                }
                .padding(.top, 18)
            }

            VStack(spacing: 11) {
                if editingName {
                    HStack(spacing: 8) {
                        TextField("Nick", text: $nameDraft)
                            .font(KODEType.title)
                            .multilineTextAlignment(.center)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit { saveName() }
                        KODESaveButton(saved: nameDraft == model.ownNickname) { saveName() }
                    }
                    .padding(.horizontal, 16)
                } else {
                    Button {
                        nameDraft = model.ownNickname
                        editingName = true
                        nameFocused = true
                    } label: {
                        Text(model.ownNickname)
                            .font(KODEType.title)
                            .foregroundStyle(model.palette.text)
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }

                Button { showNotePicker = true } label: {
                    Text(model.ownNote)
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Not")

                HStack(spacing: 8) {
                    Button { showPresence = true } label: {
                        HStack(spacing: 6) {
                            PresenceDot(status: model.profile.presence, size: 8)
                            Text(model.profile.presence.pillLabel)
                        }
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .accentTint))
                    .accessibilityLabel("Durum")

                    Button { model.showIdentity = true } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "qrcode")
                                .font(.system(size: 11, weight: .bold))
                            Text(kodeAdi.isEmpty ? "Kimliğim" : "@\(kodeAdi)")
                        }
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .primary))
                }

                SparkCountBadge(count: model.sparkCount)
                    .padding(.top, 2)

                OwnNowPlayingCard()
                    .padding(.horizontal, 16)

                Text("KODE · sürüm \(KODEVersion.short)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(model.palette.secondary.opacity(0.85))
                    .padding(.top, 2)
            }
            .padding(.top, activeSpark != nil ? 4 : 10)
            .padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    activeSpark != nil
                        ? AnyShapeStyle(
                            LinearGradient(
                                colors: [
                                    activeSpark!.primaryColor.opacity(0.55),
                                    model.palette.hairline,
                                    activeSpark!.secondaryColor.opacity(0.40)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        : AnyShapeStyle(model.palette.hairline),
                    lineWidth: activeSpark != nil ? 1.2 : 1
                )
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 18)
    }

    private var pureSettingsTabs: some View {
        HStack(spacing: 6) {
            ForEach(Array(["Hızlı", "Gizlilik", "Sohbet", "Cihaz"].enumerated()), id: \.offset) { index, title in
                Button(title) { settingsTab = index }
                    .font(.caption.weight(.heavy))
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
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: "242938"), lineWidth: 1))
    }

    @ViewBuilder
    private var pureSettingsBody: some View {
        switch settingsTab {
        case 0:
            VStack(spacing: 10) {
                Button {
                    model.setPowerModeEnabled(!model.powerModeEnabled)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Güç Modu").font(.subheadline.weight(.heavy))
                            Text("Uygulama genelinde animasyonları tek dokunuşla durdurur.")
                                .font(.caption)
                                .foregroundStyle(Color(hex: "94A3B8"))
                        }
                        Spacer()
                        Text(model.powerModeEnabled ? "AÇIK" : "KAPALI")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(model.powerModeEnabled ? Color(hex: "042F2E") : Color(hex: "94A3B8"))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(model.powerModeEnabled ? Color(hex: "2DD4BF") : Color(hex: "181C26"))
                            .clipShape(Capsule())
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(Color(hex: "101218"))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    settingsTile("Bildirimler", model.settings.hideNotificationPreview ? "Gizli" : "Açık") { route = "notifications" }
                    settingsTile("Face ID Kilit", model.settings.biometricLock ? "Koruma aktif" : "Kapalı") { route = "privacy" }
                    settingsTile("SS Uyarısı", model.settings.screenshotAlerts ? "Bildir" : "Kapalı") {
                        model.updateSettings { $0.screenshotAlerts.toggle() }
                    }
                    settingsTile("Relay Ağı", model.relayConnected ? "Bağlı" : "Bekliyor") { route = "network" }
                }
            }
        case 1:
            VStack(alignment: .leading, spacing: 10) {
                Text("Kendini İmha Süresi").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                Text("Mesajlar seçilen sürede silinir, özet tutulmaz.")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "94A3B8"))
                HStack {
                    ForEach([DestructInterval.oneHour, .twelveHours, .twentyFourHours], id: \.self) { item in
                        Button(item.turkishLabel) {
                            model.updateSettings { $0.defaultDestruct = item }
                        }
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(model.settings.defaultDestruct == item ? Color(hex: "2DD4BF") : Color(hex: "94A3B8"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color(hex: "181C26"))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }
                Button("Gizlilik ve kilit") { route = "privacy" }
                    .foregroundStyle(Color(hex: "2DD4BF"))
            }
            .padding(14)
            .background(Color(hex: "101218"))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        case 2:
            VStack(alignment: .leading, spacing: 12) {
                Text("Canlı Yazı Boyutu Önizleme").font(.caption.weight(.bold)).foregroundStyle(.white)
                Text("Bu akşam 22:00'de Masa 1'de buluşalım mı?")
                    .font(.system(size: model.settings.fontSize))
                    .foregroundStyle(.white)
                    .padding(model.settings.bubbleDensity == "compact" ? 8 : 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "181C26"))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                HStack {
                    fontChip("Küçük", 14)
                    fontChip("Orta", 16)
                    fontChip("Büyük", 20)
                }
                Button(model.settings.bubbleDensity == "compact" ? "Yoğunluk: Sıkı" : "Yoğunluk: Ferah") {
                    model.updateSettings { $0.bubbleDensity = $0.bubbleDensity == "compact" ? "comfortable" : "compact" }
                }
                .foregroundStyle(.white)
            }
            .padding(14)
            .background(Color(hex: "101218"))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        default:
            VStack(spacing: 0) {
                deviceRow("Profil Fotoğrafı & Biyografi", "Düzenle") { route = "profile" }
                deviceRow("KODE Nasıl Çalışır?", "3 kartlık tur") { showGuide = true }
                deviceRow("Dil", model.settings.language == "en" ? "English" : "Türkçe") { route = "language" }
                deviceRow("Sürüm", "KODE \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")") { route = "about" }
                deviceRow(model.signingOut ? "Yedekleniyor…" : "Oturumu kapat", "") {
                    guard !model.signingOut else { return }
                    confirmSignOut = true
                }
            }
            .padding(14)
            .background(Color(hex: "101218"))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func settingsTile(_ title: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption.weight(.bold)).foregroundStyle(.white)
                Text(value).font(.caption2).foregroundStyle(Color(hex: "2DD4BF"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(hex: "101218"))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func fontChip(_ title: String, _ size: Double) -> some View {
        Button(title) { model.updateSettings { $0.fontSize = size } }
            .font(.caption.weight(.heavy))
            .foregroundStyle(abs(model.settings.fontSize - size) < 0.5 ? Color(hex: "2DD4BF") : Color(hex: "94A3B8"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color(hex: "181C26"))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func deviceRow(_ title: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(.white)
                Spacer()
                Text(value.isEmpty ? "›" : "\(value) ›")
                    .foregroundStyle(Color(hex: "2DD4BF"))
                    .font(.caption.weight(.bold))
            }
            .padding(.vertical, 10)
        }
    }

    private func saveName() {
        model.saveOwnNickname(nameDraft)
        editingName = false
        nameFocused = false
    }

    @ViewBuilder
    private var settingsDestination: some View {
        switch route {
        case "appearance": AppearanceSettings()
        case "privacy": PrivacySettings()
        case "notifications": NotificationSettings()
        case "storage": StorageSettingsView()
        case "help": SettingsHelpView()
        case "profile": IdentityProfileSettings()
        case "chat": ChatSettings()
        case "media": MediaSettings()
        case "haptics": HapticSettings()
        case "destruct": DestructSettings()
        case "calls": CallRadioSettings()
        case "music": NowPlayingSettings()
        case "about": AboutSettingsView()
        case "blocked": BlockedContactsSettings()
        case "language": LanguageSettings()
        case "network": NetworkSettings()
        default: AppearanceSettings()
        }
    }

    private func settingsCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        KODEGroupedCard(title: title) {
            VStack(spacing: 0) { content() }
        }
    }

    private func hubLink<Destination: View>(_ title: String, _ icon: String, value: String, tone: String, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            hubRow(title, icon, value: value, tone: tone, danger: false)
        }
    }

    private func hubButton(_ title: String, _ icon: String, tone: String, danger: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            hubRow(title, icon, value: "", tone: tone, danger: danger)
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func hubRow(_ title: String, _ icon: String, value: String, tone: String, danger: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: tone))
                .frame(width: 30, height: 30)
                .background(Color(hex: tone).opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
                .foregroundStyle(danger ? model.palette.danger : model.palette.text)
            Spacer()
            if !value.isEmpty {
                Text(value)
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
                    .lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(model.palette.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, KODESpace.listRow)
        .frame(minHeight: KODESpace.listMinRow)
    }

    private var destroyAccountSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                confirmDestroy = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(model.palette.danger)
                        .frame(width: 30, height: 30)
                        .background(model.palette.danger.opacity(0.16))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text("Hesabı imha et")
                        .font(KODEType.headline)
                        .foregroundStyle(model.palette.danger)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, KODESpace.listRow)
                .frame(maxWidth: .infinity, minHeight: KODESpace.listMinRow, alignment: .leading)
                .background(model.palette.danger.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(model.palette.danger.opacity(0.55), lineWidth: 1)
                )
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Hesabı imha et")
            Text("İmha geri alınamaz.")
                .font(KODEType.caption)
                .foregroundStyle(model.palette.danger.opacity(0.85))
                .padding(.horizontal, 4)
        }
        .padding(.horizontal, 16)
        .padding(.top, KODESpace.xl)
        .padding(.bottom, KODESpace.sm)
    }
}

struct DestroyAccountSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var busy = false
    @State private var errorText = ""

    private var ownKodeAdi: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    private var matches: Bool {
        typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == ownKodeAdi.lowercased() && !ownKodeAdi.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Bu işlem geri alınamaz. Silinecekler:")
                        .font(KODEType.headline)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("• Mesajlar")
                        Text("• Arkadaşlar")
                        Text("• Alan üyelikleri")
                        Text("• Gönderiler ve hikâyeler")
                        Text("• KODE ADI 30 gün rezerve kalır")
                    }
                    .font(KODEType.body)
                    .foregroundStyle(model.palette.secondary)
                    Text("Onaylamak için kendi KODE ADI’nı yaz, ardından Face ID veya cihaz parolası iste.")
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                    TextField("KODE ADI", text: $typed)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    if !errorText.isEmpty {
                        Text(errorText)
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.danger)
                    }
                    Button(busy ? "Doğrulanıyor" : "Hesabı imha et") {
                        Task { await confirm() }
                    }
                    .buttonStyle(KODEDestructiveButtonStyle())
                    .disabled(!matches || busy)
                    .opacity(matches ? 1 : 0.45)
                }
                .padding(20)
            }
            .background(model.palette.background)
            .foregroundStyle(model.palette.text)
            .navigationTitle("Hesabı imha et")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Vazgeç") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func confirm() async {
        guard matches else {
            errorText = "KODE ADI eşleşmedi"
            return
        }
        busy = true
        let ok = await model.authenticateForDestroy()
        busy = false
        guard ok else {
            errorText = "Face ID veya cihaz parolası doğrulanamadı"
            return
        }
        dismiss()
        model.destroyAccount()
    }
}

struct ChangePasswordSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var next = ""
    @State private var confirm = ""
    @State private var show = false
    @State private var busy = false

    private var ready: Bool {
        next.count >= 8 && next.contains(where: \.isLetter) && next.contains(where: \.isNumber) && next == confirm && !current.isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                SecureField("Mevcut parola", text: $current)
                    .padding(12)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Group {
                    if show { TextField("Yeni parola", text: $next) }
                    else { SecureField("Yeni parola", text: $next) }
                }
                .padding(12)
                .background(model.palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                SecureField("Yeni parolayı doğrula", text: $confirm)
                    .padding(12)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                rule("En az 8 karakter", next.count >= 8)
                rule("En az 1 harf", next.contains(where: \.isLetter))
                rule("En az 1 rakam", next.contains(where: \.isNumber))
                rule("Parolalar eşleşiyor", !confirm.isEmpty && confirm == next)
                Button(show ? "Gizle" : "Göster") { show.toggle() }
                    .font(.caption.weight(.semibold))
                Button(busy ? "Bekleyin" : "Parolayı değiştir") {
                    busy = true
                    Task {
                        if await model.changeAccountPassword(current: current, next: next) { dismiss() }
                        busy = false
                    }
                }
                .buttonStyle(KODEPrimaryButtonStyle())
                .disabled(!ready || busy)
                Spacer()
            }
            .padding(20)
            .background(model.palette.background)
            .foregroundStyle(model.palette.text)
            .navigationTitle("Parolayı değiştir")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
    }

    private func rule(_ title: String, _ ok: Bool) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ok ? model.palette.accent : model.palette.secondary)
            Text(title).font(.caption).foregroundStyle(model.palette.secondary)
        }
    }
}

private struct AccountAvatarPreview: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ProfileAvatarView(size: size)
            PresenceDot(status: model.profile.presence, size: 12)
        }
    }
}

struct IdentityKeyView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Kimlik bu cihazda, anahtar zincirinde durur.")
                .foregroundStyle(model.palette.secondary)
            Text(model.kodeID)
                .font(.system(.body, design: .monospaced))
            Text("Özel anahtar dışa aktarılmaz.")
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
            Spacer()
        }
        .padding(KODESpace.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(model.palette.background)
        .navigationTitle("Kimlik anahtarı")
    }
}

struct BlockedContactsSettings: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            if model.blockedContacts.isEmpty {
                KODEEmptyState(icon: "hand.raised", title: "Engellenen yok", detail: "Bir kişiyi sohbet bilgisinden engellersen burada görünür. Engel kalkınca mesajlar yeniden gelir.")
                    .listRowBackground(Color.clear)
            }
            ForEach(model.blockedContacts) { contact in
                HStack {
                    Text(contact.shownName)
                    Spacer()
                    Button("Engeli kaldır") { model.setBlocked(contact, false) }
                }
                .frame(minHeight: KODESpace.listMinRow)
            }
        }
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle("Engellenenler")
    }
}

struct ArchivedChatsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            if model.archivedContacts.isEmpty {
                KODEEmptyState(icon: "archivebox", title: "Arşiv boş", detail: "Bir sohbeti arşivlersen listeden çıkar, burada durur. Yeni mesaj gelince sohbet geri döner.")
                    .listRowBackground(Color.clear)
            }
            ForEach(model.archivedContacts) { contact in
                HStack {
                    Text(contact.shownName)
                    Spacer()
                    Button("Çıkar") { model.setArchived(contact, false) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle("Arşiv")
    }
}

struct CallRadioSettings: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Arama") {
                    Toggle("Hoparlörü varsayılan yap", isOn: bind(\.preferSpeaker)).padding(14)
                    KODEHairline()
                    Toggle("Görüntülü aramada kamerayı aç", isOn: bind(\.cameraDefaultOn)).padding(14)
                }
                settingsFooter("Arama sohbetin içinden başlar. Geçmiş ayrı sekmede durmaz.")
                KODEGroupedCard(title: "Telsiz") {
                    Toggle("Klipleri sırayla oynat", isOn: bind(\.radioAutoPlay)).padding(14)
                    KODEHairline()
                    Toggle("Yakınlık sensörüyle ahize", isOn: bind(\.proximityEarpiece)).padding(14)
                    KODEHairline()
                    Toggle("Canlı telsiz", isOn: bind(\.liveRadio)).padding(14)
                }
                settingsFooter("Canlı telsiz, basılı tutarken sesi karşı tarafa anlık iletir.")
            }
            .padding(.vertical, 12)
            .tint(model.palette.accent)
            .foregroundStyle(model.palette.text)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Arama ve telsiz")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bind(_ keyPath: WritableKeyPath<KODESettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct StorageSettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var cleared = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Kasa") {
                    HStack {
                        Text("Önbellek").foregroundStyle(model.palette.text)
                        Spacer()
                        Text(byteLabel(model.vault.cacheBytes())).foregroundStyle(model.palette.secondary)
                    }
                    .padding(14)
                }
                settingsFooter("Önbellek geçici dosyalardır. Temizlemek sohbet geçmişini silmez.")
                KODEGroupedCard(title: "Sohbetler") {
                    if model.contacts.isEmpty {
                        KODEEmptyState(icon: "internaldrive", title: "Henüz sohbet yok", detail: "Medya boyutu arkadaş ekledikten sonra burada görünür.")
                            .padding(8)
                    } else {
                        ForEach(model.contacts) { contact in
                            HStack {
                                Text(contact.shownName).foregroundStyle(model.palette.text)
                                Spacer()
                                Text(byteLabel(chatBytes(contact.id))).foregroundStyle(model.palette.secondary)
                            }
                            .padding(14)
                            KODEHairline()
                        }
                    }
                }
                settingsFooter("Boyut, bu cihazdaki ses ve fotoğraf dosyalarından hesaplanır.")
                Button("Tüm sohbetleri sil", role: .destructive) {
                    model.deleteAllChats()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                settingsFooter("Bu işlem yalnızca bu cihazdaki mesaj geçmişini siler. Arkadaşlar Kişiler’de kalır; yeni mesaj sohbeti yeniden açar.")
                Button(cleared ? "Önbellek temizlendi" : "Önbelleği temizle") {
                    URLCache.shared.removeAllCachedResponses()
                    let temp = FileManager.default.temporaryDirectory
                    if let items = try? FileManager.default.contentsOfDirectory(at: temp, includingPropertiesForKeys: nil) {
                        for url in items where url.lastPathComponent.hasPrefix("kode-") {
                            try? FileManager.default.removeItem(at: url)
                        }
                    }
                    cleared = true
                }
                .buttonStyle(KODEPrimaryButtonStyle())
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 12)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Depolama")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func chatBytes(_ contactID: String) -> Int64 {
        model.messages(for: contactID).reduce(0) { sum, message in
            var total = sum
            if let file = message.audioFile, let data = model.vault.readBlob(file) { total += Int64(data.count) }
            if let file = message.mediaFile, let data = model.vault.readBlob(file) { total += Int64(data.count) }
            return total
        }
    }

    private func byteLabel(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

struct SettingsHelpView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Başlarken") {
                    helpRow("KODE ADI", "Telefon veya e-posta yok. Giriş KODE ADI ve parolayla yapılır.")
                    KODEHairline()
                    helpRow("Arkadaş ekle", "Karşı tarafı KODE ADI, davet bağlantısı veya Kimliğim QR ile eklersin.")
                    KODEHairline()
                    helpRow("Sohbet", "Mesajlar uçtan uca şifrelenir ve en fazla 24 saat durur.")
                }
                settingsFooter("Kişiler listesi sohbet silinse de kalır. Arkadaşlıktan çıkmak ayrı bir işlemdir.")
                KODEGroupedCard(title: "Alan ve arama") {
                    helpRow("Alan", "Metin ve ses odaları, üye rolleri ve kısa davet bağlantısı.")
                    KODEHairline()
                    helpRow("Arama", "Sesli arama sohbetin içinden başlar. Geçmiş Ayarlar › Arama geçmişi satırındadır.")
                }
                if KODEFeatureFlags.screenSharingEnabled {
                settingsFooter("Ekran paylaşımı arama sırasında açılır. Karşı taraf paylaşımı ayrı bir sahnede görür.")
            }
            }
            .padding(.vertical, 12)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Yardım")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func helpRow(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(KODEType.headline).foregroundStyle(model.palette.text)
            Text(detail).font(KODEType.caption).foregroundStyle(model.palette.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }
}

struct AboutSettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                KODEGroupedCard(title: "Sürüm") {
                    aboutRow("KODE", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    KODEHairline()
                    aboutRow("Yapı", Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1")
                }
                settingsFooter("Bu yapı TestFlight için hazırlanır. Yükleme ayrıca onay ister.")
                KODEGroupedCard(title: "Lisanslar") {
                    aboutRow("WebRTC", "BSD")
                    KODEHairline()
                    aboutRow("swift-crypto", "Apache 2.0")
                }
                settingsFooter("Mesajlar uçtan uca şifrelenir. Sunucu düz metin görmez.")
                Text("KODE · uçtan uca şifreli")
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(model.palette.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 24)
            }
            .padding(.vertical, 12)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Hakkında")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func aboutRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(model.palette.text)
            Spacer()
            Text(value).foregroundStyle(model.palette.secondary)
        }
        .padding(14)
    }
}

struct ProfileNotePickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var notes = ["", "", ""]
    @State private var selected = 0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(0..<ProfileNotes.limit, id: \.self) { index in
                    HStack(spacing: 10) {
                        Button {
                            selected = index
                        } label: {
                            Image(systemName: selected == index ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(model.palette.accent)
                        }
                        TextField(index == 0 ? ProfileNotes.slogan : "Not \(index + 1)", text: $notes[index])
                            .padding(10)
                            .background(model.palette.elevated)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                Spacer()
            }
            .padding(16)
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle("Not")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton {
                        model.saveOwnNotes(notes, selected: selected)
                        dismiss()
                    }
                }
            }
            .onAppear {
                notes = ProfileNotes.sanitized(model.profile.notes, bio: model.profile.bio)
                selected = model.profile.selectedNoteIndex
            }
        }
        .presentationDetents([.medium])
    }
}
