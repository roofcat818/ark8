import SwiftUI
import UIKit
import KODECore

struct AccountAvatarButton: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat = 32

    var body: some View {
        Button { model.showOwnProfileCard = true } label: {
            ZStack(alignment: .bottomTrailing) {
                ProfileAvatarView(size: size)
                PresenceDot(status: model.profile.presence, size: max(10, size * 0.3))
                    .padding(1.5)
                    .background(Circle().fill(Koz.ink))
                    .offset(x: 2, y: 2)
            }
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Hesap ve ayarlar")
    }
}

/// Cover on/off control. The two states use different fill, icon and label so a tap is obvious.
struct ProfileCoverToggleButton: View {
    var isOn: Bool
    var accent: Color
    var action: () -> Void

    var body: some View {
        Button {
            KODEHaptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "photo.fill" : "eye.slash.fill")
                    .font(.system(size: 11, weight: .bold))
                Text(isOn ? "Kapak Açık" : "Kapak Kapalı")
                    .font(.system(size: 11, weight: .bold))
                Capsule()
                    .fill(isOn ? Koz.ok : Koz.paper.opacity(0.28))
                    .frame(width: 22, height: 12)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle()
                            .fill(isOn ? Koz.onEmber : Koz.paper)
                            .frame(width: 10, height: 10)
                            .padding(1)
                    }
            }
            .foregroundStyle(isOn ? Koz.onEmber : Koz.paper)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isOn ? accent.opacity(0.92) : Koz.surface)
            .clipShape(Capsule())
            .overlay(
                Capsule().stroke(isOn ? Koz.apricot.opacity(0.55) : Koz.line, lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(isOn ? "Profil kapağını kapat" : "Profil kapağını aç")
        .accessibilityValue(isOn ? "Kapak Açık" : "Kapak Kapalı")
        .accessibilityAddTraits(.isButton)
    }
}

