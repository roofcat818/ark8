import SwiftUI
import KODECore

enum ChatZamanIzi {
    static let rail = Color(hex: "242938")
    static let ownNode = Color(hex: "2DD4BF")
    static let incomingNode = Color(hex: "A1A7B5")
    static let sparkNode = Color(hex: "C084FC")
    static let incomingCard = Color(hex: "101218")
    static let ownCard = Color(hex: "112A2B")
    static let ownBorder = Color(hex: "1E5654")

    static func ttlLabel(expiresAt: Date, now: Date = Date()) -> String {
        let remain = expiresAt.timeIntervalSince(now)
        if remain <= 0 { return "0s" }
        let hours = Int(remain / 3600)
        if hours >= 1 { return "\(hours)s" }
        let minutes = max(1, Int(remain / 60))
        return "\(minutes)dk"
    }

    static func nodeColor(for message: ChatMessage) -> Color {
        if ChatRenderRules.isLegacyNudge(kind: message.kind.rawValue, text: message.text) || message.kind == .nudge {
            return sparkNode
        }
        return message.outgoing ? ownNode : incomingNode
    }

    static func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

struct ChatZamanIziRow<Content: View>: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    let senderName: String
    var senderPersonID: String? = nil
    var onLongPress: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                Circle()
                    .fill(ChatZamanIzi.nodeColor(for: message))
                    .frame(width: 9, height: 9)
                    .padding(.top, 14)
                Rectangle()
                    .fill(ChatZamanIzi.rail)
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
            }
            .frame(width: 12)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    if !message.outgoing, let personID = senderPersonID {
                        Button {
                            model.personCardContact = model.contacts.first(where: { $0.id == personID })
                        } label: {
                            KAvatar(name: senderName, personID: personID, size: 22, animated: false)
                        }
                        .buttonStyle(.plain)
                    }
                    Text(senderName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(message.outgoing ? ChatZamanIzi.ownNode : Color(hex: "A1A7B5"))
                        .lineLimit(1)
                    Text(ChatZamanIzi.clock(message.createdAt))
                        .font(.caption2)
                        .foregroundStyle(Color(hex: "A1A7B5"))
                    Spacer(minLength: 4)
                    Text(ChatZamanIzi.ttlLabel(expiresAt: message.expiresAt))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color(hex: "A1A7B5"))
                }
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(message.outgoing ? ChatZamanIzi.ownCard : ChatZamanIzi.incomingCard)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(message.outgoing ? ChatZamanIzi.ownBorder : ChatZamanIzi.rail, lineWidth: 1)
            )
        }
        if let reaction = message.reaction, !reaction.isEmpty {
            Text(reaction)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color(hex: "181C26"))
                .clipShape(Capsule())
                .padding(.leading, 22)
        }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                guard let onLongPress else { return }
                KODEHaptics.soft()
                onLongPress()
            }
        )
    }
}

struct ChatHizliGecisStrip: View {
    @EnvironmentObject var model: AppModel
    var currentID: String
    var onLeaveCurrent: () -> Void

    var body: some View {
        let contacts = model.activeContacts.filter { $0.id != currentID }
        let groups = model.activeGroups.filter { "g:\($0.id)" != currentID }
        if contacts.isEmpty && groups.isEmpty {
            EmptyView()
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(contacts) { contact in
                        shortcut(
                            title: contact.shownName,
                            unread: model.unreadCount(for: contact.id),
                            online: contact.displayedPresence != .offline
                        ) {
                            jump(to: contact.id)
                        }
                    }
                    ForEach(groups) { group in
                        shortcut(
                            title: group.name,
                            unread: model.unreadCount(for: "g:\(group.id)"),
                            online: false
                        ) {
                            jump(to: "g:\(group.id)")
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 8)
            .background(Color(hex: "07080C"))
        }
    }

    private func shortcut(title: String, unread: Int, online: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(online ? ChatZamanIzi.ownNode : Color(hex: "242938"))
                    .frame(width: 7, height: 7)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color(hex: "07080C"))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(ChatZamanIzi.ownNode)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color(hex: "181C26"))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color(hex: "242938"), lineWidth: 1))
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func jump(to id: String) {
        onLeaveCurrent()
        DispatchQueue.main.async {
            model.selectedTab = 0
            if id.hasPrefix("g:") {
                model.pendingOpenChatID = nil
                model.pendingOpenGroupID = String(id.dropFirst(2))
            } else {
                model.pendingOpenGroupID = nil
                model.unhideChat(for: id)
                model.pendingOpenChatID = id
            }
        }
    }
}

