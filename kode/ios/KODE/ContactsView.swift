import SwiftUI
import AVFoundation
import KODECore

struct ContactsView: View {
    @EnvironmentObject var model: AppModel
    @State private var showManual = false
    var inHub = false
    @State private var localQuery = ""
    private var query: String { inHub ? model.chatsHubQuery : localQuery }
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
            .sorted { $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending }
    }

    private var offline: [Contact] {
        friends.filter { $0.displayedPresence == .offline }
            .sorted { $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KODESpace.listSection) {
                    if !inHub {
                        KozSearchField(placeholder: "KODE ADI ile ara", text: $localQuery)
                            .padding(.horizontal, 16)
                    }

                    Button { showManual = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.badge.plus")
                                .foregroundStyle(model.palette.accent)
                                .frame(width: 36, height: 36)
                                .background(model.palette.accent.opacity(0.16))
                                .clipShape(Circle())
                            Text("Arkadaş ekle")
                                .font(KODEType.headline)
                                .foregroundStyle(model.palette.text)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, KODESpace.listRow)
                        .kozListRowFrame()
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    .padding(.horizontal, 16)

                    let pending = model.contacts.filter { $0.friendship == "pendingIn" }
                    if !pending.isEmpty {
                        KozLabel(text: "Arkadaşlık istekleri").padding(.horizontal, 20)
                        VStack(spacing: 8) {
                            ForEach(pending) { contact in
                                HStack(spacing: 12) {
                                    KozAvatarLink(personID: contact.id, name: contact.shownName) {
                                        ContactAvatarView(contact: contact, size: 40, isAnimated: true, showsOnlineDot: true)
                                    }
                                    Text(contact.shownName).font(KozFont.body(14, weight: .semibold)).foregroundStyle(model.palette.text).lineLimit(1)
                                    Spacer(minLength: 4)
                                    KozButton(title: "Reddet", ghost: true, compact: true) { model.declineFriend(contact) }
                                    KozButton(title: "Kabul et", compact: true) { model.acceptFriend(contact) }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, KODESpace.listRow)
                                .kozListRowFrame()
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    let outgoing = model.contacts.filter { $0.friendship == "pendingOut" }
                    if !outgoing.isEmpty {
                        KozLabel(text: "Gönderilen istekler").padding(.horizontal, 20)
                        VStack(spacing: 8) {
                            ForEach(outgoing) { contact in
                                HStack(spacing: 12) {
                                    KozAvatarLink(personID: contact.id, name: contact.shownName) {
                            ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: false)
                        }
                                    Text(contact.shownName).foregroundStyle(model.palette.text)
                                    Spacer()
                                    Text("Bekliyor")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(model.palette.secondary)
                                    Button("Yeniden gönder") { model.resendFriendRequest(contact) }
                                        .font(.caption.weight(.semibold))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, KODESpace.listRow)
                                .kozListRowFrame()
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if allFriends.isEmpty && pending.isEmpty && outgoing.isEmpty {
                        KODEEmptyState(
                            icon: "person.2",
                            title: "Henüz arkadaş yok",
                            detail: "KODE ADI veya QR ile arkadaş ekleyin.",
                            actionTitle: "Arkadaş ekle",
                            action: { showManual = true }
                        )
                        .padding(.top, 12)
                    } else {
                        if !online.isEmpty {
                            KozLabel(text: "Çevrimiçi — \(online.count)").padding(.horizontal, 20)
                            VStack(spacing: 8) {
                                ForEach(online) { contact in
                                    personRow(contact)
                                        .kozListRowFrame()
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                        if !offline.isEmpty {
                            KozLabel(text: "Çevrimdışı — \(offline.count)").padding(.horizontal, 20)
                            VStack(spacing: 8) {
                                ForEach(offline) { contact in
                                    personRow(contact)
                                        .kozListRowFrame()
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                }
                .kozContentInsets(horizontal: 0)
            }
            .modifier(ChatsHubHeaderInset(enabled: inHub, accessory: EmptyView()))
            .background(KozBackdrop())
            .kodeTabRoot()
            .sheet(item: $selected) { contact in
                ContactDetailSheet(contact: contact, editNickname: {}, standalone: true)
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
        let offline = contact.displayedPresence == .offline
        return HStack(spacing: 12) {
            Button { selected = contact } label: {
                HStack(spacing: 12) {
                    ContactAvatarView(contact: contact, size: 44, isAnimated: true, showsOnlineDot: true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(contact.shownName)
                            .font(KozFont.body(15, weight: .semibold))
                            .foregroundStyle(model.palette.text)
                            .lineLimit(1)
                        Text(statusLine(contact))
                            .font(KozFont.body(12.5, relativeTo: .caption))
                            .foregroundStyle(contact.displayedPresence.semanticColor)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
            }
            .buttonStyle(KODEPressButtonStyle())
            KozIconButton(icon: "bubble.left", label: "Mesaj", side: 36) {
                model.unhideChat(for: contact.id)
                model.pendingOpenChatID = contact.id
                model.selectedTab = 0
            }
            KozIconButton(icon: "phone", label: "Ara", side: 36, tint: offline || contact.blocked ? Koz.dim : Koz.apricot) {
                model.startCall(with: contact)
            }
            .disabled(offline || contact.blocked)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 64)
        .opacity(offline ? 0.88 : 1)
    }

    private func statusLine(_ contact: Contact) -> String {
        if contact.displayedPresence == .offline {
            return "Çevrimdışı"
        }
        if !contact.presenceNote.isEmpty { return contact.presenceNote }
        return contact.displayedPresence.pillLabel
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
            .background(KozBackdrop())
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
                if let sparkChar = live.effectiveSparkCharacter {
                        let peerAnimated = live.avatarAnimated && !model.pausesAmbientMotion
                        let peerFrame = SparkFrameStyle.resolved(live.avatarFrame, for: sparkChar)
                        VStack(spacing: 0) {
                            if let cover = live.effectiveProfileCover {
                                SparkProfileCoverView(
                                    style: cover,
                                    height: 132,
                                    animated: peerAnimated,
                                    fadeToColor: model.palette.background
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            ProfileCardAvatarButton(personID: live.id, name: live.shownName, heroSize: 108) {
                            SparkHeroProfileAvatar(
                                character: sparkChar,
                                frameStyle: peerFrame,
                                size: 108,
                                animated: peerAnimated,
                                ozelPose: live.avatarPose ?? 0
                            )
                            }
                            .padding(.top, live.effectiveProfileCover != nil ? -64 : 0)
                        }
                    } else {
                        ProfileCardAvatarButton(personID: live.id, name: live.shownName, plainSize: 72) {
                            KAvatar(name: live.shownName, personID: live.id, size: 72)
                        }
                    }
                Text(live.shownName).font(KODEType.title)
                if !live.username.isEmpty, !live.hideUsername {
                    Text("@\(live.username)").foregroundStyle(model.palette.secondary)
                }
                PresenceLabel(status: live.displayedPresence, size: 13)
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
            .background(KozBackdrop())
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
