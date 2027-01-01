import SwiftUI
import UIKit
import WebRTC
import KODECore

enum AlanSahneTheme {
    static var background: Color { Koz.ink }
    static var surface: Color { Koz.surface }
    static var elevated: Color { Koz.layer }
    static var hairline: Color { Koz.line }
    static var accent: Color { Koz.ember }
    static var text: Color { Koz.paper }
    static var secondary: Color { Koz.muted }
    static var danger: Color { Koz.danger }
}

func alanRoomDisplayName(_ name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let first = trimmed.first else { return "Oda" }
    return String(first).uppercased() + trimmed.dropFirst()
}

struct AlanCanliSahneView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var keyboard = KODEKeyboardGate.shared
    @State private var selectedAlanID: String?
    @State private var selectedRoomID: String?
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var showSettings = false
    @State private var showAlanKodi = false
    @State private var showMembers = false
    @State private var showRooms = false
    @State private var showInvite = false
    @State private var showOverview = false
    @State private var showAddRoom = false
    @State private var roomName = ""
    @State private var voicePresence: [String: Int] = [:]
    @State private var masaSummaries: [String: RosterSummary] = [:]
    @State private var openedVoiceRoomID: String?

    private var alan: KodeAlan? {
        if let selectedAlanID {
            return model.alanlar.first(where: { $0.id == selectedAlanID })
        }
        return model.alanlar.first
    }

    private var room: KodeAlanRoom? {
        guard let alan else { return nil }
        if let selectedRoomID, let match = alan.chatRooms.first(where: { $0.id == selectedRoomID }) {
            return match
        }
        return alan.chatRooms.first ?? alan.rooms.first
    }

    var body: some View {
        sahneRoot
        .kodeTabRoot()
        .onAppear {
            syncSelection()
            syncAlanRoomChrome()
            if let id = model.pendingAlanInviteID {
                selectedAlanID = id
                showInvite = true
                model.pendingAlanInviteID = nil
            }
        }
        .onDisappear {
            model.leaveConversationChrome("alan-sahne")
        }
        .onChange(of: model.alanlar.map(\.id)) { old, new in
            syncSelection()
            if let added = new.first(where: { !old.contains($0) }), !old.isEmpty {
                selectedAlanID = added
                selectedRoomID = model.alanlar.first(where: { $0.id == added })?.chatRooms.first?.id
                model.showsAlanList = false
            }
            syncAlanRoomChrome()
        }
        .onChange(of: model.alanCreateRequest) { _, _ in showCreate = true }
        .onChange(of: model.showsAlanList) { _, _ in
            KODEKeyboard.dismiss()
            syncAlanRoomChrome()
        }
        .onChange(of: model.selectedTab) { _, _ in
            syncAlanRoomChrome()
        }
        .onChange(of: model.alanListResetTick) { _, _ in
            showSettings = false
            showMembers = false
            showRooms = false
            showInvite = false
            showOverview = false
            showCreate = false
            showJoin = false
            showAddRoom = false
            KODEKeyboard.dismiss()
        }
        .onChange(of: model.pendingOpenAlanID) { _, id in
            if let id {
                selectedAlanID = id
                selectedRoomID = rememberedRoom(for: id) ?? selectedRoomID
                model.showsAlanList = false
                syncAlanRoomChrome()
            }
        }
        .onChange(of: model.pendingAlanInviteID) { _, id in
            guard let id, id == selectedAlanID || selectedAlanID == nil else { return }
            selectedAlanID = id
            showInvite = true
            model.pendingAlanInviteID = nil
        }
        .onChange(of: model.pendingOpenRoomID) { _, id in
            if let id {
                selectedRoomID = id
                model.showsAlanList = false
            }
        }
        .onChange(of: selectedRoomID) { _, id in
            KODEKeyboard.dismiss()
            if let id, let alanID = selectedAlanID { rememberRoom(alanID: alanID, roomID: id) }
        }
        .onChange(of: showSettings) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: showMembers) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: showRooms) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: showInvite) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: showOverview) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: selectedAlanID) { _, id in
            KODEKeyboard.dismiss()
            model.viewingAlanID = id
            if let id, !model.showsAlanList { model.rememberVisitedAlan(id) }
            if let alan, let preferred = alan.chatRooms.first ?? alan.rooms.first {
                if selectedRoomID == nil || alan.chatRooms.contains(where: { $0.id == selectedRoomID }) == false {
                    selectedRoomID = preferred.id
                }
            }
            if model.pendingAlanSettingsID == id {
                showSettings = true
                model.pendingAlanSettingsID = nil
            }
            if model.pendingAlanInviteID == id {
                showInvite = true
                model.pendingAlanInviteID = nil
            }
        }
        .task {
            while !Task.isCancelled {
                if model.selectedTab == 3, model.appIsActive, !RelayRegionGate.blocked {
                    await refreshPresence()
                }
                try? await Task.sleep(nanoseconds: 15_000_000_000)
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
        .alert("Yeni oda", isPresented: $showAddRoom) {
            TextField("Oda adı", text: $roomName)
            Button("Ekle") {
                if let alan { model.addAlanRoom(alanID: alan.id, name: roomName) }
                roomName = ""
            }
            Button("Vazgeç", role: .cancel) { roomName = "" }
        }
        .overlay {
            if showSettings, let alan {
                AlanSettingsView(alanID: alan.id) {
                    showSettings = false
                }
            }
        }
        .sheet(isPresented: $showAlanKodi) {
            if let alan { AlanKodiChatView(alanID: alan.id) }
        }
        .sheet(isPresented: $showMembers) {
            if let alan { AlanSahneMembersSheet(alan: alan) }
        }
        .sheet(isPresented: $showRooms) {
            if let alan { AlanSahneRoomsSheet(alan: alan, selectedRoomID: $selectedRoomID, openedVoiceRoomID: $openedVoiceRoomID) }
        }
        .sheet(isPresented: $showInvite) {
            if let alan, isAdmin(alan) { KozAlanInviteView(alan: alan) }
        }
        .sheet(isPresented: $showOverview) {
            if let alan {
                AlanGenelBakisSheet(
                    alan: alan,
                    summaries: masaSummaries,
                    selectedRoomID: $selectedRoomID
                )
            }
        }
    }

    /// Xcode 26 type-checks this tree separately from the modifier chain on `body`.
    private var sahneRoot: some View {
        ZStack {
            Kagit.paper.ignoresSafeArea()
            if model.alanlar.isEmpty {
                emptyWelcome
            } else if let alan, let room, !model.showsAlanList {
                sahneOrShare(alan: alan, room: room)
            } else {
                alanlarimList
            }
        }
    }

    private func sahneOrShare(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        VStack(spacing: 0) {
            if model.alanScreenTabOpen, model.remoteScreenShare, model.isAlanHangout {
                ScreenShareViewer(
                    peerName: model.remoteScreenSharerName,
                    embedded: true,
                    onClose: { model.alanScreenTabOpen = false },
                    onExpand: { model.showAlanScreenViewer = true }
                )
                .environmentObject(model)
            } else {
                sahne(alan: alan, room: room)
                    .task(id: alan.id) {
                        guard showsNewBadge(alan) else { return }
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        if !Task.isCancelled { model.rememberVisitedAlan(alan.id) }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Listede sağdaki sekme, açılmamış yeni Alan varsa onu, yoksa son ziyaret edilen Alan'ı gösterir.
    private func segmentAlan(_ current: KodeAlan) -> KodeAlan {
        model.showsAlanList ? (model.alanSelectorAlan ?? current) : current
    }

    private func showsNewBadge(_ item: KodeAlan) -> Bool {
        model.latestAlanIsNew && model.latestAlanID == item.id
    }

    private func alanSegmentItems(_ alan: KodeAlan) -> [KozSegmentItem<String>] {
        var items = [
            KozSegmentItem(id: "list", title: "Alanlarım", icon: "hexagon", badge: model.showsAlanList ? 0 : max(0, model.alanUnreadTotal - model.alanUnreadCount(alan))),
            KozSegmentItem(id: "alan", title: segmentAlan(alan).name, icon: "text.bubble", isNew: showsNewBadge(segmentAlan(alan)))
        ]
        if KODEFeatureFlags.screenSharingEnabled, model.remoteScreenShare, model.isAlanHangout {
            items.append(KozSegmentItem(id: "screen", title: "Ekran", icon: "rectangle.on.rectangle"))
        }
        return items
    }

    private var segmentSelection: Binding<String> {
        Binding(
            get: {
                if model.alanScreenTabOpen, model.remoteScreenShare, model.isAlanHangout { return "screen" }
                return model.showsAlanList ? "list" : "alan"
            },
            set: { tab in
                if tab == "screen" {
                    model.alanScreenTabOpen = true
                    model.showsAlanList = false
                    return
                }
                model.alanScreenTabOpen = false
                let list = tab == "list"
                if !list, model.showsAlanList, let chosen = model.alanSelectorAlan {
                    if selectedAlanID != chosen.id {
                        selectedAlanID = chosen.id
                        selectedRoomID = chosen.chatRooms.first?.id ?? chosen.rooms.first?.id
                    }
                    model.rememberVisitedAlan(chosen.id)
                }
                model.showsAlanList = list
            }
        )
    }

    private var seatedAlan: KodeAlan? {
        guard let id = model.hangoutAlanID else { return nil }
        return model.alanlar.first(where: { $0.id == id })
    }

    private var expandedAlan: KodeAlan? {
        if let seatedAlan { return seatedAlan }
        if let id = model.previewAlanMasaID {
            return model.alanlar.first(where: { $0.id == id })
        }
        return alan
    }

    private var alanlarimList: some View {
        let items = model.orderedAlanlar()
        return ScrollView {
            LazyVStack(spacing: 10) {
                HStack {
                    Text("Alanlar")
                        .font(KozFont.display(28))
                        .foregroundStyle(Koz.paper)
                    Spacer()
                    Menu {
                        Button("Alan oluştur") { showCreate = true }
                        Button("Bağlantı ile katıl") { showJoin = true }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Koz.onEmber)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Koz.emberGradient))
                    }
                    .accessibilityLabel("Alan oluştur veya katıl")
                }
                .padding(.horizontal, 2)
                ForEach(items) { item in
                    alanCard(item)
                }
            }
            .kozContentInsets()
        }
        .refreshable { await refreshPresence() }
    }

    private func openAlan(_ item: KodeAlan) {
        KODEHaptics.tap()
        selectedAlanID = item.id
        selectedRoomID = rememberedRoom(for: item.id) ?? item.chatRooms.first?.id ?? item.rooms.first?.id
        model.showsAlanList = false
        model.rememberVisitedAlan(item.id)
        syncAlanRoomChrome()
    }

    /// Room chat keeps the tab bar so Sohbetler and Ayarlar stay reachable.
    private func syncAlanRoomChrome() {
        if model.selectedTab == 3, !model.showsAlanList, !model.alanlar.isEmpty {
            model.enterConversationChrome("alan-sahne")
        } else {
            model.leaveConversationChrome("alan-sahne")
        }
    }

    private func rememberedRoom(for alanID: String) -> String? {
        let key = "kode.lastAlanRoom.\(alanID)"
        guard let id = UserDefaults.standard.string(forKey: key) else { return nil }
        guard let alan = model.alanlar.first(where: { $0.id == alanID }) else { return nil }
        return alan.chatRooms.contains(where: { $0.id == id }) ? id : nil
    }

    private func rememberRoom(alanID: String, roomID: String) {
        UserDefaults.standard.set(roomID, forKey: "kode.lastAlanRoom.\(alanID)")
    }

    private func alanPreview(_ item: KodeAlan) -> (text: String, time: String) {
        let ids = Set(item.rooms.map { CallChrome.alanRoomContactID(alanID: item.id, roomID: $0.id) })
        guard let last = model.messages.last(where: { ids.contains($0.contactID) }) else {
            return ("Henüz mesaj yok", "")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = Calendar.current.isDateInToday(last.createdAt) ? "HH:mm" : "d MMM"
        return (last.text, formatter.string(from: last.createdAt))
    }

    private func alanCard(_ item: KodeAlan) -> some View {
        let unread = model.alanUnreadCount(item)
        let seated = seatedCount(item)
        let preview = alanPreview(item)
        return VStack(spacing: 10) {
            Button { openAlan(item) } label: {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        KozAlanTile(alan: item, size: 50)
                        if seated > 0 {
                            Circle().fill(Koz.ok).frame(width: 12, height: 12)
                                .overlay(Circle().stroke(Koz.ink, lineWidth: 2))
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.name)
                                .font(KozFont.heading(17))
                                .foregroundStyle(Koz.paper)
                                .lineLimit(1)
                            if showsNewBadge(item) { KozNewBadge() }
                            if model.isAlanPinned(item.id) {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Koz.dim)
                            }
                            if model.isAlanMuted(item) {
                                Image(systemName: "bell.slash.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Koz.dim)
                            }
                        }
                        Text(preview.text)
                            .font(KozFont.body(12.5, relativeTo: .caption))
                            .foregroundStyle(Koz.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(preview.time)
                            .font(KozFont.body(11, relativeTo: .caption2))
                            .foregroundStyle(Koz.dim)
                        if unread > 0 { KozCount(count: unread) }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
        }
        .padding(12)
        .kozListRowFrame()
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(seated > 0 ? Koz.ember.opacity(0.6) : Color.clear, lineWidth: 1)
        )
        .contextMenu {
            if model.isAlanPinned(item.id) {
                Button("Sabitlemeyi kaldır") { model.unpinAlan(item.id) }
            } else {
                Button("Başa sabitle") { model.pinAlanToFront(item.id) }
            }
            Button(model.isAlanMuted(item) ? "Sesi Aç" : "Sessize Al") {
                model.muteAlan(item, muted: !model.isAlanMuted(item))
            }
        }
    }

    private func masaIdentities(_ item: KodeAlan) -> [String] {
        if model.isSeatedAtMasa(alanID: item.id), let roster = model.sfuRoster?.participants.map(\.identity), !roster.isEmpty {
            return roster
        }
        if let ids = currentMasaSummary(item)?.identities, !ids.isEmpty { return ids }
        for room in item.rooms {
            if let ids = masaSummaries[room.id]?.identities, !ids.isEmpty { return ids }
        }
        return []
    }

    private func sahne(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        VStack(spacing: 8) {
            alanHeader(alan, room: room)
                .padding(.horizontal, 12)
                .frame(height: 52)
                .background(Kagit.paper)
                .zIndex(2)
            AlanRoomChatScreen(
                alanID: alan.id,
                roomID: room.id,
                embedded: true,
                selectedRoomID: $selectedRoomID,
                onAddRoom: alan.canModerate(model.kodeID) ? { showAddRoom = true } : nil,
                aboveComposer: nil
            )
            .id("\(alan.id)-\(room.id)")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func headerRoomName(alan: KodeAlan, room: KodeAlanRoom) -> String {
        alanRoomDisplayName(room.name)
    }

    private func masaTitle(alan: KodeAlan) -> String {
        if let openedVoiceRoomID, let voice = alan.rooms.first(where: { $0.id == openedVoiceRoomID }) {
            return alanRoomDisplayName(voice.name)
        }
        return "Canlı Masa"
    }

    private func masaStageOpen(_ alan: KodeAlan) -> Bool {
        let seatedHere = model.isSeatedAtMasa(alanID: alan.id)
        let previewing = model.previewAlanMasaID == alan.id
        return (seatedHere || previewing) && model.alanMasaPresentation != .kucuk
    }

    private func masaDock(_ alan: KodeAlan) -> some View {
        let seatedHere = model.isSeatedAtMasa(alanID: alan.id)
        return CanliMasaIdleCard(
            alan: alan,
            summary: currentMasaSummary(alan),
            seatedCount: seatedCount(alan),
            alreadySeated: seatedHere,
            identities: masaIdentities(alan)
        )
    }

    private func alanHeader(_ alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 10) {
            KagitBackButton(label: "Alan listesi") {
                openedVoiceRoomID = nil
                model.returnToAlanlarList()
            }
            VStack(alignment: .leading, spacing: 1) {
                Button { showRooms = true } label: {
                    Text(roomTitle(room))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Kagit.ink)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(roomTitle(room))
                Button { showSettings = true } label: {
                    Text("\(alan.name) · \(alan.members.count) üye")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Kagit.muted)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(alan.name), ayarlar")
            }
            Spacer(minLength: 4)
            Button {
                model.expandAlanMasa(alan: alan)
            } label: {
                Text(seatedCount(alan) > 0 ? "Masa · \(seatedCount(alan))" : "Masa")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Kagit.pine)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Capsule().fill(Kagit.liveWash))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Canlı Masa")
            .accessibilityIdentifier("masa.pill")
            Button { showMembers = true } label: {
                Image(systemName: "person.2")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Kagit.ink)
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel("Üyeler ve davet")
        }
    }

    private func masaHeader(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 10) {
            KagitBackButton(label: "Alan listesi") {
                model.minimizeAlanMasa()
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Canlı Masa")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Text("\(roomTitle(room)) · \(alan.name)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Kagit.muted)
            }
            Spacer()
        }
    }

    private func roomTitle(_ room: KodeAlanRoom) -> String {
        let name = alanRoomDisplayName(room.name)
        return name.hasPrefix("#") ? name : "# \(name)"
    }

    private func roomChips(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(alan.chatRooms) { item in
                        roomChip(alan: alan, item: item, selected: item.id == room.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 1)
            }
        }
    }

    private func roomChip(alan: KodeAlan, item: KodeAlanRoom, selected: Bool) -> some View {
        let unread = selected ? 0 : model.roomUnreadCount(alanID: alan.id, roomID: item.id)
        let live = (masaSummaries[item.id]?.count ?? 0) > 0
        return Button { selectedRoomID = item.id } label: {
            HStack(spacing: 5) {
                KozRoomGlyph(size: 13, active: selected)
                Text(alanRoomDisplayName(item.name))
                    .font(KozFont.body(12.5, weight: .semibold, relativeTo: .caption))
                    .foregroundStyle(selected ? Koz.paper : Koz.muted)
                    .lineLimit(1)
                if live {
                    Circle().fill(Koz.ok).frame(width: 6, height: 6)
                }
                if unread > 0 { KozCount(count: unread) }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(selected ? Koz.ember.opacity(0.18) : Koz.layer))
            .overlay(Capsule().stroke(selected ? Koz.ember.opacity(0.7) : Koz.line, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var emptyWelcome: some View {
        VStack(spacing: 16) {
            Spacer()
            VStack(alignment: .leading, spacing: 12) {
                Text("Canlı Sahne")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AlanSahneTheme.text)
                Text("Küçük bir topluluk kur veya davet bağlantısıyla katıl. Masada konuş, altta yazış.")
                    .font(.subheadline)
                    .foregroundStyle(AlanSahneTheme.secondary)
                Button("Alan Oluştur") { showCreate = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Koz.onEmber)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(AlanSahneTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button("Bağlantı ile Katıl") { showJoin = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AlanSahneTheme.text)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(AlanSahneTheme.elevated)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(AlanSahneTheme.hairline, lineWidth: 1)
                    )
            }
            .padding(18)
            .background(AlanSahneTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AlanSahneTheme.hairline, lineWidth: 1)
            )
            .padding(.horizontal, 20)
            Spacer()
        }
    }

    private func currentMasaSummary(_ alan: KodeAlan) -> RosterSummary? {
        guard let room = model.masaRoom(for: alan) else { return nil }
        return masaSummaries[room.id]
    }

    private func seatedCount(_ alan: KodeAlan) -> Int {
        if model.isSeatedAtMasa(alanID: alan.id) {
            return max(model.sfuRoster?.participants.count ?? 1, 1)
        }
        return currentMasaSummary(alan)?.count ?? voicePresence[alan.id] ?? 0
    }

    private func isAdmin(_ alan: KodeAlan) -> Bool {
        alan.members.first(where: { $0.id == model.kodeID })?.role == .admin
    }

    private func syncSelection() {
        if let pending = model.pendingOpenAlanID, model.alanlar.contains(where: { $0.id == pending }) {
            selectedAlanID = pending
        } else if selectedAlanID == nil || model.alanlar.contains(where: { $0.id == selectedAlanID }) == false {
            selectedAlanID = model.alanSelectorAlan?.id
        }
        if let pendingRoom = model.pendingOpenRoomID {
            selectedRoomID = pendingRoom
        }
        if model.pendingOpenRoomID != nil || model.pendingAlanSettingsID != nil || model.pendingAlanInviteID != nil {
            model.showsAlanList = false
        }
        if let id = selectedAlanID, model.pendingAlanSettingsID == id {
            showSettings = true
            model.pendingAlanSettingsID = nil
        }
        model.viewingAlanID = selectedAlanID
        model.viewingAlanDetail = false
    }

    private func refreshPresence() async {
        var next: [String: Int] = [:]
        var summaries: [String: RosterSummary] = [:]
        for item in model.alanlar {
            var count = 0
            let rooms = item.rooms.filter(\.isVoice)
            for room in rooms {
                if let summary = await model.refreshRoomSummary(alanID: item.id, roomID: room.id) {
                    summaries[room.id] = summary
                    count += summary.count
                }
            }
            if count == 0, let room = model.masaRoom(for: item),
               let summary = await model.refreshRoomSummary(alanID: item.id, roomID: room.id) {
                summaries[room.id] = summary
                count = summary.count
            }
            if count > 0 { next[item.id] = count }
        }
        voicePresence = next
        masaSummaries = summaries
        model.noteMasaRoster(model.sfuRoster)
    }
}

struct CanliMasaIdleCard: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let summary: RosterSummary?
    let seatedCount: Int
    var alreadySeated = false
    var identities: [String] = []

    var body: some View {
        let people = identities.isEmpty ? (summary?.identities ?? []) : identities
        let speaker = people.first(where: { model.speakingIDs.contains($0) })
        HStack(spacing: 10) {
            if people.isEmpty {
                Image(systemName: "waveform")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Koz.apricot)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Koz.raised))
            } else {
                KozMasaFaces(alan: alan, identities: people)
            }
            Button { model.expandAlanMasa(alan: alan) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(seatedCount > 0 ? "Masa · \(seatedCount)" : "Masa")
                            .font(KozFont.body(13, weight: .bold, relativeTo: .subheadline))
                            .foregroundStyle(Koz.paper)
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Koz.dim)
                    }
                    Text(subtitle(speaker: speaker))
                        .font(KozFont.body(11.5, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Canlı Masa, büyüt")
            if alreadySeated {
                KozButton(title: "Aç", ghost: true, compact: true) { model.restoreAlanMasaOrta() }
            } else {
                KozButton(title: "Katıl", compact: true) { model.sitAtMasa(alan: alan) }
                    .accessibilityLabel("Masaya katıl")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Koz.fold(16, sharp: 5).fill(Koz.layer))
        .overlay(Koz.fold(16, sharp: 5).stroke(seatedCount > 0 ? Koz.ember.opacity(0.45) : Koz.line, lineWidth: 1))
    }

    private func subtitle(speaker: String?) -> String {
        let seats = "\(seatedCount)/\(KodeLimits.voiceParticipantsMax) koltuk"
        if let speaker {
            return "\(seats) · \(KozMasaFaces.name(speaker, alan: alan, model: model)) konuşuyor"
        }
        if model.masaConnectingAlanID == alan.id {
            return "Bağlanıyor"
        }
        return seatedCount > 0 ? seats : "Masa boş · ilk sen otur"
    }
}

