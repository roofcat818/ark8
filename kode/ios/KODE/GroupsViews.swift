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
    @State private var searchTick = 0
    @Environment(\.dismiss) private var dismiss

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
                hidesChrome: true,
                searchTick: searchTick,
                onSend: { text, reply, gif in
                    model.sendGroupText(text, group: group, replyTo: reply, gif: gif)
                }
            )
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    groupHeader(group)
                    ChatHizliGecisStrip(currentID: "g:\(group.id)") {
                        if model.pendingOpenGroupID == group.id { model.pendingOpenGroupID = nil }
                        dismiss()
                    }
                }
            }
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
                        .buttonStyle(KODEPillButtonStyle(role: .primary))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(model.palette.surface)
                }
            }
            .task {
                while !Task.isCancelled {
                    await model.refreshGroupVoice(group)
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                }
            }
            .toolbar(.hidden, for: .tabBar)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showMembers) { GroupInfoSheet(groupID: groupID) }
            .sheet(isPresented: $showFriendInvite) { GroupFriendInviteSheet(groupID: groupID) }
            .sheet(isPresented: $showInfo) { GroupInfoSheet(groupID: groupID) }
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
            VStack(spacing: 0) {
                HStack {
                    Button {
                        model.pendingOpenGroupID = nil
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .foregroundStyle(model.palette.text)
                            .frame(width: 32, height: 44)
                    }
                    .accessibilityLabel("Sohbetler")
                    Spacer()
                }
                .padding(.horizontal, 12)
                KODEEmptyState(icon: "person.3", title: "Grup bulunamadı", detail: "Bu grup artık bu cihazda yok.")
            }
            .background(model.palette.background)
            .navigationBarBackButtonHidden(true)
        }
    }

    private func groupHeader(_ group: KodeGroup) -> some View {
        HStack(spacing: 10) {
            Button {
                if model.pendingOpenGroupID == group.id { model.pendingOpenGroupID = nil }
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .foregroundStyle(model.palette.text)
                    .frame(width: 28, height: 44)
            }
            .accessibilityLabel("Sohbetler")
            Button { showInfo = true } label: {
                HStack(spacing: 10) {
                    GroupAvatarView(name: group.name, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(group.name)
                            .font(.headline)
                            .foregroundStyle(model.palette.text)
                            .lineLimit(1)
                        Text("\(group.members.count)/\(KodeLimits.groupMembersMax) üye")
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Grup bilgisi")
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                capsuleIcon("phone.fill", "Sesli Ara") { model.startGroupCall(group) }
                capsuleIcon("video.fill", "Görüntülü Ara") { model.startGroupCall(group) }
                capsuleIcon("magnifyingglass", "Ara") { searchTick += 1 }
                capsuleIcon("slider.horizontal.3", "Grup ayarları") { showInfo = true }
                capsuleIcon("person.badge.plus", "Arkadaş davet et") { showFriendInvite = true }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Color(hex: "181C26"))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color(hex: "242938"), lineWidth: 1))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .contentShape(Rectangle())
        .zIndex(2)
    }

    private func capsuleIcon(_ systemName: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(model.palette.text)
                .frame(width: 32, height: 32)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(label)
    }
}

struct GroupAvatarView: View {
    @EnvironmentObject var model: AppModel
    let name: String
    var size: CGFloat = 40

    var body: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.headline.weight(.bold))
            .foregroundStyle(model.palette.onAccent)
            .frame(width: size, height: size)
            .background(model.palette.accent)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
            .shadow(color: model.palette.accent.opacity(0.55), radius: 8, y: 0)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                    .stroke(model.palette.accent.opacity(0.8), lineWidth: 1)
            )
    }
}

struct GroupInfoSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let groupID: String
    @State private var showFriendInvite = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let group = model.groups.first(where: { $0.id == groupID }) {
                    VStack(spacing: 16) {
                        GroupAvatarView(name: group.name, size: 84)
                        Text(group.name).font(KODEType.title).foregroundStyle(model.palette.text)
                        Text("\(group.members.count)/\(KodeLimits.groupMembersMax) üye")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                        GroupMembersSheet(groupID: groupID, embedded: true)
                        Button("Grup ayarları") { showSettings = true }
                            .buttonStyle(KODESecondaryButtonStyle())
                            .padding(.horizontal, 16)
                    }
                    .padding(.vertical, 16)
                }
            }
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle("Grup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .sheet(isPresented: $showFriendInvite) { GroupFriendInviteSheet(groupID: groupID) }
            .sheet(isPresented: $showSettings) {
                if let group = model.groups.first(where: { $0.id == groupID }) {
                    ThreadSettingsSheet(threadID: "g:\(group.id)", members: group.members, retention: group.retention, shareHistory: group.shareHistory)
                }
            }
        }
    }
}

struct GroupMembersSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let groupID: String
    var embedded = false
    @State private var showFriendInvite = false

    var body: some View {
        if embedded {
            sheetBody
        } else {
            NavigationStack { sheetBody }
        }
    }

    private var sheetBody: some View {
        Group {
            ScrollView {
                if let group = model.groups.first(where: { $0.id == groupID }) {
                    VStack(alignment: .leading, spacing: 16) {
                        KODEGroupedCard(title: "Üyeler") {
                            ForEach(group.members) { member in
                                HStack(spacing: 12) {
                                    KAvatar(name: member.displayName, personID: member.id, size: 36)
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
                                .padding(.vertical, KODESpace.listRow)
                                .frame(minHeight: KODESpace.listMinRow)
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
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .topBarTrailing) { KCloseButton() }
                }
            }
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
