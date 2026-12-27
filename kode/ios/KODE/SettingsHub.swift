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

    var embedded = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        IdentityProfileSettings()
                    } label: {
                        HStack(spacing: 12) {
                            AccountAvatarPreview(size: 56)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(model.profile.displayName.isEmpty ? "KODE" : model.profile.displayName)
                                    .font(KODEType.headline)
                                Text(model.profile.presence.pillLabel)
                                    .font(KODEType.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                        }
                    }
                }

                Section("Hesap") {
                    hubLink("QR kodum ve kimlik", "qrcode") { IdentityView() }
                    hubLink("Güvenlik numarası", "checkmark.shield") { SafetyNumberList() }
                    hubLink("Kimlik anahtarı", "key") { IdentityKeyView() }
                }

                Section("Gizlilik ve Güvenlik") {
                    hubLink("Gizlilik ve kilit", "lock.shield") { PrivacySettings() }
                    hubLink("Engellenenler", "hand.raised") { BlockedContactsSettings() }
                    hubLink("Davetler ve imha süresi", "timer") { DestructSettings() }
                }

                Section("Sohbetler") {
                    hubLink("Yazı boyutu ve balon", "textformat.size") { ChatSettings() }
                    hubLink("Medya ve bağlantılar", "photo") { MediaSettings() }
                    hubLink("Arşivlenen sohbetler", "archivebox") { ArchivedChatsView() }
                }

                Section("Bildirimler ve Sesler") {
                    hubLink("Bildirimler", "bell") { NotificationSettings() }
                    hubLink("Sesler ve titreşim", "waveform") { HapticSettings() }
                }

                Section("Aramalar ve Telsiz") {
                    hubLink("Arama ve telsiz", "phone") { CallRadioSettings() }
                }

                Section("Bağlı hesaplar") {
                    hubLink("Spotify ve müzik", "music.note") { NowPlayingSettings() }
                }

                Section("Depolama ve Veri") {
                    hubLink("Depolama", "internaldrive") { StorageSettingsView() }
                }

                Section("Görünüm") {
                    hubLink("Görünüm ve dil", "paintbrush") { AppearanceSettings() }
                }

                Section("Hakkında") {
                    hubLink("Sürüm ve lisanslar", "info.circle") { AboutSettingsView() }
                    Button {
                        showGuide = true
                    } label: {
                        Label("Yardım", systemImage: "questionmark.circle")
                    }
                    Button {
                        model.toast = "Sorun bildirimi alındı"
                    } label: {
                        Label("Sorun bildir", systemImage: "exclamationmark.bubble")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle("Ayarlar")
            .navigationBarTitleDisplayMode(.inline)
            .kodeScrollChrome()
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
        }
    }

    private func hubLink<Destination: View>(_ title: String, _ icon: String, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            Label(title, systemImage: icon)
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
