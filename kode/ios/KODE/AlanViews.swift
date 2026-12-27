import SwiftUI
import KODECore

struct AlanlarView: View {
    @EnvironmentObject var model: AppModel
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var selectedAlanID: String?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        if sizeClass == .regular {
            NavigationSplitView {
                alanList
            } detail: {
                if let selectedAlanID {
                    NavigationStack { AlanDetailView(alanID: selectedAlanID) }
                } else {
                    KODEEmptyState(
                        icon: "square.grid.2x2",
                        title: "Bir alan seçin",
                        detail: "Odalar ve üyeler burada açılır."
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(model.palette.background)
                }
            }
        } else {
            NavigationStack {
                alanList
            }
        }
    }

    private var alanList: some View {
            Group {
                if model.alanlar.isEmpty {
                    KODEEmptyState(
                        icon: "square.grid.2x2",
                        title: "Henüz alan yok",
                        detail: "Odaları olan küçük bir topluluk kurun veya davet koduyla katılın.",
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
                                    Button { selectedAlanID = alan.id } label: { alanRow(alan) }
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
                        Button("Kod ile katıl") { showJoin = true }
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
                TextField("Davet kodu", text: $codeDraft)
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
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
    @State private var roomName = ""
    @State private var showRoom = false

    var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }

    var body: some View {
        List {
            if let alan {
                Section("Davet") {
                    Text(alan.inviteCode).font(.headline.monospaced())
                    Text(model.alanShareLink(alan))
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                    ShareLink(item: model.alanShareLink(alan)) {
                        Label("Davet bağlantısını paylaş", systemImage: "square.and.arrow.up")
                    }
                    if alan.members.first(where: { $0.id == model.kodeID })?.role == .admin {
                        Button("Bağlantıyı yenile / iptal et") { model.rotateAlanInvite(alan) }
                    }
                    Text("\(alan.members.count)/\(KodeLimits.alanMembersMax) üye")
                        .font(.caption)
                    if alan.members.first(where: { $0.id == model.kodeID })?.role == .admin {
                        ForEach(model.contacts.filter { contact in !alan.members.contains(where: { $0.id == contact.id }) }) { contact in
                            Button("Davet et: \(contact.shownName)") {
                                model.inviteToAlan(contact, alan: alan)
                            }
                        }
                    }
                    Button("Ayrıl", role: .destructive) { model.leaveAlan(alan) }
                    if alan.members.first(where: { $0.id == model.kodeID })?.role == .admin {
                        Button("Alanı sil", role: .destructive) { model.destroyAlan(alan) }
                    }
                }
                Section("Odalar") {
                    ForEach(alan.rooms) { room in
                        AlanRoomRow(alan: alan, room: room)
                    }
                    if alan.rooms.count < KodeLimits.roomsPerAlanMax, alan.members.first(where: { $0.id == model.kodeID })?.role == .admin {
                        Button("Oda ekle") { showRoom = true }
                    }
                }
                Section("Üyeler") {
                    ForEach(alan.members) { member in
                        HStack {
                            Text(member.displayName)
                            Spacer()
                            Text(member.role.turkishLabel).font(.caption).foregroundStyle(model.palette.secondary)
                            if alan.members.first(where: { $0.id == model.kodeID })?.role == .admin, member.id != model.kodeID {
                                Button("Çıkar") { model.kickAlanMember(member.id, alan: alan) }
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle(alan?.name ?? "Alan")
        .kodeScrollChrome()
        .navigationDestination(isPresented: Binding(
            get: {
                guard let roomID = model.pendingOpenRoomID else { return false }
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
}

struct AlanRoomRow: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let room: KodeAlanRoom
    @State private var summary: RosterSummary?

    var body: some View {
        HStack(spacing: 10) {
            NavigationLink {
                AlanRoomChatScreen(alanID: alan.id, roomID: room.id)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "waveform")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(room.name)
                        if let summary, let label = CallChrome.occupancyLabel(count: summary.count) {
                            HStack(spacing: 4) {
                                ForEach(summary.identities.prefix(4), id: \.self) { identity in
                                    Circle()
                                        .fill(model.palette.elevated)
                                        .frame(width: 18, height: 18)
                                        .overlay(Text(String(identity.prefix(1)).uppercased()).font(.system(size: 9, weight: .semibold)))
                                }
                                Text(label)
                                    .font(.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                        }
                    }
                }
            }
            Spacer()
            EmptyView()
        }
        .contextMenu {
            ShareLink(item: model.alanShareLink(alan)) { Text("Davet linki") }
            Button("Sessize al") { model.muteChat(CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id), option: "forever") }
            Button("Ayrıl", role: .destructive) { model.leaveAlan(alan) }
        }
        .task {
            summary = await model.refreshRoomSummary(alanID: alan.id, roomID: room.id)
        }
    }
}

struct AlanRoomChatScreen: View {
    @EnvironmentObject var model: AppModel
    let alanID: String
    let roomID: String
    @State private var summary: RosterSummary?
    @State private var showSettings = false

    var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }
    var room: KodeAlanRoom? { alan?.rooms.first(where: { $0.id == roomID }) }
    var threadID: String { CallChrome.alanRoomContactID(alanID: alanID, roomID: roomID) }
    var isAdmin: Bool { alan?.members.first(where: { $0.id == model.kodeID })?.role == .admin }

    var body: some View {
        if let alan, let room {
            ThreadChatScreen(
                threadID: threadID,
                title: "# \(room.name)",
                subtitle: alan.name,
                members: alan.members,
                mailbox: model.alanRoomMailbox(alan: alan, roomID: room.id),
                key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id),
                headerAccessory: AnyView(roomStrip(alan: alan, room: room)),
                onSend: { text, reply, gif in
                    model.sendAlanRoomText(text, alan: alan, room: room, replyTo: reply, gif: gif)
                }
            )
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text("# \(room.name)").font(.headline)
                        Text(alan.name).font(.caption2).foregroundStyle(model.palette.secondary)
                    }
                }
                if isAdmin {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                ThreadSettingsSheet(threadID: threadID, members: alan.members, retention: room.retention, shareHistory: room.shareHistory)
            }
            .task {
                while !Task.isCancelled {
                    summary = await model.refreshRoomSummary(alanID: alan.id, roomID: room.id)
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ShareLink(item: model.alanShareLink(alan)) { Text("Davet linki") }
                        Button("Ayarlar") { showSettings = true }
                        Button("Sessize al") { model.muteChat(threadID, option: "forever") }
                        Button("Sohbeti temizle", role: .destructive) { model.clearThread(threadID) }
                        Button("Ayrıl", role: .destructive) { model.leaveAlan(alan) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Oda seçenekleri")
                }
            }
        } else {
            KODEEmptyState(icon: "waveform", title: "Oda bulunamadı", detail: "Bu oda artık bu cihazda yok.")
        }
    }

    private func roomStrip(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 8) {
            MemberAvatarStack(members: alan.members)
            Text(CallChrome.occupancyLabel(count: summary?.count ?? 0) ?? "0 kişi içeride")
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
            Spacer()
            Button("Sese katıl") { model.startAlanRoomCall(alan: alan, room: room) }
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, KODESpace.md)
        .padding(.vertical, 8)
        .background(model.palette.surface)
    }
}
