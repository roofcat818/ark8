import SwiftUI
import UIKit
import WebRTC
import KODECore

enum AlanSahneTheme {
    static let background = Color(hex: "07080C")
    static let surface = Color(hex: "101218")
    static let elevated = Color(hex: "181C26")
    static let hairline = Color(hex: "242938")
    static let accent = Color(hex: "2DD4BF")
    static let text = Color(hex: "F4F7FB")
    static let secondary = Color(hex: "8B93A7")
    static let danger = Color(hex: "F87171")
}

func alanRoomDisplayName(_ name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let first = trimmed.first else { return "Oda" }
    return String(first).uppercased() + trimmed.dropFirst()
}

struct AlanCanliSahneView: View {
    @EnvironmentObject var model: AppModel
    @State private var selectedAlanID: String?
    @State private var selectedRoomID: String?
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var showSettings = false
    @State private var showMembers = false
    @State private var showRooms = false
    @State private var showInvite = false
    @State private var showOverview = false
    @State private var showAddRoom = false
    @State private var roomName = ""
    @State private var voicePresence: [String: Int] = [:]
    @State private var masaSummaries: [String: RosterSummary] = [:]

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
        ZStack {
            AlanSahneTheme.background.ignoresSafeArea()
            if model.alanlar.isEmpty {
                emptyWelcome
            } else if let alan, let room {
                sahne(alan: alan, room: room)
            } else {
                emptyWelcome
            }
            if model.showsExpandedAlanMasa, let alan = expandedAlan {
                CanliMasaExpandedView(alan: alan, summary: masaSummaries[model.masaRoom(for: alan)?.id ?? ""])
                    .transition(.opacity)
                    .zIndex(4)
            }
        }
        .kodeTabRoot()
        .onAppear { syncSelection() }
        .onChange(of: model.alanlar.map(\.id)) { _, _ in syncSelection() }
        .onChange(of: model.pendingOpenAlanID) { _, id in
            if let id { selectedAlanID = id }
        }
        .onChange(of: model.pendingOpenRoomID) { _, id in
            if let id { selectedRoomID = id }
        }
        .onChange(of: selectedRoomID) { _, _ in
            KODEKeyboard.dismiss()
        }
        .onChange(of: showSettings) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: showMembers) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: showRooms) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: showInvite) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: showOverview) { _, open in if open { KODEKeyboard.dismiss() } }
        .onChange(of: selectedAlanID) { _, id in
            KODEKeyboard.dismiss()
            model.viewingAlanID = id
            if let alan, let preferred = alan.chatRooms.first ?? alan.rooms.first {
                if selectedRoomID == nil || alan.chatRooms.contains(where: { $0.id == selectedRoomID }) == false {
                    selectedRoomID = preferred.id
                }
            }
            if model.pendingAlanSettingsID == id {
                showSettings = true
                model.pendingAlanSettingsID = nil
            }
        }
        .task {
            while !Task.isCancelled {
                await refreshPresence()
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        .refreshable { await refreshPresence() }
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
        .sheet(isPresented: $showSettings) {
            if let alan { AlanSettingsView(alanID: alan.id) }
        }
        .sheet(isPresented: $showMembers) {
            if let alan { AlanSahneMembersSheet(alan: alan) }
        }
        .sheet(isPresented: $showRooms) {
            if let alan { AlanSahneRoomsSheet(alan: alan, selectedRoomID: $selectedRoomID) }
        }
        .sheet(isPresented: $showInvite) {
            if let alan, isAdmin(alan) { AlanFriendInviteSheet(alan: alan) }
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

    private func sahne(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        VStack(spacing: 0) {
            spaceRail(alan: alan)
            Button { showOverview = true } label: {
                HStack(spacing: 6) {
                    Text(alan.name)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AlanSahneTheme.text)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AlanSahneTheme.secondary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(alan.name), Alan genel bakış")
            if model.isSeatedAtMasa(alanID: alan.id), model.alanMasaPresentation != .kucuk {
                CanliMasaOrtaCard(alan: alan, summary: currentMasaSummary(alan))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            } else {
                CanliMasaIdleCard(
                    alan: alan,
                    summary: currentMasaSummary(alan),
                    seatedCount: seatedCount(alan),
                    alreadySeated: model.isSeatedAtMasa(alanID: alan.id)
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            Text("Masa İçi Sohbet · \(alanRoomDisplayName(room.name))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AlanSahneTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 6)
            AlanRoomChatScreen(
                alanID: alan.id,
                roomID: room.id,
                embedded: true,
                selectedRoomID: $selectedRoomID,
                onAddRoom: isAdmin(alan) ? { showAddRoom = true } : nil
            )
            .id("\(alan.id)-\(room.id)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func spaceRail(alan: KodeAlan) -> some View {
        HStack(alignment: .center, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(model.orderedAlanlar()) { item in
                        Button {
                            selectedAlanID = item.id
                            selectedRoomID = item.chatRooms.first?.id ?? item.rooms.first?.id
                        } label: {
                            VStack(spacing: 4) {
                                ZStack(alignment: .bottomTrailing) {
                                    AlanIconView(alan: item, size: 42)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .stroke(item.id == alan.id ? AlanSahneTheme.accent : AlanSahneTheme.hairline, lineWidth: item.id == alan.id ? 2 : 1)
                                        )
                                    if (voicePresence[item.id] ?? 0) > 0 {
                                        Circle()
                                            .fill(AlanSahneTheme.accent)
                                            .frame(width: 9, height: 9)
                                            .overlay(Circle().stroke(AlanSahneTheme.background, lineWidth: 1.5))
                                            .offset(x: 2, y: 2)
                                    }
                                    if model.isAlanPinned(item.id) {
                                        Image(systemName: "pin.fill")
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundStyle(Color.black)
                                            .padding(3)
                                            .background(AlanSahneTheme.accent)
                                            .clipShape(Circle())
                                            .offset(x: -2, y: 2)
                                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                    }
                                }
                                .frame(width: 44, height: 44)
                                Text(item.name)
                                    .font(.caption2.weight(item.id == alan.id ? .bold : .medium))
                                    .foregroundStyle(item.id == alan.id ? AlanSahneTheme.text : AlanSahneTheme.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .frame(width: 56)
                            }
                            .frame(width: 56)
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
                    Menu {
                        Button("Alan Oluştur") { showCreate = true }
                        Button("Bağlantı ile Katıl") { showJoin = true }
                    } label: {
                        VStack(spacing: 4) {
                            KODEIcon(kind: .plus, size: 16)
                                .foregroundStyle(AlanSahneTheme.accent)
                                .frame(width: 44, height: 44)
                                .background(AlanSahneTheme.elevated)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(AlanSahneTheme.hairline, lineWidth: 1))
                            Text("Yeni")
                                .font(.caption2)
                                .foregroundStyle(AlanSahneTheme.secondary)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if isAdmin(alan) {
                    Button { showInvite = true } label: {
                        HStack(spacing: 6) {
                            KODEIcon(kind: .invite, size: 14)
                            Text("Davet")
                        }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AlanSahneTheme.text)
                            .padding(.horizontal, 10)
                            .frame(height: 34)
                            .background(AlanSahneTheme.elevated)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(AlanSahneTheme.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Davet")
                }
                Menu {
                    Button("Üyeler") { showMembers = true }
                    Button("Odalar") { showRooms = true }
                    if isAdmin(alan), alan.rooms.count < KodeLimits.roomsPerAlanMax {
                        Button("Oda Ekle") { showAddRoom = true }
                    }
                    Button("Alan Ayarları") { showSettings = true }
                    Button(model.isAlanMuted(alan) ? "Sesi Aç" : "Sessize Al") {
                        model.muteAlan(alan, muted: !model.isAlanMuted(alan))
                    }
                    if isAdmin(alan) {
                        Button("Davet Bağlantısı") {
                            UIPasteboard.general.string = model.alanShareLink(alan)
                            model.toast = "Davet bağlantısı kopyalandı"
                        }
                    }
                } label: {
                    KODEIcon(kind: .settings, size: 16)
                        .foregroundStyle(AlanSahneTheme.text)
                        .frame(width: 34, height: 34)
                        .background(AlanSahneTheme.elevated)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(AlanSahneTheme.hairline, lineWidth: 1))
                }
                .accessibilityLabel("Alan menüsü")
            }
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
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
                    .foregroundStyle(Color.black)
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
            selectedAlanID = model.alanlar.first?.id
        }
        if let pendingRoom = model.pendingOpenRoomID {
            selectedRoomID = pendingRoom
        }
        model.viewingAlanID = selectedAlanID
        model.viewingAlanDetail = false
    }

    private func refreshPresence() async {
        var next: [String: Int] = [:]
        var summaries: [String: RosterSummary] = [:]
        for item in model.alanlar {
            var count = 0
            let rooms = item.chatRooms.isEmpty ? item.rooms : item.chatRooms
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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(alan.name) · Canlı Masa")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AlanSahneTheme.text)
                    Text(seatedCount > 0 ? "\(seatedCount) kişi masada" : "Masada konuş, altta yazış")
                        .font(.caption)
                        .foregroundStyle(AlanSahneTheme.secondary)
                }
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    Button("Büyüt") { model.expandAlanMasa(alan: alan) }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AlanSahneTheme.accent)
                    if !alreadySeated {
                        Button("Masaya Otur") { model.sitAtMasa(alan: alan) }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(AlanSahneTheme.accent)
                            .clipShape(Capsule())
                    }
                }
            }
            if let identities = summary?.identities, !identities.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(identities.prefix(KodeLimits.voiceParticipantsMax), id: \.self) { identity in
                            MasaPersonCard(alan: alan, identity: identity, compact: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AlanSahneTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AlanSahneTheme.hairline, lineWidth: 1)
        )
    }
}

struct CanliMasaOrtaCard: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let summary: RosterSummary?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(alan.name) · Canlı Masa")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AlanSahneTheme.text)
                        Text("Masada konuş, altta yazış")
                            .font(.caption)
                            .foregroundStyle(AlanSahneTheme.secondary)
                    }
                    Spacer()
                    Button("Küçült") { model.minimizeAlanMasa() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AlanSahneTheme.text)
                    Button("Büyüt") { model.expandAlanMasa() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AlanSahneTheme.accent)
                }
                masaSeats(now: context.date)
                MasaLiveControls(style: .labeled)
                sahneSlot
            }
            .padding(14)
            .background(AlanSahneTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(AlanSahneTheme.accent.opacity(0.45), lineWidth: 1)
            )
        }
    }

    private func masaSeats(now: Date) -> some View {
        let identities = seatedIdentities
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(identities.prefix(KodeLimits.voiceParticipantsMax), id: \.self) { identity in
                    MasaPersonCard(alan: alan, identity: identity, compact: true, now: now)
                }
                if identities.count < KodeLimits.voiceParticipantsMax {
                    emptySeat
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var seatedIdentities: [String] {
        if let roster = model.sfuRoster?.participants.map(\.identity), !roster.isEmpty {
            return roster
        }
        return summary?.identities ?? [model.localCallIdentity]
    }

    private var emptySeat: some View {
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
        .frame(width: 84)
    }

    private var sahneSlot: some View {
        HStack(spacing: 6) {
            Image(systemName: "rectangle.on.rectangle")
            Text(KODEFeatureFlags.screenSharingEnabled ? "Sahne · Ekran Paylaşımı" : "Sahne · yakında")
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(AlanSahneTheme.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(AlanSahneTheme.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .opacity(KODEFeatureFlags.screenSharingEnabled ? 1 : 0.7)
    }
}

struct CanliMasaExpandedView: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let summary: RosterSummary?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(spacing: 12) {
                HStack {
                    Button("Orta") { model.restoreAlanMasaOrta() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AlanSahneTheme.text)
                    Spacer()
                    Text("\(alan.name) · Canlı Masa")
                        .font(.headline)
                        .foregroundStyle(AlanSahneTheme.text)
                        .lineLimit(1)
                    Spacer()
                    Button("Küçült") { model.minimizeAlanMasa() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AlanSahneTheme.accent)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                expandedTables(now: context.date)
                Spacer(minLength: 4)
                expandedFooter
                    .padding(.horizontal, 16)
                    .padding(.bottom, 18)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AlanSahneTheme.background.ignoresSafeArea())
        }
    }

    private var seated: Bool { model.isSeatedAtMasa(alanID: alan.id) }

    @ViewBuilder
    private var expandedFooter: some View {
        if seated {
            MasaLiveControls(style: .expanded)
        } else {
            VStack(spacing: 10) {
                Text("Boş bir koltuğa dokun")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AlanSahneTheme.secondary)
                Button("Masaya Otur") {
                    model.sitAtMasa(alan: alan, seat: model.firstOpenMasaSeat(identities: seatedIdentities))
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(AlanSahneTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func expandedTables(now: Date) -> some View {
        let seats = model.masaSeatAssignments(identities: seatedIdentities)
        return VStack(spacing: 10) {
            masaTable(title: "Masa 1", seatOffset: 0, seats: seats, now: now)
            masaTable(title: "Masa 2", seatOffset: 4, seats: seats, now: now)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
    }

    private func masaTable(title: String, seatOffset: Int, seats: [Int: String], now: Date) -> some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AlanSahneTheme.elevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(AlanSahneTheme.hairline, lineWidth: 1)
                    )
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        seatSlot(index: seatOffset, seats: seats, now: now)
                        seatSlot(index: seatOffset + 1, seats: seats, now: now)
                    }
                    HStack {
                        Rectangle()
                            .fill(AlanSahneTheme.hairline)
                            .frame(height: 1)
                        Text(title)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AlanSahneTheme.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AlanSahneTheme.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(AlanSahneTheme.hairline, lineWidth: 1))
                        Rectangle()
                            .fill(AlanSahneTheme.hairline)
                            .frame(height: 1)
                    }
                    HStack(spacing: 8) {
                        seatSlot(index: seatOffset + 2, seats: seats, now: now)
                        seatSlot(index: seatOffset + 3, seats: seats, now: now)
                    }
                }
                .padding(10)
            }
        }
    }

    @ViewBuilder
    private func seatSlot(index: Int, seats: [Int: String], now: Date) -> some View {
        if let identity = seats[index] {
            Button {
                model.tapMasaSeat(index, alan: alan)
            } label: {
                MasaPersonCard(alan: alan, identity: identity, compact: true, dense: true, now: now)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
        } else {
            Button {
                model.tapMasaSeat(index, alan: alan)
            } label: {
                VStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(AlanSahneTheme.accent)
                        .frame(width: 48, height: 48)
                        .overlay(Circle().stroke(AlanSahneTheme.accent, lineWidth: 1.6))
                    Text("Otur")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AlanSahneTheme.accent)
                }
                .frame(maxWidth: .infinity, minHeight: 86)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Koltuk \(index + 1), Otur")
        }
    }

    private var seatedIdentities: [String] {
        if seated {
            return model.currentMasaIdentities()
        }
        return Array((summary?.identities ?? model.masaPreviewIdentities(for: alan)).prefix(KodeLimits.voiceParticipantsMax))
    }
}

struct MasaPersonCard: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let identity: String
    var compact: Bool
    var dense: Bool = false
    var now: Date = Date()

    var body: some View {
        let name = displayName
        let size: CGFloat = dense ? 40 : (compact ? 56 : 78)
        VStack(spacing: dense ? 4 : 6) {
            ZStack(alignment: .bottom) {
                masaAvatar(name: name, size: size)
                if cameraOn {
                    Text("CAM")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(AlanSahneTheme.accent)
                        .clipShape(Capsule())
                        .offset(y: 6)
                }
            }
            Text(name)
                .font((dense ? Font.caption2 : Font.caption).weight(.semibold))
                .foregroundStyle(AlanSahneTheme.text)
                .lineLimit(1)
            if !dense {
                Text(model.masaSeatDurationLabel(for: identity, now: now))
                    .font(.caption2)
                    .foregroundStyle(AlanSahneTheme.secondary)
            }
        }
        .frame(width: compact && !dense ? 84 : nil)
        .frame(maxWidth: compact && !dense ? 84 : .infinity)
        .padding(.vertical, dense ? 6 : (compact ? 8 : 12))
        .background(dense ? Color.clear : AlanSahneTheme.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(dense ? Color.clear : (speaking ? AlanSahneTheme.accent : AlanSahneTheme.hairline), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func masaAvatar(name: String, size: CGFloat) -> some View {
        ZStack {
            TimelineView(.animation(minimumInterval: speaking ? 1.0 / 12.0 : 1, paused: !speaking || model.settings.reduceMotion)) { context in
                let level = max(0, min(1, model.speakingLevel(for: identity)))
                let pulse = speaking ? 0.45 + 0.55 * abs(sin(context.date.timeIntervalSinceReferenceDate * (4 + level * 8))) : 0
                Circle()
                    .stroke(Color(hex: "2DD4BF").opacity(speaking ? 0.35 + 0.65 * max(level, pulse) : (cameraOn ? 0.95 : 0.35)), lineWidth: speaking ? 2.2 + 2.4 * max(level, 0.25) : 2.4)
                    .frame(width: size + 8, height: size + 8)
                    .shadow(color: speaking ? Color(hex: "2DD4BF").opacity(0.25 + 0.55 * max(level, pulse)) : .clear, radius: speaking ? 6 : 0)
            }
            if cameraOn, let preview = cameraPreview {
                preview
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                KAvatar(
                    name: name,
                    personID: memberID,
                    callIdentity: identity,
                    size: size,
                    speaking: speaking
                )
            }
        }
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
                    active: !model.callMuted
                ) { model.setCallMuted(!model.callMuted) }
                labeledButton(
                    title: model.callDeafened ? "Hoparlör kapalı" : "Hoparlör açık",
                    icon: model.callDeafened ? .speakerOff : .speaker,
                    active: !model.callDeafened
                ) { model.toggleMasaSpeaker() }
            }
            HStack(spacing: 8) {
                labeledButton(
                    title: model.callCameraOn ? "Kamera açık" : "Kamera kapalı",
                    icon: model.callCameraOn ? .camera : .cameraOff,
                    active: model.callCameraOn
                ) { model.toggleCallCamera() }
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
            compactButton(icon: model.callMuted ? .micOff : .mic, label: "Mikrofon") {
                model.setCallMuted(!model.callMuted)
            }
            compactButton(icon: model.callDeafened ? .speakerOff : .speaker, label: "Hoparlör") {
                model.toggleMasaSpeaker()
            }
            compactButton(icon: model.callCameraOn ? .camera : .cameraOff, label: "Kamera") {
                model.toggleCallCamera()
            }
            compactButton(icon: .leave, label: "Masadan Ayrıl", destructive: true) {
                model.endCall()
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
        .background(AlanSahneTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AlanSahneTheme.hairline, lineWidth: 1)
        )
    }

    private var compactRow: some View {
        HStack(spacing: 6) {
            compactButton(icon: model.callMuted ? .micOff : .mic, label: "Mikrofon") {
                model.setCallMuted(!model.callMuted)
            }
            compactButton(icon: model.callDeafened ? .speakerOff : .speaker, label: "Hoparlör") {
                model.toggleMasaSpeaker()
            }
            compactButton(icon: model.callCameraOn ? .camera : .cameraOff, label: "Kamera") {
                model.toggleCallCamera()
            }
            compactButton(icon: "arrow.up.left.and.arrow.down.right", label: "Büyüt") {
                model.expandAlanMasa()
            }
            compactButton(icon: .leave, label: "Ayrıl", destructive: true) {
                model.endCall()
            }
        }
    }

    private func labeledButton(title: String, icon: KODEIconKind, active: Bool, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                KODEIcon(kind: icon, size: 16)
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(destructive ? Color.white : (active ? Color.black : AlanSahneTheme.text))
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(destructive ? AlanSahneTheme.danger : (active ? AlanSahneTheme.accent : AlanSahneTheme.elevated))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AlanSahneTheme.hairline, lineWidth: destructive || active ? 0 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func compactButton(icon: KODEIconKind, label: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        compactButton(label: label, destructive: destructive, action: action) {
            KODEIcon(kind: icon, size: 16)
        }
    }

    private func compactButton(icon: String, label: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        compactButton(label: label, destructive: destructive, action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
        }
    }

    private func compactButton<Icon: View>(label: String, destructive: Bool = false, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                icon()
                Text(label)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(destructive ? AlanSahneTheme.danger : AlanSahneTheme.text)
            .frame(maxWidth: .infinity, minHeight: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct MiniMasaBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alanName)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AlanSahneTheme.text)
                            .lineLimit(1)
                        Text("\(seatedCount) kişi · \(liveDuration(now: context.date))")
                            .font(.caption2)
                            .foregroundStyle(AlanSahneTheme.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                }
                MasaLiveControls(style: .compact)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(AlanSahneTheme.surface)
            .overlay(alignment: .top) {
                Rectangle().fill(AlanSahneTheme.hairline).frame(height: 1)
            }
        }
    }

    private var alan: KodeAlan? {
        guard let id = model.hangoutAlanID else { return nil }
        return model.alanlar.first(where: { $0.id == id })
    }

    private var alanName: String { alan?.name ?? "Canlı Masa" }

    private var seatedCount: Int {
        max(model.sfuRoster?.participants.count ?? 1, 1)
    }

    private func liveDuration(now: Date) -> String {
        model.masaSeatDurationLabel(for: model.localCallIdentity, now: now)
    }
}

struct AlanSahneMembersSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alan: KodeAlan

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(alan.members) { member in
                        HStack(spacing: 10) {
                            KAvatar(name: member.displayName, personID: member.id, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.displayName)
                                    .foregroundStyle(AlanSahneTheme.text)
                                Text(member.role == .admin ? "Yönetici" : "Üye")
                                    .font(.caption)
                                    .foregroundStyle(AlanSahneTheme.secondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }
            .background(AlanSahneTheme.background.ignoresSafeArea())
            .navigationTitle("Üyeler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct AlanSahneRoomsSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alan: KodeAlan
    @Binding var selectedRoomID: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(alan.chatRooms) { room in
                        Button {
                            selectedRoomID = room.id
                            dismiss()
                        } label: {
                            HStack {
                                Text(alanRoomDisplayName(room.name))
                                    .foregroundStyle(AlanSahneTheme.text)
                                Spacer()
                                if selectedRoomID == room.id {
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
            .background(AlanSahneTheme.background.ignoresSafeArea())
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

    private var liveAlan: KodeAlan {
        model.alanlar.first(where: { $0.id == alan.id }) ?? alan
    }

    private var isAdmin: Bool {
        liveAlan.members.first(where: { $0.id == model.kodeID })?.role == .admin
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    roomsSection
                    membersSection
                }
                .padding(16)
            }
            .background(AlanSahneTheme.background.ignoresSafeArea())
            .navigationTitle("Alan Genel Bakış")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(liveAlan.name)
                .font(.title3.weight(.bold))
                .foregroundStyle(AlanSahneTheme.text)
            Text("\(liveAlan.chatRooms.count) oda · \(liveAlan.members.count) üye · \(seatedTotal) kişi masada")
                .font(.caption)
                .foregroundStyle(AlanSahneTheme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AlanSahneTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AlanSahneTheme.hairline, lineWidth: 1)
        )
    }

    private var roomsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Odalar & Canlı Masalar")
                .font(.caption.weight(.bold))
                .foregroundStyle(AlanSahneTheme.secondary)
            ForEach(liveAlan.chatRooms) { room in
                Button {
                    selectedRoomID = room.id
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(alanRoomDisplayName(room.name))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AlanSahneTheme.text)
                            Spacer()
                            if selectedRoomID == room.id {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(AlanSahneTheme.accent)
                            }
                        }
                        Text(occupancyLabel(for: room))
                            .font(.caption)
                            .foregroundStyle(AlanSahneTheme.secondary)
                        let people = seatedPeople(for: room)
                        if !people.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(people, id: \.self) { identity in
                                        HStack(spacing: 6) {
                                            KAvatar(name: displayName(identity), personID: memberID(identity), callIdentity: identity, size: 22)
                                            Text(displayName(identity))
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(AlanSahneTheme.text)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(AlanSahneTheme.elevated)
                                        .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(AlanSahneTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(selectedRoomID == room.id ? AlanSahneTheme.accent.opacity(0.55) : AlanSahneTheme.hairline, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            if isAdmin, liveAlan.rooms.count < KodeLimits.roomsPerAlanMax {
                if addingRoom {
                    HStack(spacing: 8) {
                        TextField("Oda adı", text: $roomNameDraft)
                            .textInputAutocapitalization(.sentences)
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(AlanSahneTheme.elevated)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Button("Kaydet") {
                            model.addAlanRoom(alanID: liveAlan.id, name: roomNameDraft)
                            roomNameDraft = ""
                            addingRoom = false
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AlanSahneTheme.accent)
                        .disabled(roomNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(14)
                    .background(AlanSahneTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(AlanSahneTheme.hairline, lineWidth: 1)
                    )
                } else {
                    Button {
                        addingRoom = true
                    } label: {
                        HStack {
                            Image(systemName: "plus")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                        }
                        .foregroundStyle(AlanSahneTheme.accent)
                        .padding(14)
                        .background(AlanSahneTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(AlanSahneTheme.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Oda ekle")
                }
            }
        }
    }

    private var membersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Üyeler")
                .font(.caption.weight(.bold))
                .foregroundStyle(AlanSahneTheme.secondary)
            ForEach(liveAlan.members) { member in
                HStack(spacing: 10) {
                    KAvatar(name: member.displayName, personID: member.id, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(member.displayName)
                                .foregroundStyle(AlanSahneTheme.text)
                            if member.role == .admin {
                                Text("Yönetici")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(AlanSahneTheme.accent)
                                    .clipShape(Capsule())
                            }
                        }
                        Text(memberStatus(member))
                            .font(.caption)
                            .foregroundStyle(AlanSahneTheme.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(AlanSahneTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