struct CanliMasaOrtaCard: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let summary: RosterSummary?
    var title: String = "Canlı Masa"

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(spacing: 12) {
                masaSeats(now: context.date)
                if model.isSeatedAtMasa(alanID: alan.id) {
                    MasaPaperControls()
                } else {
                    Button("Masaya katıl") { model.sitAtMasa(alan: alan) }
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Kagit.sheet)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Kagit.ink))
                        .accessibilityLabel("Masaya katıl")
                        .accessibilityIdentifier("masa.join")
                }
            }
            .padding(.vertical, 4)
            .background(Kagit.paper)
        }
    }

    private func masaSeats(now: Date) -> some View {
        let identities = Array(seatedIdentities.prefix(8))
        let assignments = model.masaSeatAssignments(identities: identities)
        return ZStack {
            Circle()
                .stroke(Kagit.muted.opacity(0.7), style: StrokeStyle(lineWidth: 2.5, dash: [6, 5]))
                .frame(width: 220, height: 220)
            ForEach(0..<8, id: \.self) { seat in
                let angle = Double(seat) / 8 * 2 * Double.pi - Double.pi / 2
                Group {
                    if let identity = assignments[seat] {
                        MasaPersonCard(
                            alan: alan,
                            identity: identity,
                            compact: true,
                            dense: true,
                            now: now,
                            highlighted: model.isLocalMasaIdentity(identity)
                        )
                    } else if !model.isSeatedAtMasa(alanID: alan.id) {
                        emptySeatButton(seat: seat)
                    } else {
                        Circle()
                            .stroke(Kagit.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .frame(width: 44, height: 44)
                    }
                }
                .offset(x: CGFloat(cos(angle)) * 108, y: CGFloat(sin(angle)) * 108)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 300)
    }

    private func emptySeatButton(seat: Int) -> some View {
        Button {
            model.sitAtMasa(alan: alan, seat: seat)
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Kagit.pine)
                .frame(width: 44, height: 44)
                .overlay(
                    Circle()
                        .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(Kagit.pine.opacity(0.7))
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Masaya Otur")
    }

    private var seatedIdentities: [String] {
        if model.isSeatedAtMasa(alanID: alan.id) {
            return model.currentMasaIdentities()
        }
        if let roster = model.sfuRoster?.participants.map(\.identity), !roster.isEmpty {
            return roster
        }
        let preview = model.masaPreviewIdentities(for: alan)
        if !preview.isEmpty { return preview }
        return summary?.identities ?? []
    }

    private var emptySeat: some View {
        Button {
            model.sitAtMasa(alan: alan, seat: model.firstOpenMasaSeat(identities: seatedIdentities))
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AlanSahneTheme.accent)
                    .frame(width: 56, height: 56)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                            .foregroundStyle(AlanSahneTheme.accent.opacity(0.7))
                    )
                Text("Masaya Otur")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AlanSahneTheme.accent)
            }
            .frame(width: 88)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Masaya Otur")
    }

}