struct KisilerHizliSohbetStrip: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let contacts = model.activeContacts
        let groups = model.activeGroups
        VStack(alignment: .leading, spacing: 8) {
            Text("Hızlı Sohbet Kısayolları")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(hex: "A1A7B5"))
                .padding(.horizontal, 16)
            if contacts.isEmpty && groups.isEmpty {
                Text("Aktif sohbet yok")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "A1A7B5"))
                    .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(contacts) { contact in
                            Button {
                                model.unhideChat(for: contact.id)
                                model.pendingOpenGroupID = nil
                                model.pendingOpenChatID = contact.id
                                model.selectedTab = 0
                            } label: {
                                shortcutCard(
                                    title: contact.shownName,
                                    unread: model.unreadCount(for: contact.id),
                                    online: contact.displayedPresence != .offline,
                                    personID: contact.id
                                )
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                        ForEach(groups) { group in
                            Button {
                                model.pendingOpenChatID = nil
                                model.pendingOpenGroupID = group.id
                                model.selectedTab = 0
                            } label: {
                                shortcutCard(
                                    title: group.name,
                                    unread: model.unreadCount(for: "g:\(group.id)"),
                                    online: false
                                )
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private func shortcutCard(title: String, unread: Int, online: Bool, personID: String? = nil) -> some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                if let personID {
                    KAvatar(name: title, personID: personID, size: 44, animated: true)
                        .clipShape(Circle())
                } else {
                    GroupAvatarView(name: title, size: 44)
                }
                if online {
                    Circle()
                        .fill(ChatZamanIzi.ownNode)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Color(hex: "07080C"), lineWidth: 1.5))
                        .offset(x: 2, y: -2)
                }
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(.system(size: 9, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color(hex: "07080C"))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .offset(x: 6, y: 30)
                }
            }
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .frame(width: 64)
        }
    }
}

struct GrupKurSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var preselected: Contact? = nil
    @State private var name = ""
    @State private var selected: Set<String> = []

    private var friends: [Contact] {
        model.contacts.filter { $0.friendship == "friends" && !$0.blocked && !$0.archived }
            .sorted { $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                KTextField(placeholder: "Grup adı", text: $name)
                Text("Üyeler")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.secondary)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(friends) { contact in
                            Button {
                                if selected.contains(contact.id) { selected.remove(contact.id) }
                                else { selected.insert(contact.id) }
                            } label: {
                                HStack(spacing: 12) {
                                    ContactAvatarView(contact: contact, size: 36, isAnimated: false, showsOnlineDot: true)
                                    Text(contact.shownName)
                                        .foregroundStyle(model.palette.text)
                                    Spacer()
                                    Image(systemName: selected.contains(contact.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected.contains(contact.id) ? model.palette.accent : model.palette.secondary)
                                }
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(KODEPressButtonStyle())
                            KODEHairline()
                        }
                    }
                }
                Button("Grup Kur") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    model.createGroup(name: trimmed)
                    if let id = model.pendingOpenGroupID, let group = model.groups.first(where: { $0.id == id }) {
                        for contact in friends where selected.contains(contact.id) {
                            model.inviteToGroup(contact, group: group)
                        }
                    }
                    model.selectedTab = 0
                    dismiss()
                }
                .buttonStyle(KODEPrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(16)
            .background(model.palette.background)
            .navigationTitle("Grup Kur")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .onAppear {
                if let preselected { selected.insert(preselected.id) }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
