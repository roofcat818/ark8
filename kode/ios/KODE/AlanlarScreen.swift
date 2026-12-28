import SwiftUI
import UIKit
import KODECore

struct AlanlarScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var selectedAlanID: String?
    @State private var selectedRoomID: String?
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var showAddRoom = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var roomName = ""
    @State private var showInvite = false
    @State private var showRooms = false
    @State private var showMembers = false
    @State private var showSettings = false
    @State private var showOverview = false
    @State private var masaSummaries: [String: RosterSummary] = [:]

    private var alan: KodeAlan? {
        if let selectedAlanID { return model.alanlar.first(where: { $0.id == selectedAlanID }) }
        return model.orderedAlanlar().first ?? model.alanlar.first
    }

    private var room: KodeAlanRoom? {
        guard let alan else { return nil }
        if let selectedRoomID, let match = alan.chatRooms.first(where: { $0.id == selectedRoomID }) { return match }
        return alan.chatRooms.first ?? alan.rooms.first
    }

    var body: some View {
        ZStack {
            Color(hex: "07080C").ignoresSafeArea()
            if let alan, let room {
                sahne(alan: alan, room: room)
            } else {
                empty
            }
            if model.showsExpandedAlanMasa, let alan = expandedAlan {
                CanliMasaExpandedView(alan: alan, summary: masaSummaries[model.masaRoom(for: alan)?.id ?? ""])
                    .zIndex(4)
            }
        }
        .kodeTabRoot()
        .onAppear { sync() }
        .onChange(of: model.alanlar.map(\.id)) { _, _ in sync() }
        .onChange(of: model.pendingOpenAlanID) { _, id in
            if let id { selectedAlanID = id }
        }
        .onChange(of: model.pendingOpenRoomID) { _, id in
            if let id { selectedRoomID = id }
        }
        .onChange(of: selectedAlanID) { _, id in
            model.viewingAlanID = id
            if let alan, selectedRoomID == nil || alan.chatRooms.contains(where: { $0.id == selectedRoomID }) == false {
                selectedRoomID = alan.chatRooms.first?.id ?? alan.rooms.first?.id
            }
        }
        .task {
            while !Task.isCancelled {
                await refreshPresence()
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        .sheet(isPresented: $showInvite) {
            if let alan { AlanFriendInviteSheet(alan: alan) }
        }
        .sheet(isPresented: $showRooms) {
            if let alan { AlanSahneRoomsSheet(alan: alan, selectedRoomID: $selectedRoomID) }
        }
        .sheet(isPresented: $showMembers) {
            if let alan { AlanSahneMembersSheet(alan: alan) }
        }
        .sheet(isPresented: $showSettings) {
            if let alan { AlanSettingsView(alanID: alan.id) }
        }
        .sheet(isPresented: $showOverview) {
            if let alan {
                AlanGenelBakisSheet(alan: alan, summaries: masaSummaries, selectedRoomID: $selectedRoomID)
            }
        }
        .alert("Alan kur", isPresented: $showCreate) {
            TextField("Alan adı", text: $nameDraft)
            Button("Kur") {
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
        .alert("Yeni oda", isPresented: $showAddRoom) {
            TextField("Oda adı", text: $roomName)
            Button("Ekle") {
                if let alan { model.addAlanRoom(alanID: alan.id, name: roomName) }
                roomName = ""
            }
            Button("Vazgeç", role: .cancel) { roomName = "" }
        }
    }

    private var expandedAlan: KodeAlan? {
        if let id = model.hangoutAlanID { return model.alanlar.first(where: { $0.id == id }) }
        if let id = model.previewAlanMasaID { return model.alanlar.first(where: { $0.id == id }) }
        return alan
    }

    private func sahne(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        VStack(spacing: 0) {
            header(alan)
            alanRail
            alanNameButton(alan)
            masaStrip(alan)
            roomStrip(alan)
            ZamanIziAlanChatView(alanID: alan.id, roomID: room.id, embedded: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id("\(alan.id)-\(room.id)")
        }
    }

    private func header(_ alan: KodeAlan) -> some View {
        HStack(spacing: 10) {
            Text("Alanlar")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Color(hex: "F3F4F6"))
            Spacer(minLength: 8)
            settingsMenu(alan)
            Menu {
                Button("Alan kur") { showCreate = true }
                Button("Alana katıl") { showJoin = true }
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
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func settingsMenu(_ alan: KodeAlan) -> some View {
        Menu {
            Button("Odalar") { showRooms = true }
            Button("Üyeler") { showMembers = true }
            if isAdmin(alan), alan.rooms.count < KodeLimits.roomsPerAlanMax {
                Button("Oda Ekle") { showAddRoom = true }
            }
            Menu("Davet") {
                Button("Arkadaşlarını Davet Et") { showInvite = true }
                Button("Link ile davet et") {
                    UIPasteboard.general.string = model.alanShareLink(alan)
                    model.toast = "Davet bağlantısı kopyalandı"
                }
            }
            Button("Alan Ayarları") { showSettings = true }
            Button(model.isAlanMuted(alan) ? "Sesi Aç" : "Sessize Al") {
                model.muteAlan(alan, muted: !model.isAlanMuted(alan))
            }
        } label: {
            KODEIcon(kind: .settings, size: 16, stroke: 1.8, style: .chrome)
                .frame(width: 36, height: 36)
                .background(Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color(hex: "242938"), lineWidth: 1)
                )
        }
        .accessibilityLabel("Alan menüsü")
    }

    private var alanRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(model.orderedAlanlar()) { item in
                    Button {
                        if selectedAlanID == item.id {
                            showOverview = true
                        } else {
                            selectedAlanID = item.id
                            selectedRoomID = item.chatRooms.first?.id ?? item.rooms.first?.id
                        }
                    } label: {
                        VStack(spacing: 4) {
                            ZStack(alignment: .topLeading) {
                                AlanIconView(alan: item, size: 42)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(item.id == alan?.id ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: item.id == alan?.id ? 2 : 1)
                                    )
                                if model.isAlanPinned(item.id) {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(Color.black)
                                        .padding(3)
                                        .background(Color(hex: "2DD4BF"))
                                        .clipShape(Circle())
                                        .offset(x: -2, y: -2)
                                }
                            }
                            .frame(width: 42, height: 42)
                            Text(item.name)
                                .font(.caption2.weight(item.id == alan?.id ? .bold : .medium))
                                .foregroundStyle(item.id == alan?.id ? Color(hex: "F3F4F6") : Color(hex: "A1A7B5"))
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                                .multilineTextAlignment(.center)
                                .frame(width: 64)
                        }
                        .frame(width: 64)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if model.isAlanPinned(item.id) {
                            Button("Sabitlemeyi kaldır") { model.unpinAlan(item.id) }
                        } else {
                            Button("Başa sabitle") { model.pinAlanToFront(item.id) }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 6)
    }

    private func alanNameButton(_ alan: KodeAlan) -> some View {
        Button { showOverview = true } label: {
            HStack(spacing: 6) {
                Text(alan.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                    .lineLimit(1)
                Text("\(alan.chatRooms.count) oda · \(alan.members.count) üye")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "A1A7B5"))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(alan.name), odalar ve üyeler")
    }

    @ViewBuilder
    private func masaStrip(_ alan: KodeAlan) -> some View {
        let summary = currentMasaSummary(alan)
        if model.isSeatedAtMasa(alanID: alan.id), model.alanMasaPresentation != .kucuk {
            CanliMasaOrtaCard(alan: alan, summary: summary)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        } else {
            CanliMasaIdleCard(
                alan: alan,
                summary: summary,
                seatedCount: seatedCount(alan, summary: summary),
                alreadySeated: model.isSeatedAtMasa(alanID: alan.id)
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    private func roomStrip(_ alan: KodeAlan) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(alan.chatRooms) { item in
                    Button {
                        selectedRoomID = item.id
                    } label: {
                        Text(alanRoomDisplayName(item.name))
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .foregroundStyle(item.id == room?.id ? Color(hex: "042423") : Color(hex: "A1A7B5"))
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(item.id == room?.id ? Color(hex: "2DD4BF") : Color(hex: "101218"))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 6)
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Text("Alanlar")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(Color(hex: "F3F4F6"))
            Text("Canlı Masa için bir Alan kur veya davet koduyla katıl.")
                .font(.caption)
                .foregroundStyle(Color(hex: "A1A7B5"))
                .multilineTextAlignment(.center)
            Button("Alan kur") { showCreate = true }
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color(hex: "042423"))
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(Color(hex: "2DD4BF"))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Button("Alana katıl") { showJoin = true }
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color(hex: "2DD4BF"))
        }
        .padding(24)
    }

    private func currentMasaSummary(_ alan: KodeAlan) -> RosterSummary? {
        guard let room = model.masaRoom(for: alan) else { return nil }
        return masaSummaries[room.id]
    }

    private func seatedCount(_ alan: KodeAlan, summary: RosterSummary?) -> Int {
        if model.isSeatedAtMasa(alanID: alan.id) {
            return max(model.sfuRoster?.participants.count ?? 1, 1)
        }
        return summary?.count ?? 0
    }

    private func isAdmin(_ alan: KodeAlan) -> Bool {
        alan.members.first(where: { $0.id == model.kodeID })?.role == .admin
    }

    private func sync() {
        if let pending = model.pendingOpenAlanID, model.alanlar.contains(where: { $0.id == pending }) {
            selectedAlanID = pending
        } else if selectedAlanID == nil || model.alanlar.contains(where: { $0.id == selectedAlanID }) == false {
            selectedAlanID = model.orderedAlanlar().first?.id ?? model.alanlar.first?.id
        }
        if let pendingRoom = model.pendingOpenRoomID {
            selectedRoomID = pendingRoom
        } else if selectedRoomID == nil {
            selectedRoomID = alan?.chatRooms.first?.id ?? alan?.rooms.first?.id
        }
        model.viewingAlanID = selectedAlanID
    }

    private func refreshPresence() async {
        var summaries: [String: RosterSummary] = [:]
        for item in model.alanlar {
            let rooms = item.chatRooms.isEmpty ? item.rooms : item.chatRooms
            for room in rooms {
                if let summary = await model.refreshRoomSummary(alanID: item.id, roomID: room.id) {
                    summaries[room.id] = summary
                }
            }
        }
        masaSummaries = summaries
        model.noteMasaRoster(model.sfuRoster)
    }
}
