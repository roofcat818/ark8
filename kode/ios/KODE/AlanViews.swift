import SwiftUI
import UIKit
import KODECore

struct AlanlarView: View {
    @EnvironmentObject var model: AppModel
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var selectedAlanID: String?
    @State private var selectedRoomID: String?
    @State private var showMembers = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        if sizeClass == .regular {
            iPadColumns
        } else {
            NavigationStack {
                alanList
            }
        }
    }

    private var iPadColumns: some View {
        HStack(spacing: 0) {
            NavigationStack { alanList }
                .frame(width: 280)
            Divider().overlay(model.palette.hairline)
            if let selectedAlanID {
                AlanDetailView(alanID: selectedAlanID, selectedRoomID: $selectedRoomID, embedsRoomNavigation: false)
                    .frame(width: 340)
                Divider().overlay(model.palette.hairline)
                if let selectedRoomID {
                    AlanRoomChatScreen(alanID: selectedAlanID, roomID: selectedRoomID, showsMemberToggle: true, showMembers: $showMembers)
                } else {
                    KODEEmptyState(icon: "number", title: "Bir oda seçin", detail: "Metin odası burada açılır.")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(model.palette.background)
                }
                if showMembers, let alan = model.alanlar.first(where: { $0.id == selectedAlanID }) {
                    Divider().overlay(model.palette.hairline)
                    AlanMemberColumn(alan: alan)
                        .frame(width: 240)
                }
            } else {
                KODEEmptyState(icon: "square.grid.2x2", title: "Bir alan seçin", detail: "Odalar ve üyeler burada açılır.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(model.palette.background)
            }
        }
        .background(model.palette.background.ignoresSafeArea())
        .onChange(of: model.pendingOpenAlanID) { _, id in
            if let id { selectedAlanID = id }
        }
        .onAppear {
            if selectedAlanID == nil { selectedAlanID = model.pendingOpenAlanID ?? model.alanlar.first?.id }
            if selectedRoomID == nil { selectedRoomID = model.pendingOpenRoomID }
        }
        .onChange(of: model.pendingOpenRoomID) { _, id in
            if let id { selectedRoomID = id }
        }
    }

    private var alanList: some View {
        Group {
            if model.alanlar.isEmpty {
                KODEEmptyState(
                    icon: "square.grid.2x2",
                    title: "Henüz alan yok",
                    detail: "Odaları olan küçük bir topluluk kurun veya davet bağlantısıyla katılın.",
                    actionTitle: "Alan oluştur",
                    action: { showCreate = true }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(model.palette.background)
            } else {
                List {
                    Section("Alanların") {
                        ForEach(model.alanlar) { alan in
                            if sizeClass == .regular {
                                Button {
                                    selectedAlanID = alan.id
                                    selectedRoomID = nil
                                } label: { alanRow(alan) }
                                .buttonStyle(.plain)
                            } else {
                                NavigationLink {
                                    AlanDetailView(alanID: alan.id)
                                } label: {
                                    alanRow(alan)
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .kodeScrollChrome()
            }
        }
        .background(model.palette.background)
        .navigationTitle("Alanlar")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { AccountAvatarButton() }
        }
        .refreshable { model.watchSocialMailboxes() }
        .onChange(of: model.pendingOpenAlanID) { _, id in
            if sizeClass == .regular, let id { selectedAlanID = id }
        }
        .navigationDestination(isPresented: Binding(
            get: { sizeClass != .regular && model.pendingOpenAlanID != nil },
            set: { if !$0 { model.pendingOpenAlanID = nil } }
        )) {
            if let id = model.pendingOpenAlanID {
                AlanDetailView(alanID: id)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Alan oluştur") { showCreate = true }
                    Button("Bağlantı ile katıl") { showJoin = true }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .alert("Yeni alan", isPresented: $showCreate) {
            TextField("Alan adı", text: $nameDraft)
            Button("Oluştur") {
                model.createAlan(name: nameDraft)
                nameDraft = ""
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .alert("Alana katıl", isPresented: $showJoin) {
            TextField("Davet bağlantısı", text: $codeDraft)
            Button("Katıl") {
                model.joinAlan(code: codeDraft)
                codeDraft = ""
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private func alanRow(_ alan: KodeAlan) -> some View {
        HStack(spacing: 12) {
            Text(String(alan.name.prefix(1)).uppercased())
                .font(KODEType.headline)
                .foregroundStyle(model.palette.onAccent)
                .frame(width: 44, height: 44)
                .background(model.palette.accent)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(alan.name).foregroundStyle(model.palette.text)
                Text("\(alan.members.count) üye · \(alan.rooms.count) oda")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
        }
        .listRowBackground(model.palette.surface)
    }
}

struct AlanDetailView: View {
    @EnvironmentObject var model: AppModel
    let alanID: String
    var selectedRoomID: Binding<String?>? = nil
    var embedsRoomNavigation = true
    @State private var roomName = ""
    @State private var showRoom = false
    @State private var selectedMember: GroupMember?
    @State private var pendingKick: GroupMember?
    @State private var summaries: [String: RosterSummary] = [:]

    var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }

    var body: some View {
        ScrollView {
            if let alan {
                VStack(alignment: .leading, spacing: 16) {
                    header(alan)
                    KODEGroupedCard(title: "Metin odaları") {
                        VStack(spacing: 0) {
                            ForEach(alan.rooms) { room in
                                textRoomRow(alan: alan, room: room)
                                KODEHairline()
                            }
                            if alan.rooms.count < KodeLimits.roomsPerAlanMax, isAdmin(alan) {
                                Button("Oda ekle") { showRoom = true }
                                    .padding(14)
                            }
                        }
                    }
                    KODEGroupedCard(title: "Ses odaları") {
                        VStack(spacing: 0) {
                            ForEach(alan.rooms) { room in
                                voiceRoomBlock(alan: alan, room: room)
                                KODEHairline()
                            }
                        }
                    }
                    KODEGroupedCard(title: "Yönetici") {
                        VStack(spacing: 0) {
                            ForEach(alan.members.filter { $0.role == .admin }) { member in
                                memberRow(member, alan: alan)
                                KODEHairline()
                            }
                        }
                    }
                    KODEGroupedCard(title: "Çevrimiçi") {
                        VStack(spacing: 0) {
                            ForEach(alan.members.filter { $0.role != .admin }) { member in
                                memberRow(member, alan: alan)
                                KODEHairline()
                            }
                        }
                    }
                    ShareLink(item: model.alanShareLink(alan)) {
                        Label("Davet bağlantısını paylaş", systemImage: "square.and.arrow.up")
                            .font(KODEType.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.vertical, 12)
            }
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle(alan?.name ?? "Alan")
        .navigationBarTitleDisplayMode(.inline)
        .kodeScrollChrome()
        .task(id: alanID) {
            await refreshSummaries()
        }
        .sheet(item: $selectedMember) { member in
            NavigationStack {
                VStack(spacing: 12) {
                    KAvatar(name: member.displayName, size: 72)
                    Text(member.displayName).font(.title3.weight(.semibold))
                    Text(member.role.turkishLabel).foregroundStyle(model.palette.secondary)
                    Text(model.memberActivity(for: member))
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                }
                .padding(24)
                .navigationTitle("Üye")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { selectedMember = nil } } }
            }
            .presentationDetents([.medium])
        }
        .confirmationDialog("Üyeyi çıkar", isPresented: Binding(get: { pendingKick != nil }, set: { if !$0 { pendingKick = nil } }), titleVisibility: .visible) {
            Button("Çıkar", role: .destructive) {
                if let member = pendingKick, let alan { model.kickAlanMember(member.id, alan: alan) }
                pendingKick = nil
            }
            Button("Vazgeç", role: .cancel) { pendingKick = nil }
        }
        .navigationDestination(isPresented: Binding(
            get: {
                guard embedsRoomNavigation, let roomID = model.pendingOpenRoomID else { return false }
                return model.alanlar.first(where: { $0.id == alanID })?.rooms.contains(where: { $0.id == roomID }) == true
            },
            set: { if !$0 { model.pendingOpenRoomID = nil } }
        )) {
            if let roomID = model.pendingOpenRoomID {
                AlanRoomChatScreen(alanID: alanID, roomID: roomID)
            }
        }
        .alert("Yeni oda", isPresented: $showRoom) {
            TextField("Oda adı", text: $roomName)
            Button("Ekle") {
                model.addAlanRoom(alanID: alanID, name: roomName)
                roomName = ""
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private func header(_ alan: KodeAlan) -> some View {
        HStack(spacing: 12) {
            Text(String(alan.name.prefix(1)).uppercased())
                .font(.title2.weight(.bold))
                .foregroundStyle(model.palette.onAccent)
                .frame(width: 52, height: 52)
                .background(model.palette.accent)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(alan.name).font(KODEType.title).foregroundStyle(model.palette.text)
                Text("\(alan.members.count) üye")
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
    }

    private func textRoomRow(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        Button {
            if let selectedRoomID {
                selectedRoomID.wrappedValue = room.id
            } else {
                model.pendingOpenRoomID = room.id
            }
        } label: {
            HStack(spacing: 10) {
                Text("#")
                    .font(.headline)
                    .foregroundStyle(model.palette.secondary)
                    .frame(width: 22)
                Text(room.name)
                    .foregroundStyle(model.palette.text)
                Spacer()
                let unread = model.unreadCount(for: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id))
                if unread > 0 {
                    Text("\(unread)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(model.palette.onAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(model.palette.accent)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }

    private func voiceRoomBlock(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        let summary = summaries[room.id]
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(model.palette.accent)
                Text(room.name).foregroundStyle(model.palette.text)
                Spacer()
                Button("Sese katıl") { model.startAlanRoomCall(alan: alan, room: room) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(model.palette.accent)
                    .clipShape(Capsule())
            }
            if let summary, summary.count > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(summary.identities.prefix(6), id: \.self) { identity in
                        let name = participantName(identity, alan: alan)
                        HStack(spacing: 8) {
                            KAvatar(name: name, size: 22, speaking: model.speakingIDs.contains(identity))
                            Text(name)
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                        }
                        .padding(.leading, 18)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func memberRow(_ member: GroupMember, alan: KodeAlan) -> some View {
        Button {
            selectedMember = member
        } label: {
            HStack(spacing: 10) {
                KAvatar(name: member.displayName, size: 34, online: true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(member.displayName)
                            .foregroundStyle(member.role == .admin ? model.palette.accent : model.palette.text)
                        if member.role == .admin {
                            Image(systemName: "crown.fill")
                                .font(.caption2)
                                .foregroundStyle(model.palette.accent)
                        }
                    }
                    Text(model.memberActivity(for: member))
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if isAdmin(alan), member.id != model.kodeID {
                Button("Üyeyi çıkar", role: .destructive) { pendingKick = member }
            }
        }
    }

    private func isAdmin(_ alan: KodeAlan) -> Bool {
        alan.members.first(where: { $0.id == model.kodeID })?.role == .admin
    }

    private func participantName(_ identity: String, alan: KodeAlan) -> String {
        alan.members.first(where: { $0.id == identity })?.displayName ?? "Üye"
    }

    private func refreshSummaries() async {
        guard let alan else { return }
        for room in alan.rooms {
            summaries[room.id] = await model.refreshRoomSummary(alanID: alan.id, roomID: room.id)
        }
    }
}

struct AlanMemberColumn: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                KODEGroupedCard(title: "Yönetici") {
                    ForEach(alan.members.filter { $0.role == .admin }) { member in
                        memberLine(member)
                    }
                }
                KODEGroupedCard(title: "Çevrimiçi") {
                    ForEach(alan.members.filter { $0.role != .admin }) { member in
                        memberLine(member)
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .background(model.palette.background)
    }

    private func memberLine(_ member: GroupMember) -> some View {
        HStack(spacing: 8) {
            KAvatar(name: member.displayName, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(member.role == .admin ? model.palette.accent : model.palette.text)
                Text(model.memberActivity(for: member))
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct AlanRoomChatScreen: View {
    @EnvironmentObject var model: AppModel
    let alanID: String
    let roomID: String
    var showsMemberToggle = false
    var showMembers: Binding<Bool>? = nil
    @State private var voiceRoom: KodeAlanRoom?
    @State private var voiceCount = 0
    @State private var showInfo = false
    @State private var draft = ""
    @State private var replyTo: ChatMessage?
    @FocusState private var composerFocused: Bool

    var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }
    var room: KodeAlanRoom? { alan?.rooms.first(where: { $0.id == roomID }) }
    var threadID: String { CallChrome.alanRoomContactID(alanID: alanID, roomID: roomID) }

    var body: some View {
        if let alan, let room {
            VStack(spacing: 0) {
                header(alan: alan, room: room)
                pinnedStrip
                if let voiceRoom, voiceCount > 0 {
                    voiceBanner(alan: alan, room: voiceRoom, count: voiceCount)
                }
                messageList(alan: alan)
                if let line = model.typingPreview(for: threadID) {
                    HStack(spacing: 8) {
                        KAvatar(name: "D", size: 18)
                        Text(line)
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                }
                composer(room: room, alan: alan)
            }
            .background(model.palette.background)
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .onAppear {
                model.activeChatID = threadID
                model.markChatRead(threadID)
                if draft.isEmpty { draft = model.chatDrafts[threadID] ?? "" }
                model.requestHistoryIfNeeded(
                    threadID: threadID,
                    mailbox: model.alanRoomMailbox(alan: alan, roomID: room.id),
                    key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                )
            }
            .task {
                while !Task.isCancelled {
                    var found: (KodeAlanRoom, Int)?
                    for candidate in alan.rooms {
                        if let summary = await model.refreshRoomSummary(alanID: alan.id, roomID: candidate.id), summary.count > 0 {
                            found = (candidate, summary.count)
                            break
                        }
                    }
                    voiceRoom = found?.0
                    voiceCount = found?.1 ?? 0
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                }
            }
            .sheet(isPresented: $showInfo) {
                ThreadSettingsSheet(threadID: threadID, members: alan.members, retention: room.retention, shareHistory: room.shareHistory)
            }
        } else {
            KODEEmptyState(icon: "number", title: "Oda bulunamadı", detail: "Bu oda artık bu cihazda yok.")
        }
    }

    private func header(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 10) {
            if !showsMemberToggle {
                Button { model.pendingOpenRoomID = nil } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline)
                        .foregroundStyle(model.palette.text)
                        .frame(width: 32, height: 32)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("# \(room.name)")
                    .font(.headline)
                    .foregroundStyle(model.palette.text)
                Text("\(alan.name) · \(alan.members.count) üye")
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
            if showsMemberToggle {
                Button {
                    showMembers?.wrappedValue.toggle()
                } label: {
                    Image(systemName: "person.2")
                        .foregroundStyle(model.palette.text)
                }
                .accessibilityLabel("Üye listesi")
            }
            Button { showInfo = true } label: {
                Image(systemName: "info.circle")
                    .foregroundStyle(model.palette.text)
            }
            .accessibilityLabel("Oda bilgisi")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private var pinnedStrip: some View {
        let pins = model.pinnedThreadMessages[threadID] ?? []
        let pinned = pins.compactMap { id in model.messages(for: threadID).first(where: { $0.id == id }) }
        return Group {
            if let first = pinned.first {
                HStack(spacing: 8) {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(model.palette.accent)
                    Text(first.text)
                        .font(.caption)
                        .foregroundStyle(model.palette.text)
                        .lineLimit(1)
                    Spacer()
                    if pinned.count > 1 {
                        Text("\(pinned.count)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(model.palette.surface)
            }
        }
    }

    private func voiceBanner(alan: KodeAlan, room: KodeAlanRoom, count: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.wave.2.fill")
                .foregroundStyle(model.palette.accent)
            Text("\(room.name) · \(count) kişi")
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.text)
            Spacer()
            Button("Katıl") { model.startAlanRoomCall(alan: alan, room: room) }
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.onAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(model.palette.accent)
                .clipShape(Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(model.palette.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func messageList(alan: KodeAlan) -> some View {
        let thread = model.messages(for: threadID)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(thread.enumerated()), id: \.element.id) { index, message in
                        roomBubble(message, alan: alan, collapsed: isCollapsed(thread, at: index))
                            .id(message.id)
                    }
                    ChatBottomAnchor()
                }
                .padding(12)
            }
            .onAppear { ChatScroll.scrollToBottom(proxy) }
        }
    }

    private func isCollapsed(_ thread: [ChatMessage], at index: Int) -> Bool {
        guard index > 0 else { return false }
        let current = senderID(thread[index])
        let previous = senderID(thread[index - 1])
        return current == previous && thread[index].createdAt.timeIntervalSince(thread[index - 1].createdAt) < 300
    }

    private func senderID(_ message: ChatMessage) -> String {
        if message.outgoing { return model.kodeID }
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        return meta?.senderID ?? message.id
    }

    private func roomBubble(_ message: ChatMessage, alan: KodeAlan, collapsed: Bool) -> some View {
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        let sender = message.outgoing ? (model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName) : (meta?.senderName ?? "Üye")
        let member = alan.members.first(where: { $0.id == (meta?.senderID ?? (message.outgoing ? model.kodeID : "")) })
        let admin = member?.role == .admin
        return HStack(alignment: .top, spacing: 10) {
            if collapsed {
                Color.clear.frame(width: 36, height: 1)
            } else {
                KAvatar(name: sender, size: 36)
            }
            VStack(alignment: .leading, spacing: 4) {
                if !collapsed {
                    HStack(spacing: 6) {
                        Text(sender)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(admin ? model.palette.accent : model.palette.text)
                        if admin {
                            Image(systemName: "crown.fill")
                                .font(.caption2)
                                .foregroundStyle(model.palette.accent)
                        }
                        Text(Self.time(message.createdAt))
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                Text(message.text)
                    .font(.system(size: model.settings.fontSize))
                    .foregroundStyle(model.palette.text)
            }
            Spacer(minLength: 12)
        }
        .padding(.vertical, collapsed ? 2 : 8)
        .contextMenu {
            Button("Yanıtla") { replyTo = message }
            Button("Sabitle") { model.togglePinnedThreadMessage(message.id, threadID: threadID) }
            Button("Kopyala") { UIPasteboard.general.string = message.text }
        }
    }

    private func composer(room: KodeAlanRoom, alan: KodeAlan) -> some View {
        HStack(spacing: 8) {
            Button { composerFocused = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            TextField("#\(room.name) kanalına yaz…", text: $draft, axis: .vertical)
                .focused($composerFocused)
            Button {
                model.sendAlanRoomText(draft, alan: alan, room: room, replyTo: replyTo?.id)
                draft = ""
                replyTo = nil
            } label: {
                Image(systemName: "paperplane.fill")
                    .foregroundStyle(model.palette.accent)
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .foregroundStyle(model.palette.text)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(model.palette.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
