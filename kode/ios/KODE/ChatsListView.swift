import SwiftUI
import KODECore

struct ChatsListView: View {
    @EnvironmentObject var model: AppModel
    @State private var pending: Contact?
    @State private var confirmClear = false
    @State private var confirmDelete = false
    @State private var nicknameDraft = ""
    @State private var editingNickname = false
    @State private var showContacts = false
    @State private var showAddFriend = false
    @State private var selectedContact: Contact?
    @State private var selectedGroupID: String?
    @State private var chatQuery = ""
    @State private var unreadOnly = false
    @State private var groupsOnly = false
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
    var body: some View {
        NavigationStack {
            chatList
        }
    }

    @ViewBuilder
    private func chatFilterRow(compact: Bool) -> some View {
        HStack(spacing: compact ? 5 : 8) {
            if compact {
                compactChatFilter("Tümü", selected: !unreadOnly && !groupsOnly) { unreadOnly = false; groupsOnly = false }
                compactChatFilter("Okunmamış", selected: unreadOnly) { unreadOnly = true; groupsOnly = false }
                compactChatFilter("Gruplar", selected: groupsOnly) { unreadOnly = false; groupsOnly = true }
            } else {
                KODEChip(title: "Tümü", selected: !unreadOnly && !groupsOnly) { unreadOnly = false; groupsOnly = false }
                KODEChip(title: "Okunmamış", selected: unreadOnly) { unreadOnly = true; groupsOnly = false }
                KODEChip(title: "Gruplar", selected: groupsOnly) { unreadOnly = false; groupsOnly = true }
            }
            Spacer(minLength: 4)
            NavigationLink {
                ArchivedChatsList()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "archivebox")
                        .font(.caption.weight(.semibold))
                    Text("Arşiv")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    if !model.archivedContacts.isEmpty {
                        Text(model.archivedContacts.count > 99 ? "99+" : "\(model.archivedContacts.count)")
                            .font(.caption2.weight(.bold))
                            .lineLimit(1)
                            .monospacedDigit()
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(model.palette.accent.opacity(0.22))
                            .foregroundStyle(model.palette.accent)
                            .clipShape(Capsule())
                    }
                }
                .foregroundStyle(model.palette.secondary)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, compact ? 7 : 10)
                .padding(.vertical, 7)
                .background(model.palette.elevated)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(model.palette.hairline, lineWidth: 1))
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Arşivlenmiş mesajlar")
        }
    }

    private func compactChatFilter(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(selected ? model.palette.onAccent : model.palette.text)
                .padding(.horizontal, 7)
                .padding(.vertical, 7)
                .background(selected ? model.palette.accent : model.palette.elevated)
                .clipShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var chatList: some View {
            VStack(alignment: .leading, spacing: KODESpace.listSection) {
                KTextField(placeholder: "Sohbetlerde ara", text: $chatQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 16)
                    .padding(.top, KODESpace.sm)
                ViewThatFits(in: .horizontal) {
                    chatFilterRow(compact: false)
                    chatFilterRow(compact: true)
                }
                .padding(.horizontal, 16)
                List {
                    if !model.archivedContacts.isEmpty {
                        NavigationLink {
                            ArchivedChatsList()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "archivebox")
                                    .foregroundStyle(model.palette.accent)
                                    .frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Arşivlenenler")
                                        .foregroundStyle(model.palette.text)
                                    Text("\(model.archivedContacts.count) sohbet")
                                        .font(.caption)
                                        .foregroundStyle(model.palette.secondary)
                                }
                                Spacer()
                                if model.archivedUnreadTotal > 0 {
                                    Text("\(model.archivedUnreadTotal)")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(model.palette.accent)
                                }
                            }
                        }
                        .listRowBackground(model.palette.surface)
                        .listRowInsets(EdgeInsets(top: KODESpace.sm, leading: 14, bottom: KODESpace.sm, trailing: 14))
                    }
                    if inboxItems.isEmpty {
                        KODEEmptyState(
                            icon: groupsOnly ? "person.3" : (unreadOnly ? "checkmark.bubble" : "bubble.left.and.bubble.right"),
                            title: groupsOnly ? "Henüz grup yok" : (unreadOnly ? "Okunmamış mesaj yok" : "Henüz sohbet yok"),
                            detail: groupsOnly
                                ? "Yeni bir şifreli grup kurduğunda burada görünür."
                                : (unreadOnly ? "Tüm mesajlarını okudun." : "Şifreli sohbetlerin burada listelenir.")
                        )
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(inboxItems) { item in
                            switch item {
                            case .contact(let contact):
                                chatRow(contact)
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button("Arşivle") { model.setArchived(contact, true) }
                                            .tint(model.palette.accent)
                                    }
                            case .group(let group):
                                groupRow(group)
                            }
                        }
                        .listRowBackground(model.palette.surface)
                        .listRowInsets(EdgeInsets(top: KODESpace.sm, leading: 4, bottom: KODESpace.sm, trailing: 8))
                        .listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
                .environment(\.defaultMinListRowHeight, KODESpace.listMinRow)
                .navigationLinkIndicatorVisibility(.hidden)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 0, for: .scrollContent)
                .contentMargins(.bottom, 88, for: .scrollContent)
            }
            .background(model.palette.background)
            .kodeTabRoot()
            .task {
                while !Task.isCancelled {
                    for group in model.groups { await model.refreshGroupVoice(group) }
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Menu {
                    Button("Yeni sohbet") { showContacts = true }
                    Button("Yeni grup") { showCreateGroup = true }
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
                .padding(.bottom, 96)
                .accessibilityLabel("Yeni")
            }
            .sheet(isPresented: $showAddFriend) {
                AddFriendSheet()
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
                Text(unread > 99 ? "99+" : "\(unread)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, KODESpace.listRow)
        .frame(maxWidth: .infinity, minHeight: KODESpace.listMinRow, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .leading) {
            if model.unreadCount(for: thread) > 0 {
                Rectangle().fill(model.palette.accent).frame(width: 3)
            }
        }
        return NavigationLink { GroupChatScreen(groupID: group.id) } label: { label }
            .buttonStyle(.plain)
    }

    private func groupPreview(_ group: KodeGroup) -> String {
        let thread = "g:\(group.id)"
        if let draft = model.chatDrafts[thread], !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Taslak: \(draft)"
        }
        if let last = model.messages(for: thread).last {
            let label = ChatPreview.label(for: last)
            if label == "Bağlantı" {
                let text = last.text.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? "\(group.members.count) üye" : text
            }
            return label.isEmpty ? "\(group.members.count) üye" : label
        }
        return "\(group.members.count) üye"
    }

    private func chatRow(_ contact: Contact) -> some View {
        NavigationLink {
            ChatScreen(contact: contact)
        } label: {
            chatRowLabel(contact)
        }
        .buttonStyle(.plain)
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
                    let subtitle = model.typingPreview(for: contact.id) ?? preview(for: contact)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(model.typingPreview(for: contact.id) == nil ? model.palette.secondary : model.palette.accent)
                            .lineLimit(1)
                    }
                    NowPlayingLine(track: contact.aboutHidden ? nil : contact.nowPlaying)
                }
                Spacer()
                if model.pinnedChatIDs.contains(contact.id) {
                    Image(systemName: "pin.fill").font(.caption2).foregroundStyle(model.palette.secondary)
                }
                let unread = model.unreadCount(for: contact.id)
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(model.palette.accent)
                }
                if contact.blocked {
                    Text("Engelli").font(.caption2).foregroundStyle(model.palette.danger)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, KODESpace.listRow)
            .frame(maxWidth: .infinity, minHeight: KODESpace.listMinRow, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .leading) {
                if model.unreadCount(for: contact.id) > 0 {
                    Rectangle().fill(model.palette.accent).frame(width: 3)
                }
            }
    }

    private func preview(for contact: Contact) -> String {
        if let draft = model.chatDrafts[contact.id], !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Taslak: \(draft)"
        }
        if let last = model.messages(for: contact.id).last {
            return ChatPreview.label(for: last)
        }
        return ""
    }

}