struct MasaPersonCard: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let identity: String
    var compact: Bool
    var dense: Bool = false
    var now: Date = Date()
    var highlighted: Bool = false

    var body: some View {
        let name = displayName
        let size: CGFloat = dense ? 52 : (compact ? 50 : 78)
        VStack(spacing: dense ? 4 : 6) {
            ZStack(alignment: .bottom) {
                KozAvatarLink(personID: isSelf ? model.kodeID : memberID, name: name, callIdentity: identity) {
                    masaAvatar(name: name, size: size)
                }
                if cameraOn {
                    Text("CAM")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(Koz.onEmber)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(AlanSahneTheme.accent)
                        .clipShape(Capsule())
                        .offset(y: 6)
                }
                if model.isParticipantMuted(identity) {
                    Image(systemName: "mic.slash.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Koz.paper)
                        .padding(4)
                        .background(Koz.danger)
                        .clipShape(Circle())
                        .offset(x: 16, y: 8)
                }
            }
            Text(highlighted ? "Sen" : name)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(highlighted ? Kagit.pine : Kagit.ink)
                .lineLimit(1)
            if !dense {
                Text(model.masaSeatDurationLabel(for: identity, now: now))
                    .font(.caption2)
                    .foregroundStyle(AlanSahneTheme.secondary)
            }
        }
        .frame(width: compact && !dense ? 88 : nil)
        .frame(maxWidth: compact && !dense ? 88 : .infinity)
        .padding(.vertical, dense ? 6 : (compact ? 8 : 12))
        .background(Color.clear)
    }

    @ViewBuilder
    private func masaAvatar(name: String, size: CGFloat) -> some View {
        let canvas = SparkFrameMetrics.canvasSide(avatar: size)
        let contact = memberID.flatMap { id in model.contacts.first(where: { $0.id == id }) }
        let character = (isSelf ? model.activeSparkCharacter : nil)
            ?? contact.flatMap { AvatarPreset(rawValue: $0.avatarPreset)?.sparkCharacter }
            ?? AvatarPreset(rawValue: model.avatarPreset(personID: memberID, name: name, callIdentity: identity))?.sparkCharacter
        ZStack {
            TimelineView(.animation(minimumInterval: speaking ? 1.0 / 12.0 : 1, paused: !speaking || model.pausesAmbientMotion)) { context in
                let level = max(0, min(1, model.speakingLevel(for: identity)))
                let wave = model.pausesAmbientMotion ? 1 : (0.72 + 0.28 * abs(sin(context.date.timeIntervalSinceReferenceDate * (3 + level * 6))))
                Circle()
                    .fill(Kagit.clay.opacity(speaking ? (0.16 + 0.42 * level) * wave : 0))
                    .frame(width: canvas + 18 + CGFloat(level) * 16, height: canvas + 18 + CGFloat(level) * 16)
            }
            if cameraOn, let preview = cameraPreview {
                preview
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                KagitPersonFace(personID: memberID, name: name, character: character, avatarSize: size)
            }
        }
        .frame(width: canvas + 28, height: canvas + 28)
        .overlay {
            if highlighted {
                Circle()
                    .stroke(Kagit.pine, lineWidth: 3)
                    .frame(width: canvas + 10, height: canvas + 10)
            }
        }
    }

    private var ringIsRound: Bool {
        if cameraOn, cameraPreview != nil { return true }
        let preset = model.avatarPreset(personID: memberID, name: displayName, callIdentity: identity)
        return SparkStoreCatalog.character(forPreset: preset) != nil
            && model.profileFace(personID: memberID, name: displayName, callIdentity: identity) == .avatar
    }

    private var cameraPreview: AnyView? {
        if isSelf, model.callCameraOn {
            if let track = model.activeLocalVideoTrack {
                return AnyView(WebRTCVideoView(track: track))
            }
            return AnyView(CallCameraPreview(session: model.callCamera.session))
        }
        if model.sfuRoster?.participants.first(where: { $0.identity == identity })?.cameraOn == true,
           let track = model.groupRemoteVideoTracks.first {
            return AnyView(WebRTCVideoView(track: track))
        }
        return nil
    }

    private var cameraOn: Bool {
        if isSelf { return model.callCameraOn }
        return model.sfuRoster?.participants.first(where: { $0.identity == identity })?.cameraOn == true
    }

    private var speaking: Bool {
        model.speakingIDs.contains(identity)
            || (isSelf && (model.speakingIDs.contains(model.localCallIdentity) || model.speakingIDs.contains(model.kodeID)))
    }

    private var isSelf: Bool {
        identity == model.localCallIdentity || identity == model.kodeID
    }

    private var memberID: String? {
        alan.members.first(where: { member in
            member.id == identity || model.relayIdentity(for: member.signingPub) == identity
        })?.id
    }

    private var displayName: String {
        if isSelf {
            let username = UserDefaults.standard.string(forKey: "kode.username") ?? ""
            if !username.isEmpty { return username }
            return model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName
        }
        if let member = alan.members.first(where: { model.relayIdentity(for: $0.signingPub) == identity || $0.id == identity }) {
            return member.displayName
        }
        return model.callDisplayName(for: identity)
    }
}

