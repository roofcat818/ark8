import SwiftUI
import UIKit
import PhotosUI
import KODECore

// MARK: - Ortak yüz

enum KagitFace {
    static func asset(for character: SparkCharacterID?) -> String {
        switch character {
        case .mistik: return "MistikAvatar_static"
        case .duman: return "DumanAvatar_static"
        case .pera: return "PeraAvatar_static"
        case .kaptan: return "KaptanAvatar_static"
        case .lop: return "LopAlanAvatar_static"
        case .minder: return "MinderAlanAvatar_static"
        case .sakal: return "SakalAvatar_kahve"
        case nil: return "MistikAvatar_static"
        }
    }

    static func heroAsset(for character: SparkCharacterID?) -> String {
        switch character {
        case .mistik: return "MistikPose_selam"
        case .pera: return "PeraAvatar_static"
        case .duman: return "DumanAvatar_static"
        default: return asset(for: character)
        }
    }
}

/// Mevcut Spark çerçevesi. `avatarSize` delik ölçüsüdür; tuval `SparkFrameMetrics` ile büyür.
/// Maket halkası veya yeni çerçeve çizilmez. Emekli çerçeve `resolved` ile canlı varsayılana döner.
struct KagitPersonFace: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.kodePauseMotion) private var pauseMotion
    var personID: String?
    var name: String
    var character: SparkCharacterID?
    var avatarSize: CGFloat

    private var motion: Bool {
        !pauseMotion && model.avatarAnimated(personID: personID, name: name)
    }

    var body: some View {
        Group {
            if let character {
                SparkCharacterBadge(
                    character: character,
                    size: avatarSize,
                    animated: motion,
                    frameStyle: resolvedFrame(for: character),
                    showsSavedScene: personID == nil || personID == model.kodeID,
                    ozelPose: model.avatarPose(for: character, personID: personID, name: name),
                    level: model.avatarLevel(personID: personID, name: name)
                )
            } else {
                BasicProfileFrameAvatar(
                    assetName: "profile_basic",
                    size: avatarSize,
                    level: model.avatarLevel(personID: personID, name: name),
                    animated: motion
                ) {
                    Circle().fill(Kagit.well)
                }
            }
        }
        .accessibilityLabel(name)
    }

    private func resolvedFrame(for character: SparkCharacterID) -> SparkFrameStyle {
        let raw = model.avatarFrame(personID: personID, name: name)
        return SparkFrameStyle.resolved(raw, for: character)
    }
}

/// Kapak ve çerçeveli yüz. Kapak kenardan kenara dolar. Yüz, kapağın alt kenarına yarım biner; ikisi de görünür.
struct KagitCoverHero: View {
    var cover: SparkProfileCoverStyle?
    var character: SparkCharacterID?
    var frameStyle: SparkFrameStyle? = nil
    var pose: Int? = nil
    var level: Int?
    var name: String = ""
    var coverHeight: CGFloat = 168
    var faceSize: CGFloat = 64
    var cornerRadius: CGFloat = 22
    var animated: Bool = true
    var fadeToColor: Color = Kagit.ink
    var showsSavedScene: Bool = false

