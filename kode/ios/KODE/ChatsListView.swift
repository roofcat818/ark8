import SwiftUI

struct ChatsListView: View {
    @EnvironmentObject var model: AppModel
    @State private var pending: Contact?
    @State private var confirmClear = false
    @State private var confirmDelete = false
    @State private var nicknameDraft = ""
    @State private var editingNickname = false
    @State private var showPresence = false
    @State private var showContacts = false
    @State private var selectedContact: Contact?
    @State private var selectedGroupID: String?
    @State private var chatQuery = ""
    @State private var unreadOnly = false

    private var filteredContacts: [Contact] {
        let q = chatQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = unreadOnly ? model.activeContacts.filter { model.unreadCount(for: $0.id) > 0 } : model.activeContacts
        guard !q.isEmpty else { return base }
        return base.filter { contact in
            contact.shownName.localizedCaseInsensitiveContains(q)
                || model.messages(for: contact.id).contains { $0.text.localizedCaseInsensitiveContains(q) }
        }
    }
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        if sizeClass == .regular {
            NavigationSplitView {
                chatList
            } detail: {
                if let selectedGroupID {
                    NavigationStack { GroupChatScreen(groupID: selectedGroupID) }
                } else if let selectedContact {
                    NavigationStack { ChatScreen(contact: selectedContact) }
                } else {
                    KODEEmptyState(
                        icon: "bubble.left.and.bubble.right",
                        title: "Bir sohbet seçin",
                        detail: "Soldaki listeden bir kişi veya grup açın."
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(model.palette.background)
                }
            }
        } else {
            NavigationStack {
                chatList
            }
        }
    }

