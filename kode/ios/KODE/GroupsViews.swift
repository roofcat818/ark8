import SwiftUI
import KODECore

struct GroupsSection: View {
    @EnvironmentObject var model: AppModel
    @State private var showCreate = false
    @State private var nameDraft = ""

    var body: some View {
        Section("Gruplar") {
            if model.groups.isEmpty {
                Text("Henüz grup yok. En fazla 8 kişilik şifreli grup kurabilirsiniz.")
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            ForEach(model.groups) { group in
                NavigationLink {
                    GroupChatScreen(groupID: group.id)
                } label: {
                    HStack {
                        Image(systemName: "person.3.fill")
                            .foregroundStyle(model.palette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.name).foregroundStyle(model.palette.text)
                            Text("\(group.members.count)/\(KodeLimits.groupMembersMax) üye")
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                }
                .listRowBackground(model.palette.surface)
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
    @State private var draft = ""
    @State private var showMembers = false

    var group: KodeGroup? { model.groups.first(where: { $0.id == groupID }) }

    var body: some View {
        VStack(spacing: 0) {
            if let group {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: KODESpace.sm) {
                        ForEach(model.messages(for: "g:\(group.id)")) { message in
                            VStack(alignment: message.outgoing ? .trailing : .leading, spacing: 4) {
                                Text(message.outgoing ? "Siz" : message.text)
                                    .font(.caption2)
                                    .foregroundStyle(model.palette.secondary)
                                    .opacity(message.outgoing ? 0 : 1)
                                Text(message.outgoing ? message.text : message.text)
                                    .padding(12)
                                    .background(message.outgoing ? model.palette.bubbleMine : model.palette.bubbleTheirs)
                                    .foregroundStyle(message.outgoing ? model.palette.onAccent : model.palette.text)
                                    .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                            }
                            .frame(maxWidth: .infinity, alignment: message.outgoing ? .trailing : .leading)
                        }
                    }
                    .padding(KODESpace.md)
                }
                HStack(spacing: KODESpace.sm) {
                    TextField("Mesaj", text: $draft)
                        .padding(10)
                        .background(model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: KODERadius.sm, style: .continuous))
                    Button("Gönder") {
                        model.sendGroupText(draft, group: group)
                        draft = ""
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(KODESpace.md)
            } else {
                KODEEmptyState(icon: "person.3", title: "Grup bulunamadı", detail: "Bu grup artık bu cihazda yok.")
            }
        }
        .background(model.palette.background)
        .navigationTitle(group?.name ?? "Grup")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showMembers = true } label: { Image(systemName: "person.2") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if let group { model.startGroupCall(group) }
                } label: { Image(systemName: "phone.fill") }
            }
        }
        .sheet(isPresented: $showMembers) {
            GroupMembersSheet(groupID: groupID)
        }
        .onAppear { model.markChatRead("g:\(groupID)") }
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
                            Text(member.displayName)
                            Spacer()
                            Text(member.role.turkishLabel)
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                    if group.role(of: model.kodeID) == .admin {
                        ForEach(model.contacts.filter { contact in !group.members.contains(where: { $0.id == contact.id }) }) { contact in
                            Button("Ekle: \(contact.shownName)") {
                                model.addMember(contact, to: group)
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