    private var canvas: CGFloat {
        character == nil ? faceSize : SparkFrameMetrics.canvasSide(avatar: faceSize)
    }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                coverLayer
                Color.clear.frame(height: canvas / 2)
            }
            face
                .offset(y: coverHeight - canvas / 2)
        }
        .frame(maxWidth: .infinity)
        .frame(height: coverHeight + canvas / 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(name)
    }

    private var coverLayer: some View {
        Group {
            if let cover {
                SparkProfileCoverView(
                    style: cover,
                    height: coverHeight,
                    animated: animated,
                    fadeToColor: fadeToColor,
                    fill: true
                )
            } else {
                LinearGradient(colors: [Kagit.profileTop, Kagit.ink], startPoint: .top, endPoint: .bottom)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: coverHeight)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    @ViewBuilder
    private var face: some View {
        if let character {
            SparkCharacterBadge(
                character: character,
                size: faceSize,
                animated: animated,
                frameStyle: frameStyle ?? character.defaultFrameStyle,
                showsSavedScene: showsSavedScene,
                ozelPose: pose,
                level: level
            )
        } else {
            BasicProfileFrameAvatar(
                assetName: "profile_basic",
                size: faceSize,
                level: level ?? 1,
                animated: animated
            ) {
                Circle().fill(Kagit.well)
            }
        }
    }
}

/// Eski Sen yüzü. Kahraman artık `KagitCoverHero` ile çerçeveli çizilir.
struct KagitFramelessHeroFace: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.kodePauseMotion) private var pauseMotion
    var size: CGFloat

    var body: some View {
        let character = model.activeSparkCharacter ?? .mistik
        let motion = !pauseMotion && model.avatarAnimated(personID: model.kodeID, name: model.profile.displayName)
        let pose = SparkProfilePose.resolved(model.profile.ozelPose(for: character), for: character)
        ZStack {
            Circle().fill(Color(hex: "2A221C"))
            if let pose, let video = pose.videoResource {
                SparkLoopingVideoView(
                    videoName: video,
                    stillAsset: pose.avatarAsset,
                    circular: true,
                    animated: motion
                )
                .padding(6)
            } else if character == .kaptan {
                KaptanCharacterAvatar(size: size * 0.86, animated: motion, showsSavedScene: true)
            } else if character == .mistik {
                MistikCharacterAvatar(size: size * 0.86, animated: motion)
            } else {
                Image(pose?.avatarAsset ?? KagitFace.heroAsset(for: character))
                    .resizable()
                    .scaledToFit()
                    .padding(8)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

private func kagitClock(_ date: Date?) -> String {
    guard let date else { return "" }
    let cal = Calendar.current
    if cal.isDateInToday(date) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
    if cal.isDateInYesterday(date) { return "Dün" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "tr_TR")
    f.dateFormat = "d MMM"
    return f.string(from: date)
}

// MARK: - Sohbet evi (ui-02)

struct KagitSohbetHomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var query = ""
    @State private var selectedContactID: String?
    @State private var selectedGroupID: String?
    @State private var showKodi = false
    @State private var showArchive = false
    @State private var showNewCall = false
    @State private var showAddFriend = false
    @State private var showNewMessage = false
    @State private var profileContact: Contact?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                header
                search
                segments
                content
            }
            .background(Kagit.paper)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: contactPresented) {
                if let id = selectedContactID, let contact = model.contacts.first(where: { $0.id == id }) {
                    ChatScreen(contact: contact, onLeave: { selectedContactID = nil })
                        .id(contact.id)
                }
            }
            .navigationDestination(isPresented: groupPresented) {
                if let id = selectedGroupID {
                    GroupChatScreen(groupID: id)
                }
            }
            .navigationDestination(isPresented: $showKodi) {
                SparkHelperChatView()
            }
            .navigationDestination(isPresented: $showArchive) {
                ArchivedChatsList()
            }
            .sheet(isPresented: $showNewCall) {
                CallContactPickerSheet {
                    showNewCall = false
                }
                .presentationDetents([.height(420), .medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(Kagit.paper)
            }
            .sheet(isPresented: $showAddFriend) {
                AddFriendSheet()
            }
            .sheet(isPresented: $showNewMessage) {
                NewMessageFriendSheet { contact in
                    showNewMessage = false
                    openContact(contact.id)
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Kagit.paper)
            }
            .sheet(item: $profileContact) { contact in
                ContactDetailSheet(contact: contact, editNickname: {}, standalone: true)
            }
        }
        .onChange(of: model.pendingOpenChatID) { _, id in
            guard let id, model.contacts.contains(where: { $0.id == id }) else { return }
            openContact(id)
            model.pendingOpenChatID = nil
        }
        .onChange(of: model.pendingOpenGroupID) { _, id in
            guard let id else { return }
            openGroup(id)
            model.pendingOpenGroupID = nil
        }
        .onChange(of: showKodi) { _, open in
            if open { model.enterConversationChrome("bot") }
            else { model.leaveConversationChrome("bot") }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !model.hidesTabBar {
                Color.clear.frame(height: KODEChromeMetrics.tabBarClearance)
            }
        }
    }

    private var contactPresented: Binding<Bool> {
        Binding(
            get: { selectedContactID != nil },
            set: { if !$0 {
                if let id = selectedContactID { model.leaveConversationChrome("chat:\(id)") }
                selectedContactID = nil
                model.activeChatID = nil
            } }
        )
    }

    private var groupPresented: Binding<Bool> {
        Binding(
            get: { selectedGroupID != nil },
            set: { if !$0 {
                if let id = selectedGroupID { model.leaveConversationChrome("thread:g:\(id)") }
                selectedGroupID = nil
            } }
        )
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Sohbet")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(Kagit.ink)
            Spacer()
            HStack(spacing: 8) {
                headerSegmentAction
                Button {
                    model.showNowPlaying = true
                } label: {
                    Text(nowPlayingLabel)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Kagit.ink)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(Kagit.sheet)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Şimdi çalan")

                Button {
                    model.showFeedActivity = true
                } label: {
                    Text(model.unreadActivityCount > 0 ? "\(model.unreadActivityCount)" : "0")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Kagit.ink)
                        .padding(.horizontal, 10)
                        .frame(minWidth: 32, minHeight: 32)
                        .background(Kagit.sheet)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Bildirimler")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    /// Her bölümün kendi başlık simgesi vardır. Geçiş aynı yerde değişir.
    @ViewBuilder
    private var headerSegmentAction: some View {
        let motion = !model.pausesAmbientMotion
        Group {
            switch model.chatsHubSection {
            case .people:
                headerIconButton(symbol: "person.badge.plus", label: "Arkadaş ekle") {
                    showAddFriend = true
                }
                .transition(.opacity.combined(with: .scale(scale: 0.86)))
            case .calls:
                headerIconButton(symbol: "phone.badge.plus", label: "Yeni arama") {
                    showNewCall = true
                }
                .transition(.opacity.combined(with: .scale(scale: 0.86)))
            case .messages:
                headerIconButton(symbol: "square.and.pencil", label: "Yeni mesaj") {
                    showNewMessage = true
                }
                .transition(.opacity.combined(with: .scale(scale: 0.86)))
            }
        }
        .animation(motion ? .easeInOut(duration: 0.18) : nil, value: model.chatsHubSection)
    }

    private func headerIconButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Kagit.clay)
                .frame(width: 32, height: 32)
                .background(Kagit.sheet)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Kagit.clay.opacity(0.55), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var nowPlayingLabel: String {
        if let title = model.profile.nowPlaying?.title, !title.isEmpty {
            return "♪ \(title)"
        }
        return "♪ —"
    }

    private var search: some View {
        TextField("Kişi, sohbet veya arama ara", text: $query)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Kagit.ink)
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(Kagit.sheet)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 18)
            .padding(.top, 14)
    }

    private var segments: some View {
        HStack(spacing: 8) {
            segment("Mesajlar", .messages)
            segment("Kişiler", .people)
            segment("Aramalar", .calls)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func segment(_ title: String, _ section: ChatsHubSection) -> some View {
        let on = model.chatsHubSection == section
        return Button {
            model.chatsHubSection = section
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(on ? Kagit.sheet : Kagit.muted)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(on ? Kagit.ink : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var content: some View {
        switch model.chatsHubSection {
        case .messages:
            messageList
        case .people:
            peopleList
        case .calls:
            callList
        }
    }

    private var messageList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if kodiVisible { kodiRow }
                if model.totalArchivedChatsCount > 0 {
                    Button { showArchive = true } label: {
                        KagitRow(title: "Arşiv", preview: "\(model.totalArchivedChatsCount) sohbet", unread: model.archivedUnreadTotal)
                    }
                    .buttonStyle(.plain)
                }
                ForEach(sortedInbox, id: \.id) { item in
                    inboxRow(item)
                }
            }
        }
    }

    private var peopleQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var pendingInFriends: [Contact] {
        model.contacts.filter { contact in
            contact.friendship == "pendingIn" && matchesPeopleQuery(contact)
        }
    }

    private var pendingOutFriends: [Contact] {
        model.contacts.filter { contact in
            contact.friendship == "pendingOut" && matchesPeopleQuery(contact)
        }
    }

    private var onlineFriends: [Contact] {
        paperFriends.filter { $0.displayedPresence != .offline }
            .sorted { $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending }
    }

    private var offlineFriends: [Contact] {
        paperFriends.filter { $0.displayedPresence == .offline }
            .sorted { $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending }
    }

    private var paperFriends: [Contact] {
        model.contacts.filter { contact in
            contact.friendship == "friends" && !contact.blocked && matchesPeopleQuery(contact)
        }
    }

    private func matchesPeopleQuery(_ contact: Contact) -> Bool {
        let q = peopleQuery
        guard !q.isEmpty else { return true }
        return contact.shownName.localizedCaseInsensitiveContains(q)
            || contact.username.localizedCaseInsensitiveContains(q)
    }

    private var peopleList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !pendingInFriends.isEmpty {
                    peopleSection("İstek")
                    ForEach(pendingInFriends) { contact in
                        requestRow(contact, outgoing: false)
                    }
                }
                if !pendingOutFriends.isEmpty {
                    peopleSection("Gönderilen")
                    ForEach(pendingOutFriends) { contact in
                        requestRow(contact, outgoing: true)
                    }
                }
                if !onlineFriends.isEmpty {
                    peopleSection("Çevrimiçi")
                    ForEach(onlineFriends) { contact in
                        friendRow(contact)
                    }
                }
                if !offlineFriends.isEmpty {
                    peopleSection("Çevrimdışı")
                    ForEach(offlineFriends) { contact in
                        friendRow(contact)
                    }
                }
                if pendingInFriends.isEmpty && pendingOutFriends.isEmpty && onlineFriends.isEmpty && offlineFriends.isEmpty {
                    Text("KODE adı veya QR ile arkadaş ekleyin.")
                        .font(KagitFont.preview)
                        .foregroundStyle(Kagit.muted)
                        .padding(.horizontal, KagitListRow.gutter)
                        .padding(.top, 24)
                }
            }
        }
        .padding(.bottom, KODEChromeMetrics.tabBarClearance)
    }

    private func peopleSection(_ title: String) -> some View {
        Text(title)
            .font(KagitFont.section)
            .foregroundStyle(Kagit.muted)
            .padding(.horizontal, KagitListRow.gutter)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }

    private func friendRow(_ contact: Contact) -> some View {
        let character = AvatarPreset(rawValue: contact.avatarPreset)?.sparkCharacter
        return KagitRow(
            title: contact.shownName,
            preview: peopleStatus(contact),
            online: contact.displayedPresence == .online,
            face: AnyView(
                KagitPersonFace(
                    personID: contact.id,
                    name: contact.shownName,
                    character: character,
                    avatarSize: KagitListRow.framedHole
                )
            ),
            trailing: AnyView(friendActions(contact))
        )
        .onTapGesture { profileContact = contact }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(contact.shownName)
    }

    private func requestRow(_ contact: Contact, outgoing: Bool) -> some View {
        let character = AvatarPreset(rawValue: contact.avatarPreset)?.sparkCharacter
        return KagitRow(
            title: contact.shownName,
            preview: outgoing ? "Bekliyor" : "Arkadaşlık isteği",
            face: AnyView(
                KagitPersonFace(
                    personID: contact.id,
                    name: contact.shownName,
                    character: character,
                    avatarSize: KagitListRow.framedHole
                )
            ),
            trailing: AnyView(requestActions(contact, outgoing: outgoing))
        )
    }

    private func friendActions(_ contact: Contact) -> some View {
        let offline = contact.displayedPresence == .offline
        return HStack(spacing: 8) {
            paperIconButton(icon: "bubble.left", label: "Mesaj") {
                model.unhideChat(for: contact.id)
                model.pendingOpenChatID = contact.id
                model.selectedTab = 0
            }
            paperIconButton(icon: "phone", label: "Ara", enabled: !offline && !contact.blocked) {
                model.startCall(with: contact)
            }
        }
    }

    private func requestActions(_ contact: Contact, outgoing: Bool) -> some View {
        Group {
            if outgoing {
                Button("Yeniden gönder") { model.resendFriendRequest(contact) }
                    .font(KagitFont.chip)
                    .foregroundStyle(Kagit.pine)
                    .buttonStyle(.plain)
            } else {
                HStack(spacing: 8) {
                    Button("Reddet") { model.declineFriend(contact) }
                        .font(KagitFont.chip)
                        .foregroundStyle(Kagit.muted)
                        .buttonStyle(.plain)
                    Button("Kabul") { model.acceptFriend(contact) }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Kagit.sheet)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(Kagit.clay))
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private func paperIconButton(icon: String, label: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? Kagit.ink : Kagit.muted)
                .frame(width: 36, height: 36)
                .background(Kagit.sheet)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Kagit.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func peopleStatus(_ contact: Contact) -> String {
        if contact.displayedPresence == .offline { return "Çevrimdışı" }
        if !contact.presenceNote.isEmpty { return contact.presenceNote }
        return contact.displayedPresence.pillLabel
    }

    private var filteredCalls: [CallRecord] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.calls.filter { call in
            guard AppModel.shouldRecordInCallHistory(contactID: call.contactID) else { return false }
            return q.isEmpty || call.contactName.localizedCaseInsensitiveContains(q)
        }
    }

    private var callList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if filteredCalls.isEmpty {
                    Text("Gelen, giden ve cevapsız aramalar burada durur.")
                        .font(KagitFont.preview)
                        .foregroundStyle(Kagit.muted)
                        .padding(.horizontal, KagitListRow.gutter)
                        .padding(.top, 24)
                } else {
                    ForEach(filteredCalls) { call in
                        callRow(call)
                    }
                }
            }
        }
        .padding(.bottom, KODEChromeMetrics.tabBarClearance)
    }

    private func callRow(_ call: CallRecord) -> some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let character = contact.flatMap { AvatarPreset(rawValue: $0.avatarPreset)?.sparkCharacter }
        return KagitRow(
            title: call.contactName,
            preview: callPreview(call),
            time: kagitClock(call.startedAt),
            previewColor: call.missed ? Kagit.clay : Kagit.muted,
            face: AnyView(
                KagitPersonFace(
                    personID: call.contactID,
                    name: call.contactName,
                    character: character,
                    avatarSize: KagitListRow.framedHole
                )
            ),
            trailing: AnyView(callBackButton(contact))
        )
        .onTapGesture { openContact(call.contactID) }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(call.contactName), \(callPreview(call))")
    }

    private func callBackButton(_ contact: Contact?) -> some View {
        let blocked = contact?.blocked == true
        return Button {
            if let contact, !blocked {
                model.startCall(with: contact)
            }
        } label: {
            Image(systemName: "phone")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(blocked || contact == nil ? Kagit.muted : Kagit.ink)
                .frame(width: 36, height: 36)
                .background(Kagit.sheet)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Kagit.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(blocked || contact == nil)
        .accessibilityLabel("Ara")
    }

    private func callPreview(_ call: CallRecord) -> String {
        if call.missed { return "Cevapsız" }
        let direction = call.outgoing ? "Giden" : "Gelen"
        let seconds = Int(call.duration)
        guard seconds > 0 else { return direction }
        let length = seconds >= 60
            ? String(format: "%d:%02d", seconds / 60, seconds % 60)
            : "\(seconds) sn"
        return "\(direction) · \(length)"
    }

    private enum InboxEntry: Identifiable {
        case group(KodeGroup)
        case contact(Contact)
        var id: String {
            switch self {
            case .group(let group): return "g:\(group.id)"
            case .contact(let contact): return contact.id
            }
        }
        var date: Date {
            switch self {
            case .group: return .distantPast
            case .contact: return .distantPast
            }
        }
    }

    private var sortedInbox: [InboxEntry] {
        let groups = filteredGroups.map { InboxEntry.group($0) }
        let people = filteredContacts.map { InboxEntry.contact($0) }
        return (groups + people).sorted { lhs, rhs in
            lastDate(lhs) > lastDate(rhs)
        }
    }

    private func lastDate(_ item: InboxEntry) -> Date {
        switch item {
        case .group(let group):
            return model.messages(for: "g:\(group.id)").last?.createdAt ?? .distantPast
        case .contact(let contact):
            return model.messages(for: contact.id).last?.createdAt ?? .distantPast
        }
    }

    @ViewBuilder
    private func inboxRow(_ item: InboxEntry) -> some View {
        switch item {
        case .group(let group):
            Button { openGroup(group.id) } label: {
                chatRow(
                    title: group.name,
                    preview: groupPreview(group),
                    time: kagitClock(model.messages(for: "g:\(group.id)").last?.createdAt),
                    unread: model.unreadCount(for: "g:\(group.id)"),
                    personID: groupFaceID(group),
                    character: groupFaceCharacter(group),
                    online: false
                )
            }
            .buttonStyle(.plain)
        case .contact(let contact):
            Button { openContact(contact.id) } label: {
                chatRow(
                    title: contact.shownName,
                    preview: contactPreview(contact),
                    time: kagitClock(model.messages(for: contact.id).last?.createdAt),
                    unread: model.unreadCount(for: contact.id),
                    personID: contact.id,
                    character: AvatarPreset(rawValue: contact.avatarPreset)?.sparkCharacter,
                    online: contact.displayedPresence == .online
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var kodiVisible: Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return !q.isEmpty && SparkHelper.botName.localizedCaseInsensitiveContains(q)
    }

    private var kodiRow: some View {
        Button {
            showKodi = true
        } label: {
            chatRow(
                title: SparkHelper.botName,
                preview: "Görevler ve Spark",
                time: "",
                unread: 0,
                personID: nil,
                character: .mistik,
                online: false
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(SparkHelper.botName)
    }

    private func chatRow(title: String, preview: String, time: String, unread: Int, personID: String?, character: SparkCharacterID?, online: Bool) -> some View {
        KagitRow(
            title: title,
            preview: preview,
            time: time,
            unread: unread,
            online: online,
            face: AnyView(
                KagitPersonFace(
                    personID: personID,
                    name: title,
                    character: character,
                    avatarSize: KagitListRow.framedHole
                )
            )
        )
    }

    private var filteredContacts: [Contact] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = model.activeContacts
        guard !q.isEmpty else { return base }
        return base.filter { $0.shownName.localizedCaseInsensitiveContains(q) }
    }

    private var filteredGroups: [KodeGroup] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = model.activeGroups
        guard !q.isEmpty else { return base }
        return base.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    private func contactPreview(_ contact: Contact) -> String {
        if let last = model.messages(for: contact.id).last {
            return ChatPreview.label(for: last)
        }
        return contact.statusText
    }

    private func groupFaceID(_ group: KodeGroup) -> String? {
        group.members.first(where: { member in
            model.contacts.contains(where: { $0.id == member.id })
        })?.id
    }

    private func groupFaceCharacter(_ group: KodeGroup) -> SparkCharacterID? {
        guard let id = groupFaceID(group),
              let contact = model.contacts.first(where: { $0.id == id }) else { return .duman }
        return AvatarPreset(rawValue: contact.avatarPreset)?.sparkCharacter ?? .duman
    }

    private func groupPreview(_ group: KodeGroup) -> String {
        if let last = model.messages(for: "g:\(group.id)").last {
            return ChatPreview.label(for: last)
        }
        return ""
    }

    private func openContact(_ id: String) {
        model.enterConversationChrome("chat:\(id)")
        model.activeChatID = id
        selectedContactID = id
    }

    private func openGroup(_ id: String) {
        model.enterConversationChrome("thread:g:\(id)")
        selectedGroupID = id
    }
}

/// Yeni mesaj: arkadaş listesi. Dokununca o kişinin bire bir sohbeti açılır.
struct NewMessageFriendSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var onPick: (Contact) -> Void
    @State private var query = ""

    private var friends: [Contact] {
        model.contacts
            .filter { $0.friendship == "friends" && !$0.blocked }
            .filter { contact in
                let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !q.isEmpty else { return true }
                return contact.shownName.localizedCaseInsensitiveContains(q)
                    || contact.username.localizedCaseInsensitiveContains(q)
            }
            .sorted { $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Yeni mesaj")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                Spacer()
                Button("Kapat") { dismiss() }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Kagit.clay)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            TextField("Arkadaş ara", text: $query)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Kagit.ink)
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(Kagit.sheet)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 12)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(friends) { contact in
                        Button {
                            onPick(contact)
                        } label: {
                            HStack(spacing: 10) {
                                KagitPersonFace(
                                    personID: contact.id,
                                    name: contact.shownName,
                                    character: AvatarPreset(rawValue: contact.avatarPreset)?.sparkCharacter,
                                    avatarSize: KagitListRow.framedHole
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(contact.shownName)
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(Kagit.ink)
                                    Text(contact.displayedPresence == .online ? "Çevrimiçi" : "Çevrimdışı")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Kagit.muted)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .frame(height: KagitListRow.height)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(contact.shownName)
                    }
                }
                .padding(.top, 8)
            }
        }
        .background(Kagit.paper)
    }
}