enum MasaControlStyle {
    case labeled
    case compact
    case expanded
}

struct MasaLiveControls: View {
    @EnvironmentObject var model: AppModel
    var style: MasaControlStyle

    var body: some View {
        Group {
            if style == .compact {
                compactRow
            } else if style == .expanded {
                expandedRow
            } else {
                labeledGrid
            }
        }
    }

    private var labeledGrid: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                labeledButton(
                    title: model.callMuted ? "Mikrofon kapalı" : "Mikrofon açık",
                    icon: model.callMuted ? .micOff : .mic,
                    active: !model.callMuted,
                    muted: model.callMuted
                ) { model.setCallMuted(!model.callMuted) }
                CallAudioRouteButton(masaLabeled: true)
                labeledButton(
                    title: model.callDeafened ? "Sessiz açık" : "Sessiz",
                    icon: model.callDeafened ? .speakerOff : .speaker,
                    active: model.callDeafened
                ) { model.toggleCallDeafened() }
            }
            HStack(spacing: 8) {
                labeledButton(
                    title: model.callCameraOn ? "Kamera açık" : "Kamera kapalı",
                    icon: model.callCameraOn ? .camera : .cameraOff,
                    active: model.callCameraOn
                ) { model.toggleCallCamera() }
                alanScreenShareLabeledButton
                labeledButton(
                    title: "Masadan Ayrıl",
                    icon: .leave,
                    active: false,
                    destructive: true
                ) { model.endCall() }
            }
        }
    }

    private var expandedRow: some View {
        HStack(spacing: 8) {
            compactButton(icon: model.callMuted ? .micOff : .mic, label: "Mikrofon", muted: model.callMuted) {
                model.setCallMuted(!model.callMuted)
            }
            CallAudioRouteButton(masaCompact: true)
            compactButton(icon: model.callDeafened ? .speakerOff : .speaker, label: "Sessiz") {
                model.toggleCallDeafened()
            }
            compactButton(icon: model.callCameraOn ? .camera : .cameraOff, label: "Kamera") {
                model.toggleCallCamera()
            }
            alanScreenShareCompactButton
            compactButton(icon: .leave, label: "Masadan Ayrıl", destructive: true) {
                model.endCall()
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(AlanSahneTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AlanSahneTheme.hairline, lineWidth: 1)
        )
    }

    private var compactRow: some View {
        HStack(spacing: 6) {
            compactButton(icon: model.callMuted ? .micOff : .mic, label: "Mikrofon", muted: model.callMuted) {
                model.setCallMuted(!model.callMuted)
            }
            CallAudioRouteButton(masaCompact: true)
            compactButton(icon: model.callDeafened ? .speakerOff : .speaker, label: "Sessiz") {
                model.toggleCallDeafened()
            }
            compactButton(icon: model.callCameraOn ? .camera : .cameraOff, label: "Kamera") {
                model.toggleCallCamera()
            }
            alanScreenShareCompactButton
            compactButton(icon: "arrow.up.left.and.arrow.down.right", label: "Büyüt") {
                model.expandAlanMasa()
            }
            compactButton(icon: .leave, label: "Ayrıl", destructive: true) {
                model.endCall()
            }
        }
    }

    private var alanScreenShareLabeledButton: some View {
        let active = model.callScreenOn || model.remoteScreenShare
        let title = model.callScreenOn ? "Paylaşımı durdur" : (model.remoteScreenShare ? "Ekranı izle" : "Ekran paylaş")
        return ZStack {
            Button {
                model.toast = "Ekran paylaşımı bu sürümde yalnızca düğme"
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: active ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle")
                    Text(title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(active ? Koz.onEmber : AlanSahneTheme.text)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(active ? AlanSahneTheme.accent : AlanSahneTheme.elevated)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(AlanSahneTheme.hairline, lineWidth: active ? 0 : 1)
                )
            }
            .buttonStyle(.plain)
            if model.callScreenOn {
                BroadcastPickerButton()
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .opacity(0.02)
            }
        }
    }

    private var alanScreenShareCompactButton: some View {
        ZStack {
            compactButton(
                icon: model.callScreenOn || model.remoteScreenShare ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle",
                label: model.callScreenOn ? "Durdur" : (model.remoteScreenShare ? "İzle" : "Ekran")
            ) {
                model.toast = "Ekran paylaşımı bu sürümde yalnızca düğme"
            }
            if model.callScreenOn {
                BroadcastPickerButton()
                    .frame(width: 44, height: 40)
                    .opacity(0.02)
            }
        }
    }

    private func labeledButton(title: String, icon: KODEIconKind, active: Bool, destructive: Bool = false, muted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                KODEIcon(kind: icon, size: 16)
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(destructive || muted ? Koz.paper : (active ? Koz.onEmber : AlanSahneTheme.text))
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(destructive || muted ? Koz.danger : (active ? AlanSahneTheme.accent : AlanSahneTheme.elevated))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AlanSahneTheme.hairline, lineWidth: destructive || active ? 0 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func compactButton(icon: KODEIconKind, label: String, destructive: Bool = false, muted: Bool = false, action: @escaping () -> Void) -> some View {
        compactButton(label: label, destructive: destructive, muted: muted, action: action) {
            KODEIcon(kind: icon, size: 16)
        }
    }

    private func compactButton(icon: String, label: String, destructive: Bool = false, muted: Bool = false, action: @escaping () -> Void) -> some View {
        compactButton(label: label, destructive: destructive, muted: muted, action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
        }
    }

    private func compactButton<Icon: View>(label: String, destructive: Bool = false, muted: Bool = false, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                icon()
                Text(label)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(muted ? Koz.danger : (destructive ? AlanSahneTheme.danger : AlanSahneTheme.text))
            .frame(maxWidth: .infinity, minHeight: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct MasaPaperControls: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                paperControl(title: "Sessiz", leave: false) {
                    model.toggleCallDeafened()
                } icon: {
                    ZStack {
                        Circle()
                            .stroke(Kagit.ink, lineWidth: 1.8)
                            .frame(width: 16, height: 16)
                        Circle()
                            .fill(model.callDeafened ? Kagit.clay : Kagit.ink)
                            .frame(width: 6, height: 6)
                    }
                }
                paperControl(title: "Hoparlör", leave: false) {
                    model.setCallSpeaker(!model.callSpeaker)
                } icon: {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 14, weight: .bold))
                }
                paperControl(title: "Küçült", leave: false) {
                    model.minimizeAlanMasa()
                } icon: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .bold))
                }
                .accessibilityIdentifier("masa.minimize")
                paperControl(title: "Ayrıl", leave: true) {
                    model.endCall()
                } icon: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                }
                .accessibilityIdentifier("masa.leave")
            }
            HStack(spacing: 0) {
                paperControl(title: "Kamera", leave: false) {
                    model.toggleCallCamera()
                } icon: {
                    Image(systemName: model.callCameraOn ? "video.fill" : "video")
                        .font(.system(size: 14, weight: .bold))
                }
                paperControl(title: "Ekran paylaş", leave: false) {
                    model.toast = "Ekran paylaşımı bu sürümde yalnızca düğme"
                } icon: {
                    Image(systemName: "rectangle.on.rectangle")
                        .font(.system(size: 14, weight: .bold))
                }
            }
        }
    }

    private func paperControl<Icon: View>(title: String, leave: Bool, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                icon()
                    .foregroundStyle(leave ? Kagit.sheet : Kagit.ink)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(leave ? Kagit.clay : Kagit.sheet))
                    .overlay(Circle().stroke(leave ? Kagit.clay : Kagit.line, lineWidth: 1))
                Text(title)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Kagit.muted)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

