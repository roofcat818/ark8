import SwiftUI
import KODECore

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
    @State private var groupsOnly = false
    @State private var showActivity = false
    @State private var showCreateGroup = false
    @State private var groupNameDraft = ""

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
                VStack(spacing: 0) {
                    HStack {
                        KODEWordmark(markSize: 28)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    Text("Sohbetler")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 4)
                    chatList
                }
                .background(model.palette.background)
            } detail: {
                if let selectedGroupID {
                    NavigationStack {
                        GroupChatScreen(groupID: selectedGroupID)
                            .toolbar {
                                ToolbarItem(placement: .topBarLeading) {
                                    Button("Sohbetler") { self.selectedGroupID = nil }
                                }
                            }
                    }
                } else if let selectedContact {
                    NavigationStack {
                        ChatScreen(contact: selectedContact)
                            .toolbar {
                                ToolbarItem(placement: .topBarLeading) {
                                    Button("Sohbetler") { self.selectedContact = nil }
                                }
                            }
                    }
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
                HStack(spacing: 8) {
                    chatChip("Tümü", selected: !unreadOnly && !groupsOnly) { unreadOnly = false; groupsOnly = false }
                    chatChip("Okunmamış", selected: unreadOnly) { unreadOnly = true; groupsOnly = false }
                    chatChip("Gruplar", selected: groupsOnly) { groupsOnly = true; unreadOnly = false }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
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
                Section("Sohbetler") {
                    if inboxItems.isEmpty {
                        KODEEmptyState(
                            icon: "bubble.left.and.bubble.right",
                            title: "Henüz sohbet yok",
                            detail: "Bir kişiyi ekleyerek veya grup kurarak şifreli sohbet başlatın.",
                            actionTitle: "Kişi ekle",
                            action: { showContacts = true }
                        )
                        .listRowBackground(Color.clear)
                    }
                    ForEach(inboxItems) { item in
                        switch item {
                        case .contact(let contact):
                            chatRow(contact)
                        case .group(let group):
                            groupRow(group)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle("Sohbetler")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $chatQuery, prompt: "KODE ADI ile ara")
            .refreshable { model.relay.ensureConnected() }
            .task {
                while !Task.isCancelled {
                    for group in model.groups { await model.refreshGroupVoice(group) }
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                }
            }
            .kodeScrollChrome()
            .overlay(alignment: .bottomTrailing) {
                Menu {
                    Button("Yeni sohbet") { showContacts = true }
                    Button("Yeni grup") { showCreateGroup = true }
                    Button("Arkadaş ekle") { showContacts = true }
                } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(model.palette.onAccent)
                        .frame(width: 56, height: 56)
                        .background(model.palette.accent)
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
                }
                .padding(.trailing, 18)
                .padding(.bottom, 18)
                .accessibilityLabel("Yeni")
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showActivity = true } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "bell")
                            if model.unreadActivityCount > 0 {
                                Text(model.unreadActivityCount > 9 ? "9+" : "\(model.unreadActivityCount)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(model.palette.onAccent)
                                    .padding(3)
                                    .background(model.palette.accent)
                                    .clipShape(Circle())
                                    .offset(x: 8, y: -8)
                            }
                        }
                    }
                    .accessibilityLabel("Bildirimler")
                }
                ToolbarItem(placement: .topBarLeading) {
                    KODEWordmark(markSize: 26)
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
            .sheet(isPresented: $showActivity) {
                FeedActivityView()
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
            .alert("Yeni grup", isPresented: $showCreateGroup) {
                TextField("Grup adı", text: $groupNameDraft)
                Button("Oluştur") {
                    model.createGroup(name: groupNameDraft)
                    groupNameDraft = ""
                }
                Button("Vazgeç", role: .cancel) {}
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

    private func chatChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(selected ? model.palette.onAccent : model.palette.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? model.palette.accent : model.palette.elevated)
                .clipShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private enum InboxItem: Identifiable {
        case contact(Contact)
        case group(KodeGroup)
        var id: String {
            switch self {
            case .contact(let contact): return contact.id
            case .group(let group): return "g:\(group.id)"
            }
        }
    }

    private var inboxItems: [InboxItem] {
        let q = chatQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        var items: [InboxItem] = groupsOnly ? [] : filteredContacts.map { .contact($0) }
        for group in model.groups {
            let thread = "g:\(group.id)"
            if unreadOnly && model.unreadCount(for: thread) == 0 { continue }
            if !q.isEmpty && !group.name.localizedCaseInsensitiveContains(q) { continue }
            items.append(.group(group))
        }
        return items.sorted { lastDate($0) > lastDate($1) }
    }

    private func lastDate(_ item: InboxItem) -> Date {
        switch item {
        case .contact(let contact):
            return model.messages(for: contact.id).last?.createdAt ?? .distantPast
        case .group(let group):
            return model.messages(for: "g:\(group.id)").last?.createdAt ?? group.createdAt
        }
    }

    private func groupRow(_ group: KodeGroup) -> some View {
        let thread = "g:\(group.id)"
        let label = HStack(spacing: 12) {
            Image(systemName: "person.3.fill")
                .foregroundStyle(model.palette.accent)
                .frame(width: 44, height: 44)
                .background(model.palette.elevated)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(group.name).foregroundStyle(model.palette.text)
                Text(model.typingPreview(for: thread) ?? groupPreview(group))
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                    .lineLimit(1)
                let voice = model.voiceCount(for: thread)
                if voice > 0 {
                    HStack(spacing: 6) {
                        Image(systemName: "speaker.wave.2.fill")
                        Text("Seste · \(voice)")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(model.palette.accent.opacity(0.16))
                    .clipShape(Capsule())
                }
            }
            Spacer()
            let unread = model.unreadCount(for: thread)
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
        return Group {
            if sizeClass == .regular {
                Button {
                    selectedContact = nil
                    selectedGroupID = group.id
                } label: { label }
                .buttonStyle(KODEPressButtonStyle())
            } else {
                NavigationLink { GroupChatScreen(groupID: group.id) } label: { label }
            }
        }
        .listRowBackground(model.palette.surface)
    }

    private func groupPreview(_ group: KodeGroup) -> String {
        let thread = "g:\(group.id)"
        if let draft = model.chatDrafts[thread], !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Taslak: \(draft)"
        }
        if let last = model.messages(for: thread).last { return last.text }
        return "\(group.members.count)/\(KodeLimits.groupMembersMax) üye"
    }

    private func chatRow(_ contact: Contact) -> some View {
        Group {
            if sizeClass == .regular {
                Button {
                    selectedGroupID = nil
                    selectedContact = contact
                } label: { chatRowLabel(contact) }
                    .buttonStyle(KODEPressButtonStyle())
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