// MARK: - Alan evi (ui-04)

struct KagitAlanTabView: View {
    @EnvironmentObject var model: AppModel
    @State private var roomOpen = false

    /// Room, settings, and invite still live on the existing stage screen.
    private var stageRequested: Bool {
        roomOpen
            || model.pendingOpenRoomID != nil
            || model.pendingAlanSettingsID != nil
            || model.pendingAlanInviteID != nil
    }

    var body: some View {
        Group {
            if model.alanlar.isEmpty {
                KagitAlanHomeView(onOpenAlanlar: {})
            } else if stageRequested {
                AlanCanliSahneView()
            } else if model.showsAlanList && model.pendingOpenAlanID == nil {
                KagitAlanlarListView(
                    onClose: {},
                    onOpen: { alan in
                        model.rememberVisitedAlan(alan.id)
                        model.latestAlanIsNew = false
                        model.viewingAlanID = alan.id
                        model.pendingOpenAlanID = alan.id
                        model.showsAlanList = false
                        roomOpen = false
                    }
                )
            } else {
                KagitAlanHomeView(onOpenAlanlar: { model.returnToAlanlarList() })
            }
        }
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-KODEKagitAlanlar") {
                model.showsAlanList = true
            }
            openPendingStageIfNeeded()
        }
        .onChange(of: model.alanListResetTick) { _, _ in
            roomOpen = false
        }
        .onChange(of: model.showsAlanList) { _, list in
            if list { roomOpen = false }
        }
        .onChange(of: model.pendingOpenRoomID) { _, id in
            if id != nil { openPendingStageIfNeeded() }
        }
        .onChange(of: model.pendingAlanSettingsID) { _, id in
            if id != nil { openPendingStageIfNeeded() }
        }
        .onChange(of: model.pendingAlanInviteID) { _, id in
            if id != nil { openPendingStageIfNeeded() }
        }
        .onChange(of: model.pendingOpenAlanID) { _, id in
            if id != nil, !stageRequested {
                model.showsAlanList = false
            }
        }
    }

    private func openPendingStageIfNeeded() {
        guard model.pendingOpenRoomID != nil
            || model.pendingAlanSettingsID != nil
            || model.pendingAlanInviteID != nil else { return }
        model.showsAlanList = false
        roomOpen = true
    }
}

