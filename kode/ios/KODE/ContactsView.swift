import SwiftUI
import AVFoundation

struct ContactsView: View {
    @EnvironmentObject var model: AppModel
    @State private var showManual = false
    @State private var query = ""
    @State private var selected: Contact?
    @State private var confirmRemove: Contact?

    private var allFriends: [Contact] {
        model.contacts.filter { $0.friendship == "friends" && !$0.blocked }
    }

    private var friends: [Contact] {
        let base = allFriends
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        return base.filter {
            $0.shownName.localizedCaseInsensitiveContains(q)
                || $0.username.localizedCaseInsensitiveContains(q)
        }
    }

    private var online: [Contact] {
        friends.filter { $0.displayedPresence != .offline }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !allFriends.isEmpty {
                        KTextField(placeholder: "KODE ADI ile ara", text: $query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 16)
                            .padding(.bottom, 12)
                    }

                    let pending = model.contacts.filter { $0.friendship == "pendingIn" }
                    if !pending.isEmpty {
                        KODEGroupedCard(title: "Bekleyen istekler") {
                            ForEach(pending) { contact in
                                HStack {
                                    KAvatar(name: contact.shownName, personID: contact.id, size: 36)
                                    Text(contact.shownName).foregroundStyle(model.palette.text)
                                    Spacer()
                                    Button("Kabul et") { model.acceptFriend(contact) }
                                        .font(.caption.weight(.semibold))
                                    Button("Reddet", role: .destructive) { model.declineFriend(contact) }
                                        .font(.caption.weight(.semibold))
                                }
                                .padding(14)
                                KODEHairline()
                            }
                        }
                    }
                    let outgoing = model.contacts.filter { $0.friendship == "pendingOut" }
                    if !outgoing.isEmpty {
                        KODEGroupedCard(title: "Gönderilen istekler") {
                            ForEach(outgoing) { contact in
                                HStack {
                                    KAvatar(name: contact.shownName, personID: contact.id, size: 36)
                                    Text(contact.shownName).foregroundStyle(model.palette.text)
                                    Spacer()
                                    Text("Bekliyor")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(model.palette.secondary)
                                    Button("Yeniden gönder") { model.resendFriendRequest(contact) }
                                        .font(.caption.weight(.semibold))
                                }
                                .padding(14)
                                KODEHairline()
                            }
                        }
                    }

                    if allFriends.isEmpty && pending.isEmpty && outgoing.isEmpty {
                        KODEEmptyState(
                            icon: "bubble.left.and.bubble.right",
                            title: "Henüz sohbet yok",
                            detail: "Bir kişiyi ekleyerek veya grup kurarak şifreli sohbet başlatın.",
                            actionTitle: "Arkadaş ekle",
                            action: { showManual = true }
                        )
                        .padding(.top, 24)
                    } else if !friends.isEmpty {
                        KODEGroupedCard(title: "Çevrimiçi — \(online.count)") {
                            if online.isEmpty {
                                Text("Şu an çevrimiçi arkadaş yok.")
                                    .font(KODEType.caption)
                                    .foregroundStyle(model.palette.secondary)
                                    .padding(14)
                            }
                            ForEach(online) { contact in
                                personRow(contact)
                                KODEHairline()
                            }
                        }
                        KODEGroupedCard(title: "Tümü — \(friends.count)") {
                            ForEach(friends) { contact in
                                personRow(contact)
                                KODEHairline()
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle("Kişiler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showManual = true } label: {
                        Image(systemName: "person.badge.plus")
                    }
                    .accessibilityLabel("Arkadaş ekle")
                }
            }
            .sheet(item: $selected) { contact in
                ContactProfileSheet(contact: contact)
            }
            .sheet(isPresented: $showManual) {
                AddFriendSheet()
            }
            .confirmationDialog("Arkadaşlıktan çıkar", isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } }), titleVisibility: .visible) {
                Button("Arkadaşlıktan çıkar", role: .destructive) {
                    if let confirmRemove { model.removeContact(confirmRemove) }
                    confirmRemove = nil
                }
                Button("Vazgeç", role: .cancel) { confirmRemove = nil }
            }
        }
    }

    private func personRow(_ contact: Contact) -> some View {
        Button { selected = contact } label: {
            HStack(spacing: 12) {
                KAvatar(name: contact.shownName, personID: contact.id, size: 40, online: contact.displayedPresence != .offline)
                VStack(alignment: .leading, spacing: 3) {
                    Text(contact.shownName).foregroundStyle(model.palette.text)
                    Text(contact.displayedPresence == .offline ? "Çevrimdışı" : contact.displayedPresence.pillLabel)
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    model.startCall(with: contact)
                } label: {
                    Image(systemName: "phone")
                        .foregroundStyle(contact.displayedPresence == .offline ? model.palette.secondary : model.palette.accent)
                }
                .disabled(contact.displayedPresence == .offline || contact.blocked)
                .accessibilityLabel(contact.displayedPresence == .offline ? "Çevrimdışı" : "Ara")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .opacity(contact.displayedPresence == .offline ? 0.55 : 1)
        }
        .buttonStyle(KODEPressButtonStyle())
    }

}

