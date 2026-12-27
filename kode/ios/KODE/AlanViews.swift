import SwiftUI
import KODECore

struct AlanlarView: View {
    @EnvironmentObject var model: AppModel
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""

    var body: some View {
        NavigationStack {
            Group {
                if model.alanlar.isEmpty {
                    KODEEmptyState(
                        icon: "square.grid.2x2",
                        title: "Henüz alan yok",
                        detail: "Alan, odaları olan küçük bir topluluktur. En fazla 50 üye ve 8 oda."
                    )
                } else {
                    List {
                        ForEach(model.alanlar) { alan in
                            NavigationLink {
                                AlanDetailView(alanID: alan.id)
                            } label: {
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
                    .scrollContentBackground(.hidden)
                }
            }
            .background(model.palette.background)
            .navigationTitle("Alanlar")
            .kodeHeaderChrome()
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
                    Text(AlanInvite.link(for: alan.inviteCode))
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                    Text("\(alan.members.count)/\(KodeLimits.alanMembersMax) üye")
                        .font(.caption)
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
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(model.palette.background)
        .navigationTitle(alan?.name ?? "Alan")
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
        Button {
            model.startAlanRoomCall(alan: alan, room: room)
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
                Spacer()
                Text("Katıl").font(.caption)
            }
        }
        .task {
            summary = await model.refreshRoomSummary(alanID: alan.id, roomID: room.id)
        }
    }
}