struct MiniMasaBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            liveDot
            VStack(alignment: .leading, spacing: 1) {
                Text("Masadasın · \(alanName) · \(seatedCount) kişi")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                    .lineLimit(1)
                Text(model.callMuted ? "Mikrofon kapalı" : "Mikrofon açık")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(model.callMuted ? Kagit.clay : Kagit.pine)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Button("Aç") {
                model.expandAlanMasa()
            }
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(Kagit.sheet)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Kagit.pine)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityIdentifier("masa.open")
            Button("Ayrıl") {
                model.endCall()
            }
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(Kagit.clay)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .accessibilityIdentifier("masa.bar.leave")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Kagit.sheet)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Kagit.line).frame(height: 1)
        }
        .accessibilityIdentifier("masa.mini")
    }

    private var liveDot: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: model.pausesAmbientMotion)) { context in
            let pulse = model.pausesAmbientMotion ? 1 : (0.55 + 0.45 * abs(sin(context.date.timeIntervalSinceReferenceDate * 3.2)))
            Circle()
                .fill(Kagit.online)
                .frame(width: 10, height: 10)
                .overlay(
                    Circle()
                        .stroke(Kagit.online.opacity(0.35), lineWidth: 4)
                        .scaleEffect(1 + 0.35 * pulse)
                )
                .opacity(0.7 + 0.3 * pulse)
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }

    private var alan: KodeAlan? {
        guard let id = model.hangoutAlanID else { return nil }
        return model.alanlar.first(where: { $0.id == id })
    }

    private var alanName: String { alan?.name ?? "Canlı Masa" }

    private var seatedCount: Int {
        max(model.sfuRoster?.participants.count ?? 1, 1)
    }
}

