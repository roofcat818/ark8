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
    @State private var selectedContactID: String?
    @State private var selectedGroupID: String?
    @State private var showKodiChat = false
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
        guard !groupsOnly, !unreadOnly else { return false }
        let q = chatQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty || SparkHelper.botName.localizedCaseInsensitiveContains(q)
    }

    private var sparkHelperRow: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                KodeBotAvatar(size: 48)
                Image(systemName: "sparkle")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Koz.onEmber)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Koz.emberGradient))
                    .overlay(Circle().stroke(model.palette.surface, lineWidth: 1.5))
                    .offset(x: 2, y: 2)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(SparkHelper.botName)
                        .font(KozFont.body(15, weight: .semibold))
                        .foregroundStyle(model.palette.text)
                    Text("YARDIMCI")
                        .font(KozFont.mono(8.5, weight: .semibold))
                        .foregroundStyle(Koz.apricot)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Koz.ember.opacity(0.16)))
                }
                Text("Görevler, seviye ve Spark")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.leading, 4)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(Koz.emberGradient)
                .frame(width: 3, height: 28)
                .padding(.leading, 2)
        }
    }

    var body: some View {
        NavigationStack {
            chatList
        }
        .background(KODESwipeBack())
        .background(KozBackdrop().ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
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

    private var filterStrip: some View {
        ViewThatFits(in: .horizontal) {
            chatFilterRow(compact: false)
            chatFilterRow(compact: true)
        }
        .padding(.horizontal, 16)
    }

    private var chatList: some View {
            VStack(alignment: .leading, spacing: 10) {
                if !inHub {
                    KozSearchField(placeholder: "Sohbetlerde ara", text: $localChatQuery)
                        .padding(.horizontal, 16)
                        .padding(.top, KODESpace.sm)
                    filterStrip
                }
                List {
                    if showsSparkHelperChat {
                        Button {
                            model.enterConversationChrome("bot")
                            showKodiChat = true
                        } label: {
                            sparkHelperRow
                        }
                        .buttonStyle(.plain)
                        .kozListRowFrame()
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: KODESpace.sm, leading: 4, bottom: KODESpace.sm, trailing: 8))
                        .listRowSeparator(.hidden)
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
                                    ChatListSwipeRow(
                                        onOpen: {
                                            model.enterConversationChrome("chat:\(contact.id)")
                                            selectedContactID = contact.id
                                        },
                                        onArchive: { model.setArchived(contact, true) }
                                    ) {
                                        chatRow(contact)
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
                                    ChatListSwipeRow(
                                        onOpen: {
                                            model.enterConversationChrome("thread:g:\(group.id)")
                                            selectedGroupID = group.id
                                        },
                                        onArchive: { model.setGroupArchived(group, true) }
                                    ) {
                                        groupRow(group)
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
                .contentMargins(.top, KozLayout.contentTop, for: .scrollContent)
                .contentMargins(.bottom, KozLayout.fabClearance, for: .scrollContent)
            }
            .modifier(ChatsHubHeaderInset(enabled: inHub, accessory: filterStrip))
            .background(KozBackdrop())
            .kodeTabRoot()
            .onAppear { model.leaveConversationChrome("bot") }
            .task {
                while !Task.isCancelled {
                    if model.selectedTab == 0, model.appIsActive, !RelayRegionGate.blocked {
                        for group in model.groups { await model.refreshGroupVoice(group) }
                    }
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Button {
                    KODEHaptics.tap()
                    showCreateGroup = true
                } label: {
                    KozNewGroupGlyph(size: 28)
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
                .buttonStyle(KODEPressButtonStyle())
                .padding(.trailing, 18)
                .padding(.bottom, 18)
                .accessibilityLabel("Yeni grup")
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
                if let newID {
                    showContacts = false
                    model.chatsHubSection = .messages
                    model.selectedTab = 0
                    model.enterConversationChrome("chat:\(newID)")
                }
            }
            .onChange(of: model.pendingOpenGroupID) { _, newID in
                if let newID {
                    model.enterConversationChrome("thread:g:\(newID)")
                }
            }
            .navigationDestination(isPresented: Binding(
                get: {
                    guard let id = model.pendingOpenChatID else { return false }
                    return model.contacts.contains(where: { $0.id == id })
                },
                set: { if !$0 {
                    if let id = model.pendingOpenChatID { model.leaveConversationChrome("chat:\(id)") }
                    model.pendingOpenChatID = nil
                    model.activeChatID = nil
                } }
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
                set: { if !$0 {
                    if let id = model.pendingOpenGroupID { model.leaveConversationChrome("thread:g:\(id)") }
                    model.pendingOpenGroupID = nil
                } }
            )) {
                if let id = model.pendingOpenGroupID {
                    GroupChatScreen(groupID: id)
                }
            }
            .navigationDestination(isPresented: $showKodiChat) {
                SparkHelperChatView()
            }
            .onChange(of: showKodiChat) { _, open in
                if open {
                    model.enterConversationChrome("bot")
                } else {
                    model.leaveConversationChrome("bot")
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { selectedContactID != nil && model.contacts.contains(where: { $0.id == selectedContactID }) },
                set: { if !$0 {
                    if let id = selectedContactID { model.leaveConversationChrome("chat:\(id)") }
                    selectedContactID = nil
                } }
            )) {
                if let id = selectedContactID, let contact = model.contacts.first(where: { $0.id == id }) {
                    ChatScreen(contact: contact, onLeave: { selectedContactID = nil })
                        .id(contact.id)
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { selectedGroupID != nil && model.groups.contains(where: { $0.id == selectedGroupID }) },
                set: { if !$0 {
                    if let id = selectedGroupID { model.leaveConversationChrome("thread:g:\(id)") }
                    selectedGroupID = nil
                } }
            )) {
                if let id = selectedGroupID {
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
                KODEEmojiText(model.typingPreview(for: thread) ?? groupPreview(group), size: 12, relativeTo: .caption)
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
        return label
            .onTapGesture { selectedGroupID = group.id }
            .kozListRowFrame()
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
        chatRowLabel(contact)
            .padding(.leading, 60)
            .contentShape(Rectangle())
            .onTapGesture { selectedContactID = contact.id }
        .kozListRowFrame()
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
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(contact.shownName)
                        .font(KozFont.body(15, weight: .semibold))
                        .foregroundStyle(model.palette.text)
                        .lineLimit(1)
                    if !contact.aboutHidden, contact.displayedPresence == .offline, !model.settings.hideLastSeen, contact.lastSeenAt != nil {
                        KODEStatusGlyph(kind: .lastSeen, size: 11)
                    }
                    if model.pinnedChatIDs.contains(contact.id) {
                        Image(systemName: "pin.fill").font(.caption2).foregroundStyle(model.palette.secondary)
                    }
                    if contact.blocked {
                        Text("Engelli").font(.caption2).foregroundStyle(model.palette.danger)
                    }
                }
                if !subtitle.isEmpty {
                    KODEEmojiText(subtitle, size: 13, relativeTo: .footnote)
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
    @Environment(\.dismiss) private var dismiss
    @State private var pendingDelete: Contact?
    @State private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Koz.paper)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sohbetler")
                Text("Arşiv")
                    .font(KozFont.heading(16))
                    .foregroundStyle(Koz.paper)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .kozChrome(.top)
            archiveList
        }
        .background(KozBackdrop())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .background(KODESwipeBack())
    }

    private var archiveList: some View {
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
                        ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: true)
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
        .background(KozBackdrop())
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

/// İki kişi ve küçük bir kıvılcım. Sekme çubuğundaki paylaş düğmesinden ayrı durur.
struct KozNewGroupGlyph: View {
    var size: CGFloat = 28

    var body: some View {
        Canvas { context, canvas in
            let s = min(canvas.width, canvas.height)
            let ink = Koz.onEmber
            func person(cx: CGFloat, cy: CGFloat, scale: CGFloat) {
                let head = CGRect(x: cx - s * 0.11 * scale, y: cy - s * 0.28 * scale, width: s * 0.22 * scale, height: s * 0.22 * scale)
                context.fill(Path(ellipseIn: head), with: .color(ink))
                var body = Path()
                body.addRoundedRect(
                    in: CGRect(x: cx - s * 0.18 * scale, y: cy - s * 0.02 * scale, width: s * 0.36 * scale, height: s * 0.28 * scale),
                    cornerSize: CGSize(width: s * 0.12 * scale, height: s * 0.12 * scale)
                )
                context.fill(body, with: .color(ink))
            }
            person(cx: s * 0.36, cy: s * 0.50, scale: 0.92)
            person(cx: s * 0.62, cy: s * 0.54, scale: 1.0)
            var spark = Path()
            let c = CGPoint(x: s * 0.78, y: s * 0.24)
            let outer = s * 0.13
            let inner = s * 0.045
            for i in 0..<8 {
                let angle = Double(i) * .pi / 4 - .pi / 2
                let radius = i.isMultiple(of: 2) ? outer : inner
                let point = CGPoint(x: c.x + CGFloat(cos(angle)) * radius, y: c.y + CGFloat(sin(angle)) * radius)
                if i == 0 { spark.move(to: point) } else { spark.addLine(to: point) }
            }
            spark.closeSubpath()
            context.fill(spark, with: .color(ink))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Row follows the finger. List swipeActions never appeared because each row was a Button,
/// which swallowed the drag and opened the chat on release.
struct ChatListSwipeRow<Content: View>: View {
    var onOpen: () -> Void
    var onArchive: () -> Void
    @ViewBuilder var content: () -> Content
    @State private var offset: CGFloat = 0
    @State private var horizontal = false

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if offset > 6 {
                    swipeLabel("Aç", tint: Color(hex: "38BDF8"))
                        .frame(width: max(offset, 0))
                    Spacer(minLength: 0)
                } else if offset < -6 {
                    Spacer(minLength: 0)
                    Button(action: onArchive) {
                        swipeLabel("Arşivle", tint: Color(hex: "FFB36B"))
                    }
                    .buttonStyle(.plain)
                    .frame(width: max(-offset, 0))
                }
            }
            content()
                .offset(x: offset)
        }
        .clipShape(RoundedRectangle(cornerRadius: offset == 0 ? 0 : 18, style: .continuous))
        .simultaneousGesture(
            DragGesture(minimumDistance: 16, coordinateSpace: .local)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if !horizontal {
                        guard abs(dx) > abs(dy) * 1.2, abs(dx) > 12 else { return }
                        horizontal = true
                    }
                    offset = min(96, max(-108, dx))
                }
                .onEnded { value in
                    let dx = value.translation.width
                    let flung = value.predictedEndTranslation.width
                    defer { horizontal = false }
                    if horizontal, dx > 72 || flung > 140 {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) { offset = 0 }
                        onOpen()
                    } else if horizontal, dx < -72 || flung < -140 {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) { offset = 0 }
                        onArchive()
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) { offset = 0 }
                    }
                }
        )
    }

    private func swipeLabel(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(tint)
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