struct AddFriendSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var manualCode = ""
    @State private var showScanner = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    KimligimCard()
                    TextField("KODE ADI ile ara", text: $manualCode)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button("Bağlantı veya KODE ADI ile ekle") {
                        Task { await model.addFriend(username: manualCode) }
                        dismiss()
                    }
                    .buttonStyle(KODEPrimaryButtonStyle())
                    Button("QR tara") { showScanner = true }
                        .font(KODEType.headline)
                        .foregroundStyle(model.palette.accent)
                }
                .padding(16)
            }
            .background(model.palette.background)
            .navigationTitle("Arkadaş ekle")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .sheet(isPresented: $showScanner) {
                QRScannerSheet { code in
                    model.addContactFromQR(code)
                    showScanner = false
                    dismiss()
                }
            }
        }
    }
}

struct ContactProfileSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let contact: Contact
    @State private var confirmRemove = false

    private var live: Contact {
        model.contacts.first(where: { $0.id == contact.id }) ?? contact
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                KAvatar(name: live.shownName, personID: live.id, size: 72, online: live.displayedPresence != .offline)
                Text(live.shownName).font(KODEType.title)
                if !live.username.isEmpty, !live.hideUsername {
                    Text("@\(live.username)").foregroundStyle(model.palette.secondary)
                }
                Text(live.displayedPresence.pillLabel).foregroundStyle(model.palette.secondary)
                Button("Mesaj gönder") {
                    model.unhideChat(for: live.id)
                    model.pendingOpenChatID = live.id
                    model.selectedTab = 0
                    dismiss()
                }
                .buttonStyle(KODEPrimaryButtonStyle())
                Button(live.displayedPresence == .offline ? "Ara · Çevrimdışı" : "Ara") { model.startCall(with: live) }
                    .disabled(live.displayedPresence == .offline || live.blocked)
                Button(live.displayedPresence == .offline ? "Görüntülü · Çevrimdışı" : "Görüntülü") {
                    model.startCall(with: live)
                    model.toggleCallCamera()
                }
                .disabled(live.displayedPresence == .offline || live.blocked)
                Button(model.isChatMuted(live.id) ? "Sesi aç" : "Sessize al") {
                    model.muteChat(live.id, option: model.isChatMuted(live.id) ? "off" : "forever")
                }
                Button(live.blocked ? "Engeli kaldır" : "Engelle", role: .destructive) {
                    model.setBlocked(live, !live.blocked)
                }
                .foregroundStyle(model.palette.danger)
                Button("Arkadaşlıktan çıkar", role: .destructive) { confirmRemove = true }
                    .foregroundStyle(model.palette.danger)
                Spacer()
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background(model.palette.background)
            .foregroundStyle(model.palette.text)
            .navigationTitle("Profil")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .confirmationDialog("Arkadaşlıktan çıkar", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Arkadaşlıktan çıkar", role: .destructive) {
                    model.removeContact(live)
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct QRScannerSheet: View {
    var onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var holder = ScannerHolder()

    var body: some View {
        ZStack {
            CameraPreview(session: holder.controller.session)
                .ignoresSafeArea()
            VStack {
                HStack {
                    KCloseButton()
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.55))
                        .clipShape(Capsule())
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                Text("QR kodu çerçeveye alın")
                    .padding(8)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                    .padding(.top, 12)
                Spacer()
            }
        }
        .onAppear {
            holder.controller.onCode = onCode
            holder.controller.configure()
            holder.controller.start()
        }
        .onDisappear { holder.controller.stop() }
    }
}

final class ScannerHolder: ObservableObject {
    let controller = QRScannerController()
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }
    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
