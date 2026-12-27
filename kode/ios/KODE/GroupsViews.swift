import SwiftUI
import KODECore

struct GroupsSection: View {
    @EnvironmentObject var model: AppModel
    var onSelect: ((KodeGroup) -> Void)? = nil
    @State private var showCreate = false
    @State private var nameDraft = ""

    private func groupLabel(_ group: KodeGroup) -> some View {
        HStack {
            Image(systemName: "person.3.fill")
                .foregroundStyle(model.palette.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).foregroundStyle(model.palette.text)
                Text(model.typingPreview(for: "g:\(group.id)") ?? "\(group.members.count)/\(KodeLimits.groupMembersMax) üye")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
        }
    }

    var body: some View {
        Section("Gruplar") {
            if model.groups.isEmpty {
                Text("Henüz grup yok. En fazla 8 kişilik şifreli grup kurabilirsiniz.")
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            ForEach(model.groups) { group in
                if let onSelect {
                    Button { onSelect(group) } label: { groupLabel(group) }
                        .buttonStyle(.plain)
                        .listRowBackground(model.palette.surface)
                } else {
                    NavigationLink {
                        GroupChatScreen(groupID: group.id)
                    } label: {
                        groupLabel(group)
                    }
                    .listRowBackground(model.palette.surface)
                }
            }
            Button("Grup oluştur") { showCreate = true }
        }
        .alert("Yeni grup", isPresented: $showCreate) {
            TextField("Grup adı", text: $nameDraft)
            Button("Oluştur") {
                model.createGroup(name: nameDraft)
                nameDraft = ""
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }
}

struct GroupChatScreen: View {
    @EnvironmentObject var model: AppModel
    let groupID: String
    @State private var showMembers = false
    @State private var showSettings = false

    var group: KodeGroup? { model.groups.first(where: { $0.id == groupID }) }

    var body: some View {
        if let group {
            ThreadChatScreen(
                threadID: "g:\(group.id)",
                title: group.name,
                subtitle: "\(group.members.count)/\(KodeLimits.groupMembersMax) üye",
                members: group.members,
                mailbox: group.mailbox,
                key: group.key,
                onSend: { text, reply, gif in
                    model.sendGroupText(text, group: group, replyTo: reply, gif: gif)
                }
            )
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 2) {
                        Text(group.name).font(.headline)
                        HStack(spacing: 6) {
                            MemberAvatarStack(members: group.members)
                            Text("\(group.members.count)/\(KodeLimits.groupMembersMax) üye")
                                .font(.caption2)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showMembers = true } label: { Image(systemName: "person.2") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.startGroupCall(group) } label: { Image(systemName: "phone.fill") }
                }
                if group.role(of: model.kodeID) == .admin {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    }
                }
            }
            .sheet(isPresented: $showMembers) { GroupMembersSheet(groupID: groupID) }
            .sheet(isPresented: $showSettings) {
                ThreadSettingsSheet(threadID: "g:\(group.id)", members: group.members, retention: group.retention, shareHistory: group.shareHistory)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Temizle") { model.clearThread("g:\(group.id)") }
                }
            }
        } else {
            KODEEmptyState(icon: "person.3", title: "Grup bulunamadı", detail: "Bu grup artık bu cihazda yok.")
        }
    }
}

struct GroupMembersSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let groupID: String

    var body: some View {
        NavigationStack {
            List {
                if let group = model.groups.first(where: { $0.id == groupID }) {
                    ForEach(group.members) { member in
                        HStack {
                            Circle()
                                .fill(MemberChrome.color(for: member.id))
                                .frame(width: 28, height: 28)
                                .overlay(alignment: .bottomTrailing) {
                                    PresenceDot(status: model.contacts.first(where: { $0.id == member.id })?.displayedPresence ?? .offline, size: 10)
                                }
                            Text(member.displayName)
                            Spacer()
                            Text(member.role.turkishLabel)
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                            if group.role(of: model.kodeID) == .admin, member.id != model.kodeID {
                                Button("Çıkar") { model.kickMember(member.id, from: group) }
                                    .font(.caption)
                            }
                        }
                    }
                    Button("Gruptan ayrıl", role: .destructive) { model.leaveGroup(group) }
                    if group.role(of: model.kodeID) == .admin {
                        Button("Grubu sil", role: .destructive) { model.destroyGroup(group) }
                    }
                    if group.role(of: model.kodeID) == .admin {
                        ForEach(model.contacts.filter { contact in !group.members.contains(where: { $0.id == contact.id }) }) { contact in
                            Button("Davet et: \(contact.shownName)") {
                                model.inviteToGroup(contact, group: group)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Üyeler")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
        }
    }
}