struct KagitAlanHomeView: View {
    @EnvironmentObject var model: AppModel
    var onOpenAlanlar: () -> Void = {}
    @State private var showSettings = false
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var showIconPicker = false
    @State private var showCoverPicker = false
    @State private var iconPickerItem: PhotosPickerItem?
    @State private var coverPickerItem: PhotosPickerItem?
    @State private var coverCropItem: AlanCoverCropItem?
    @State private var inviteAlan: KodeAlan?
    @State private var profileMember: GroupMember?
    @State private var pendingKick: GroupMember?

    private var alan: KodeAlan? {
        if let id = model.lastVisitedAlanID, let match = model.alanlar.first(where: { $0.id == id }) {
            return match
        }
        return model.alanSelectorAlan ?? model.orderedAlanlar().first
    }

    var body: some View {
        Group {
            if let alan {
                filled(alan)
            } else {
                empty
            }
        }
        .background(Kagit.paper)
        .ignoresSafeArea(edges: .top)
        .overlay {
            if showSettings, let alan {
                AlanSettingsView(alanID: alan.id) {
                    showSettings = false
                }
            }
        }
        .photosPicker(isPresented: $showIconPicker, selection: $iconPickerItem, matching: .images)
        .photosPicker(isPresented: $showCoverPicker, selection: $coverPickerItem, matching: .images)
        .onChange(of: iconPickerItem) { _, item in
            Task { await applyPickedIcon(item) }
        }
        .onChange(of: coverPickerItem) { _, item in
            Task { await applyPickedCover(item) }
        }
        .fullScreenCover(item: $coverCropItem) { item in
            AlanCoverCropSheet(source: item.data) { cropped in
                saveCover(cropped)
                coverCropItem = nil
            } onCancel: {
                coverCropItem = nil
            }
        }
        .alert("Alan oluştur", isPresented: $showCreate) {
            TextField("Alan adı", text: $nameDraft)
            Button("Oluştur") {
                let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                model.createAlan(name: name)
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .alert("Bağlantı ile katıl", isPresented: $showJoin) {
            TextField("Davet kodu", text: $codeDraft)
            Button("Katıl") {
                let code = codeDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !code.isEmpty else { return }
                model.joinAlan(code: code)
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .sheet(item: $inviteAlan) { alan in
            KozAlanInviteView(alan: alan)
                .environmentObject(model)
        }
        .sheet(item: $profileMember) { member in
            alanMemberCard(member)
        }
    }

    private func filled(_ alan: KodeAlan) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                cover(alan)
                VStack(alignment: .leading, spacing: 0) {
                    masaCard(alan)
                    section("METİN ODALARI")
                    ForEach(alan.chatRooms) { room in
                        roomRow(alan: alan, room: room, detail: roomDetail(alan, room))
                    }
                    section("SES ODALARI")
                    ForEach(alan.rooms.filter(\.isVoice)) { room in
                        roomRow(alan: alan, room: room, detail: voiceDetail(room))
                    }
                    membersHeader(alan)
                    memberFaces(alan)
                }
                .padding(.horizontal, KagitSpace.gutter)
                .padding(.top, 18)
                .padding(.bottom, KODEChromeMetrics.tabBarClearance + 36)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .ignoresSafeArea(edges: .top)
    }

    /// ui-04 kapak bandı. Kapak yoksa pine geçiş kalır. Fotoğraf Alan’ın kendi fotoğrafıdır.
    private func cover(_ alan: KodeAlan) -> some View {
        let admin = alan.canAdminister(model.kodeID)
        let coverImage = alanCoverImage(alan)
        return ZStack(alignment: .topTrailing) {
            Button {
                if admin {
                    showCoverPicker = true
                } else {
                    showSettings = true
                }
            } label: {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 196)
                    .overlay {
                        if let coverImage {
                            Image(uiImage: coverImage)
                                .resizable()
                                .scaledToFill()
                        } else {
                            LinearGradient(colors: [Kagit.pine, Kagit.alanDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
                        }
                    }
                    .overlay {
                        if coverImage != nil {
                            LinearGradient(
                                colors: [.clear, Kagit.ink.opacity(0.62)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                        }
                    }
                    .clipped()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("alan.cover")
            .accessibilityLabel(admin ? "Alan kapağı, değiştirmek için dokun" : "Alan kapağı")
            HStack(spacing: 12) {
                alanPhotoMark(alan, admin: admin)
                Button {
                    showSettings = true
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alan.name)
                            .font(.system(size: 24, weight: .heavy))
                            .foregroundStyle(Kagit.sheet)
                        Text("\(alan.members.count) üye · davet kodu açık")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(hex: "D7EFE9"))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Alan ayarları")
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            alanlarCoverButton
                .padding(.top, alanHomeStatusInset + 8)
                .padding(.trailing, 18)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 196)
        .clipped()
        .accessibilityElement(children: .contain)
    }

    private var alanHomeStatusInset: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        return window?.safeAreaInsets.top ?? 47
    }

    /// Kapak üstünde okunur kalsın diye dolu kâğıt hap. Çip yüksekliği 32 pt.
    private var alanlarCoverButton: some View {
        Button(action: onOpenAlanlar) {
            HStack(spacing: 4) {
                Text("Alanlar")
                    .font(KagitFont.chip)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(Kagit.ink)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Kagit.sheet)
            .overlay(
                RoundedRectangle(cornerRadius: KagitRadius.pill, style: .continuous)
                    .stroke(Kagit.line, lineWidth: KagitStroke.line)
            )
            .clipShape(RoundedRectangle(cornerRadius: KagitRadius.pill, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("alan.switcher")
        .accessibilityLabel("Alanlar")
    }

    private func alanCoverImage(_ alan: KodeAlan) -> UIImage? {
        if let image = model.displayedAlanCoverImage(alan) { return image }
        guard let data = model.displayedAlanCover(alan) ?? alan.coverJPEG else { return nil }
        return UIImage(data: data)
    }

    private func alanPhotoMark(_ alan: KodeAlan, admin: Bool) -> some View {
        Button {
            if admin {
                showIconPicker = true
            } else {
                showSettings = true
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Kagit.sheet)
                if let data = alan.iconJPEG, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Text(String(alan.name.prefix(1)).uppercased())
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(Kagit.pine)
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Kagit.paper, lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("alan.photo")
        .accessibilityLabel(admin ? "Alan fotoğrafı, değiştirmek için dokun" : "Alan fotoğrafı")
    }

    private func applyPickedIcon(_ item: PhotosPickerItem?) async {
        guard let alan, alan.canAdminister(model.kodeID),
              let item,
              let data = try? await item.loadTransferable(type: Data.self),
              let jpeg = MediaSanitizer.alanIconJPEG(from: data) else { return }
        await MainActor.run {
            model.updateAlanProfile(
                alanID: alan.id,
                name: alan.name,
                detail: alan.detail,
                iconJPEG: jpeg,
                coverEdit: .unchanged
            )
            iconPickerItem = nil
        }
    }

    private func applyPickedCover(_ item: PhotosPickerItem?) async {
        guard let alan, alan.canAdminister(model.kodeID),
              let item,
              let data = try? await item.loadTransferable(type: Data.self) else { return }
        await MainActor.run {
            coverCropItem = AlanCoverCropItem(data: data)
            coverPickerItem = nil
        }
    }

    private func saveCover(_ cropped: Data) {
        guard let alan, alan.canAdminister(model.kodeID) else { return }
        model.updateAlanProfile(
            alanID: alan.id,
            name: alan.name,
            detail: alan.detail,
            iconJPEG: alan.iconJPEG,
            coverEdit: .replace(cropped)
        )
    }

    private func masaCard(_ alan: KodeAlan) -> some View {
        let seated = model.masaPreviewIdentities(for: alan).count
        let sample = ProcessInfo.processInfo.arguments.contains("-KODEKagitStage1Tabs")
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Canlı Masa")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Text(sample ? "3 kişi konuşuyor" : (seated > 0 ? "\(seated) kişi konuşuyor" : "Masa boş"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Kagit.muted)
            }
            Spacer()
            Button("Katıl") { model.sitAtMasa(alan: alan) }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Kagit.sheet)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Kagit.pine)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Kagit.sheet)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Kagit.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func section(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .bold))
            .tracking(0.96)
            .foregroundStyle(Kagit.muted)
            .padding(.top, 16)
            .padding(.bottom, 8)
            .padding(.horizontal, 2)
    }

    private func roomRow(alan: KodeAlan, room: KodeAlanRoom, detail: String) -> some View {
        Button {
            openRoom(alan: alan, room: room)
        } label: {
            HStack {
                Text(room.isVoice ? room.name : "# \(room.name)")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Spacer()
                Text(detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Kagit.muted)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 4)
            .overlay(alignment: .bottom) { Rectangle().fill(Kagit.line).frame(height: 1) }
        }
        .buttonStyle(.plain)
    }

    private func roomDetail(_ alan: KodeAlan, _ room: KodeAlanRoom) -> String {
        let sample = ProcessInfo.processInfo.arguments.contains("-KODEKagitStage1Tabs")
        if sample, room.name == "genel" { return "2 yeni" }
        if sample, room.name == "duyuru" { return "sabit" }
        let unread = model.roomUnreadCount(alanID: alan.id, roomID: room.id)
        if unread > 0 { return "\(unread) yeni" }
        return ""
    }

    private func voiceDetail(_ room: KodeAlanRoom) -> String {
        let sample = ProcessInfo.processInfo.arguments.contains("-KODEKagitStage1Tabs")
        if sample, room.name == "Gece odası" { return "4 kişi" }
        if sample, room.name == "Sakin oda" { return "boş" }
        return "Masa"
    }

    private func membersHeader(_ alan: KodeAlan) -> some View {
        HStack(alignment: .center, spacing: 8) {
            section("ÜYELER")
            Spacer(minLength: 8)
            if alan.canAdminister(model.kodeID) {
                Button {
                    inviteAlan = alan
                } label: {
                    Text("+ Davet et")
                        .font(KagitFont.chip)
                        .foregroundStyle(Kagit.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Kagit.sheet)
                        .overlay(
                            RoundedRectangle(cornerRadius: KagitRadius.pill, style: .continuous)
                                .stroke(Kagit.line, lineWidth: KagitStroke.line)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: KagitRadius.pill, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                .accessibilityIdentifier("alan.invite")
                .accessibilityLabel("Davet et")
            }
        }
    }

    private func memberFaces(_ alan: KodeAlan) -> some View {
        // Çerçeveli yüz, 36 pt delikten geniştir. Sıra ekranı genişletmesin diye yatay kayar.
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(alan.members) { member in
                    let contact = model.contacts.first(where: { $0.id == member.id })
                    let character = member.id == model.kodeID
                        ? model.activeSparkCharacter
                        : contact.flatMap { AvatarPreset(rawValue: $0.avatarPreset)?.sparkCharacter }
                    Button {
                        profileMember = member
                    } label: {
                        KagitPersonFace(
                            personID: member.id,
                            name: member.displayName,
                            character: character,
                            avatarSize: 36
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(member.displayName) profil kartı")
                }
            }
            .padding(.top, 4)
        }
    }

    /// Mevcut mini profil kartı. Yönetici, kendini ve yöneticiyi çıkaramaz.
    private func alanMemberCard(_ member: GroupMember) -> some View {
        let live = alan ?? model.alanlar.first
        let canRemove = live.map { alan in
            alan.canAdminister(model.kodeID) && member.id != model.kodeID && alan.role(of: member.id) != .admin
        } ?? false
        return VStack(spacing: 0) {
            KozPersonCard(personID: member.id, name: member.displayName)
            if canRemove {
                Button("Alan'dan çıkar") { pendingKick = member }
                    .buttonStyle(KagitButtonStyle(kind: .primaryClay, height: 44, radius: 14))
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
                    .accessibilityIdentifier("alan.kick")
            }
        }
        .background(Kagit.paper)
        .kagitSheet()
        .environmentObject(model)
        .confirmationDialog(
            "\(member.displayName) Alan'dan çıkarılsın mı?",
            isPresented: Binding(get: { pendingKick?.id == member.id }, set: { if !$0 { pendingKick = nil } }),
            titleVisibility: .visible
        ) {
            Button("Alan'dan çıkar", role: .destructive) {
                if let alan {
                    model.kickAlanMember(member.id, alan: alan)
                }
                pendingKick = nil
                profileMember = nil
            }
            Button("Vazgeç", role: .cancel) { pendingKick = nil }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Alan")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(Kagit.ink)
            Text("Bir topluluk kur veya davet koduyla katıl.")
                .font(KagitFont.body)
                .foregroundStyle(Kagit.muted)
            Button("Alan oluştur") { showCreate = true }
                .buttonStyle(KagitButtonStyle(kind: .primaryClay, height: 44, radius: 14))
            Button("Bağlantı ile katıl") { showJoin = true }
                .buttonStyle(KagitButtonStyle(kind: .secondary, height: 44, radius: 14))
            Spacer()
        }
        .padding(18)
        .padding(.bottom, KODEChromeMetrics.tabBarClearance)
    }

    private func openRoom(alan: KodeAlan, room: KodeAlanRoom) {
        model.pendingOpenAlanID = alan.id
        model.pendingOpenRoomID = room.id
        model.showsAlanList = false
    }
}

/// Alan listesi. yeni-arayuz ayrı maket çizmedi; `SAYFA-ENVANTERI` ui-04 kalıbını ister:
/// Alan satırı, oluştur, katıl. Satır kapak küçük resmi, Alan fotoğrafı, ad, üye, Masa ve okunmamış taşır.
struct KagitAlanlarListView: View {
    @EnvironmentObject var model: AppModel
    var onClose: () -> Void
    var onOpen: (KodeAlan) -> Void
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var inviteAlan: KodeAlan?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.orderedAlanlar()) { alan in
                        alanRow(alan)
                    }
                    actions
                }
                .padding(.horizontal, KagitSpace.gutter)
                .padding(.top, 8)
                .padding(.bottom, KODEChromeMetrics.tabBarClearance + 24)
            }
        }
        .background(Kagit.paper)
        .padding(.top, alanListStatusInset)
        .alert("Alan oluştur", isPresented: $showCreate) {
            TextField("Alan adı", text: $nameDraft)
            Button("Oluştur") {
                let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                model.createAlan(name: name)
                if let created = model.alanSelectorAlan {
                    onOpen(created)
                }
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .alert("Bağlantı ile katıl", isPresented: $showJoin) {
            TextField("Davet kodu", text: $codeDraft)
            Button("Katıl") {
                let code = codeDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !code.isEmpty else { return }
                model.joinAlan(code: code)
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .sheet(item: $inviteAlan) { alan in
            KozAlanInviteView(alan: alan)
                .environmentObject(model)
        }
    }

    /// Alan sekmesi kapağı durum çubuğunun arkasına çıkar. Liste başlığı o bandın altında kalır.
    private var alanListStatusInset: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        return window?.safeAreaInsets.top ?? 47
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Alanlar")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(Kagit.ink)
            Spacer()
        }
        .padding(.horizontal, KagitSpace.gutter)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func alanRow(_ alan: KodeAlan) -> some View {
        let unread = model.alanUnreadCount(alan)
        let seated = masaCount(alan)
        let current = (model.lastVisitedAlanID ?? model.alanSelectorAlan?.id ?? model.orderedAlanlar().first?.id) == alan.id
        return Button {
            onOpen(alan)
        } label: {
            HStack(spacing: 12) {
                alanThumb(alan, live: seated > 0)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(alan.name)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Kagit.ink)
                            .lineLimit(1)
                        if current {
                            Text("açık")
                                .font(KagitFont.micro)
                                .foregroundStyle(Kagit.pine)
                        }
                    }
                    Text(rowDetail(alan, seated: seated))
                        .font(KagitFont.preview)
                        .foregroundStyle(Kagit.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(KagitFont.unread)
                        .foregroundStyle(Kagit.sheet)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(Kagit.clay))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(Kagit.sheet)
            .overlay(
                RoundedRectangle(cornerRadius: KagitRadius.rowCard, style: .continuous)
                    .stroke(seated > 0 ? Kagit.pine.opacity(0.45) : Kagit.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: KagitRadius.rowCard, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("alan.row.\(alan.id)")
        .accessibilityLabel(alan.name)
        .contextMenu {
            if model.isAlanPinned(alan.id) {
                Button("Sabitlemeyi kaldır") { model.unpinAlan(alan.id) }
            } else {
                Button("Başa sabitle") { model.pinAlanToFront(alan.id) }
            }
            Button(model.isAlanMuted(alan) ? "Sesi Aç" : "Sessize Al") {
                model.muteAlan(alan, muted: !model.isAlanMuted(alan))
            }
            if model.canInviteToAlan(alan) {
                Button("Davet et") { inviteAlan = alan }
            }
        }
    }

    private func alanThumb(_ alan: KodeAlan, live: Bool) -> some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let image = alanCoverImage(alan) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(colors: [Kagit.pine, Kagit.alanDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .frame(width: 112, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            alanPhoto(alan)
                .padding(.leading, 6)
                .offset(y: 10)
            if live {
                Circle()
                    .fill(Kagit.online)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Kagit.sheet, lineWidth: 2))
                    .padding(.trailing, 6)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .frame(width: 112, height: 84, alignment: .top)
    }

    private func alanPhoto(_ alan: KodeAlan) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Kagit.sheet)
            if let data = alan.iconJPEG, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(String(alan.name.prefix(1)).uppercased())
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(Kagit.pine)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Kagit.paper, lineWidth: 3))
    }

    private func alanCoverImage(_ alan: KodeAlan) -> UIImage? {
        if let image = model.displayedAlanCoverImage(alan) { return image }
        guard let data = model.displayedAlanCover(alan) ?? alan.coverJPEG else { return nil }
        return UIImage(data: data)
    }

    private func masaCount(_ alan: KodeAlan) -> Int {
        let sample = ProcessInfo.processInfo.arguments.contains("-KODEKagitStage1Tabs")
        if sample, alan.name == "Kod Ekibi" { return 3 }
        let preview = model.masaPreviewIdentities(for: alan).count
        if preview > 0 { return preview }
        guard let room = model.masaRoom(for: alan) else { return 0 }
        let key = model.alanRoomKey(alanID: alan.id, roomID: room.id)
        return model.demoRoomOccupancy[key]?.identities.count
            ?? model.demoRoomOccupancy[room.id]?.identities.count
            ?? 0
    }

    private func rowDetail(_ alan: KodeAlan, seated: Int) -> String {
        var parts = ["\(alan.members.count) üye"]
        if seated > 0 {
            parts.append("Masa · \(seated)")
        }
        return parts.joined(separator: " · ")
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button("Alan oluştur") { showCreate = true }
                .buttonStyle(KagitButtonStyle(kind: .primaryClay, height: 44, radius: 14))
                .accessibilityIdentifier("alan.create")
            Button("Katıl") { showJoin = true }
                .buttonStyle(KagitButtonStyle(kind: .secondary, height: 44, radius: 14))
                .accessibilityIdentifier("alan.join")
        }
        .padding(.top, 8)
    }
}

// MARK: - Sahne evi (ui-08)

struct KagitSahneStage: Identifiable {
    var id: String
    var personName: String
    var character: SparkCharacterID
    var circleName: String
    var line: String
    var contactID: String?
    var personID: String?
}

struct KagitSahneHomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var selectedIndex = 0
    @State private var picked: SparkCharacterID = .mistik
    @State private var showQuests = false
    @State private var showStore = false
    @State private var studio = false
    @State private var yazContact: Contact?
    @State private var visiting: KagitSahneStage?
    @State private var showCember = false

    private var sampleOn: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-KODEKagitSahneSample") || args.contains("-KODEKagitStage1Tabs")
    }

    private var stages: [KagitSahneStage] {
        if sampleOn { return sampleStages }
        return liveStages
    }

    var body: some View {
        Group {
            if model.activeSparkCharacter == nil && !sampleOn {
                firstOpen
            } else {
                stageHome
            }
        }
        .background(Kagit.paper)
        .sheet(isPresented: $showQuests) {
            NavigationStack { QuestsHubView() }
        }
        .sheet(isPresented: $showStore) {
            SparkStoreSheet(startInStudio: studio || model.sparkHubStartsInStudio)
        }
        .sheet(item: $yazContact) { contact in
            NavigationStack {
                ChatScreen(contact: contact, onLeave: { yazContact = nil })
            }
        }
        .fullScreenCover(item: $visiting) { stage in
            KagitSahneVisitView(stage: stage) {
                visiting = nil
                openYaz(stage)
            }
            .environmentObject(model)
        }
        .fullScreenCover(isPresented: $showCember) {
            KagitCemberView(stages: stages) { stage in
                showCember = false
                visiting = stage
            }
            .environmentObject(model)
        }
    }

    private var stageHome: some View {
        let stage = stages.isEmpty ? nil : stages[min(selectedIndex, stages.count - 1)]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                Text("Sahne")
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                Spacer()
                Button("Çember") { showCember = true }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(Kagit.sheet))
                    .overlay(Capsule().stroke(Kagit.line, lineWidth: 1))
                HStack(spacing: 6) {
                    SparkEmblemView(size: 22, animated: !model.pausesAmbientMotion, showHalo: false)
                    Text(SparkPoints.displayText(fifths: model.sparkBalanceFifths))
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(Kagit.gold)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(stages.enumerated()), id: \.element.id) { index, item in
                        Button {
                            selectedIndex = index
                        } label: {
                            VStack(spacing: 4) {
                                KagitPersonFace(
                                    personID: item.personID,
                                    name: item.personName,
                                    character: item.character,
                                    avatarSize: 52
                                )
                                .opacity(index == selectedIndex ? 1 : 0.92)
                                Text(item.personName)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Kagit.ink)
                            }
                            .frame(width: SparkFrameMetrics.canvasSide(avatar: 52) + 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)

            if let stage {
                Button { visiting = stage } label: {
                    stageCard(stage)
                }
                .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .gesture(
                        DragGesture(minimumDistance: 24).onEnded { value in
                            if value.translation.width < -40 { step(1) }
                            if value.translation.width > 40 { step(-1) }
                        }
                    )

                HStack(spacing: 8) {
                    Button("İz bırak") { visiting = stage }
                        .buttonStyle(KagitButtonStyle(kind: .primaryClay, height: 44, radius: 14))
                    Button("Yaz") { openYaz(stage) }
                        .buttonStyle(KagitButtonStyle(kind: .secondary, height: 44, radius: 14))
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                HStack(spacing: 8) {
                    door("Görevler", sampleOn ? "2 hazır" : (model.questState.claimableCount > 0 ? "\(model.questState.claimableCount) hazır" : "görev")) {
                        showQuests = true
                    }
                    door("Mağaza", "yeni yüz") {
                        studio = false
                        model.sparkHubStartsInStudio = false
                        showStore = true
                    }
                    door("Stüdyo", "poz, kapak") {
                        studio = true
                        model.sparkHubStartsInStudio = true
                        showStore = true
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, KODEChromeMetrics.tabBarClearance)
        .onAppear {
            if sampleOn { selectedIndex = min(1, max(0, stages.count - 1)) }
        }
    }

    private func stageCard(_ stage: KagitSahneStage) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Kagit.ink)
            VStack(alignment: .leading, spacing: 6) {
                Text("\(stage.personName.uppercased()) · \(stage.circleName.uppercased())")
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(1.1)
                    .foregroundStyle(Kagit.stageGold)
                Text(shortCharacterName(stage.character))
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(Kagit.sheet)
                Text(stage.line)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Kagit.line)
                    .frame(width: 170, alignment: .leading)
            }
            .padding(16)
            KagitPersonFace(
                personID: stage.personID,
                name: stage.personName,
                character: stage.character,
                avatarSize: 124
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.trailing, 8)
            .padding(.bottom, 8)
        }
        .frame(height: 292)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func door(_ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Text(detail)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Kagit.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .frame(height: 64)
            .background(Kagit.sheet)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// Sahne sekmesine ilk giriş. Uygulama açılışı ui-16 tanıtımıdır; seçim burada olur.
    /// Kâğıt maket yok; vizyon 04’ün kâğıt kalıbı.
    private var firstOpen: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sahneni seç")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(Kagit.ink)
            Text("Bir karakter seç. Sahneyi açınca köşen kurulur.")
                .font(KagitFont.body)
                .foregroundStyle(Kagit.muted)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach([SparkCharacterID.mistik, .pera, .duman, .lop], id: \.self) { character in
                    Button {
                        picked = character
                    } label: {
                        VStack(spacing: 8) {
                            KagitPersonFace(
                                personID: nil,
                                name: character.displayName,
                                character: character,
                                avatarSize: 72
                            )
                            Text(character.displayName)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Kagit.ink)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Kagit.sheet)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(picked == character ? Kagit.clay : Kagit.line, lineWidth: picked == character ? 2 : 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
            Button("Sahneyi aç") {
                openStage()
            }
            .buttonStyle(KagitButtonStyle(kind: .primaryClay, height: 48, radius: 16))
            .accessibilityIdentifier("sahne.open")
        }
        .padding(18)
        .padding(.bottom, KODEChromeMetrics.tabBarClearance)
        .accessibilityIdentifier("sahne.firstOpen")
    }

    private var sampleStages: [KagitSahneStage] {
        [
            KagitSahneStage(id: "sen", personName: "Sen", character: model.activeSparkCharacter ?? .mistik, circleName: "Kod Ekibi", line: "Kaydırarak sonraki sahneye geç.", contactID: nil, personID: model.kodeID),
            KagitSahneStage(id: "ece", personName: "Ece", character: .pera, circleName: "Kod Ekibi", line: "Pera yeni poz açtı, bugün sahnesinde 3 iz var.", contactID: contactID(named: "Ece"), personID: contactID(named: "Ece")),
            KagitSahneStage(id: "arda", personName: "Arda", character: .duman, circleName: "Kod Ekibi", line: "Bugün sahnesinde iz yok.", contactID: contactID(named: "Arda"), personID: contactID(named: "Arda")),
            KagitSahneStage(id: "lara", personName: "Lara", character: .lop, circleName: "Kod Ekibi", line: "Lara ilk sahnesini açtı.", contactID: contactID(named: "Lara"), personID: contactID(named: "Lara")),
            KagitSahneStage(id: "mert", personName: "Mert", character: .sakal, circleName: "Kod Ekibi", line: "Kaydırarak sonraki sahneye geç.", contactID: contactID(named: "Mert"), personID: contactID(named: "Mert"))
        ]
    }

    private var liveStages: [KagitSahneStage] {
        var rows: [KagitSahneStage] = []
        if let mine = model.activeSparkCharacter {
            rows.append(KagitSahneStage(id: "sen", personName: "Sen", character: mine, circleName: model.alanlar.first?.name ?? "Çember", line: "Kendi sahnen.", contactID: nil, personID: model.kodeID))
        }
        for contact in model.activeContacts {
            let character = AvatarPreset(rawValue: contact.avatarPreset)?.sparkCharacter ?? .mistik
            rows.append(KagitSahneStage(
                id: contact.id,
                personName: contact.shownName,
                character: character,
                circleName: model.alanlar.first?.name ?? "Çember",
                line: "Sahnesine bak. Kaydırarak sonraki sahneye geç.",
                contactID: contact.id,
                personID: contact.id
            ))
        }
        return rows
    }

    private func shortCharacterName(_ character: SparkCharacterID) -> String {
        switch character {
        case .mistik: return "Mıstık"
        case .pera: return "Pera"
        case .duman: return "Duman"
        case .lop: return "Löp"
        case .kaptan: return "Kaptan"
        case .minder: return "Çorapzade"
        case .sakal: return "Sakal"
        }
    }

    private func contactID(named name: String) -> String? {
        model.contacts.first(where: { $0.shownName == name })?.id
    }

    private func step(_ delta: Int) {
        guard !stages.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + stages.count) % stages.count
    }

    private func openYaz(_ stage: KagitSahneStage) {
        if let id = stage.contactID, let contact = model.contacts.first(where: { $0.id == id }) {
            yazContact = contact
        } else {
            model.toast = "Bu sahne için sohbet yok"
        }
    }

    private func openStage() {
        model.openSahneCorner(picked)
    }
}

// MARK: - Sen evi (ui-07)

struct KagitSenHomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var route: SenRoute?
    @State private var showAllSettings = false
    @State private var showNote = false
    @State private var showStudio = false

