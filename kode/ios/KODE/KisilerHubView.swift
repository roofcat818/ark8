import SwiftUI
import KODECore

private enum KisilerFilter: String, CaseIterable {
    case all = "Tümü"
    case unread = "Okunmamış"
    case groups = "Gruplar"
    case archive = "Arşiv"
}

private enum KisilerRow: Identifiable {
    case person(Contact)
    case group(KodeGroup)

    var id: String {
        switch self {
        case .person(let contact): return contact.id
        case .group(let group): return "g:\(group.id)"
        }
    }
}

private struct KisilerLiveItem: Identifiable {
    enum Kind {
        case masa(alan: KodeAlan, caption: String)
        case story
        case pin
    }

    var id: String
    var title: String
    var caption: String
    var personID: String?
    var contact: Contact?
    var group: KodeGroup?
    var kind: Kind
    var online: Bool
}

struct KisilerHubView: View {
    @EnvironmentObject var model: AppModel
    @State private var query = ""
    @State private var filter: KisilerFilter = .all
    @State private var showAddFriend = false
    @State private var showGroupCreate = false
    @State private var showIdentityQR = false
    @State private var pendingDelete: Contact?
    @State private var confirmDelete = false
    @State private var revealedRowID: String?
    @State private var recordingTarget: KisilerRow?
    @State private var recording = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                header
                if !liveItems.isEmpty {
                    liveStrip
                }
                filters
                listBody
            }
            .background(Color(hex: "07080C"))
            .kodeTabRoot()
            .navigationDestination(isPresented: chatDestination) {
                if let id = model.pendingOpenChatID, let contact = model.contacts.first(where: { $0.id == id }) {
                    ZamanIziDirectChatView(contact: contact, onLeave: {
                        model.pendingOpenChatID = nil
                        model.activeChatID = nil
                    })
                    .id(contact.id)
                }
            }
            .navigationDestination(isPresented: groupDestination) {
                if let id = model.pendingOpenGroupID {
                    ZamanIziGroupChatView(groupID: id)
                }
            }
            .sheet(isPresented: $showAddFriend) { AddFriendSheet() }
            .sheet(isPresented: $showGroupCreate) { GrupKurSheet() }
            .sheet(isPresented: $showIdentityQR) { KisilerIdentityQRSheet() }
            .confirmationDialog("Sohbeti sil", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sohbeti sil", role: .destructive) {
                    if let pendingDelete { model.deleteChat(pendingDelete) }
                    pendingDelete = nil
                }
                Button("Vazgeç", role: .cancel) { pendingDelete = nil }
            }
            .overlay(alignment: .bottom) {
                if recordingTarget != nil {
                    recordingBar
                }
            }
            .task { await refreshLiveSources() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Text("Kişiler")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Spacer(minLength: 8)
                Menu {
                    Button("Arkadaş ekle") { showAddFriend = true }
                    Button("Yeni Grup Kur") { showGroupCreate = true }
                } label: {
                    KODEIcon(kind: .plus, size: 16, stroke: 1.9, style: .chrome)
                        .frame(width: 36, height: 36)
                        .background(Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color(hex: "242938"), lineWidth: 1)
                        )
                }
                .accessibilityLabel("Ekle")
            }
            HStack(spacing: 8) {
                KODEIcon(kind: .search, size: 15, stroke: 1.7, style: .line)
                    .foregroundStyle(Color(hex: "6E7585"))
                TextField("Kişi, @kode veya grup ara...", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Color(hex: "F3F4F6"))
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Text("Sil")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: "A1A7B5"))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Color(hex: "101218"))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color(hex: "242938"), lineWidth: 1)
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    private var liveStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CANLI ŞERİT")
                .font(.system(size: 10, weight: .heavy))
                .tracking(0.8)
                .foregroundStyle(Color(hex: "6E7585"))
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(liveItems) { item in
                        Button {
                            openLive(item)
                        } label: {
                            VStack(spacing: 6) {
                                liveAvatar(item)
                                Text(item.title)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color(hex: "F3F4F6"))
                                    .lineLimit(1)
                                    .frame(width: 72)
                                Text(item.caption)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(Color(hex: "A1A7B5"))
                                    .lineLimit(1)
                                    .frame(width: 72)
                            }
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 10)
    }

    private var filters: some View {
        HStack(spacing: 6) {
            ForEach(KisilerFilter.allCases, id: \.self) { item in
                Button {
                    filter = item
                    revealedRowID = nil
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 12, weight: .bold))
                        .kodeFitLabel()
                        .foregroundStyle(filter == item ? Color(hex: "2DD4BF") : Color(hex: "A1A7B5"))
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(filter == item ? Color(hex: "112A2B") : Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(filter == item ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: 1)
                        )
                }
                .buttonStyle(KODEPressButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var listBody: some View {
        let rows = visibleRows
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                requestBlocks
                if rows.isEmpty {
                    emptyState
                } else {
                    ForEach(rows) { row in
                        KisilerSwipeRow(
                            revealed: revealedRowID == row.id,
                            showsLightning: showsLightning(for: row),
                            onReveal: { revealedRowID = row.id },
                            onClose: { if revealedRowID == row.id { revealedRowID = nil } },
                            onLightning: { sendLightning(row) },
                            onVoice: { startVoice(row) }
                        ) {
                            rowContent(row)
                        }
                        .contextMenu { rowMenu(row) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 96)
        }
    }

    @ViewBuilder
    private var requestBlocks: some View {
        if filter == .all {
            let pending = model.contacts.filter { $0.friendship == "pendingIn" }
            let outgoing = model.contacts.filter { $0.friendship == "pendingOut" }
            if !pending.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ARKADAŞLIK İSTEKLERİ")
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(0.7)
                        .foregroundStyle(Color(hex: "6E7585"))
                    ForEach(pending) { contact in
                        HStack(spacing: 10) {
                            KisilerSparkAvatar(contact: contact, size: 40, animated: false)
                            Text(contact.shownName)
                                .foregroundStyle(Color(hex: "F3F4F6"))
                            Spacer()
                            Button("Kabul et") { model.acceptFriend(contact) }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color(hex: "2DD4BF"))
                            Button("Reddet") { model.declineFriend(contact) }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color(hex: "F43F5E"))
                        }
                        .padding(10)
                        .background(Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
            if !outgoing.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("GÖNDERİLEN İSTEKLER")
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(0.7)
                        .foregroundStyle(Color(hex: "6E7585"))
                    ForEach(outgoing) { contact in
                        HStack(spacing: 10) {
                            KisilerSparkAvatar(contact: contact, size: 40, animated: false)
                            Text(contact.shownName)
                                .foregroundStyle(Color(hex: "F3F4F6"))
                            Spacer()
                            Text("Bekliyor")
                                .font(.caption)
                                .foregroundStyle(Color(hex: "A1A7B5"))
                            Button("Yeniden gönder") { model.resendFriendRequest(contact) }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color(hex: "2DD4BF"))
                        }
                        .padding(10)
                        .background(Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
                .frame(width: 64, height: 64)
                .overlay {
                    Text("K")
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                }
            Text(emptyTitle)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(Color(hex: "F3F4F6"))
            Text(emptyDetail)
                .font(.caption)
                .foregroundStyle(Color(hex: "A1A7B5"))
                .multilineTextAlignment(.center)
            if filter == .all || filter == .groups {
                HStack(spacing: 10) {
                    Button("Arkadaş ekle") { showAddFriend = true }
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Color(hex: "042423"))
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Color(hex: "2DD4BF"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button("KODE Kimlik QR") { showIdentityQR = true }
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Color(hex: "112A2B"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color(hex: "1E5654"), lineWidth: 1)
                        )
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 36)
        .padding(.horizontal, 12)
    }

    private var recordingBar: some View {
        HStack(spacing: 12) {
            Text(recording ? "Ses İzi kaydı" : "Ses İzi")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color(hex: "F3F4F6"))
            Spacer()
            Button("İptal") { cancelVoice() }
                .font(.caption.weight(.bold))
                .foregroundStyle(Color(hex: "F43F5E"))
            Button(recording ? "Gönder" : "Kapat") {
                if recording { finishVoice() } else { recordingTarget = nil }
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(Color(hex: "2DD4BF"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(hex: "101218"))
        .overlay(alignment: .top) {
            Rectangle().fill(Color(hex: "242938")).frame(height: 1)
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func rowContent(_ row: KisilerRow) -> some View {
        switch row {
        case .person(let contact):
            personRow(contact)
        case .group(let group):
            groupRow(group)
        }
    }

    private func personRow(_ contact: Contact) -> some View {
        let thread = contact.id
        return HStack(spacing: 10) {
            Button {
                model.personCardContact = contact
            } label: {
                KisilerSparkAvatar(contact: contact, size: 44, animated: model.sparkAvatarMotionEnabled)
            }
            .buttonStyle(.plain)
            Button {
                openChat(contact)
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(contact.shownName)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Color(hex: "F3F4F6"))
                                .lineLimit(1)
                            if model.pinnedChatIDs.contains(thread) {
                                Text("Sabit")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color(hex: "A1A7B5"))
                            }
                            if model.isChatMuted(thread) {
                                Text("Sessiz")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color(hex: "6E7585"))
                            }
                        }
                        Text(snippet(for: thread, fallback: contact.friendship == "friends" ? "Zaman İzi yok" : ""))
                            .font(.system(size: 12))
                            .foregroundStyle(model.typingPreview(for: thread) == nil ? Color(hex: "A1A7B5") : Color(hex: "2DD4BF"))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 4) {
                        if let remain = remainingLabel(for: thread) {
                            Text(remain)
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color(hex: "6E7585"))
                        }
                        let unread = model.unreadCount(for: thread)
                        if unread > 0 {
                            Text(unread > 99 ? "99+" : "\(unread)")
                                .font(.system(size: 10, weight: .heavy).monospacedDigit())
                                .foregroundStyle(Color(hex: "042423"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(hex: "2DD4BF"))
                                .clipShape(Capsule())
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
        )
    }

    private func groupRow(_ group: KodeGroup) -> some View {
        let thread = "g:\(group.id)"
        return HStack(spacing: 10) {
            Button {
                openGroup(group)
            } label: {
                KisilerStackedAvatars(members: group.members)
            }
            .buttonStyle(.plain)
            Button {
                openGroup(group)
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(group.name)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Color(hex: "F3F4F6"))
                                .lineLimit(1)
                            if model.pinnedChatIDs.contains(thread) {
                                Text("Sabit")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color(hex: "A1A7B5"))
                            }
                        }
                        Text(snippet(for: thread, fallback: "\(group.members.count) üye"))
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: "A1A7B5"))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 4) {
                        if let remain = remainingLabel(for: thread) {
                            Text(remain)
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color(hex: "6E7585"))
                        }
                        let unread = model.unreadCount(for: thread)
                        if unread > 0 {
                            Text(unread > 99 ? "99+" : "\(unread)")
                                .font(.system(size: 10, weight: .heavy).monospacedDigit())
                                .foregroundStyle(Color(hex: "042423"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(hex: "2DD4BF"))
                                .clipShape(Capsule())
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func rowMenu(_ row: KisilerRow) -> some View {
        switch row {
        case .person(let contact):
            Button(model.pinnedChatIDs.contains(contact.id) ? "Sabiti kaldır" : "Sabitle") {
                model.togglePin(contact.id)
            }
            Menu("Sessize al") {
                Button("1 saat") { model.muteChat(contact.id, option: "1h") }
                Button("8 saat") { model.muteChat(contact.id, option: "8h") }
                Button("Her zaman") { model.muteChat(contact.id, option: "forever") }
                if model.isChatMuted(contact.id) {
                    Button("Sesi aç") { model.muteChat(contact.id, option: "off") }
                }
            }
            Button(contact.archived ? "Arşivden çıkar" : "Arşive taşı") {
                model.setArchived(contact, !contact.archived)
            }
            Button(model.unreadCount(for: contact.id) > 0 ? "Okundu" : "Okunmadı") {
                if model.unreadCount(for: contact.id) > 0 { model.markChatRead(contact.id) }
                else { model.markChatUnread(contact.id) }
            }
            Button("Ara") { model.startCall(with: contact) }
            Button("Sil", role: .destructive) {
                pendingDelete = contact
                confirmDelete = true
            }
        case .group(let group):
            let thread = "g:\(group.id)"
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
            Button("Gruptan ayrıl", role: .destructive) { model.leaveGroup(group) }
        }
    }

    @ViewBuilder
    private func liveAvatar(_ item: KisilerLiveItem) -> some View {
        let story = {
            if case .story = item.kind { return true }
            return false
        }()
        ZStack {
            if story {
                Circle()
                    .stroke(Color(hex: "C084FC"), lineWidth: 2)
                    .frame(width: 54, height: 54)
            }
            if let contact = item.contact {
                KisilerSparkAvatar(contact: contact, size: 44, animated: model.sparkAvatarMotionEnabled)
            } else if let group = item.group {
                KisilerStackedAvatars(members: group.members)
            }
        }
        .frame(width: 56, height: 56)
    }

    private var liveItems: [KisilerLiveItem] {
        var seen = Set<String>()
        var items: [KisilerLiveItem] = []
        let friends = friendContacts

        for alan in model.alanlar {
            let identities = model.masaPreviewIdentities(for: alan)
            let seats = model.masaSeatAssignments(identities: identities)
            for contact in friends {
                guard !seen.contains(contact.id) else { continue }
                guard let seat = seatIndex(for: contact, identities: identities, seats: seats) else { continue }
                seen.insert(contact.id)
                items.append(
                    KisilerLiveItem(
                        id: "masa-\(contact.id)",
                        title: contact.shownName,
                        caption: "\(alan.name) · Masa \(seat + 1)",
                        personID: contact.id,
                        contact: contact,
                        group: nil,
                        kind: .masa(alan: alan, caption: "\(alan.name) · Masa \(seat + 1)"),
                        online: contact.displayedPresence != .offline
                    )
                )
            }
        }

        let now = Date()
        for story in model.worldStories where story.expiresAt > now {
            guard let contact = friends.first(where: { $0.id == story.authorID }), !seen.contains(contact.id) else { continue }
            seen.insert(contact.id)
            items.append(
                KisilerLiveItem(
                    id: "story-\(contact.id)",
                    title: contact.shownName,
                    caption: "Hikâye",
                    personID: contact.id,
                    contact: contact,
                    group: nil,
                    kind: .story,
                    online: contact.displayedPresence != .offline
                )
            )
        }

        for pinID in model.pinnedChatIDs where !seen.contains(pinID) {
            if let contact = friends.first(where: { $0.id == pinID }) {
                seen.insert(pinID)
                items.append(
                    KisilerLiveItem(
                        id: "pin-\(pinID)",
                        title: contact.shownName,
                        caption: "Sabit",
                        personID: contact.id,
                        contact: contact,
                        group: nil,
                        kind: .pin,
                        online: contact.displayedPresence != .offline
                    )
                )
            } else if pinID.hasPrefix("g:"),
                      let group = model.groups.first(where: { "g:\($0.id)" == pinID && !$0.archived }) {
                seen.insert(pinID)
                items.append(
                    KisilerLiveItem(
                        id: "pin-\(pinID)",
                        title: group.name,
                        caption: "Sabit",
                        personID: nil,
                        contact: nil,
                        group: group,
                        kind: .pin,
                        online: false
                    )
                )
            }
        }
        return items
    }

    private var visibleRows: [KisilerRow] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows: [KisilerRow]
        switch filter {
        case .all:
            rows = unifiedRows(archived: false)
        case .unread:
            rows = unifiedRows(archived: false).filter { model.unreadCount(for: $0.id) > 0 }
        case .groups:
            rows = model.activeGroups.map { .group($0) }
        case .archive:
            rows = model.archivedContacts.map { .person($0) } + model.archivedGroups.map { .group($0) }
        }
        guard !q.isEmpty else { return rows }
        return rows.filter { row in
            switch row {
            case .person(let contact):
                return contact.shownName.localizedCaseInsensitiveContains(q)
                    || contact.username.localizedCaseInsensitiveContains(q)
                    || model.messages(for: contact.id).contains { $0.text.localizedCaseInsensitiveContains(q) }
            case .group(let group):
                let thread = "g:\(group.id)"
                return group.name.localizedCaseInsensitiveContains(q)
                    || model.messages(for: thread).contains { $0.text.localizedCaseInsensitiveContains(q) }
            }
        }
    }

    private func unifiedRows(archived: Bool) -> [KisilerRow] {
        let people = model.contacts.filter {
            $0.friendship == "friends" && !$0.blocked && $0.archived == archived
        }
        let groups = model.groups.filter { $0.archived == archived }
        let stamped: [(KisilerRow, Date?, Bool)] = people.map { contact in
            let last = model.messages(for: contact.id).last?.createdAt
            return (.person(contact), last, model.pinnedChatIDs.contains(contact.id))
        } + groups.map { group in
            let thread = "g:\(group.id)"
            let last = model.messages(for: thread).last?.createdAt
            return (.group(group), last, model.pinnedChatIDs.contains(thread))
        }
        return stamped.sorted { lhs, rhs in
            if lhs.2 != rhs.2 { return lhs.2 }
            switch (lhs.1, rhs.1) {
            case let (l?, r?):
                if l != r { return l > r }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }
            return rowName(lhs.0).localizedCaseInsensitiveCompare(rowName(rhs.0)) == .orderedAscending
        }.map(\.0)
    }

    private var friendContacts: [Contact] {
        model.contacts.filter { $0.friendship == "friends" && !$0.blocked && !$0.archived }
    }

    private func rowName(_ row: KisilerRow) -> String {
        switch row {
        case .person(let contact): return contact.shownName
        case .group(let group): return group.name
        }
    }

    private func snippet(for thread: String, fallback: String) -> String {
        if let typing = model.typingPreview(for: thread) { return typing }
        if let draft = model.chatDrafts[thread], !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Taslak: \(draft)"
        }
        if let last = model.messages(for: thread).last {
            let label = ChatPreview.label(for: last)
            return label.isEmpty ? fallback : label
        }
        return fallback
    }

    private func remainingLabel(for thread: String) -> String? {
        guard let last = model.messages(for: thread).last else { return nil }
        let remain = last.expiresAt.timeIntervalSinceNow
        if remain <= 0 { return "0sa" }
        let hours = Int(remain / 3600)
        if hours >= 1 { return "\(hours)sa" }
        return "\(max(1, Int(remain / 60)))dk"
    }

    private func seatIndex(for contact: Contact, identities: [String], seats: [Int: String]) -> Int? {
        let relay = model.relayIdentity(for: contact.signingPub)
        guard let identity = identities.first(where: { $0 == contact.id || $0 == relay }) else { return nil }
        return seats.first(where: { $0.value == identity })?.key
    }

    private func showsLightning(for row: KisilerRow) -> Bool {
        if case .person = row { return model.usesSparkAvatar() }
        return false
    }

    private func openChat(_ contact: Contact) {
        revealedRowID = nil
        model.unhideChat(for: contact.id)
        model.pendingOpenGroupID = nil
        model.pendingOpenChatID = contact.id
        model.selectedTab = 0
    }

    private func openGroup(_ group: KodeGroup) {
        revealedRowID = nil
        model.pendingOpenChatID = nil
        model.pendingOpenGroupID = group.id
        model.selectedTab = 0
    }

    private func openLive(_ item: KisilerLiveItem) {
        switch item.kind {
        case .masa(let alan, _):
            model.sitAtMasa(alan: alan)
        case .story:
            if let contact = item.contact {
                model.worldViewerStartAuthorID = contact.id
                model.selectedTab = 1
                model.showWorldViewer = true
            }
        case .pin:
            if let contact = item.contact { openChat(contact) }
            else if let group = item.group { openGroup(group) }
        }
    }

    private func sendLightning(_ row: KisilerRow) {
        revealedRowID = nil
        if case .person(let contact) = row {
            model.sendNudge(to: contact)
        }
    }

    private func startVoice(_ row: KisilerRow) {
        revealedRowID = nil
        recordingTarget = row
        if case .person(let contact) = row {
            model.destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
            model.sendActivity(.recordingAudio, to: contact)
        }
        KODEHaptics.soft()
        if model.settings.radioChirp { model.haptics.chirp() }
        do {
            _ = try model.haptics.startRecording()
            recording = true
        } catch {
            recording = false
            recordingTarget = nil
            model.toast = "Kayıt başlatılamadı"
        }
    }

    private func finishVoice() {
        defer {
            recording = false
            recordingTarget = nil
        }
        guard let recorded = model.haptics.stopRecording(), recorded.duration >= 0.28, !recorded.data.isEmpty else {
            model.haptics.cancelRecording()
            return
        }
        switch recordingTarget {
        case .person(let contact):
            model.sendVoice(recorded.data, to: contact, duration: recorded.duration, waveform: recorded.samples)
        case .group(let group):
            Task {
                await model.sendEncryptedMedia(data: recorded.data, name: "voice.m4a", video: false, contact: nil, threadID: "g:\(group.id)")
            }
        case nil:
            break
        }
        KODEHaptics.soft()
    }

    private func cancelVoice() {
        model.haptics.cancelRecording()
        if case .person(let contact) = recordingTarget {
            model.sendActivity(.idle, to: contact)
        }
        recording = false
        recordingTarget = nil
    }

    private var emptyTitle: String {
        switch filter {
        case .unread: return "Okunmamış yok"
        case .groups: return "Henüz grup yok"
        case .archive: return "Arşiv boş"
        case .all: return "Henüz kimse yok"
        }
    }

    private var emptyDetail: String {
        switch filter {
        case .unread: return "Tüm Zaman İzi satırları okundu."
        case .groups: return "Yeni bir şifreli grup kurduğunda burada durur."
        case .archive: return "Arşive taşıdığın kişiler ve gruplar burada durur."
        case .all: return "KODE ADI veya Kimlik QR ile arkadaş ekle."
        }
    }

    private var chatDestination: Binding<Bool> {
        Binding(
            get: {
                guard let id = model.pendingOpenChatID else { return false }
                return model.contacts.contains(where: { $0.id == id })
            },
            set: { if !$0 { model.pendingOpenChatID = nil; model.activeChatID = nil } }
        )
    }

    private var groupDestination: Binding<Bool> {
        Binding(
            get: {
                guard let id = model.pendingOpenGroupID else { return false }
                return model.groups.contains(where: { $0.id == id })
            },
            set: { if !$0 { model.pendingOpenGroupID = nil } }
        )
    }

    private func refreshLiveSources() async {
        if model.worldStories.isEmpty {
            await model.refreshWorldStories(reset: true)
        }
        while !Task.isCancelled {
            for alan in model.alanlar {
                if let room = model.masaRoom(for: alan) {
                    _ = await model.refreshRoomSummary(alanID: alan.id, roomID: room.id)
                }
            }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
        }
    }
}

private struct KisilerSparkAvatar: View {
    @EnvironmentObject var model: AppModel
    let contact: Contact
    var size: CGFloat
    var animated: Bool
    @State private var onScreen = false

    var body: some View {
        let motion = animated && onScreen && model.sparkAvatarMotionEnabled
        ZStack(alignment: .bottomTrailing) {
            ContactAvatarView(contact: contact, size: size, isAnimated: motion, showsOnlineDot: true)
        }
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
    }
}

private struct KisilerStackedAvatars: View {
    let members: [GroupMember]

    var body: some View {
        let shown = Array(members.prefix(3))
        ZStack(alignment: .leading) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, member in
                KAvatar(name: member.displayName, personID: member.id, size: 28, animated: false, staticRender: true)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Color(hex: "07080C"), lineWidth: 1.5)
                    )
                    .offset(x: CGFloat(index) * 12)
            }
        }
        .frame(width: 28 + CGFloat(max(shown.count - 1, 0)) * 12, height: 36, alignment: .leading)
        .frame(width: 52, alignment: .leading)
    }
}

