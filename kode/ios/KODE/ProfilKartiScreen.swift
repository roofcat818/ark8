import SwiftUI
import KODECore

struct ProfilKartiScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showQR = false
    @State private var settingsTab = 0
    @State private var confirmDestroy = false

    private var username: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    cover
                    passport
                    Button {
                        model.openKODEWorld(tab: "studyo")
                        dismiss()
                    } label: {
                        Text("Spark avatar, kapak ve Sesli İmza → Stüdyom")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color(hex: "2DD4BF"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    KODEInlineSettingsPanel(
                        settingsTab: $settingsTab,
                        onDestroy: { confirmDestroy = true },
                        onGuide: {},
                        onSignOut: { model.selectedTab = 3 }
                    )
                }
                .padding(16)
            }
            .background(Color(hex: "07080C"))
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .sheet(isPresented: $confirmDestroy) { DestroyAccountSheet() }
        }
        .presentationDetents([.large])
        .onAppear {
            if model.usesSparkAvatar() {
                SparkSignatureEngine.shared.playSparkla(character: model.activeSparkCharacter)
            }
        }
    }

    private var cover: some View {
        ZStack(alignment: .bottom) {
            if let style = model.activeProfileCover {
                SparkProfileCoverView(style: style, height: 168, animated: model.sparkAvatarMotionEnabled, fadeToColor: Color(hex: "07080C"))
                    .frame(height: 168)
                    .clipped()
            } else {
                LinearGradient(colors: [Color(hex: "161B26"), Color(hex: "07080C")], startPoint: .top, endPoint: .bottom)
                    .frame(height: 132)
            }
        }
    }

    private var passport: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ProfileAvatarView(size: 58)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.ownNickname)
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(.white)
                    Text(model.profile.presence == .online ? "Çevrimiçi" : "Meşgul")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                    Text(username.isEmpty ? "Kayıt yok. İz yok." : "@\(username) · Kayıt yok. İz yok.")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "94A3B8"))
                }
                Spacer()
                Button(showQR ? "Kapat" : "QR") { showQR.toggle() }
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Color(hex: "2DD4BF"))
            }
            if showQR, let image = QRRenderer.branded(from: model.profileShareLink) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 120, height: 120)
                    .padding(8)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(14)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct KisiKartiScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let contact: Contact
    @State private var confirmRemove = false
    @State private var showGroup = false

    private var live: Contact {
        model.contacts.first(where: { $0.id == contact.id }) ?? contact
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    cover
                    Text(live.shownName)
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(.white)
                    Text(live.displayedPresence == .offline ? "Çevrimdışı" : "Çevrimiçi")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                    actions
                    Button(model.isChatMuted(live.id) ? "Sesi aç" : "Sessize al") {
                        model.muteChat(live.id, option: model.isChatMuted(live.id) ? "off" : "forever")
                    }
                    .foregroundStyle(Color(hex: "2DD4BF"))
                    Button(live.blocked ? "Engeli kaldır" : "Engelle") {
                        model.setBlocked(live, !live.blocked)
                    }
                    .foregroundStyle(Color(hex: "F43F5E"))
                    Button("Arkadaşlıktan çıkar") { confirmRemove = true }
                        .foregroundStyle(Color(hex: "F43F5E"))
                }
                .padding(16)
            }
            .background(Color(hex: "07080C"))
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .sheet(isPresented: $showGroup) { GrupKurSheet(preselected: live) }
            .confirmationDialog("Arkadaşlıktan çıkar", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Arkadaşlıktan çıkar", role: .destructive) {
                    model.removeContact(live)
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
        }
        .presentationDetents([.large])
        .onAppear {
            if live.effectiveSparkCharacter != nil || model.usesSparkAvatar(contact: live) {
                SparkSignatureEngine.shared.playSparkla(character: live.effectiveSparkCharacter)
            }
        }
    }

    private var cover: some View {
        ZStack {
            if let cover = live.effectiveProfileCover {
                SparkProfileCoverView(style: cover, height: 168, animated: live.avatarAnimated && model.sparkAvatarMotionEnabled, fadeToColor: Color(hex: "07080C"))
                    .frame(height: 168)
                    .clipped()
            } else {
                Color(hex: "101218").frame(height: 140)
            }
            ContactAvatarView(contact: live, size: 72, isAnimated: model.sparkAvatarMotionEnabled, showsOnlineDot: true)
                .offset(y: 48)
        }
        .padding(.bottom, 36)
    }

    private var actions: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            action("Sohbet Aç") {
                model.unhideChat(for: live.id)
                model.pendingOpenChatID = live.id
                model.selectedTab = 0
                dismiss()
            }
            action("Sesli Ara", disabled: live.displayedPresence == .offline || live.blocked) {
                dismiss()
                model.startCall(with: live)
            }
            action("Görüntülü Ara", disabled: live.displayedPresence == .offline || live.blocked) {
                dismiss()
                model.startCall(with: live)
                model.toggleCallCamera()
            }
            if model.usesSparkAvatar() {
                action("Lightning", disabled: live.blocked) {
                    dismiss()
                    model.sendNudge(to: live)
                }
            }
            action("Grup Oluştur") { showGroup = true }
            action(live.archived ? "Arşivden Çıkar" : "Arşive Al") {
                model.setArchived(live, !live.archived)
                dismiss()
            }
        }
    }

    private func action(_ title: String, disabled: Bool = false, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title)
                .font(.caption.weight(.bold))
                .kodeFitLabel()
                .foregroundStyle(disabled ? Color(hex: "6E7585") : Color(hex: "F3F4F6"))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
        .disabled(disabled)
    }
}