/// ui-31: expanded Canlı Masa over the current screen. Küçült returns to the mini bar.
struct CanliMasaExpandedScreen: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let alan = model.expandedMasaAlan {
            let chatRoom = alan.chatRooms.first ?? model.masaRoom(for: alan)
            VStack(spacing: 0) {
                header(alan)
                CanliMasaOrtaCard(alan: alan, summary: nil, title: "Canlı Masa")
                    .padding(.horizontal, 12)
                if let chatRoom {
                    AlanRoomChatScreen(
                        alanID: alan.id,
                        roomID: chatRoom.id,
                        embedded: true
                    )
                    .id("masa-chat-\(alan.id)-\(chatRoom.id)")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .safeAreaPadding(.top)
            .background(Kagit.paper.ignoresSafeArea())
            .accessibilityIdentifier("masa.expanded")
        }
    }

    private func header(_ alan: KodeAlan) -> some View {
        let seated = model.isSeatedAtMasa(alanID: alan.id)
        let count = max(model.sfuRoster?.participants.count ?? model.masaPreviewIdentities(for: alan).count, seated ? 1 : 0)
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(seated ? "Masadasın" : "Canlı Masa")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                    .accessibilityIdentifier("masa.status")
                Text(model.masaConnectingAlanID == alan.id ? "Bağlanıyor · \(alan.name)" : "\(alan.name) · \(count) kişi")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Kagit.muted)
            }
            Spacer()
            Button("Küçült") {
                model.minimizeAlanMasa()
            }
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(Kagit.pine)
            .accessibilityIdentifier("masa.header.minimize")
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
}