struct ArchivedChatsList: View {
    @EnvironmentObject var model: AppModel
    @State private var pendingDelete: Contact?
    @State private var confirmDelete = false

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
                // "Çıkar" NavigationLink etiketinin içindeyken dokunuş satıra gidip sohbeti açıyordu.
                // Bu yüzden düğme bağlantının dışında, ayrı bir düğme olarak duruyor.
                HStack(spacing: 10) {
                    NavigationLink {
                        ChatScreen(contact: contact)
                    } label: {
                        HStack {
                            ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: false)
                            Text(contact.shownName)
                            Spacer(minLength: 8)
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
                        .frame(maxWidth: .infinity, minHeight: KODESpace.listMinRow, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { archivedChatMenu(contact) }

                    Button {
                        unarchive(contact)
                    } label: {
                        Text("Çıkar")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(model.palette.accent)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(model.palette.accent.opacity(0.14))
                            .clipShape(Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("\(contact.shownName) sohbetini arşivden çıkar")
                }
                .padding(.vertical, KODESpace.sm)
                .frame(minHeight: KODESpace.listMinRow)
                .listRowBackground(model.palette.surface)
                .contextMenu { archivedChatMenu(contact) }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    unarchiveSwipeButton(contact)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    unarchiveSwipeButton(contact)
                }
            }
        }
        .environment(\.defaultMinListRowHeight, KODESpace.listMinRow)
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle("Arşiv")
        .kodeScrollChrome()
        .confirmationDialog("Sohbeti sil", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Sohbeti sil", role: .destructive) {
                if let pendingDelete { model.deleteChat(pendingDelete) }
                pendingDelete = nil
            }
        }
    }

    /// Normal sohbet satırındaki basılı tutma menüsüyle aynı seçenekler; arşivde "Arşivden çıkar" en üstte.
    @ViewBuilder
    private func archivedChatMenu(_ contact: Contact) -> some View {
        Button {
            unarchive(contact)
        } label: {
            Label("Arşivden çıkar", systemImage: "tray.and.arrow.up")
        }
        Button(model.pinnedChatIDs.contains(contact.id) ? "Sabiti kaldır" : "Sabitle") { model.togglePin(contact.id) }
        Menu("Sessize al") {
            Button("1 saat") { model.muteChat(contact.id, option: "1h") }
            Button("8 saat") { model.muteChat(contact.id, option: "8h") }
            Button("Her zaman") { model.muteChat(contact.id, option: "forever") }
            if model.isChatMuted(contact.id) {
                Button("Sesi aç") { model.muteChat(contact.id, option: "off") }
            }
        }
        Button(model.unreadCount(for: contact.id) > 0 ? "Okundu" : "Okunmadı") {
            if model.unreadCount(for: contact.id) > 0 { model.markChatRead(contact.id) }
            else { model.markChatUnread(contact.id) }
        }
        Button("Sil", role: .destructive) { pendingDelete = contact; confirmDelete = true }
    }

    private func unarchiveSwipeButton(_ contact: Contact) -> some View {
        Button {
            unarchive(contact)
        } label: {
            Label("Arşivden çıkar", systemImage: "tray.and.arrow.up")
        }
        .tint(model.palette.accent)
    }

    private func unarchive(_ contact: Contact) {
        withAnimation {
            model.setArchived(contact, false)
        }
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
