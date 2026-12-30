import SwiftUI
import KODECore

private struct SparkHelperEntry: Identifiable {
    let id = UUID()
    var cmd: String
    var reply: String
    var card: SparkHelperCardKind = .none
}

private enum SparkHelperCardKind: Equatable {
    case none
    case loading
    case quests
    case invite
    case tables([SparkHelperTable])
    case online
    case store(String)
    case stories
    case status
    case help
}

private struct SparkHelperStoryTarget: Identifiable {
    let id: String
}

struct SparkHelperChatView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draftBridge = ChatDraftBridge()
    @State private var composerEmpty = true
    @State private var suggestionDraft = ""
    @State private var log: [SparkHelperEntry] = []
    @State private var pendingAdminCommand: String?
    @State private var showAlanPick = false
    @State private var confirmMemberID: String?
    @State private var confirmAlanID: String?
    @State private var confirmText = ""
    @State private var sparkStep: SparkAdminStep = .commands
    @State private var pendingMemberName = ""
    @State private var chatContactID: String?
    @State private var profileContact: Contact?
    @State private var pendingProfileChatID: String?
    @State private var profileOpen = false
    @State private var storyTarget: SparkHelperStoryTarget?
    @State private var scroll = ChatScrollState()
    @State private var scrollPositionID: String?
    @State private var keyboardScrollTick = 0

    private enum SparkAdminStep: Equatable {
        case commands
        case roomAlans
        case adminAlans
        case adminMembers(String)
    }

    private var voice: SparkHelperVoice {
        SparkHelperVoice.from(character: model.activeSparkCharacter)
    }

    private var isAdmin: Bool { !model.adminAlanlar().isEmpty }

    private var chipItems: [(cmd: String, label: String)] {
        var items = SparkHelper.commands.filter { $0.cmd != "/alan-davet" || !model.invitableAlanlar().isEmpty }
        if isAdmin { items += SparkHelper.adminCommands }
        return items
    }

    var body: some View {
        KozConversationScaffold {
            helperHeader
        } content: {
            transcript
        } composer: {
            VStack(spacing: 0) {
                suggestionBar
                composer
            }
        }
        .background(KozBackdrop())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .background(KODESwipeBack())
        .kodeInteractiveSwipeBack { dismiss() }
        .onAppear { model.enterConversationChrome("bot") }
        .onDisappear { model.leaveConversationChrome("bot") }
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
                append(SparkHelper.botName, "Tamam, yönetici işlemini iptal ettim.")
                confirmMemberID = nil
                confirmAlanID = nil
            }
            Button("Onayla") { confirmAdmin() }
        } message: {
            Text(confirmText)
        }
        .alanInviteHost()
        .background { profileHost }
        .background { storyHost }
        .navigationDestination(isPresented: Binding(
            get: { chatContactID != nil },
            set: { if !$0 { chatContactID = nil } }
        )) {
            chatDestination
        }
    }

    // MARK: Layout

    private var helperHeader: some View {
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
            KodeBotAvatar(size: 28)
            Text(SparkHelper.botName)
                .font(KozFont.heading(16))
                .foregroundStyle(Koz.paper)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    stepContent
                    ChatBottomAnchor()
                }
                .scrollTargetLayout()
                .padding(16)
            }
            .kozChatKeyboardDismiss()
            .chatBottomPin(
                lastID: log.last?.id.uuidString,
                lastOutgoing: true,
                keyboardTick: keyboardScrollTick,
                proxy: proxy,
                follow: $scroll.follow,
                pendingNew: $scroll.pendingNew,
                positionID: $scrollPositionID
            )
            .kodeScrollChrome(unread: scroll.pendingNew, chat: true, awayFromLatest: !scroll.follow)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                if scroll.follow { keyboardScrollTick += 1 }
            }
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch sparkStep {
        case .commands:
            welcomeCard
            ForEach(log) { entry in
                entryView(entry)
                    .id(entry.id.uuidString)
            }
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
        }
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                KodeBotAvatar(size: 44)
                Text(SparkHelper.welcome(voice))
                    .font(KozFont.body(14.5, relativeTo: .subheadline))
                    .foregroundStyle(Koz.paper)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SparkHelperChipCloud(items: chipItems) { ask($0) }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kozCard(radius: 20, folded: true)
    }

    private func entryView(_ entry: SparkHelperEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.cmd)
                .font(KozFont.mono(11.5, weight: .semibold))
                .foregroundStyle(Koz.bubbleMineText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Koz.fold(10, sharp: 4).fill(Koz.mineGradient))
            KODEEmojiText(entry.reply, size: 14.5, relativeTo: .subheadline)
                .font(KozFont.body(14.5, relativeTo: .subheadline))
                .foregroundStyle(Koz.paper)
                .fixedSize(horizontal: false, vertical: true)
            cardView(entry.card)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kozCard(radius: 20, folded: true)
    }

    @ViewBuilder
    private func cardView(_ card: SparkHelperCardKind) -> some View {
        switch card {
        case .none:
            EmptyView()
        case .loading:
            ProgressView().tint(Koz.ember)
        case .quests:
            SparkHelperQuestsCard()
        case .invite:
            SparkHelperInviteCard()
        case .tables(let tables):
            SparkHelperTablesCard(tables: tables)
        case .online:
            SparkHelperOnlineCard(onChat: { openChat($0.id) }, onProfile: { profileOpen = true; profileContact = $0 })
        case .store(let query):
            SparkHelperStoreCard(targetQuery: query)
        case .stories:
            SparkHelperStoriesCard { storyTarget = SparkHelperStoryTarget(id: $0) }
        case .status:
            SparkHelperStatusCard { saveStatus($0, cmd: SparkHelper.botName) }
        case .help:
            SparkHelperChipCloud(items: chipItems) { ask($0) }
        }
    }

    @ViewBuilder
    private var suggestionBar: some View {
        let items = SparkHelperIntent.suggestions(
            for: suggestionDraft,
            includeAdmin: isAdmin,
            includeInvite: !model.invitableAlanlar().isEmpty
        )
        if !items.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(items, id: \.cmd) { item in
                        SparkHelperChip(cmd: item.cmd, label: item.label) { ask(item.cmd) }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
    }

    private var composer: some View {
        let empty = composerEmpty
        return HStack(spacing: 8) {
            IsolatedChatTextField(
                placeholder: "Bir şey sor ya da / yaz",
                vertical: false,
                seed: "",
                bridge: draftBridge,
                disablePredictive: true,
                onChange: { value in
                    let nextEmpty = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    if nextEmpty != composerEmpty { composerEmpty = nextEmpty }
                    let oldCmds = SparkHelperIntent.suggestions(for: suggestionDraft, includeAdmin: isAdmin, includeInvite: !model.invitableAlanlar().isEmpty).map(\.cmd)
                    let newCmds = SparkHelperIntent.suggestions(for: value, includeAdmin: isAdmin, includeInvite: !model.invitableAlanlar().isEmpty).map(\.cmd)
                    if oldCmds != newCmds { suggestionDraft = value }
                }
            )
                .font(KozFont.body(15))
                .foregroundStyle(Koz.paper)
                .tint(Koz.ember)
                .submitLabel(.send)
                .onSubmit { ask(draftBridge.text) }
                .padding(.horizontal, 14)
                .frame(minHeight: 42)
                .background(Capsule().fill(Koz.layer))
                .overlay(Capsule().stroke(Koz.line, lineWidth: 1))
            KozIconButton(icon: "arrow.up", label: "Sor", side: 42, filled: true) { ask(draftBridge.text) }
                .disabled(empty)
                .opacity(empty ? 0.45 : 1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: Destinations

    private var profileHost: some View {
        Color.clear
            .sheet(item: $profileContact, onDismiss: {
                profileOpen = false
                if let id = pendingProfileChatID {
                    pendingProfileChatID = nil
                    openChat(id)
                }
            }) { contact in
                KozPersonCard(personID: contact.id, name: contact.shownName)
                    .environmentObject(model)
            }
            .onChange(of: model.pendingOpenChatID) { _, newID in
                // The profile card asks the root list to open a chat; route it here instead.
                guard profileOpen, let newID else { return }
                pendingProfileChatID = newID
                DispatchQueue.main.async { model.pendingOpenChatID = nil }
            }
    }

    private var storyHost: some View {
        Color.clear
            .fullScreenCover(item: $storyTarget) { target in
                StoryViewer(startID: target.id)
                    .environmentObject(model)
            }
    }

    @ViewBuilder
    private var chatDestination: some View {
        if let id = chatContactID, let contact = model.contacts.first(where: { $0.id == id }) {
            ChatScreen(contact: contact, onLeave: {
                chatContactID = nil
                model.activeChatID = nil
            })
            .id(contact.id)
        }
    }

    private func openChat(_ id: String) {
        model.unhideChat(for: id)
        KODEKeyboard.dismiss()
        chatContactID = id
    }

    // MARK: Admin pickers

    private func commandRow(_ cmd: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(cmd)
                    .font(KozFont.body(12, weight: .bold, relativeTo: .caption))
                    .foregroundStyle(Koz.ember)
                Text(label)
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                Spacer()
            }
            .padding(12)
            .kozCard(radius: 14, folded: true)
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func alanPickList(title: String, onPick: @escaping (KodeAlan) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            backButton { sparkStep = .commands }
            KozLabel(text: title)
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
            KozLabel(text: alan?.name ?? "Üyeler")
            if members.isEmpty {
                Text("Yönetici yapılabilecek üye yok.")
                    .font(KozFont.body(14.5, relativeTo: .subheadline))
                    .foregroundStyle(Koz.muted)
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

    private func backButton(action: @escaping () -> Void) -> some View {
        Button("Geri", action: action)
            .font(KozFont.body(14.5, weight: .semibold, relativeTo: .subheadline))
            .foregroundStyle(Koz.ember)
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
            append("/oda-ac", "\(alan.name) Alan'ında \(roomName) hazır!")
        } else {
            append("/oda-ac", model.toast ?? "Odayı açamadım.")
        }
        sparkStep = .commands
    }

    private func confirmAdmin() {
        guard let memberID = confirmMemberID, let alanID = confirmAlanID else { return }
        model.setAlanMemberRole(memberID, alanID: alanID, role: .admin)
        let member = model.alanlar.first(where: { $0.id == alanID })?.members.first(where: { $0.id == memberID })
        if member?.role == .admin {
            model.toast = "\(member?.displayName ?? pendingMemberName) yönetici yapıldı"
            append(SparkHelper.botName, "\(member?.displayName ?? "Üye") artık yönetici!")
        } else {
            append(SparkHelper.botName, "Yönetici yapamadım, bir daha deneyelim mi?")
        }
        confirmMemberID = nil
        confirmAlanID = nil
        sparkStep = .commands
    }

    // MARK: Commands

    @discardableResult
    private func append(_ cmd: String, _ reply: String, card: SparkHelperCardKind = .none) -> UUID {
        let entry = SparkHelperEntry(cmd: cmd, reply: reply, card: card)
        log.append(entry)
        return entry.id
    }

    private func update(_ id: UUID, reply: String, card: SparkHelperCardKind) {
        guard let index = log.firstIndex(where: { $0.id == id }) else { return }
        log[index].reply = reply
        log[index].card = card
    }

    private func replyText(_ command: String) -> String {
        SparkHelper.reply(for: command, voice: voice, context: model.sparkHelperSnapshot())
    }

    private func ask(_ raw: String) {
        let cmd = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        draftBridge.replace("")
        composerEmpty = true
        suggestionDraft = ""
        sparkStep = .commands
        scroll.follow = true
        scroll.pendingNew = 0

        if SparkHelper.asksForSummary(cmd) {
            append(cmd, SparkHelper.reply(command: cmd, voice: voice, context: SparkHelperContext()))
            return
        }
        let lower = cmd.lowercased()
        if lower.hasPrefix("yeni oda aç") || lower.hasPrefix("yeni oda ac")
            || lower.hasSuffix(" yönetici yap") || lower.hasSuffix(" yonetici yap") {
            applyAdminCommand(cmd, alanID: nil)
            return
        }
        guard let request = SparkHelperIntent.resolve(cmd) else {
            append(cmd, SparkHelper.reply(command: cmd, voice: voice, context: SparkHelperContext()), card: .help)
            return
        }
        run(request, cmd: cmd)
    }

    private func run(_ request: SparkHelperRequest, cmd: String) {
        switch request.command {
        case "/gorevler":
            let id = append(cmd, replyText(request.command), card: .quests)
            Task { @MainActor in
                await model.refreshQuestState()
                update(id, reply: replyText("/gorevler"), card: .quests)
            }
        case "/alan-davet":
            append(cmd, replyText(request.command), card: .invite)
        case "/masa-durumu":
            loadTables(cmd)
        case "/kim-cevrimici":
            append(cmd, replyText(request.command), card: .online)
        case "/magaza":
            let query = request.argument
            let id = append(cmd, replyText(request.command), card: .store(query))
            Task { @MainActor in
                await model.refreshSparkStore()
                update(id, reply: replyText("/magaza"), card: .store(query))
            }
        case "/hikaye":
            loadStories(cmd)
        case "/durum":
            if request.argument.isEmpty {
                append(cmd, replyText(request.command), card: .status)
            } else {
                saveStatus(request.argument, cmd: cmd)
            }
        case "/oda-ac":
            runAdmin(request, cmd: cmd, legacy: "yeni oda aç \(request.argument)", step: .roomAlans)
        case "/yonetici-yap":
            runAdmin(request, cmd: cmd, legacy: "\(request.argument) yönetici yap", step: .adminAlans)
        case "/yardim":
            append(cmd, replyText(request.command), card: .help)
        default:
            append(cmd, replyText(request.command))
        }
    }

    private func runAdmin(_ request: SparkHelperRequest, cmd: String, legacy: String, step: SparkAdminStep) {
        guard isAdmin else {
            append(cmd, SparkHelper.noAdminReply(voice))
            return
        }
        if request.argument.isEmpty {
            KODEKeyboard.dismiss()
            sparkStep = step
        } else {
            applyAdminCommand(legacy, alanID: nil)
        }
    }

    private func loadTables(_ cmd: String) {
        guard !model.alanlar.isEmpty else {
            append(cmd, replyText("/masa-durumu"))
            return
        }
        let id = append(cmd, SparkHelper.line("Masalara bakıyorum…", voice: voice), card: .loading)
        Task { @MainActor in
            let tables = await model.refreshSparkHelperTables()
            let text: String
            if tables.isEmpty {
                text = replyText("/masa-durumu")
            } else {
                text = SparkHelper.line("\(tables.count) dolu masa var. İstediğine oturabilirsin!", voice: voice)
            }
            update(id, reply: text, card: .tables(tables))
        }
    }

    private func loadStories(_ cmd: String) {
        let id = append(cmd, replyText("/hikaye"), card: .stories)
        Task { @MainActor in
            await model.refreshFeed()
            update(id, reply: replyText("/hikaye"), card: .stories)
        }
    }

    private func saveStatus(_ note: String, cmd: String) {
        let saved = model.setSparkHelperStatus(note)
        append(cmd, SparkHelper.statusSaved(saved, voice: voice))
    }

    private func applyAdminCommand(_ cmd: String, alanID: String?) {
        guard let result = model.sparkAdminCommandReply(cmd, alanID: alanID) else { return }
        if result.pickAlan {
            pendingAdminCommand = cmd
            showAlanPick = true
            append(cmd, result.reply)
            return
        }
        if let memberID = result.confirmMemberID, let confirmAlan = result.confirmAlanID {
            confirmMemberID = memberID
            confirmAlanID = confirmAlan
            confirmText = result.reply
            pendingAdminCommand = nil
            append(cmd, result.reply)
            return
        }
        append(cmd, result.reply)
        pendingAdminCommand = nil
    }
}
