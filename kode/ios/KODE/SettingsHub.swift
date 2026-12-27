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
        .buttonStyle(.plain)
        .accessibilityLabel("Hesap ve ayarlar")
    }
}

struct SettingsHubView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showGuide = false
    @State private var confirmDestroy = false

    var embedded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    KODEAurora().frame(height: 90)
                    NavigationLink {
                        IdentityProfileSettings()
                    } label: {
                        HStack(spacing: 12) {
                            AccountAvatarPreview(size: 56)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(model.profile.displayName.isEmpty ? "KODE" : model.profile.displayName)
                                    .font(KODEType.headline)
                                    .foregroundStyle(model.palette.text)
                                Text(model.profile.presence.pillLabel)
                                    .font(KODEType.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(model.palette.secondary)
                        }
                        .padding(14)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(model.palette.hairline, lineWidth: 1))
                        .padding(.horizontal, 16)
                    }
                    .padding(.bottom, 16)

                    settingsCard("Hesap") {
                        hubLink("Kimliğim", "person.crop.square") { IdentityView() }
                        KODEHairline()
                        Button {
                            confirmDestroy = true
                        } label: {
                            HStack {
                                Text("Hesabı imha et")
                                    .foregroundStyle(model.palette.danger)
                                Spacer()
                            }
                            .padding(14)
                        }
                        .buttonStyle(.plain)
                    }
                    settingsCard("Gizlilik ve Güvenlik") {
                        hubLink("Gizlilik ve kilit", "lock.shield") { PrivacySettings() }
                        KODEHairline()
                        hubLink("Engellenenler", "hand.raised") { BlockedContactsSettings() }
                        KODEHairline()
                        hubLink("Davetler ve imha süresi", "timer") { DestructSettings() }
                    }
                    settingsCard("Sohbetler") {
                        hubLink("Yazı boyutu ve balon", "textformat.size") { ChatSettings() }
                        KODEHairline()
                        hubLink("Medya ve bağlantılar", "photo") { MediaSettings() }
                        KODEHairline()
                        hubLink("Arşivlenen sohbetler", "archivebox") { ArchivedChatsView() }
                    }
                    settingsCard("Bildirimler ve Sesler") {
                        hubLink("Bildirimler", "bell") { NotificationSettings() }
                        KODEHairline()
                        hubLink("Sesler ve titreşim", "waveform") { HapticSettings() }
                    }
                    settingsCard("Aramalar ve Telsiz") {
                        hubLink("Arama ve telsiz", "phone") { CallRadioSettings() }
                    }
                    settingsCard("Bağlı hesaplar") {
                        hubLink("Spotify ve müzik", "music.note") { NowPlayingSettings() }
                    }
                    settingsCard("Depolama ve Veri") {
                        hubLink("Depolama", "internaldrive") { StorageSettingsView() }
                    }
                    settingsCard("Görünüm") {
                        hubLink("Görünüm ve dil", "paintbrush") { AppearanceSettings() }
                    }
                    settingsCard("Hakkında") {
                        hubLink("Sürüm ve lisanslar", "info.circle") { AboutSettingsView() }
                        KODEHairline()
                        Button { showGuide = true } label: { Label("Yardım", systemImage: "questionmark.circle") }
                            .padding(14)
                        KODEHairline()
                        Button { model.showProblemReport = true } label: { Label("Sorun bildir", systemImage: "exclamationmark.bubble") }
                            .padding(14)
                    }
                }
                .padding(.bottom, embedded ? 24 : 12)
            }
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle("Ayarlar")
            .navigationBarTitleDisplayMode(.large)
            .kodeScrollChrome()
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: embedded ? 12 : 0)
            }
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Kapat") { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $showGuide) {
                HowKODEWorksView { showGuide = false }
            }
            .sheet(isPresented: $confirmDestroy) {
                DestroyAccountSheet()
            }
        }
    }

    private func settingsCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        KODEGroupedCard(title: title) {
            VStack(spacing: 0) { content() }
        }
    }

    private func hubLink<Destination: View>(_ title: String, _ icon: String, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack {
                Label(title, systemImage: icon)
                    .foregroundStyle(model.palette.text)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            .padding(14)
        }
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
                    .buttonStyle(KODEPrimaryButtonStyle())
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
                ToolbarItem(placement: .cancellationAction) {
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

struct SafetyNumberList: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List(model.contacts) { contact in
            NavigationLink(contact.shownName) {
                SafetyView(contact: contact)
            }
        }
        .navigationTitle("Güvenlik numarası")
        .overlay {
            if model.contacts.isEmpty {
                KODEEmptyState(icon: "checkmark.shield", title: "Kişi yok", detail: "Güvenlik numarası bir kişiyi ekledikten sonra görünür.")
            }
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
                KODEEmptyState(icon: "hand.raised", title: "Engellenen yok", detail: "Engellediğin kişiler burada görünür.")
                    .listRowBackground(Color.clear)
            }
            ForEach(model.blockedContacts) { contact in
                HStack {
                    Text(contact.shownName)
                    Spacer()
                    Button("Engeli kaldır") { model.setBlocked(contact, false) }
                }
            }
        }
        .navigationTitle("Engellenenler")
    }
}

struct ArchivedChatsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            if model.archivedContacts.isEmpty {
                KODEEmptyState(icon: "archivebox", title: "Arşiv boş", detail: "Arşivlenen sohbetler burada durur.")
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
        .navigationTitle("Arşiv")
    }
}

struct CallRadioSettings: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Toggle("Aramada hoparlörü varsayılan yap", isOn: bind(\.preferSpeaker))
            Toggle("Görüntülü aramada kamerayı aç", isOn: bind(\.cameraDefaultOn))
            Toggle("Telsiz kliplerini sırayla oynat", isOn: bind(\.radioAutoPlay))
            Toggle("Yakınlık sensörüyle ahizeden çal", isOn: bind(\.proximityEarpiece))
            Toggle("Canlı telsiz", isOn: bind(\.liveRadio))
        }
        .navigationTitle("Aramalar ve Telsiz")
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
        List {
            Section("Kasa") {
                Text(byteLabel(model.vault.cacheBytes()))
            }
            Section("Sohbetler") {
                ForEach(model.contacts) { contact in
                    HStack {
                        Text(contact.shownName)
                        Spacer()
                        Text(byteLabel(chatBytes(contact.id)))
                            .foregroundStyle(model.palette.secondary)
                    }
                }
            }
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
        }
        .navigationTitle("Depolama")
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

struct AboutSettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            HStack {
                Text("Sürüm")
                Spacer()
                Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    .foregroundStyle(model.palette.secondary)
            }
            Text("WebRTC")
            Text("swift-crypto")
            Text("Mesajlar uçtan uca şifrelenir. Sunucu düz metin görmez.")
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
        }
        .navigationTitle("Hakkında")
    }
}