struct AlanSahneMembersSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alan: KodeAlan
    @State private var pendingKick: GroupMember?
    @State private var roleTarget: GroupMember?
    @State private var showInviteFromMembers = false

    private var liveAlan: KodeAlan {
        model.alanlar.first(where: { $0.id == alan.id }) ?? alan
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if model.alanKodiEnabled(liveAlan.id) {
                        AlanKodiMemberRow(compact: false)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .kozListRowFrame()
                    }
                    ForEach(liveAlan.members) { member in
                        HStack(spacing: 10) {
                            KozAvatarLink(personID: member.id, name: member.displayName) {
                                KAvatar(name: member.displayName, personID: member.id, size: 40)
                                    .overlay(alignment: .bottomTrailing) { MemberPresenceBadge(memberID: member.id, size: 11) }
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.displayName)
                                    .foregroundStyle(AlanSahneTheme.text)
                                Text(member.role.turkishLabel)
                                    .font(.caption)
                                    .foregroundStyle(AlanSahneTheme.secondary)
                            }
                            Spacer()
                            if (liveAlan.canAdminister(model.kodeID) && member.id != model.kodeID && member.role != .admin) || canKick(member) {
                                Menu {
                                    if liveAlan.canAdminister(model.kodeID), member.id != model.kodeID, member.role != .admin {
                                        Button("Rol ver") { roleTarget = member }
                                    }
                                    if canKick(member) {
                                        Button("Çıkar", role: .destructive) { pendingKick = member }
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .foregroundStyle(Koz.muted)
                                        .frame(width: 36, height: 36)
                                }
                                .accessibilityLabel("\(member.displayName) işlemleri")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .kozListRowFrame()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(KozBackdrop())
            .navigationTitle("Üyeler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if liveAlan.canAdminister(model.kodeID) {
                        Button("Davet et") { showInviteFromMembers = true }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { KCloseButton { dismiss() } }
            }
            .sheet(isPresented: $showInviteFromMembers) {
                KozAlanInviteView(alan: liveAlan)
            }
            .confirmationDialog("Rol ver", isPresented: Binding(get: { roleTarget != nil }, set: { if !$0 { roleTarget = nil } }), titleVisibility: .visible) {
                if let member = roleTarget {
                    Button("Yönetici") { model.setAlanMemberRole(member.id, alanID: liveAlan.id, role: .admin); roleTarget = nil }
                    Button("Moderatör") { model.setAlanMemberRole(member.id, alanID: liveAlan.id, role: .moderator); roleTarget = nil }
                    Button("Üye") { model.setAlanMemberRole(member.id, alanID: liveAlan.id, role: .member); roleTarget = nil }
                }
                Button("Vazgeç", role: .cancel) { roleTarget = nil }
            }
            .confirmationDialog("Üyeyi çıkar", isPresented: Binding(get: { pendingKick != nil }, set: { if !$0 { pendingKick = nil } }), titleVisibility: .visible) {
                Button("Çıkar", role: .destructive) {
                    if let member = pendingKick { model.kickAlanMember(member.id, alan: liveAlan) }
                    pendingKick = nil
                }
                Button("Vazgeç", role: .cancel) { pendingKick = nil }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func canKick(_ member: GroupMember) -> Bool {
        guard liveAlan.canModerate(model.kodeID), member.id != model.kodeID, member.role != .admin else { return false }
        if liveAlan.canAdminister(model.kodeID) { return true }
        return member.role == .member
    }
}

struct AlanSahneRoomsSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alan: KodeAlan
    @Binding var selectedRoomID: String?
    @Binding var openedVoiceRoomID: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(alan.rooms) { room in
                        Button {
                            if room.isVoice {
                                openedVoiceRoomID = room.id
                                model.expandAlanMasa(alan: alan)
                            } else {
                                openedVoiceRoomID = nil
                                selectedRoomID = room.id
                            }
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: room.isVoice ? "waveform" : "number")
                                    .foregroundStyle(room.isVoice ? Koz.ok : AlanSahneTheme.secondary)
                                Text(alanRoomDisplayName(room.name))
                                    .foregroundStyle(AlanSahneTheme.text)
                                Spacer()
                                if room.isVoice, openedVoiceRoomID == room.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(AlanSahneTheme.accent)
                                } else if !room.isVoice, openedVoiceRoomID == nil, selectedRoomID == room.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(AlanSahneTheme.accent)
                                }
                            }
                            .padding(14)
                            .background(AlanSahneTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(KozBackdrop())
            .navigationTitle("Odalar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

struct AlanGenelBakisSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alan: KodeAlan
    let summaries: [String: RosterSummary]
    @Binding var selectedRoomID: String?
    @State private var addingRoom = false
    @State private var roomNameDraft = ""
    @State private var showAllMembers = false
    @State private var roomToDelete: KodeAlanRoom?
    @State private var swipedRoomID: String?
    @State private var editingIdentity = false
    @State private var nameDraft = ""
    @State private var detailDraft = ""
    @State private var photoEditorOpen = false
    @State private var renameRoom: KodeAlanRoom?
    @State private var renameDraft = ""

    private var liveAlan: KodeAlan {
        model.alanlar.first(where: { $0.id == alan.id }) ?? alan
    }

    private var isAdmin: Bool {
        liveAlan.members.first(where: { $0.id == model.kodeID })?.role == .admin
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                coverBanner
                header
                    .padding(.horizontal, 16)
                    .offset(y: -22)
                    .padding(.bottom, -10)
                    .zIndex(1)
                VStack(alignment: .leading, spacing: 18) {
                    roomsSection
                    membersSection
                    AlanSettingsView(alanID: liveAlan.id, embedded: true, photoEditorOpen: $photoEditorOpen)
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 0)
            .padding(.bottom, 20)
        }
        .background(Koz.surface.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Koz.surface)
        .sheet(isPresented: $showAllMembers) {
            AlanSahneMembersSheet(alan: liveAlan)
                .environmentObject(model)
        }
        .onAppear {
            nameDraft = liveAlan.name
            detailDraft = liveAlan.detail
        }
        .onDisappear { saveIdentityIfNeeded() }
        .alert("Odayı yeniden adlandır", isPresented: Binding(get: { renameRoom != nil }, set: { if !$0 { renameRoom = nil } })) {
            TextField("Oda adı", text: $renameDraft)
            Button("Kaydet") {
                if let renameRoom { model.renameAlanRoom(alanID: liveAlan.id, roomID: renameRoom.id, name: renameDraft) }
                renameRoom = nil
            }
            Button("Vazgeç", role: .cancel) { renameRoom = nil }
        }
        .alert(
            "Odayı sil",
            isPresented: Binding(get: { roomToDelete != nil }, set: { if !$0 { roomToDelete = nil; swipedRoomID = nil } }),
            presenting: roomToDelete
        ) { room in
            Button("Sil", role: .destructive) {
                model.deleteAlanRoom(alanID: liveAlan.id, roomID: room.id)
                if selectedRoomID == room.id { selectedRoomID = liveAlan.chatRooms.first?.id }
                roomToDelete = nil
                swipedRoomID = nil
            }
            Button("Vazgeç", role: .cancel) {
                roomToDelete = nil
                swipedRoomID = nil
            }
        } message: { room in
            Text("\(alanRoomDisplayName(room.name)) odası tüm üyelerden silinecek.")
        }
    }

    private var coverBanner: some View {
        ZStack(alignment: .topTrailing) {
            AlanCoverFill(image: model.displayedAlanCoverImage(liveAlan))
            LinearGradient(
                colors: [.black.opacity(0.28), .clear],
                startPoint: .top,
                endPoint: .center
            )
            LinearGradient(
                colors: [.clear, Koz.surface.opacity(0.55), Koz.surface],
                startPoint: .center,
                endPoint: .bottom
            )
            KCloseButton { dismiss() }
                .padding(.top, 12)
                .padding(.trailing, 12)
                .shadow(color: .black.opacity(0.45), radius: 6, y: 1)
        }
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 20,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 20,
                style: .continuous
            )
        )
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                if isAdmin { photoEditorOpen = true }
            } label: {
                AlanFramedAvatar(alan: liveAlan, size: 56)
            }
            .buttonStyle(.plain)
            .disabled(!isAdmin)
            .accessibilityLabel(isAdmin ? "Avatarı değiştir" : liveAlan.name)
            VStack(alignment: .leading, spacing: 3) {
                if editingIdentity, isAdmin {
                    TextField("Ad", text: $nameDraft)
                        .font(KozFont.display(20))
                    TextField("Açıklama", text: $detailDraft, axis: .vertical)
                        .font(KozFont.body(13, relativeTo: .caption))
                    Button("Kaydet") { saveIdentityIfNeeded() }
                        .font(.caption.weight(.semibold))
                } else {
                    Text(liveAlan.name)
                        .font(KozFont.display(20))
                        .foregroundStyle(Koz.paper)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                    Text(liveAlan.detail.isEmpty ? "\(liveAlan.chatRooms.count) oda · \(liveAlan.members.count) üye · \(seatedTotal) kişi masada" : liveAlan.detail)
                        .font(KozFont.body(12, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 6)
            if isAdmin {
                Button {
                    if editingIdentity { saveIdentityIfNeeded() }
                    editingIdentity.toggle()
                } label: {
                    Image(systemName: editingIdentity ? "checkmark" : "pencil")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Koz.apricot)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel(editingIdentity ? "Kaydet" : "Adı ve açıklamayı düzenle")
            }
        }
    }

    private func saveIdentityIfNeeded() {
        guard isAdmin else { return }
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        guard name != liveAlan.name || detailDraft != liveAlan.detail else { return }
        model.updateAlanProfile(
            alanID: liveAlan.id,
            name: name,
            detail: detailDraft,
            iconJPEG: liveAlan.iconJPEG,
            iconStyle: liveAlan.iconStyle,
            coverJPEG: model.displayedAlanCover(liveAlan) ?? liveAlan.coverJPEG,
            iconFrameStyle: liveAlan.iconFrameStyle,
            inviteCardStyle: liveAlan.inviteCardStyle
        )
        editingIdentity = false
    }

    private var roomsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                KozLabel(text: "Odalar")
                Spacer()
                if liveAlan.canModerate(model.kodeID), liveAlan.rooms.count < KodeLimits.roomsPerAlanMax, !addingRoom {
                    Button { addingRoom = true } label: {
                        Label("Oda ekle", systemImage: "plus")
                            .font(KozFont.body(12.5, weight: .semibold, relativeTo: .caption))
                            .foregroundStyle(Koz.apricot)
                    }
                    .buttonStyle(.plain)
                    Button("Ses") {
                        model.addAlanRoom(alanID: liveAlan.id, name: "Ses", kind: "voice")
                    }
                    .font(KozFont.body(12.5, weight: .semibold, relativeTo: .caption))
                    .foregroundStyle(Koz.apricot)
                    .buttonStyle(.plain)
                }
            }
            if addingRoom {
                HStack(spacing: 8) {
                    TextField("Oda adı", text: $roomNameDraft)
                        .textInputAutocapitalization(.sentences)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Koz.layer))
                    KozButton(title: "Kaydet", compact: true) {
                        model.addAlanRoom(alanID: liveAlan.id, name: roomNameDraft)
                        roomNameDraft = ""
                        addingRoom = false
                    }
                    .disabled(roomNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    KozIconButton(icon: "xmark", label: "Vazgeç", side: 32) {
                        roomNameDraft = ""
                        addingRoom = false
                    }
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(liveAlan.rooms.enumerated()), id: \.element.id) { index, room in
                    if index > 0 {
                        Rectangle().fill(Koz.line).frame(height: 1)
                    }
                    HStack(spacing: 0) {
                        deletableRoomRow(room)
                        if liveAlan.canModerate(model.kodeID) {
                            VStack(spacing: 0) {
                                Button { model.shiftAlanRoom(alanID: liveAlan.id, roomID: room.id, delta: -1) } label: {
                                    Image(systemName: "chevron.up").font(.system(size: 11, weight: .bold)).frame(width: 28, height: 22)
                                }
                                .disabled(index == 0)
                                Button { model.shiftAlanRoom(alanID: liveAlan.id, roomID: room.id, delta: 1) } label: {
                                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).frame(width: 28, height: 22)
                                }
                                .disabled(index == liveAlan.rooms.count - 1)
                            }
                            .foregroundStyle(Koz.muted)
                        }
                    }
                    .contextMenu {
                        if isAdmin {
                            Button("Yeniden adlandır") {
                                renameDraft = room.name
                                renameRoom = room
                            }
                        }
                    }
                }
            }
            .background(Koz.layer)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Koz.line, lineWidth: 1))
            if isAdmin, liveAlan.chatRooms.count > 1 {
                Text("Odayı silmek için sola kaydır veya basılı tut.")
                    .font(KozFont.body(11, relativeTo: .caption2))
                    .foregroundStyle(Koz.dim)
            }
        }
    }

    @ViewBuilder
    private func deletableRoomRow(_ room: KodeAlanRoom) -> some View {
        if model.canDeleteAlanRoom(alan: liveAlan, roomID: room.id) {
            AlanRoomSwipeRow(
                isOpen: swipedRoomID == room.id,
                onOpenChange: { open in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        if open { swipedRoomID = room.id } else if swipedRoomID == room.id { swipedRoomID = nil }
                    }
                },
                onDelete: { roomToDelete = room }
            ) {
                roomRow(room)
            }
            .contextMenu {
                Button(role: .destructive) { roomToDelete = room } label: {
                    Label("Odayı sil", systemImage: "trash")
                }
            }
            .accessibilityAction(named: "Odayı sil") { roomToDelete = room }
        } else {
            roomRow(room)
        }
    }

    private func roomRow(_ room: KodeAlanRoom) -> some View {
        let people = seatedPeople(for: room)
        let selected = selectedRoomID == room.id
        let unread = selected ? 0 : model.roomUnreadCount(alanID: liveAlan.id, roomID: room.id)
        return HStack(spacing: 8) {
            Button {
                if !room.isVoice {
                    selectedRoomID = room.id
                    dismiss()
                }
            } label: {
                HStack(spacing: 12) {
                    KozRoomGlyph(size: 17, active: selected)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Koz.raised))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alanRoomDisplayName(room.name))
                            .font(KozFont.body(14.5, weight: .semibold))
                            .foregroundStyle(Koz.paper)
                            .lineLimit(1)
                        Text(roomDetail(room, people: people.count, unread: unread))
                            .font(KozFont.body(11.5, relativeTo: .caption))
                            .foregroundStyle(people.isEmpty ? Koz.muted : Koz.ok)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
            if !people.isEmpty {
                KozMasaFaces(alan: liveAlan, identities: people, side: 24)
            }
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Koz.apricot)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(selected ? Koz.ember.opacity(0.12) : Color.clear)
    }

    private func roomDetail(_ room: KodeAlanRoom, people: Int, unread: Int) -> String {
        let base = people > 0 ? "Canlı Masa · \(people)/\(KodeLimits.voiceParticipantsMax)" : occupancyLabel(for: room)
        return unread > 0 ? "\(base) · \(unread) yeni" : base
    }

    private var membersSection: some View {
        let members = liveAlan.members
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                KozLabel(text: "Üyeler")
                Spacer()
                Button("Tümü (\(members.count))") { showAllMembers = true }
                    .font(KozFont.body(12.5, weight: .semibold, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                    .buttonStyle(.plain)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    if model.alanKodiEnabled(liveAlan.id) {
                        VStack(spacing: 6) {
                            KodeBotAvatar(size: 48)
                            Text(AlanKodi.botName)
                                .font(KozFont.body(11, weight: .medium, relativeTo: .caption2))
                                .foregroundStyle(Koz.muted)
                                .lineLimit(1)
                            Text(AlanKodi.botLabel)
                                .font(KozFont.mono(8, weight: .semibold))
                                .foregroundStyle(Koz.apricot)
                        }
                        .frame(width: 56)
                        .accessibilityLabel("\(AlanKodi.botName), bot")
                    }
                    ForEach(members.prefix(12)) { member in
                        VStack(spacing: 6) {
                            KozAvatarLink(personID: member.id, name: member.displayName) {
                                KAvatar(name: member.displayName, personID: member.id, size: 48, staticRender: true)
                                    .overlay(alignment: .bottomTrailing) { MemberPresenceBadge(memberID: member.id, size: 12) }
                                    .overlay(alignment: .topTrailing) {
                                        AlanRoleBadge(role: member.role, compact: true)
                                    }
                            }
                            Text(member.id == model.kodeID ? "Sen" : member.displayName)
                                .font(KozFont.body(11, weight: .medium, relativeTo: .caption2))
                                .foregroundStyle(Koz.muted)
                                .lineLimit(1)
                        }
                        .frame(width: 56)
                        .accessibilityHint(memberStatus(member))
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private var seatedTotal: Int {
        let ids = Set(liveAlan.chatRooms.flatMap { seatedPeople(for: $0) })
        if !ids.isEmpty { return ids.count }
        if model.isSeatedAtMasa(alanID: liveAlan.id) {
            return max(model.sfuRoster?.participants.count ?? 1, 1)
        }
        return 0
    }

    private func seatedPeople(for room: KodeAlanRoom) -> [String] {
        if model.isSeatedAtMasa(alanID: liveAlan.id),
           model.hangoutRoomID == room.id,
           let roster = model.sfuRoster?.participants.map(\.identity),
           !roster.isEmpty {
            return roster
        }
        return summaries[room.id]?.identities ?? []
    }

    private func occupancyLabel(for room: KodeAlanRoom) -> String {
        let count = seatedPeople(for: room).count
        return count > 0 ? "\(count) kişi masada" : "Masa boş"
    }

    private func memberStatus(_ member: GroupMember) -> String {
        if alan.chatRooms.contains(where: { room in
            seatedPeople(for: room).contains(where: { identity in
                identity == member.id || model.relayIdentity(for: member.signingPub) == identity
            })
        }) {
            return "Masada"
        }
        return model.memberActivity(for: member)
    }

    private func memberID(_ identity: String) -> String? {
        alan.members.first(where: { member in
            member.id == identity || model.relayIdentity(for: member.signingPub) == identity
        })?.id
    }

    private func displayName(_ identity: String) -> String {
        if identity == model.localCallIdentity || identity == model.kodeID {
            return model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName
        }
        if let member = alan.members.first(where: { model.relayIdentity(for: $0.signingPub) == identity || $0.id == identity }) {
            return member.displayName
        }
        return model.callDisplayName(for: identity)
    }
}