    private var chatList: some View {
            List {
                Button(unreadOnly ? "Tüm sohbetler" : "Okunmamış") { unreadOnly.toggle() }
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(unreadOnly ? model.palette.onAccent : model.palette.text)
                    .listRowBackground(unreadOnly ? model.palette.accent : model.palette.elevated)
                if !model.archivedContacts.isEmpty {
                    NavigationLink {
                        ArchivedChatsList()
                    } label: {
                        HStack {
                            Image(systemName: "archivebox")
                            Text("Arşiv")
                            Spacer()
                            let unread = model.archivedUnreadTotal
                            if unread > 0 {
                                Text("\(unread)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(model.palette.accent)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .listRowBackground(model.palette.surface)
                }
                GroupsSection(onSelect: sizeClass == .regular ? { group in
                    selectedContact = nil
                    selectedGroupID = group.id
                } : nil)
                Section("Sohbetler") {
                    if model.activeContacts.isEmpty {
                        KODEEmptyState(
                            icon: "bubble.left.and.bubble.right",
                            title: "Henüz sohbet yok",
                            detail: "Bir kişiyi ekleyerek şifreli sohbet başlatın.",
                            actionTitle: "Kişi ekle",
                            action: { showContacts = true }
                        )
                        .listRowBackground(Color.clear)
                    }
                    ForEach(filteredContacts) { contact in
                        chatRow(contact)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle("Sohbetler")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $chatQuery, prompt: "Sohbetlerde ara")
            .refreshable { model.relay.ensureConnected() }
            .kodeScrollChrome()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        ContactsView()
                    } label: {
                        Image(systemName: "person.badge.plus")
                    }
                    .accessibilityLabel("Kişi ekle")
                }
                ToolbarItem(placement: .topBarLeading) {
                    AccountAvatarButton()
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showPresence = true } label: {
                        HStack(spacing: 6) {
                            PresenceDot(status: pillPresence, size: 10)
                            Text(pillPresence.pillLabel)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(pillColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(pillColor.opacity(0.16))
                        .clipShape(Capsule())
                    }
                    .accessibilityLabel(pillPresence.pillLabel)
                }
            }
            .sheet(isPresented: $showPresence) {
                PresencePickerSheet()
            }
            .navigationDestination(isPresented: $showContacts) {
                ContactsView()
            }
            .confirmationDialog("Sohbeti temizle", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Sohbeti temizle", role: .destructive) {
                    if let pending { model.clearChat(pending) }
                }
            }
            .confirmationDialog("Sohbeti sil", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sohbeti sil", role: .destructive) {
                    if let pending { model.deleteChat(pending) }
                }
            }
            .alert("Takma ad ver", isPresented: $editingNickname) {
                TextField("Takma ad", text: $nicknameDraft)
                Button("Kaydet") {
                    if let pending { model.setNickname(pending, nicknameDraft) }
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .navigationDestination(isPresented: Binding(
                get: { model.pendingOpenChatID != nil },
                set: { if !$0 { model.pendingOpenChatID = nil } }
            )) {
                if let id = model.pendingOpenChatID, let contact = model.contacts.first(where: { $0.id == id }) {
                    ChatScreen(contact: contact)
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { model.pendingOpenGroupID != nil },
                set: { if !$0 { model.pendingOpenGroupID = nil } }
            )) {
                if let id = model.pendingOpenGroupID {
                    GroupChatScreen(groupID: id)
                }
            }
    }

    private func chatRow(_ contact: Contact) -> some View {
        Group {
            if sizeClass == .regular {
                Button {
                    selectedGroupID = nil
                    selectedContact = contact
                } label: { chatRowLabel(contact) }
                    .buttonStyle(.plain)
            } else {
                NavigationLink {
                    ChatScreen(contact: contact)
                } label: {
                    chatRowLabel(contact)
                }
            }
        }
        .listRowBackground(model.palette.surface)
        .swipeActions(edge: .trailing) {
            Button("Sil", role: .destructive) {
                pending = contact
                confirmDelete = true
            }
            Button(contact.archived ? "Çıkar" : "Arşiv") {
                model.setArchived(contact, !contact.archived)
            }
            .tint(model.palette.secondary)
        }
        .swipeActions(edge: .leading) {
            Button(model.unreadCount(for: contact.id) > 0 ? "Okundu" : "Okunmadı") {
                if model.unreadCount(for: contact.id) > 0 { model.markChatRead(contact.id) }
                else { model.markChatUnread(contact.id) }
            }
            .tint(model.palette.accent)
            Button(model.isChatMuted(contact.id) ? "Sesi aç" : "Sessiz") {
                if model.isChatMuted(contact.id) { model.muteChat(contact.id, option: "off") }
                else { model.muteChat(contact.id, option: "forever") }
            }
        }
        .contextMenu {
            Button(model.pinnedChatIDs.contains(contact.id) ? "Sabiti kaldır" : "Sabitle") { model.togglePin(contact.id) }
            Menu("Sessize al") {
                Button("1 saat") { model.muteChat(contact.id, option: "1h") }
                Button("8 saat") { model.muteChat(contact.id, option: "8h") }
                Button("Her zaman") { model.muteChat(contact.id, option: "forever") }
                if model.isChatMuted(contact.id) {
                    Button("Sesi aç") { model.muteChat(contact.id, option: "off") }
                }
            }
            Button(contact.archived ? "Arşivden çıkar" : "Arşive taşı") { model.setArchived(contact, !contact.archived) }
            Button(model.unreadCount(for: contact.id) > 0 ? "Okundu" : "Okunmadı") {
                if model.unreadCount(for: contact.id) > 0 { model.markChatRead(contact.id) }
                else { model.markChatUnread(contact.id) }
            }
            Button("Sil", role: .destructive) { pending = contact; confirmDelete = true }
        }
    }

    private func chatRowLabel(_ contact: Contact) -> some View {
            HStack(spacing: 12) {
                ContactAvatarView(contact: contact, size: 44, isAnimated: false, showsOnlineDot: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(contact.shownName).foregroundStyle(model.palette.text)
                    Text(model.typingPreview(for: contact.id) ?? preview(for: contact))
                        .font(.caption)
                        .foregroundStyle(model.typingPreview(for: contact.id) == nil ? model.palette.secondary : model.palette.accent)
                        .lineLimit(1)
                    NowPlayingLine(track: contact.aboutHidden ? nil : contact.nowPlaying)
                }
                Spacer()
                if model.pinnedChatIDs.contains(contact.id) {
                    Image(systemName: "pin.fill").font(.caption2).foregroundStyle(model.palette.secondary)
                }
                let unread = model.unreadCount(for: contact.id)
                if unread > 0 {
                    Text("\(unread)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(model.palette.accent)
                        .clipShape(Capsule())
                }
                if contact.blocked {
                    Text("Engelli").font(.caption2).foregroundStyle(model.palette.danger)
                }
            }
    }

    private func preview(for contact: Contact) -> String {
        if let draft = model.chatDrafts[contact.id], !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Taslak: \(draft)"
        }
        if let last = model.messages(for: contact.id).last {
            if last.payloadJSON?.contains("\"deleted\":true") == true { return "Bu mesaj silindi" }
            if last.kind == .feedVideo { return last.text }
            return last.text
        }
        return contact.statusText
    }

    private var pillPresence: PresenceStatus {
        return model.profile.presence
    }

    private var pillColor: Color {
        pillPresence.semanticColor
    }

    private func presenceButton(_ presence: PresenceStatus) -> some View {
        Button {
            model.setPresence(presence)
        } label: {
            Label(model.language.resolvedCode == "en" ? presence.englishLabel : presence.pillLabel, systemImage: presence.pillSymbol)
        }
    }
}

struct ArchivedChatsList: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            if model.archivedContacts.isEmpty {
                KODEEmptyState(
                    icon: "archivebox",
                    title: "Arşiv boş",
                    detail: "Arşivlediğin sohbetler burada durur."
                )
                .listRowBackground(Color.clear)
            }
            ForEach(model.archivedContacts) { contact in
                NavigationLink {
                    ChatScreen(contact: contact)
                } label: {
                    HStack {
                        ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: false)
                        Text(contact.shownName)
                        Spacer()
                        let unread = model.unreadCount(for: contact.id)
                        if unread > 0 {
                            Text("\(unread)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .background(model.palette.accent)
                                .clipShape(Capsule())
                        }
                    }
                }
                .listRowBackground(model.palette.surface)
                .swipeActions {
                    Button("Arşivden çıkar") { model.setArchived(contact, false) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle("Arşiv")
        .kodeScrollChrome()
    }
}

enum AutoDestructEngineLabel {
    static func short(_ date: Date) -> String {
        let remain = max(0, date.timeIntervalSinceNow)
        let h = Int(remain) / 3600
        let m = (Int(remain) % 3600) / 60
        return h > 0 ? "\(h)sa" : "\(m)dk"
    }
}
