import SwiftUI
import KODECore

struct AlanlarScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var selectedAlanID: String?
    @State private var selectedRoomID: String?
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var showInvite = false

    private var alan: KodeAlan? {
        if let selectedAlanID { return model.alanlar.first(where: { $0.id == selectedAlanID }) }
        return model.alanlar.first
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
                masaBuyuk(alan)
                    .zIndex(4)
            }
        }
        .kodeTabRoot()
        .onAppear { sync() }
        .onChange(of: model.alanlar.map(\.id)) { _, _ in sync() }
        .onChange(of: model.pendingOpenAlanID) { _, id in
            if let id { selectedAlanID = id }
        }
        .sheet(isPresented: $showInvite) {
            if let alan { AlanFriendInviteSheet(alan: alan) }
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
            if model.isSeatedAtMasa(alanID: alan.id), model.alanMasaPresentation != .kucuk {
                masaOrta(alan)
            } else {
                Button {
                    model.previewAlanMasaID = alan.id
                    model.alanMasaPresentation = .buyuk
                } label: {
                    Text("Canlı Masa")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            ZamanIziAlanChatView(alanID: alan.id, roomID: room.id, embedded: true)
        }
    }

    private func header(_ alan: KodeAlan) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Alanlar")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Text(alan.name)
                    .font(.caption)
                    .foregroundStyle(Color(hex: "A1A7B5"))
            }
            Spacer()
            Menu {
                Button("Alan kur") { showCreate = true }
                Button("Alana katıl") { showJoin = true }
                Button("Arkadaşlarını Davet Et") { showInvite = true }
            } label: {
                KODEIcon(kind: .plus, size: 16, stroke: 1.9, style: .chrome)
                    .frame(width: 36, height: 36)
                    .background(Color(hex: "101218"))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var alanRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.orderedAlanlar()) { item in
                    Button {
                        selectedAlanID = item.id
                        selectedRoomID = item.chatRooms.first?.id
                    } label: {
                        Text(item.name)
                            .font(.caption.weight(.bold))
                            .kodeFitLabel()
                            .foregroundStyle(item.id == alan?.id ? Color(hex: "2DD4BF") : Color(hex: "A1A7B5"))
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(Color(hex: "101218"))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 6)
    }

    private func masaOrta(_ alan: KodeAlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(alan.name) · Canlı Masa")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Spacer()
                Button("Büyüt") { model.expandAlanMasa(alan: alan) }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                Button("Küçült") { model.minimizeAlanMasa() }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "A1A7B5"))
            }
            seatRow(alan)
            MasaLiveControls(style: .compact)
        }
        .padding(12)
        .background(Color(hex: "101218"))
    }

    private func masaBuyuk(_ alan: KodeAlan) -> some View {
        VStack(spacing: 12) {
            HStack {
                Text("\(alan.name) · Canlı Masa")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Spacer()
                Button("Orta") { model.restoreAlanMasaOrta() }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            seatRow(alan)
            if model.isSeatedAtMasa(alanID: alan.id) {
                MasaLiveControls(style: .expanded)
                    .padding(.horizontal, 16)
            } else {
                Button("Masaya Otur") { model.sitAtMasa(alan: alan) }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: "042423"))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color(hex: "2DD4BF"))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "07080C").ignoresSafeArea())
    }

    private func seatRow(_ alan: KodeAlan) -> some View {
        let identities = model.masaPreviewIdentities(for: alan)
        let seats = model.masaSeatAssignments(identities: identities)
        return HStack(spacing: 8) {
            ForEach(0..<8, id: \.self) { seat in
                let identity = seats[seat]
                let speaking = identity.map { model.speakingIDs.contains($0) } ?? false
                Button {
                    model.tapMasaSeat(seat, alan: alan)
                } label: {
                    VStack(spacing: 4) {
                        Circle()
                            .stroke(speaking ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: speaking ? 3 : 1)
                            .frame(width: 36, height: 36)
                            .overlay {
                                Text(identity == nil ? "\(seat + 1)" : "●")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Color(hex: "F3F4F6"))
                            }
                        Text("Masa \(seat + 1)")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color(hex: "6E7585"))
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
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

    private func sync() {
        if selectedAlanID == nil { selectedAlanID = model.alanlar.first?.id }
        if selectedRoomID == nil { selectedRoomID = alan?.chatRooms.first?.id }
    }
}