/// Painted level frame for Classic Spark and for photo / non-Spark profile cards.
struct BasicProfileFrameAvatar<Content: View>: View {
    var assetName: String
    var size: CGFloat
    var level: Int
    var animated: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        let canvas = SparkFrameMetrics.canvasSide(avatar: size)
        let avatar = canvas * 0.619 * 1.02
        let wellW = canvas * SparkFrameMetrics.wellWidth
        let wellH = canvas * SparkFrameMetrics.wellHeight
        let wellY: CGFloat = assetName == "spark_basic" ? 0.837 : 0.854
        ZStack {
            content()
                .frame(width: avatar, height: avatar)
                .clipShape(Circle())
            Image(assetName)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: canvas, height: canvas)
                .modifier(KODELevelWellMask(canvas: canvas, wellY: wellY))
                .zIndex(2)
            if let shown = KODELevelDisplay.badgeLevel(level) {
                Text("\(shown)")
                    .font(.system(size: max(7, wellH * 0.78), weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: "FFF6DE"))
                    .minimumScaleFactor(0.45)
                    .lineLimit(1)
                    .frame(width: wellW, height: wellH)
                    .position(x: canvas * 0.5, y: canvas * wellY)
                    .zIndex(3)
            }
        }
        .frame(width: canvas, height: canvas)
        .allowsHitTesting(false)
        .accessibilityLabel(KODELevelDisplay.isVisible ? "Seviye \(level)" : "Profil çerçevesi")
        .opacity(animated ? 1 : 1)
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
    @FocusState private var nameFocused: Bool

    var embedded = false
    var profileOnly = false
    @State private var settingsQuery = ""
    @State private var showStudio = false
    @State private var showOwnIdentity = false

    private var kodeAdi: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if profileOnly {
                        profileOnlyContent
                    } else {
                    settingsHeader
                    settingsCard("Hesap", keys: "parola oturum yedek") {
                        if model.backupPendingRestore {
                            hubButton("Şifreli yedeği tekrar indir", "icloud.and.arrow.down", tone: "F5B544") {
                                Task { _ = await model.retryPendingBackupRestore(showToast: true) }
                            }
                            KODEHairline()
                        }
                        hubButton("Parolayı değiştir", "key", tone: "64748B") { showPassword = true }
                        KODEHairline()
                        hubButton(model.signingOut ? "Yedekleniyor…" : "Oturumu kapat", "rectangle.portrait.and.arrow.right", tone: "64748B") {
                            guard !model.signingOut else { return }
                            confirmSignOut = true
                        }
                    }
                    hubFooter("KODE ADI, parola ve kimlik kartın burada durur.")

                    settingsCard("Gizlilik ve kilit", keys: "face id engellenenler davetler imha") {
                        hubLink("Gizlilik ve kilit", "lock.shield", value: model.settings.biometricLock ? "Face ID" : "Kapalı", tone: "6EE7A8") { PrivacySettings() }
                        KODEHairline()
                        hubLink("Engellenenler", "hand.raised", value: "\(model.blockedContacts.count)", tone: "6EE7A8") { BlockedContactsSettings() }
                        KODEHairline()
                        hubLink("Davetler ve imha", "timer", value: model.settings.defaultDestruct.turkishLabel, tone: "6EE7A8") { DestructSettings() }
                    }
                    hubFooter("Kilit, okundu bilgisi ve son görülme bu karttan yönetilir.")

                    settingsCard("Sohbetler", keys: "sohbet davranışı medya bağlantılar") {
                        hubLink("Sohbet davranışı", "text.bubble", value: model.settings.enterToSend ? "Enter gönderir" : "Düğme", tone: "38BDF8") { ChatSettings() }
                        KODEHairline()
                        hubLink("Medya ve bağlantılar", "photo", value: model.settings.mediaAutoDownload ? "Otomatik" : "Elle", tone: "38BDF8") { MediaSettings() }
                    }
                    hubFooter("Aramalar sohbet başlığından başlar. Geçmiş her sohbetin içinde ve cevapsız aramalar Bildirimler’dedir.")

                    settingsCard("Bildirimler", keys: "sesler lightning arama ses izi") {
                        hubLink("Bildirimler", "bell", value: model.settings.hideNotificationPreview ? "Gizli önizleme" : "Önizleme açık", tone: "F5B544") { NotificationSettings() }
                        KODEHairline()
                        hubLink("Sesler ve Lightning", "bolt.fill", value: model.settings.hapticPattern ? "Açık" : "Kapalı", tone: "F5B544") { HapticSettings() }
                        KODEHairline()
                        hubLink("Arama ve Ses İzi", "dot.radiowaves.left.and.right", value: model.settings.preferSpeaker ? "Hoparlör" : "Ahize", tone: "F5B544") { CallRadioSettings() }
                    }
                    hubFooter("Önizleme açıkken kilit ekranında gönderen ve mesaj görünür.")

                    settingsCard("Görünüm", keys: "tema yazı köz") {
                        hubLink("Görünüm", "paintbrush", value: "\(model.settings.theme.turkishName) · \(Int(model.settings.fontSize)) pt", tone: "A78BFA") { AppearanceSettings() }
                    }

                    settingsCard("Depolama", keys: "önbellek") {
                        hubLink("Depolama", "internaldrive", value: ByteCountFormatter.string(fromByteCount: model.vault.cacheBytes(), countStyle: .file), tone: "6EE7A8") { StorageSettingsView() }
                    }
                    hubFooter("Önbellek temizliği mesajları silmez. Medya kasada kalır. Müzik üst çubuktaki nota düğmesinden açılır.")

                    settingsCard("Yardım", keys: "sürüm lisans sorun hakkında gizlilik kvkk koşullar yasal") {
                        hubLink("KODE nasıl çalışır", "questionmark.circle", value: "", tone: "94A3B8") { SettingsHelpView() }
                        KODEHairline()
                        hubLink("Sürüm ve lisanslar", "info.circle", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0", tone: "94A3B8") { AboutSettingsView() }
                        KODEHairline()
                        hubButton("Sorun bildir", "exclamationmark.bubble", tone: "94A3B8") { model.showProblemReport = true }
                    }
                    hubFooter("Bir şey ters giderse sorun bildirimi cihazından çıkar; mesaj içeriği eklenmez.")

                    if settingsQuery.isEmpty {
                        destroyAccountSection
                    }

                    Text("KODE")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .padding(.bottom, 28)
                        }
                    }
                    .padding(.bottom, KozLayout.contentBottom)
                }
                .background(KozBackdrop())
                .navigationTitle(embedded ? "" : (profileOnly ? "Profil kartım" : "Ayarlar"))
            .navigationBarTitleDisplayMode(.inline)
            .kodeScrollChrome()
            .modifier(EmbeddedTabRootChrome(embedded: embedded))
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
                if !profileOnly, let pending = model.pendingSettingsRoute {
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
            .sheet(isPresented: Binding(
                get: { showStudio || (profileOnly && model.showSpark) },
                set: { open in
                    if !open {
                        showStudio = false
                        if profileOnly { model.showSpark = false }
                    }
                }
            )) {
                SparkStoreSheet(startInStudio: showStudio)
            }
            .sheet(isPresented: $showOwnIdentity) {
                NavigationStack {
                    ScrollView { KimligimCard().padding(20) }
                        .background(KozBackdrop())
                        .foregroundStyle(model.palette.text)
                        .navigationTitle("Kimliğim")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { showOwnIdentity = false } } }
                }
            }
            .task {
                model.ensureProfileIdentity()
                await model.refreshSparkCount()
                await model.refreshQuestState()
            }
        }
    }

    @ViewBuilder
    private func hubFooter(_ text: String) -> some View {
        if settingsQuery.isEmpty {
            settingsFooter(text)
        }
    }

    private var settingsHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            if embedded {
                Text("Ayarlar")
                    .font(KozFont.display(28, relativeTo: .largeTitle))
                    .foregroundStyle(Koz.paper)
            }
            KozSearchField(placeholder: "Ayarlarda ara", text: $settingsQuery)
        }
        .padding(.horizontal, KozLayout.gutter)
        .padding(.top, KozLayout.contentTop)
        .padding(.bottom, KozLayout.section)
    }

    private var profileOnlyContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            profileHero
            KozLabel(text: "Profil ayarları")
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 10)
            profileTiles
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
        }
    }

    private var profileTiles: some View {
        let spark = model.activeSparkCharacter
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            NavigationLink { IdentityProfileSettings() } label: {
                KozProfileTile(icon: "person", title: "Profili düzenle", detail: "Fotoğraf, nick")
            }
            NavigationLink { IdentityProfileSettings() } label: {
                KozProfileTile(icon: "sparkles", title: "Spark avatarı", detail: spark?.displayName ?? "Avatar seç", tint: Koz.water)
            }
            Button { showStudio = true } label: {
                KozProfileTile(icon: "circle.dashed", title: "Çerçeve", detail: spark.map { model.profile.frameStyle(for: $0).title } ?? "Stüdyom", tint: Koz.ember)
            }
            NavigationLink { IdentityProfileSettings() } label: {
                KozProfileTile(icon: "photo", title: "Profil kapağı", detail: model.activeProfileCover?.title ?? (spark == nil ? "Spark avatarıyla" : "Kapalı"), tint: Koz.water)
            }
            Button { showNotePicker = true } label: {
                KozProfileTile(icon: "text.quote", title: "Profil notu", detail: model.ownNote, tint: Koz.spark)
            }
            NavigationLink { PrivacySettings() } label: {
                KozProfileTile(icon: "eye", title: "Görünürlük", detail: "Hakkında, durum", tint: Koz.ok)
            }
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var profileHero: some View {
        let activeSpark = model.activeSparkCharacter
        let activeCover = model.activeProfileCover
        let motionAllowed = !model.pausesAmbientMotion

        return VStack(spacing: 0) {
            if activeSpark != nil || activeCover != nil || !model.ownedProfileCoverStyles.isEmpty {
                let sparkChar = activeSpark
                // Full-bleed header banner — fully visible by default without pulling down.
                ZStack(alignment: .top) {
                    if let cover = activeCover {
                        SparkProfileCoverView(
                            style: cover,
                            height: profileOnly ? 320 : 176,
                            animated: motionAllowed,
                            fadeToColor: profileOnly ? Koz.ink : model.palette.surface
                        )
                        .id(cover.rawValue)
                    } else {
                        LinearGradient(
                            colors: [
                                (sparkChar?.primaryColor ?? Koz.apricot).opacity(0.22),
                                (sparkChar?.secondaryColor ?? Koz.ember).opacity(0.10),
                                model.palette.surface
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 112)
                    }

                    HStack(spacing: 8) {
                        Spacer(minLength: 8)
                        ProfileCoverToggleButton(isOn: activeCover != nil, accent: sparkChar?.primaryColor ?? Koz.apricot) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                model.setProfileCoverEnabled(activeCover == nil)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                }

                // The active avatar decides the character. The cover is only the banner behind it.
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if let sparkChar {
                            ProfileCardAvatarButton(personID: model.kodeID, heroSize: 124) {
                                SparkHeroProfileAvatar(
                                    character: sparkChar,
                                    frameStyle: model.profile.frameStyle(for: sparkChar),
                                    size: 124,
                                    animated: motionAllowed,
                                    unlockedUpgradeIDs: model.activeUpgradeIDs(for: sparkChar),
                                    showsSavedScene: true,
                                    ozelPose: model.profile.ozelPose(for: sparkChar),
                                    level: model.questState.level
                                )
                            }
                        } else {
                            ProfileCardAvatarButton(personID: model.kodeID, heroSize: 124) {
                                BasicProfileFrameAvatar(
                                    assetName: model.profile.avatarPreset == .spark ? "spark_basic" : "profile_basic",
                                    size: 124,
                                    level: model.questState.level,
                                    animated: motionAllowed
                                ) {
                                    if model.profile.avatarPreset == .spark {
                                        ProfileAvatarView(size: 124)
                                    } else {
                                        ProfilePhotoFace(personID: model.kodeID, name: model.ownFeedAuthorName(), size: 124)
                                    }
                                }
                            }
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        OwnStorySparkButton(side: 18)
                            .offset(x: -4, y: -2)
                    }
                    NavigationLink {
                        IdentityProfileSettings()
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Koz.onEmber)
                            .frame(width: 28, height: 28)
                            .background(sparkChar?.primaryColor ?? model.palette.accent)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(model.palette.surface, lineWidth: 2.5))
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    .accessibilityLabel("Profili düzenle")
                    .offset(x: -6, y: -6)
                }
                .padding(.bottom, 6)
                .padding(.top, activeCover != nil ? -72 : -58)
            } else {
                ZStack {
                    KODEAurora().frame(width: 180, height: 112)
                    ZStack(alignment: .bottomTrailing) {
                        ProfileCardAvatarButton(personID: model.kodeID, plainSize: 96) {
                            BasicProfileFrameAvatar(
                                assetName: "profile_basic",
                                size: 96,
                                level: model.questState.level,
                                animated: false
                            ) {
                                ProfileAvatarView(size: 96)
                            }
                        }
                        .overlay(alignment: .topLeading) {
                            OwnStorySparkButton(side: 16)
                                .offset(x: -4, y: -2)
                        }
                        NavigationLink {
                            IdentityProfileSettings()
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(model.palette.onAccent)
                                .frame(width: 24, height: 24)
                                .background(model.palette.accent)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(model.palette.surface, lineWidth: 2))
                                .frame(width: 44, height: 44)
                                .contentShape(Circle())
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .accessibilityLabel("Profili düzenle")
                        .offset(x: 14, y: 14)
                    }
                }
                .padding(.bottom, 10)
                .padding(.top, 18)
            }

            VStack(spacing: 11) {
                ProfileFaceToggle()
                if let sparkChar = activeSpark, !OzelSparkPose.all(for: sparkChar).isEmpty {
                    OzelPosePicker(character: sparkChar)
                        .padding(.horizontal, 16)
                }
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
                            PresenceDot(status: model.profile.presence, size: 12)
                            Text(model.profile.presence.pillLabel).foregroundStyle(model.profile.presence.semanticColor)
                        }
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .accentTint))
                    .accessibilityLabel("Durum")

                    Button {
                        if profileOnly { showOwnIdentity = true } else { model.showIdentity = true }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "qrcode")
                                .font(.system(size: 11, weight: .bold))
                            Text(kodeAdi.isEmpty ? "Kimliğim" : "@\(kodeAdi)")
                        }
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .primary))
                }

                Button { showStudio = true } label: {
                    SparkCountBadge(count: model.sparkCount)
                }
                .buttonStyle(KODEPressButtonStyle())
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
        .background(profileOnly ? Koz.ink : model.palette.surface)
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
        .padding(.horizontal, profileOnly ? 8 : 16)
        .padding(.bottom, 18)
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
        default: AppearanceSettings()
        }
    }

    @ViewBuilder
    private func settingsCard<Content: View>(_ title: String, keys: String = "", @ViewBuilder content: () -> Content) -> some View {
        let q = settingsQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty || "\(title) \(keys)".localizedCaseInsensitiveContains(q) {
            KODEGroupedCard(title: title) {
                VStack(spacing: 0) { content() }
            }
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
                .font(KozFont.body(14.5, weight: .medium))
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
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(minHeight: 54)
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
                    Text("Hesabı sil")
                        .font(KODEType.headline)
                        .foregroundStyle(model.palette.danger)
                    Spacer()
                }
                .padding(.horizontal, 14)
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
            .accessibilityLabel("Hesabı sil")
            Text("Silme geri alınamaz.")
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
                    Button(busy ? "Doğrulanıyor" : "Hesabı sil") {
                        Task { await confirm() }
                    }
                    .buttonStyle(KODEDestructiveButtonStyle())
                    .disabled(!matches || busy)
                    .opacity(matches ? 1 : 0.45)
                }
                .padding(20)
            }
            .background(KozBackdrop())
            .foregroundStyle(model.palette.text)
            .navigationTitle("Hesabı sil")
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
            .background(KozBackdrop())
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
        .background(KozBackdrop())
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
        .background(KozBackdrop())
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
        .background(KozBackdrop())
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
                KODEGroupedCard(title: "Ses İzi") {
                    Toggle("Klipleri sırayla oynat", isOn: bind(\.radioAutoPlay)).padding(14)
                    KODEHairline()
                    Toggle("Yakınlık sensörüyle ahize", isOn: bind(\.proximityEarpiece)).padding(14)
                }
            }
            .padding(.vertical, 12)
            .tint(model.palette.accent)
            .foregroundStyle(model.palette.text)
        }
        .background(KozBackdrop())
        .navigationTitle("Arama ve Ses İzi")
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
        .background(KozBackdrop())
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
                    helpRow("Sohbet", "Arkadaşlarınla yazış. Doğrudan sohbetler 24 saat sonra bu cihazdan kalkar.")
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
        .background(KozBackdrop())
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
                KODEGroupedCard(title: "Cihaz günlüğü") {
                    Text("Zamanlama ve ekran paylaşımı olayları yalnızca bu telefonda durur. Ad, ileti, anahtar ve oda kimliği yazılmaz.")
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .padding(14)
                    KODEHairline()
                    Button("Günlüğü kopyala") {
                        UIPasteboard.general.string = CallDiagnosticLog.shared.copyText()
                        model.toast = "Kopyalandı"
                    }
                    .foregroundStyle(model.palette.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }
                settingsFooter("Günlük en fazla 200 satır tutar ve sunucuya gönderilmez.")
                KodeLegalSettingsCard()
                OSSLicensesCard()
                Text("KODE")
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(model.palette.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 24)
            }
            .padding(.vertical, 12)
        }
        .background(KozBackdrop())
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
            .background(KozBackdrop())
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
