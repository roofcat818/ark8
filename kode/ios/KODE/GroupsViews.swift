import SwiftUI
import KODECore

struct GroupChatScreen: View {
    @EnvironmentObject var model: AppModel
    let groupID: String
    @State private var showMembers = false
    @State private var showSettings = false
    @State private var showInfo = false
    @State private var showMedia = false
    @State private var confirmClear = false
    @State private var confirmLeave = false
    @State private var confirmKick = false
    @State private var showFriendInvite = false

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
            .safeAreaInset(edge: .top, spacing: 0) {
                let voice = model.voiceCount(for: "g:\(group.id)")
                if voice > 0 {
                    HStack(spacing: 10) {
                        Image(systemName: "speaker.wave.2.fill")
                            .foregroundStyle(model.palette.accent)
                        Text(voice > 0 ? "Seste · \(voice) kişi" : "Sesli sohbet")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Button(voice > 0 && model.activeCall?.contactID == "g:\(group.id)" ? "Açık" : "Katıl") {
                            if model.activeCall?.contactID != "g:\(group.id)" {
                                model.startGroupCall(group)
                            } else {
                                model.callMinimized = false
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(model.palette.onAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(model.palette.accent)
                        .clipShape(Capsule())
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(model.palette.surface)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                CallHistoryStrip(threadID: "g:\(group.id)")
            }
            .task {
                while !Task.isCancelled {
                    await model.refreshGroupVoice(group)
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                }
            }
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Button { showInfo = true } label: {
                        VStack(spacing: 2) {
                            Text(group.name).font(.headline).foregroundStyle(model.palette.text)
                            HStack(spacing: 6) {
                                MemberAvatarStack(members: group.members)
                                Text("\(group.members.count)/\(KodeLimits.groupMembersMax) üye")
                                    .font(.caption2)
                                    .foregroundStyle(model.palette.secondary)
                            }
                        }
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    .accessibilityLabel("Grup bilgisi")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.startGroupCall(group) } label: { Image(systemName: "phone.fill") }
                        .accessibilityLabel("Ara")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Grup bilgisi") { showInfo = true }
                        Button("Üyeler") { showMembers = true }
                        Button("Arkadaş davet et") { showFriendInvite = true }
                        if !group.inviteCode.isEmpty {
                            ShareLink(item: model.groupShareLink(group)) { Text("Davet linki") }
                        }
                        Button(model.isChatMuted("g:\(group.id)") ? "Sesi aç" : "Sessize al") {
                            if model.isChatMuted("g:\(group.id)") { model.muteChat("g:\(group.id)", option: "off") }
                            else { model.muteChat("g:\(group.id)", option: "forever") }
                        }
                        Button("Medya") { showMedia = true }
                        Button("Ara") { model.startGroupCall(group) }
                        Button("Sohbeti temizle", role: .destructive) { confirmClear = true }
                        Button("Gruptan ayrıl", role: .destructive) { confirmLeave = true }
                        if group.role(of: model.kodeID) == .admin {
                            Button("Düzenle") { showSettings = true }
                            Button("Üye çıkar") { confirmKick = true }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Grup seçenekleri")
                }
            }
            .sheet(isPresented: $showMembers) { GroupMembersSheet(groupID: groupID) }
            .sheet(isPresented: $showFriendInvite) { GroupFriendInviteSheet(groupID: groupID) }
            .sheet(isPresented: $showInfo) { GroupMembersSheet(groupID: groupID) }
            .sheet(isPresented: $showMedia) { ChatMediaGallery(threadID: "g:\(group.id)") }
            .sheet(isPresented: $showSettings) {
                ThreadSettingsSheet(threadID: "g:\(group.id)", members: group.members, retention: group.retention, shareHistory: group.shareHistory)
            }
            .confirmationDialog("Sohbeti temizle", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Sohbeti temizle", role: .destructive) { model.clearThread("g:\(group.id)") }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Gruptan ayrıl", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Gruptan ayrıl", role: .destructive) { model.leaveGroup(group) }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Üye çıkar", isPresented: $confirmKick, titleVisibility: .visible) {
                ForEach(group.members.filter { $0.id != model.kodeID }) { member in
                    Button(member.displayName, role: .destructive) { model.kickMember(member.id, from: group) }
                }
                Button("Vazgeç", role: .cancel) {}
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
    @State private var showFriendInvite = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let group = model.groups.first(where: { $0.id == groupID }) {
                    VStack(alignment: .leading, spacing: 16) {
                        KODEGroupedCard(title: "Üyeler") {
                            ForEach(group.members) { member in
                                HStack(spacing: 12) {
                                    KAvatar(name: member.displayName, size: 36)
                                    Text(member.displayName)
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                    Spacer()
                                    KODERolePill(text: member.role.turkishLabel)
                                    if group.role(of: model.kodeID) == .admin, member.id != model.kodeID {
                                        Button("Çıkar") { model.kickMember(member.id, from: group) }
                                            .font(KODEType.caption.weight(.semibold))
                                            .foregroundStyle(model.palette.danger)
                                            .fixedSize()
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                KODEHairline()
                            }
                        }
                        KODEGroupedCard(title: "Bağlantı") {
                            if group.role(of: model.kodeID) == .admin {
                                Button { showFriendInvite = true } label: {
                                    linkRow("Arkadaş davet et", "person.badge.plus")
                                }
                                .buttonStyle(KODEPressButtonStyle())
                                KODEHairline()
                            }
                            if group.inviteCode.isEmpty, group.role(of: model.kodeID) == .admin {
                                Button { model.rotateGroupInvite(group) } label: {
                                    linkRow("Davet bağlantısı oluştur", "link")
                                }
                                .buttonStyle(KODEPressButtonStyle())
                            } else if !group.inviteCode.isEmpty {
                                ShareLink(item: model.groupShareLink(group)) {
                                    linkRow("Grup bağlantısını paylaş", "square.and.arrow.up")
                                }
                                if group.role(of: model.kodeID) == .admin {
                                    KODEHairline()
                                    Button { model.rotateGroupInvite(group) } label: {
                                        linkRow("Bağlantıyı yenile", "arrow.clockwise")
                                    }
                                    .buttonStyle(KODEPressButtonStyle())
                                }
                            }
                        }
                        VStack(spacing: 10) {
                            Button("Gruptan ayrıl") { model.leaveGroup(group) }
                                .buttonStyle(KODEDestructiveButtonStyle())
                            if group.role(of: model.kodeID) == .admin {
                                Button("Grubu sil") { model.destroyGroup(group) }
                                    .buttonStyle(KODEDestructiveButtonStyle())
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.vertical, 12)
                }
            }
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle("Üyeler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .sheet(isPresented: $showFriendInvite) { GroupFriendInviteSheet(groupID: groupID) }
        }
    }

    private func linkRow(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(model.palette.accent).frame(width: 22)
            Text(title).foregroundStyle(model.palette.text)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

struct GroupFriendInviteSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let groupID: String
    @State private var selected: Set<String> = []

    private var group: KodeGroup? { model.groups.first(where: { $0.id == groupID }) }

    private var candidates: [Contact] {
        let members = Set(group?.members.map(\.id) ?? [])
        return model.contacts.filter { $0.friendship == "friends" && !$0.blocked && !members.contains($0.id) }
    }

    private var remaining: Int {
        max(0, KodeLimits.groupMembersMax - (group?.members.count ?? 0))
    }

    var body: some View {
        FriendInvitePicker(
            title: "Arkadaş davet et",
            remaining: remaining,
            candidates: candidates,
            selected: $selected,
            onSend: {
                guard let group else { return }
                for contact in candidates where selected.contains(contact.id) {
                    model.inviteToGroup(contact, group: group)
                }
                dismiss()
            }
        )
    }
}