    private enum SenRoute: String, Identifiable {
        case about, privacy, calls, notifications, music
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    VStack(spacing: 10) {
                        chips
                        row("Durum notu", model.ownNote.isEmpty ? "not yok" : model.ownNote) { showNote = true }
                        row("Hakkımda", "düzenle") { route = .about }
                        row("Gizlilik ve kilit", model.settings.biometricLock ? "Face ID" : "Kapalı") { route = .privacy }
                        row("Arama ve Ses İzi", model.settings.preferSpeaker ? "Hoparlör" : "Ahize") { route = .calls }
                        row("Bildirimler", model.settings.hideNotificationPreview ? "gizli" : "açık") { route = .notifications }
                        powerRow
                        row("Diğer ayarlar", "hesap, görünüm") { showAllSettings = true }
                    }
                    .padding(.horizontal, KagitSpace.gutter)
                    .padding(.top, 16)
                    .padding(.bottom, KODEChromeMetrics.tabBarClearance)
                }
            }
            .background(Kagit.paper)
            .ignoresSafeArea(edges: .top)
            .toolbar(.hidden, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(item: $route) { route in
                destination(route)
            }
        }
        .ignoresSafeArea(edges: .top)
        .sheet(isPresented: $showAllSettings) {
            SettingsHubView()
        }
        .sheet(isPresented: $showNote) {
            ProfileNotePickerSheet()
        }
        .sheet(isPresented: $showStudio) {
            SparkStoreSheet(startInStudio: true)
        }
        .sheet(isPresented: $model.showNowPlaying) {
            NavigationStack { NowPlayingSettings() }
        }
    }

    /// Sen kahramanı: kapak tam genişlik, çerçeveli yüz kapağın alt kenarına yarım biner. Seviye rozettedir.
    private var hero: some View {
        let character = model.activeSparkCharacter
        let motion = !model.pausesAmbientMotion && model.avatarAnimated(personID: model.kodeID, name: model.profile.displayName)
        return VStack(spacing: 8) {
            KagitCoverHero(
                cover: model.activeProfileCover ?? character?.defaultProfileCoverStyle,
                character: character,
                frameStyle: character.map { model.profile.frameStyle(for: $0) },
                pose: character.map { model.profile.ozelPose(for: $0) },
                level: model.questState.level,
                name: model.profile.displayName,
                coverHeight: 220,
                faceSize: 72,
                cornerRadius: 0,
                animated: motion,
                fadeToColor: Kagit.ink,
                showsSavedScene: true
            )
            Text(model.profile.displayName)
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(Kagit.ink)
            Text(heroLine)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Kagit.muted)
        }
        .padding(.bottom, 8)
    }

    private var heroLine: String {
        let handle = model.ownUsername.isEmpty ? model.profile.displayName : model.ownUsername
        let character = model.activeSparkCharacter.map(shortSenName) ?? "yüz yok"
        return "@\(handle) · \(model.profile.presence.turkishLabel) · \(character)"
    }

    private var chips: some View {
        HStack(spacing: 8) {
            chip(SparkPoints.displayText(fifths: model.sparkBalanceFifths), "Spark") {
                model.selectedTab = 2
            }
            chip(nowPlayingChip, "şimdi çalan") {
                model.showNowPlaying = true
            }
            chip("Sahne", "stüdyo") {
                showStudio = true
            }
        }
    }

    private func shortSenName(_ character: SparkCharacterID) -> String {
        switch character {
        case .mistik: return "Mıstık"
        case .pera: return "Pera"
        case .duman: return "Duman"
        case .lop: return "Löp"
        case .kaptan: return "Kaptan"
        case .minder: return "Çorapzade"
        case .sakal: return "Sakal"
        }
    }

    private var nowPlayingChip: String {
        if let title = model.profile.nowPlaying?.title, !title.isEmpty { return "♪ \(title)" }
        return "♪ —"
    }

    private func chip(_ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Kagit.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Kagit.sheet)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// ui-07’de Bildirimler’in altındaki boş kâğıt. Kahramana binmez.
    private var powerRow: some View {
        let on = model.powerSavingToggleOn
        return Button {
            model.togglePowerSaving()
        } label: {
            HStack(spacing: 10) {
                PowerSavingGlyph(size: 18, lit: on)
                Text("Güç tasarrufu")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Spacer()
                Text(on ? "Açık" : "Kapalı")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(on ? Kagit.pine : Kagit.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Kagit.sheet)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(on ? Kagit.pine.opacity(0.45) : Kagit.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sen.powerSaving")
        .accessibilityLabel(on ? "Güç tasarrufu açık" : "Güç tasarrufu kapalı")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Spacer()
                Text(detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Kagit.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Kagit.sheet)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func destination(_ route: SenRoute) -> some View {
        switch route {
        case .about: IdentityProfileSettings()
        case .privacy: PrivacySettings()
        case .calls: CallRadioSettings()
        case .notifications: NotificationSettings()
        case .music: NowPlayingSettings()
        }
    }
}