private struct KisilerSwipeRow<Content: View>: View {
    var revealed: Bool
    var showsLightning: Bool
    var onReveal: () -> Void
    var onClose: () -> Void
    var onLightning: () -> Void
    var onVoice: () -> Void
    @ViewBuilder var content: () -> Content
    @State private var drag: CGFloat = 0

    private var revealWidth: CGFloat { showsLightning ? 148 : 78 }

    var body: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 8) {
                if showsLightning {
                    swipeButton(title: "Lightning", kind: .lightning, action: onLightning)
                }
                swipeButton(title: "Ses İzi", kind: .voiceWave, action: onVoice)
                Spacer(minLength: 0)
            }
            .padding(.leading, 4)
            content()
                .offset(x: revealed ? revealWidth : max(0, drag))
                .gesture(
                    DragGesture(minimumDistance: 16)
                        .onChanged { value in
                            if value.translation.width > 0 {
                                drag = min(value.translation.width, revealWidth)
                            } else if revealed {
                                drag = max(revealWidth + value.translation.width, 0) - revealWidth
                            }
                        }
                        .onEnded { value in
                            if value.translation.width > 48 {
                                onReveal()
                            } else if value.translation.width < -24 {
                                onClose()
                            }
                            drag = 0
                        }
                )
        }
        .clipped()
    }

    private func swipeButton(title: String, kind: KODEIconKind, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                KODEIcon(kind: kind, size: 16, stroke: 1.8, style: .chrome)
                Text(title)
                    .font(.system(size: 9, weight: .bold))
                    .kodeFitLabel()
            }
            .foregroundStyle(Color(hex: "F3F4F6"))
            .frame(width: 64, height: 56)
            .background(Color(hex: "181C26"))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}
