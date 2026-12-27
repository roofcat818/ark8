import SwiftUI

struct ChatsListView: View {
    @EnvironmentObject var model: AppModel
    @State private var pending: Contact?
    @State private var confirmClear = false
    @State private var confirmDelete = false
    @State private var nicknameDraft = ""
    @State private var editingNickname = false

    var body: some View {
        NavigationStack {
            List {
                GroupsSection()
                Section {
                    ForEach(model.activeContacts) { contact in
                        chatRow(contact)
                    }
                }
                if !model.archivedContacts.isEmpty {
                    Section("Arşivlenenler") {
                        ForEach(model.archivedContacts) { contact in
                            chatRow(contact)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle(model.t("tab.chats"))
            .kodeHeaderChrome()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        ContactsView()
                    } label: {
                        Image(systemName: "person.badge.plus")
                    }
                    .accessibilityLabel("Kişiler")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        CallsListView()
                    } label: {
                        Image(systemName: "phone")
                    }
                    .accessibilityLabel("Aramalar")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(PresenceStatus.switcherCases, id: \.self) { status in
                            presenceButton(status)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: pillPresence.pillSymbol)
                                .font(.system(size: 8))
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
    }

    private func chatRow(_ contact: Contact) -> some View {
        NavigationLink {
            ChatScreen(contact: contact)
        } label: {
            HStack(spacing: 12) {
                ContactAvatarView(contact: contact, size: 44, isAnimated: false, showsOnlineDot: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(contact.shownName).foregroundStyle(model.palette.text)
                    Text(preview(for: contact))
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .lineLimit(1)
                    NowPlayingLine(track: contact.aboutHidden ? nil : contact.nowPlaying)
                }
                Spacer()
                if contact.blocked {
                    Text("Engelli").font(.caption2).foregroundStyle(model.palette.danger)
                }
            }
        }
        .listRowBackground(model.palette.surface)
        .swipeActions {
            Button("Sil", role: .destructive) {
                pending = contact
                confirmDelete = true
            }
            Button(contact.archived ? "Arşivden çıkar" : "Arşivle") {
                model.setArchived(contact, !contact.archived)
            }
            .tint(model.palette.accent)
        }
        .contextMenu {
            Button("Sohbeti temizle") { pending = contact; confirmClear = true }
            Button("Sohbeti sil", role: .destructive) { pending = contact; confirmDelete = true }
            Button(contact.archived ? "Arşivden çıkar" : "Arşivle") { model.setArchived(contact, !contact.archived) }
            Button("Takma ad ver") {
                pending = contact
                nicknameDraft = contact.localNickname
                editingNickname = true
            }
            Button(contact.blocked ? "Engeli kaldır" : "Engelle") { model.setBlocked(contact, !contact.blocked) }
        }
    }

    private func preview(for contact: Contact) -> String {
        if let last = model.messages(for: contact.id).last {
            if last.kind == .feedVideo { return last.text }
            return last.text
        }
        return contact.statusText
    }

    private var pillPresence: PresenceStatus {
        if !model.relayConnected { return .offline }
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

enum AutoDestructEngineLabel {
    static func short(_ date: Date) -> String {
        let remain = max(0, date.timeIntervalSinceNow)
        let h = Int(remain) / 3600
        let m = (Int(remain) % 3600) / 60
        return h > 0 ? "\(h)sa" : "\(m)dk"
    }
}
