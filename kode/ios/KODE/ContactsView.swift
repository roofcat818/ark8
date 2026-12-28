import SwiftUI
import AVFoundation
import KODECore

private enum KisilerHubCategory: String, CaseIterable {
    case all = "Tümü"
    case people = "Kişiler"
    case groups = "Gruplar"
    case archive = "Arşiv"
}

struct ContactsView: View {
    @EnvironmentObject var model: AppModel
    @State private var showManual = false
    @State private var query = ""
    @State private var selected: Contact?
    @State private var confirmRemove: Contact?
    @State private var category: KisilerHubCategory = .all
    @State private var showGroupCreate = false

    private var allFriends: [Contact] {
        model.contacts.filter { $0.friendship == "friends" && !$0.blocked && !$0.archived }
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

    private var filteredGroups: [KodeGroup] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = model.activeGroups
        guard !q.isEmpty else { return base }
        return base.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KODESpace.listSection) {
                    HStack {
                        Text("Kişiler")
                            .font(KODEType.title)
                            .foregroundStyle(model.palette.text)
                        Spacer()
                        Button {
                            model.showCallHistory = true
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                KODEIcon(kind: .phone, size: 16)
                                    .foregroundStyle(Color(hex: "F4F7FB"))
                                    .frame(width: 36, height: 36)
                                    .background(Color(hex: "101218"))
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .stroke(Color(hex: "242938"), lineWidth: 1)
                                    )
                                if model.missedCallCount > 0 {
                                    Text(model.missedCallCount > 9 ? "9+" : "\(model.missedCallCount)")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 3)
                                        .padding(.vertical, 1)
                                        .background(Color(hex: "F87171"))
                                        .clipShape(Capsule())
                                        .offset(x: 4, y: -4)
                                }
                            }
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .accessibilityLabel("Aramalar")
                        Button("Grup Kur") { showGroupCreate = true }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: "07080C"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color(hex: "2DD4BF"))
                            .clipShape(Capsule())
                    }
                    .padding(.horizontal, 16)

                    KisilerHizliSohbetStrip()

                    KTextField(placeholder: "Kişilerde ve sohbetlerde ara", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 16)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(KisilerHubCategory.allCases, id: \.self) { item in
                                Button {
                                    category = item
                                } label: {
                                    Text(item.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(category == item ? Color(hex: "07080C") : model.palette.text)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(category == item ? Color(hex: "2DD4BF") : Color(hex: "101218"))
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(category == item ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: 1))
                                }
                                .buttonStyle(KODEPressButtonStyle())
                            }
                        }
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
                        .padding(.horizontal, 16)
                        .padding(.vertical, KODESpace.listRow)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    .padding(.horizontal, 16)

                    if category == .all || category == .people {
                        requestSections
                    }

                    switch category {
                    case .all:
                        chatInboxSection
                        peopleSection
                        groupsSection
                    case .people:
                        peopleSection
                    case .groups:
                        groupsSection
                    case .archive:
                        archiveSection
                    }
                }
                .padding(.vertical, KODESpace.listSection)
                .padding(.bottom, 76)
            }
            .background(model.palette.background)
            .kodeTabRoot()
            .sheet(item: $selected) { contact in
                ContactProfileSheet(contact: contact)
            }
            .sheet(isPresented: $showManual) {
                AddFriendSheet()
            }
            .sheet(isPresented: $showGroupCreate) {
                GrupKurSheet()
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

    @ViewBuilder
    private var requestSections: some View {
        let pending = model.contacts.filter { $0.friendship == "pendingIn" }
        if !pending.isEmpty {
            KODEGroupedCard(title: "Arkadaşlık istekleri") {
                ForEach(pending) { contact in
                    HStack(spacing: 12) {
                        ContactAvatarView(contact: contact, size: 40, isAnimated: true, showsOnlineDot: true)
                        Text(contact.shownName).foregroundStyle(model.palette.text)
                        Spacer()
                        Button("Kabul et") { model.acceptFriend(contact) }
                            .buttonStyle(KODEPillButtonStyle(role: .primary))
                        Button("Reddet", role: .destructive) { model.declineFriend(contact) }
                            .buttonStyle(KODEPillButtonStyle(role: .destructive))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, KODESpace.listRow)
                    KODEHairline()
                }
            }
        }
        let outgoing = model.contacts.filter { $0.friendship == "pendingOut" }
        if !outgoing.isEmpty {
            KODEGroupedCard(title: "Gönderilen istekler") {
                ForEach(outgoing) { contact in
                    HStack(spacing: 12) {
                        ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: false)
                        Text(contact.shownName).foregroundStyle(model.palette.text)
                        Spacer()
                        Text("Bekliyor")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(model.palette.secondary)
                        Button("Yeniden gönder") { model.resendFriendRequest(contact) }
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, KODESpace.listRow)
                    KODEHairline()
                }
            }
        }
    }

    @ViewBuilder
    private var chatInboxSection: some View {
        let chats = model.activeContacts.filter { contact in
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !q.isEmpty else { return true }
            return contact.shownName.localizedCaseInsensitiveContains(q)
        }
        if !chats.isEmpty {
            KODEGroupedCard(title: "Sohbetler — \(chats.count)") {
                ForEach(chats) { contact in
                    Button {
                        model.unhideChat(for: contact.id)
                        model.pendingOpenChatID = contact.id
                        model.selectedTab = 0
                    } label: {
                        HStack(spacing: 12) {
                            ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: true)
                            Text(contact.shownName).foregroundStyle(model.palette.text)
                            Spacer()
                            let unread = model.unreadCount(for: contact.id)
                            if unread > 0 {
                                Text("\(unread)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(model.palette.accent)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, KODESpace.listRow)
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    KODEHairline()
                }
            }
        }
    }

    @ViewBuilder
    private var peopleSection: some View {
        let pending = model.contacts.filter { $0.friendship == "pendingIn" }
        let outgoing = model.contacts.filter { $0.friendship == "pendingOut" }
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
                KODEGroupedCard(title: "Çevrimiçi — \(online.count)") {
                    ForEach(online) { contact in
                        personRow(contact)
                        KODEHairline()
                    }
                }
            }
            if !offline.isEmpty {
                KODEGroupedCard(title: "Çevrimdışı — \(offline.count)") {
                    ForEach(offline) { contact in
                        personRow(contact)
                        KODEHairline()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var groupsSection: some View {
        if filteredGroups.isEmpty {
            KODEEmptyState(
                icon: "person.3",
                title: "Henüz grup yok",
                detail: "Yeni bir şifreli grup kurduğunda burada görünür.",
                actionTitle: "Grup Kur",
                action: { showGroupCreate = true }
            )
        } else {
            KODEGroupedCard(title: "Gruplar — \(filteredGroups.count)") {
                ForEach(filteredGroups) { group in
                    Button {
                        model.pendingOpenGroupID = group.id
                        model.selectedTab = 0
                    } label: {
                        HStack(spacing: 12) {
                            GroupAvatarView(name: group.name, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.name).foregroundStyle(model.palette.text)
                                Text("\(group.members.count) üye")
                                    .font(.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                            Spacer()
                            let unread = model.unreadCount(for: "g:\(group.id)")
                            if unread > 0 {
                                Text("\(unread)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(model.palette.accent)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, KODESpace.listRow)
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    KODEHairline()
                }
            }
        }
    }

    @ViewBuilder
    private var archiveSection: some View {
        if model.archivedContacts.isEmpty && model.archivedGroups.isEmpty {
            KODEEmptyState(icon: "archivebox", title: "Arşiv boş", detail: "Arşivlediğin sohbetler ve gruplar burada durur.")
        } else {
            KODEGroupedCard(title: "Arşiv") {
                ForEach(model.archivedContacts) { contact in
                    Button { selected = contact } label: {
                        HStack(spacing: 12) {
                            ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: false)
                            Text(contact.shownName).foregroundStyle(model.palette.text)
                            Spacer()
                            Button("Çıkar") { model.setArchived(contact, false) }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(model.palette.accent)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, KODESpace.listRow)
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    KODEHairline()
                }
                ForEach(model.archivedGroups) { group in
                    HStack(spacing: 12) {
                        GroupAvatarView(name: group.name, size: 40)
                        Text(group.name).foregroundStyle(model.palette.text)
                        Spacer()
                        Button("Çıkar") { model.setGroupArchived(group, false) }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(model.palette.accent)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, KODESpace.listRow)
                    KODEHairline()
                }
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
                            .foregroundStyle(model.palette.text)
                        Text(statusLine(contact))
                            .font(.caption)
                            .foregroundStyle(offline ? model.palette.secondary : model.palette.accent)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
            }
            .buttonStyle(KODEPressButtonStyle())
            Button("Ara") { model.startCall(with: contact) }
                .font(.caption.weight(.semibold))
                .foregroundStyle(offline || contact.blocked ? model.palette.secondary : model.palette.accent)
                .disabled(offline || contact.blocked)
            Button("Sohbet") {
                model.unhideChat(for: contact.id)
                model.pendingOpenChatID = contact.id
                model.selectedTab = 0
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(model.palette.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, KODESpace.listRow)
        .frame(minHeight: KODESpace.listMinRow)
        .opacity(offline ? 0.72 : 1)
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
    @State private var showGroupCreate = false

    private var live: Contact {
        model.contacts.first(where: { $0.id == contact.id }) ?? contact
    }

    private var sharedGroups: [KodeGroup] {
        model.groups.filter { group in
            group.members.contains(where: { $0.id == live.id })
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let sparkChar = live.effectiveSparkCharacter {
                        let peerAnimated = live.avatarAnimated && model.sparkAvatarMotionEnabled
                        let peerFrame = SparkFrameStyle.resolved(live.avatarFrame, for: sparkChar)
                        SparkHeroProfileAvatar(
                            character: sparkChar,
                            frameStyle: peerFrame,
                            size: 84,
                            animated: peerAnimated
                        )
                    } else {
                        KAvatar(name: live.shownName, personID: live.id, size: 72, online: live.displayedPresence != .offline)
                    }
                    Text(live.shownName).font(KODEType.title)
                    if !live.username.isEmpty, !live.hideUsername {
                        Text("@\(live.username)").foregroundStyle(model.palette.secondary)
                    }
                    Text(live.displayedPresence.pillLabel).foregroundStyle(model.palette.secondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        hubTile("Sohbet Aç", icon: .sohbetler) {
                            model.unhideChat(for: live.id)
                            model.pendingOpenChatID = live.id
                            model.selectedTab = 0
                            dismiss()
                        }
                        hubTile("Sesli Ara", icon: .phone, disabled: live.displayedPresence == .offline || live.blocked) {
                            dismiss()
                            model.startCall(with: live)
                        }
                        hubTile("Görüntülü Ara", icon: .camera, disabled: live.displayedPresence == .offline || live.blocked) {
                            dismiss()
                            model.startCall(with: live)
                            model.toggleCallCamera()
                        }
                        hubTile("Sparkla", icon: .bolt, disabled: live.blocked) {
                            dismiss()
                            model.sendNudge(to: live)
                        }
                        hubTile("Ses İzi", icon: .voiceWave, disabled: live.blocked) {
                            model.unhideChat(for: live.id)
                            model.pendingOpenChatID = live.id
                            model.selectedTab = 0
                            dismiss()
                        }
                        hubTile("Grup Oluştur", icon: .kisiler) {
                            showGroupCreate = true
                        }
                        hubTile(live.archived ? "Arşivden Çıkar" : "Arşive Al", icon: .invite) {
                            model.setArchived(live, !live.archived)
                            dismiss()
                        }
                    }

                    if !sharedGroups.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Ortak gruplar")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(model.palette.secondary)
                            ForEach(sharedGroups) { group in
                                Button {
                                    model.pendingOpenGroupID = group.id
                                    model.selectedTab = 0
                                    dismiss()
                                } label: {
                                    HStack {
                                        GroupAvatarView(name: group.name, size: 32)
                                        Text(group.name).foregroundStyle(model.palette.text)
                                        Spacer()
                                    }
                                    .padding(10)
                                    .background(model.palette.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(KODEPressButtonStyle())
                            }
                        }
                    }

                    Button(model.isChatMuted(live.id) ? "Sesi aç" : "Sessize al") {
                        model.muteChat(live.id, option: model.isChatMuted(live.id) ? "off" : "forever")
                    }
                    Button(live.blocked ? "Engeli kaldır" : "Engelle", role: .destructive) {
                        model.setBlocked(live, !live.blocked)
                    }
                    .foregroundStyle(model.palette.danger)
                    Button("Arkadaşlıktan çıkar", role: .destructive) { confirmRemove = true }
                        .foregroundStyle(model.palette.danger)
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .background(Color(hex: "07080C"))
            .foregroundStyle(model.palette.text)
            .navigationTitle("Özel Kişi Sekmesi")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .confirmationDialog("Arkadaşlıktan çıkar", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Arkadaşlıktan çıkar", role: .destructive) {
                    model.removeContact(live)
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .sheet(isPresented: $showGroupCreate) {
                GrupKurSheet(preselected: live)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func hubTile(_ title: String, icon: KODEIconKind, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                KODEIcon(kind: icon, size: 20, stroke: 1.8)
                    .foregroundStyle(disabled ? model.palette.secondary : model.palette.accent)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .background(Color(hex: "181C26"))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color(hex: "242938"), lineWidth: 1)
            )
        }
        .buttonStyle(KODEPressButtonStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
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
                        .padding(.horizontal, 16)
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
