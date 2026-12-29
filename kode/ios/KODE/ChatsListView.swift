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
    var inHub = false
    @State private var localChatQuery = ""
    private var chatQuery: String { inHub ? model.chatsHubQuery : localChatQuery }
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

    private var filteredGroups: [KodeGroup] {
        let q = chatQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = unreadOnly ? model.activeGroups.filter { model.unreadCount(for: "g:\($0.id)") > 0 } : model.activeGroups
        guard !q.isEmpty else { return base }
        return base.filter { group in
            let thread = "g:\(group.id)"
            return group.name.localizedCaseInsensitiveContains(q)
                || model.messages(for: thread).contains { $0.text.localizedCaseInsensitiveContains(q) }
        }
    }
    private var showsSparkHelperChat: Bool {
        guard model.usesSparkAvatar(), !groupsOnly, !unreadOnly else { return false }
        let q = chatQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty || "Spark".localizedCaseInsensitiveContains(q)
    }

    private var sparkHelperRow: some View {
        HStack(spacing: 12) {
            KODEMascotAvatar(style: .spark, size: 44, accent: model.palette.accent, animated: false)
            VStack(alignment: .leading, spacing: 4) {
                Text("Spark")
                    .foregroundStyle(model.palette.text)
                Text("Görevler, seviye ve Spark")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "pin.fill")
                .font(.caption2)
                .foregroundStyle(model.palette.secondary)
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
                    if model.totalArchivedChatsCount > 0 {
                        Text(model.totalArchivedChatsCount > 99 ? "99+" : "\(model.totalArchivedChatsCount)")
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
                .foregroundStyle(selected ? Koz.emberSoft : Koz.muted)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(
                    selected
                        ? AnyShapeStyle(Koz.ember.opacity(0.16))
                        : AnyShapeStyle(model.palette.elevated)
                )
                .clipShape(Capsule())
                .overlay(Capsule().stroke(selected ? Color(hex: "FFB36B").opacity(0.45) : model.palette.hairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var chatList: some View {
            VStack(alignment: .leading, spacing: 10) {
                if !inHub {
                    KozSearchField(placeholder: "Sohbetlerde ara", text: $localChatQuery)
                        .padding(.horizontal, 16)
                        .padding(.top, KODESpace.sm)
                }
                ViewThatFits(in: .horizontal) {
                    chatFilterRow(compact: false)
                    chatFilterRow(compact: true)
                }
                .padding(.horizontal, 16)
                List {
                    if showsSparkHelperChat {
                        NavigationLink {
                            SparkHelperChatView()
                        } label: {
                            sparkHelperRow
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: KODESpace.sm, leading: 14, bottom: KODESpace.sm, trailing: 14))
                    }
                    if model.totalArchivedChatsCount > 0 {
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
                                    Text("\(model.totalArchivedChatsCount) sohbet")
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
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: KODESpace.sm, leading: 14, bottom: KODESpace.sm, trailing: 14))
                    }
                    let shownContacts = groupsOnly ? [] : filteredContacts
                    let shownGroups = filteredGroups
                    if shownContacts.isEmpty && shownGroups.isEmpty {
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
                        if !shownContacts.isEmpty {
                            Section {
                                ForEach(shownContacts) { contact in
                                    chatRow(contact)
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button("Arşivle") { model.setArchived(contact, true) }
                                                .tint(model.palette.accent)
                                        }
                                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                            Button(model.unreadCount(for: contact.id) > 0 ? "Okundu" : "Okunmadı") {
                                                if model.unreadCount(for: contact.id) > 0 { model.markChatRead(contact.id) }
                                                else { model.markChatUnread(contact.id) }
                                            }
                                            .tint(Color(hex: "38BDF8"))
                                            Button(model.pinnedChatIDs.contains(contact.id) ? "Sabiti kaldır" : "Sabitle") {
                                                model.togglePin(contact.id)
                                            }
                                            .tint(Color(hex: "F5B544"))
                                        }
                                }
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: KODESpace.sm, leading: 4, bottom: KODESpace.sm, trailing: 8))
                                .listRowSeparator(.hidden)
                            } header: {
                                if !shownGroups.isEmpty {
                                    sectionCategoryHeader(icon: "bubble.left.and.bubble.right.fill", title: "SOHBETLER", count: shownContacts.count)
                                }
                            }
                        }

                        if !shownGroups.isEmpty {
                            Section {
                                ForEach(shownGroups) { group in
                                    let thread = "g:\(group.id)"
                                    groupRow(group)
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button("Arşivle") { model.setGroupArchived(group, true) }
                                                .tint(model.palette.accent)
                                        }
                                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                            Button(model.unreadCount(for: thread) > 0 ? "Okundu" : "Okunmadı") {
                                                if model.unreadCount(for: thread) > 0 { model.markChatRead(thread) }
                                                else { model.markChatUnread(thread) }
                                            }
                                            .tint(Color(hex: "38BDF8"))
                                            Button(model.pinnedChatIDs.contains(thread) ? "Sabiti kaldır" : "Sabitle") {
                                                model.togglePin(thread)
                                            }
                                            .tint(Color(hex: "F5B544"))
                                        }
                                }
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: KODESpace.sm, leading: 4, bottom: KODESpace.sm, trailing: 8))
                                .listRowSeparator(.hidden)
                            } header: {
                                sectionCategoryHeader(icon: "person.3.fill", title: "GRUPLAR", count: shownGroups.count)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .environment(\.defaultMinListRowHeight, KODESpace.listMinRow)
                .navigationLinkIndicatorVisibility(.hidden)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 0, for: .scrollContent)
                .contentMargins(.bottom, 84, for: .scrollContent)
            }
            .modifier(ChatsHubHeaderInset(enabled: inHub))
            .background(KozBackdrop())
            .kodeTabRoot()
            .task {
                while !Task.isCancelled {
                    for group in model.groups { await model.refreshGroupVoice(group) }
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Menu {
                    Button("Yeni sohbet") {
                        if inHub { model.chatsHubSection = .people } else { showContacts = true }
                    }
                    Button("Yeni grup") { showCreateGroup = true }
                } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color(hex: "1E1420"))
                        .frame(width: 56, height: 56)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "FFB36B"), model.palette.accent],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color(hex: "FFB36B").opacity(0.45), lineWidth: 1))
                        .shadow(color: model.palette.accent.opacity(0.32), radius: 12, y: 4)
                }
                .padding(.trailing, 18)
                .padding(.bottom, 18)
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
            .onChange(of: model.pendingOpenChatID) { _, newID in
                if newID != nil {
                    showContacts = false
                }
            }
            .navigationDestination(isPresented: Binding(
                get: {
                    guard let id = model.pendingOpenChatID else { return false }
                    return model.contacts.contains(where: { $0.id == id })
                },
                set: { if !$0 { model.pendingOpenChatID = nil; model.activeChatID = nil } }
            )) {
                if let id = model.pendingOpenChatID, let contact = model.contacts.first(where: { $0.id == id }) {
                    ChatScreen(contact: contact, onLeave: {
                        model.pendingOpenChatID = nil
                        model.activeChatID = nil
                    })
                    .id(contact.id)
                }
            }
            .navigationDestination(isPresented: Binding(
                get: {
                    guard let id = model.pendingOpenGroupID else { return false }
                    return model.groups.contains(where: { $0.id == id })
                },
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
                Text(group.name).font(KozFont.body(15, weight: .semibold)).foregroundStyle(model.palette.text)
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
            if model.pinnedChatIDs.contains(thread) {
                Image(systemName: "pin.fill")
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
            if model.isChatMuted(thread) {
                Image(systemName: "bell.slash.fill")
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
            let unread = model.unreadCount(for: thread)
            if unread > 0 {
                KozCount(count: unread)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .contentShape(Rectangle())
        return NavigationLink { GroupChatScreen(groupID: group.id) } label: { label }
            .buttonStyle(.plain)
            .contextMenu {
                Button(model.pinnedChatIDs.contains(thread) ? "Sabiti kaldır" : "Sabitle") {
                    model.togglePin(thread)
                }
                Menu("Sessize al") {
                    Button("1 saat") { model.muteChat(thread, option: "1h") }
                    Button("8 saat") { model.muteChat(thread, option: "8h") }
                    Button("Her zaman") { model.muteChat(thread, option: "forever") }
                    if model.isChatMuted(thread) {
                        Button("Sesi aç") { model.muteChat(thread, option: "off") }
                    }
                }
                Button(group.archived ? "Arşivden çıkar" : "Arşive taşı") {
                    model.setGroupArchived(group, !group.archived)
                }
                Button(model.unreadCount(for: thread) > 0 ? "Okundu" : "Okunmadı") {
                    if model.unreadCount(for: thread) > 0 { model.markChatRead(thread) }
                    else { model.markChatUnread(thread) }
                }
                Button("Gruptan ayrıl", role: .destructive) {
                    model.leaveGroup(group)
                }
            }
    }

    private func sectionCategoryHeader(icon: String, title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(model.palette.accent)
            Text(title)
                .font(KODEType.micro.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(model.palette.secondary)
            Text("\(count)")
                .font(.system(size: 10, weight: .bold).monospacedDigit())
                .foregroundStyle(model.palette.accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(model.palette.accent.opacity(0.16))
                .clipShape(Capsule())
            Spacer()
        }
        .padding(.vertical, 4)
        .textCase(nil)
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
                .padding(.leading, 60)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .leading) {
            KozAvatarLink(personID: contact.id, name: contact.shownName) {
                ContactAvatarView(contact: contact, size: 48, isAnimated: false, showsOnlineDot: true)
            }
            .padding(.leading, 12)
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
        let unread = model.unreadCount(for: contact.id)
        let typing = model.typingPreview(for: contact.id)
        let subtitle = typing ?? preview(for: contact)
        let last = model.messages(for: contact.id).last
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(contact.shownName)
                        .font(KozFont.body(15, weight: .semibold))
                        .foregroundStyle(model.palette.text)
                        .lineLimit(1)
                    if model.pinnedChatIDs.contains(contact.id) {
                        Image(systemName: "pin.fill").font(.caption2).foregroundStyle(model.palette.secondary)
                    }
                    if contact.blocked {
                        Text("Engelli").font(.caption2).foregroundStyle(model.palette.danger)
                    }
                }
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(KozFont.body(13, relativeTo: .footnote))
                        .foregroundStyle(typing == nil ? model.palette.secondary : model.palette.accent)
                        .lineLimit(1)
                }
                NowPlayingLine(track: contact.aboutHidden ? nil : contact.nowPlaying)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 6) {
                if let last {
                    Text(last.createdAt, style: .time)
                        .font(KozFont.mono(10.5))
                        .foregroundStyle(Koz.dim)
                }
                if unread > 0 {
                    KozCount(count: unread)
                }
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .contentShape(Rectangle())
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
            if model.archivedContacts.isEmpty && model.archivedGroups.isEmpty {
                KODEEmptyState(
                    icon: "archivebox",
                    title: "Arşiv boş",
                    detail: "Arşivlediğin sohbetler ve gruplar burada durur."
                )
                .listRowBackground(Color.clear)
            }
            ForEach(model.archivedGroups) { group in
                let thread = "g:\(group.id)"
                HStack(spacing: 10) {
                    NavigationLink {
                        GroupChatScreen(groupID: group.id)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.3.fill")
                                .foregroundStyle(model.palette.accent)
                                .frame(width: 40, height: 40)
                                .background(model.palette.elevated)
                                .clipShape(Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.name).foregroundStyle(model.palette.text)
                                Text("\(group.members.count) üye")
                                    .font(.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                            Spacer(minLength: 8)
                            let unread = model.unreadCount(for: thread)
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

                    Button {
                        model.setGroupArchived(group, false)
                    } label: {
                        Text("Çıkar")
                            .lineLimit(1)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .accentTint))
                    .accessibilityLabel("\(group.name) grubunu arşivden çıkar")
                }
                .padding(.vertical, KODESpace.sm)
                .frame(minHeight: KODESpace.listMinRow)
                .listRowBackground(model.palette.surface)
                .contextMenu {
                    Button {
                        model.setGroupArchived(group, false)
                    } label: {
                        Label("Arşivden çıkar", systemImage: "tray.and.arrow.up")
                    }
                    Button(model.pinnedChatIDs.contains(thread) ? "Sabiti kaldır" : "Sabitle") { model.togglePin(thread) }
                    Button(model.unreadCount(for: thread) > 0 ? "Okundu" : "Okunmadı") {
                        if model.unreadCount(for: thread) > 0 { model.markChatRead(thread) }
                        else { model.markChatUnread(thread) }
                    }
                    Button("Gruptan ayrıl", role: .destructive) { model.leaveGroup(group) }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button("Arşivden çıkar") { model.setGroupArchived(group, false) }.tint(model.palette.accent)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button("Arşivden çıkar") { model.setGroupArchived(group, false) }.tint(model.palette.accent)
                }
            }
            ForEach(model.archivedContacts) { contact in
                // "Çıkar" NavigationLink etiketinin içindeyken dokunuş satıra gidip sohbeti açıyordu.
                // Bu yüzden düğme bağlantının dışında, ayrı bir düğme olarak duruyor.
                HStack(spacing: 10) {
                    KozAvatarLink(personID: contact.id, name: contact.shownName) {
                        ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: false)
                    }
                    NavigationLink {
                        ChatScreen(contact: contact)
                    } label: {
                        HStack {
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
                            .lineLimit(1)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .accentTint))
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

struct SparkHelperChatView: View {
    @EnvironmentObject var model: AppModel
    @State private var draft = ""
    @State private var log: [(cmd: String, reply: String)] = []
    @State private var pendingAdminCommand: String?
    @State private var showAlanPick = false
    @State private var confirmMemberID: String?
    @State private var confirmAlanID: String?
    @State private var confirmText = ""
    @State private var sparkStep: SparkAdminStep = .commands
    @State private var pendingMemberName = ""

    private enum SparkAdminStep: Equatable {
        case commands
        case roomAlans
        case adminAlans
        case adminMembers(String)
        case inviteAlans
        case inviteFriends(String)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch sparkStep {
                    case .commands:
                        commandList
                    case .roomAlans:
                        alanPickList(title: "Oda açılacak Alan") { alan in
                            createRoom(in: alan)
                        }
                    case .adminAlans:
                        alanPickList(title: "Yönetici yapılacak Alan") { alan in
                            sparkStep = .adminMembers(alan.id)
                        }
                    case .adminMembers(let alanID):
                        memberPickList(alanID: alanID)
                    case .inviteAlans:
                        alanPickList(title: "Davet gönderilecek Alan") { alan in
                            sparkStep = .inviteFriends(alan.id)
                        }
                    case .inviteFriends(let alanID):
                        friendPickList(alanID: alanID)
                    }
                    if sparkStep == .commands {
                        ForEach(Array(log.enumerated()), id: \.offset) { _, entry in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.cmd)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(model.palette.accent)
                                Text(entry.reply)
                                    .font(.subheadline)
                                    .foregroundStyle(model.palette.text)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(model.palette.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                .padding(16)
            }
            HStack(spacing: 8) {
                TextField("/gorevler", text: $draft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Sor") { ask(draft) }
                    .font(.subheadline.weight(.semibold))
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(12)
            .background(model.palette.surface)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Spark")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Hangi Alan için?", isPresented: $showAlanPick, titleVisibility: .visible) {
            ForEach(model.adminAlanlar()) { alan in
                Button(alan.name) {
                    if let pendingAdminCommand {
                        applyAdminCommand(pendingAdminCommand, alanID: alan.id)
                    }
                }
            }
            Button("Vazgeç", role: .cancel) { pendingAdminCommand = nil }
        }
        .alert("Yönetici yap", isPresented: Binding(
            get: { confirmMemberID != nil },
            set: { if !$0 { confirmMemberID = nil; confirmAlanID = nil } }
        )) {
            Button("Vazgeç", role: .cancel) {
                log.append(("Spark", "Yönetici işlemi iptal edildi."))
                confirmMemberID = nil
                confirmAlanID = nil
            }
            Button("Onayla") {
                guard let memberID = confirmMemberID, let alanID = confirmAlanID else { return }
                model.setAlanMemberRole(memberID, alanID: alanID, role: .admin)
                let name = model.alanlar.first(where: { $0.id == alanID })?.members.first(where: { $0.id == memberID })
                if name?.role == .admin {
                    model.toast = "\(name?.displayName ?? pendingMemberName) yönetici yapıldı"
                    log.append(("Spark", "\(name?.displayName ?? "Üye") yönetici yapıldı."))
                } else {
                    log.append(("Spark", "Yönetici yapılamadı."))
                }
                confirmMemberID = nil
                confirmAlanID = nil
                sparkStep = .commands
            }
        } message: {
            Text(confirmText)
        }
    }

    private var commandList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(SparkHelper.commands, id: \.cmd) { item in
                if item.cmd == "/alan-davet" {
                    if !model.adminAlanlar().isEmpty {
                        commandRow(item.cmd, item.label) { sparkStep = .inviteAlans }
                    }
                } else {
                    commandRow(item.cmd, item.label) { ask(item.cmd) }
                }
            }
            if !model.adminAlanlar().isEmpty {
                commandRow("/oda-ac", "Oda Aç") { sparkStep = .roomAlans }
                commandRow("/yonetici-yap", "Yönetici Yap") { sparkStep = .adminAlans }
            }
        }
    }

    private func commandRow(_ cmd: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(cmd)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(model.palette.accent)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                Spacer()
            }
            .padding(10)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func alanPickList(title: String, onPick: @escaping (KodeAlan) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            backButton { sparkStep = .commands }
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(model.palette.secondary)
            ForEach(model.adminAlanlar()) { alan in
                commandRow(alan.name, "\(alan.members.count) üye") { onPick(alan) }
            }
        }
    }

    private func memberPickList(alanID: String) -> some View {
        let alan = model.alanlar.first(where: { $0.id == alanID })
        let members = (alan?.members ?? []).filter { $0.id != model.kodeID && $0.role != .admin }
        return VStack(alignment: .leading, spacing: 10) {
            backButton { sparkStep = .adminAlans }
            Text(alan?.name ?? "Üyeler")
                .font(.caption.weight(.bold))
                .foregroundStyle(model.palette.secondary)
            if members.isEmpty {
                Text("Yönetici yapılabilecek üye yok.")
                    .font(.subheadline)
                    .foregroundStyle(model.palette.secondary)
            }
            ForEach(members) { member in
                commandRow(member.displayName, "Üye") {
                    confirmMemberID = member.id
                    confirmAlanID = alanID
                    pendingMemberName = member.displayName
                    confirmText = "\(member.displayName) yönetici yapılsın mı?"
                }
            }
        }
    }

    private func friendPickList(alanID: String) -> some View {
        let alan = model.alanlar.first(where: { $0.id == alanID })
        let memberIDs = Set((alan?.members ?? []).map(\.id))
        let friends = model.contacts.filter { $0.friendship == "friends" && !$0.blocked && !memberIDs.contains($0.id) }
        return VStack(alignment: .leading, spacing: 10) {
            backButton { sparkStep = .inviteAlans }
            Text(alan?.name ?? "Arkadaşlar")
                .font(.caption.weight(.bold))
                .foregroundStyle(model.palette.secondary)
            if friends.isEmpty {
                Text("Davet edilecek arkadaş yok.")
                    .font(.subheadline)
                    .foregroundStyle(model.palette.secondary)
            }
            ForEach(friends) { friend in
                commandRow(friend.shownName, "Arkadaş") {
                    guard let alan else { return }
                    model.inviteToAlan(friend, alan: alan)
                    sparkStep = .commands
                }
            }
        }
    }

    private func backButton(action: @escaping () -> Void) -> some View {
        Button("Geri", action: action)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(model.palette.accent)
    }

    private func createRoom(in alan: KodeAlan) {
        let names = Set(alan.rooms.map(\.name))
        var number = 1
        while names.contains("Oda \(number)") { number += 1 }
        let roomName = "Oda \(number)"
        let before = alan.rooms.count
        model.addAlanRoom(alanID: alan.id, name: roomName)
        let after = model.alanlar.first(where: { $0.id == alan.id })?.rooms.count ?? before
        if after > before {
            model.toast = "\(roomName) açıldı"
        }
        sparkStep = .commands
    }

    private func ask(_ raw: String) {
        let cmd = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        if SparkHelper.canonicalCommand(cmd) == "/alan-davet" {
            if !model.adminAlanlar().isEmpty { sparkStep = .inviteAlans }
            draft = ""
            return
        }
        if model.sparkAdminCommandReply(cmd) != nil {
            applyAdminCommand(cmd, alanID: nil)
            draft = ""
            return
        }
        let reply = SparkHelper.reply(
            command: cmd,
            voice: SparkHelperVoice.from(character: model.activeSparkCharacter),
            context: model.sparkHelperContext()
        )
        log.append((cmd, reply))
        draft = ""
    }

    private func applyAdminCommand(_ cmd: String, alanID: String?) {
        guard let result = model.sparkAdminCommandReply(cmd, alanID: alanID) else { return }
        if result.pickAlan {
            pendingAdminCommand = cmd
            showAlanPick = true
            log.append((cmd, result.reply))
            return
        }
        if let memberID = result.confirmMemberID, let confirmAlan = result.confirmAlanID {
            confirmMemberID = memberID
            confirmAlanID = confirmAlan
            confirmText = result.reply
            log.append((cmd, result.reply))
            return
        }
        log.append((cmd, result.reply))
        pendingAdminCommand = nil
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
