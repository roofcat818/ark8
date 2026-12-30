import SwiftUI
import UIKit
import PhotosUI
import KODECore

/// Kapak genişliği yerleşimi belirler. Görüntü 2:1 kutuyu doldurur ve kırpılır.
struct AlanCoverFill<Placeholder: View>: View {
    var image: UIImage?
    @ViewBuilder var placeholder: () -> Placeholder

    var body: some View {
        Color.clear
            .aspectRatio(2, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholder()
                }
            }
            .clipped()
    }
}

extension AlanCoverFill where Placeholder == LinearGradient {
    init(image: UIImage?) {
        self.image = image
        self.placeholder = {
            LinearGradient(colors: [Koz.raised, Koz.surface, Koz.ink], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct AlanlarView: View {
    var body: some View {
        AlanCanliSahneView()
    }
}

private struct AlanlarHandoffListView: View {
    @EnvironmentObject var model: AppModel
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var nameDraft = ""
    @State private var codeDraft = ""
    @State private var selectedAlanID: String?
    @State private var selectedRoomID: String?
    @State private var showMembers = false
    @State private var voicePresence: [String: Int] = [:]
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationStack {
            alanList
        }
    }

    private var iPadColumns: some View {
        HStack(spacing: 0) {
            NavigationStack {
                VStack(spacing: 0) {
                    HStack {
                        KODELogo(size: 28)
                        Text("KODE")
                            .font(.headline)
                            .foregroundStyle(model.palette.text)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    Text("Alanlar")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                    alanList
                }
                .background(KozBackdrop())
            }
                .frame(width: 280)
            Divider().overlay(model.palette.hairline)
            if let selectedAlanID {
                AlanDetailView(alanID: selectedAlanID, selectedRoomID: $selectedRoomID, embedsRoomNavigation: false)
                    .frame(width: 340)
                Divider().overlay(model.palette.hairline)
                if let selectedRoomID {
                    AlanRoomChatScreen(alanID: selectedAlanID, roomID: selectedRoomID, showsMemberToggle: true, showMembers: $showMembers)
                } else {
                    KODEEmptyState(icon: "door.left.hand.open", title: "Bir oda seçin", detail: "Metin odası burada açılır.")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(KozBackdrop())
                }
                if showMembers, let alan = model.alanlar.first(where: { $0.id == selectedAlanID }) {
                    Divider().overlay(model.palette.hairline)
                    AlanMemberColumn(alan: alan)
                        .frame(width: 240)
                }
            } else {
                KODEEmptyState(icon: "square.grid.2x2", title: "Bir alan seçin", detail: "Odalar ve üyeler burada açılır.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(KozBackdrop())
            }
        }
        .background(KozBackdrop())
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
                VStack(spacing: 12) {
                    KODEEmptyState(
                        icon: "square.grid.2x2",
                        title: "Henüz alan yok",
                        detail: "Odaları olan küçük bir topluluk kurun veya davet bağlantısıyla katılın.",
                        actionTitle: "Alan oluştur",
                        action: { showCreate = true }
                    )
                    alanActionButton("Bağlantı ile katıl", icon: "link") { showJoin = true }
                        .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(KozBackdrop())
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: KODESpace.listSection) {
                        HStack(spacing: 10) {
                            alanActionButton("Alan oluştur", icon: "plus.circle.fill") { showCreate = true }
                            alanActionButton("Bağlantı ile katıl", icon: "link") { showJoin = true }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        KODEGroupedCard(title: "Alanların") {
                            ForEach(model.alanlar) { alan in
                                NavigationLink {
                                    AlanDetailView(alanID: alan.id)
                                } label: {
                                    alanRow(alan)
                                }
                                KODEHairline()
                            }
                        }
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 76)
                }
                .kodeScrollChrome()
            }
        }
        .background(KozBackdrop())
        .kodeTabRoot()
        .onAppear { model.viewingAlanID = nil }
        .refreshable {
            model.watchSocialMailboxes()
            await refreshAlanVoice()
        }
        .task { await refreshAlanVoice() }
        .navigationDestination(isPresented: Binding(
            get: {
                guard let id = model.pendingOpenAlanID else { return false }
                return model.alanlar.contains(where: { $0.id == id })
            },
            set: {
                if !$0 {
                    model.pendingOpenAlanID = nil
                    model.pendingOpenRoomID = nil
                }
            }
        )) {
            if let id = model.pendingOpenAlanID {
                AlanDetailView(alanID: id)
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

    private func refreshAlanVoice() async {
        var next: [String: Int] = [:]
        for alan in model.alanlar {
            var count = 0
            for room in alan.rooms where room.isVoice {
                if let summary = await model.refreshRoomSummary(alanID: alan.id, roomID: room.id) {
                    count += summary.count
                }
            }
            if count > 0 { next[alan.id] = count }
        }
        voicePresence = next
    }

    private func alanActionButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(model.palette.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, KODESpace.listRow)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(model.palette.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func alanRow(_ alan: KodeAlan) -> some View {
        let unread = model.alanUnreadCount(alan)
        return HStack(spacing: 12) {
            // Show the Alan's chosen photo; AlanIconView falls back to the letter tile.
            AlanIconView(alan: alan, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(alan.name)
                    .font(unread > 0 ? .body.weight(.bold) : .body)
                    .foregroundStyle(model.palette.text)
                HStack(spacing: 6) {
                    Text("\(alan.rooms.count) oda · \(voicePresence[alan.id] ?? 0) kişi içeride")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                    if (voicePresence[alan.id] ?? 0) > 0 {
                        KODEPulseDot(active: true, size: 7)
                    }
                }
            }
            Spacer()
            if unread > 0 {
                Text(unread > 99 ? "99+" : "\(unread)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, KODESpace.listRow)
        .frame(minHeight: KODESpace.listMinRow)
    }
}

struct AlanDetailView: View {
    @EnvironmentObject var model: AppModel
    let alanID: String
    var selectedRoomID: Binding<String?>? = nil
    var embedsRoomNavigation = true

    /// Height of the custom bottom tab bar (icons + labels + padding), so bottom
    /// buttons stay fully visible and tappable above it on every iPhone size.
    static let bottomTabBarClearance: CGFloat = 64
    @State private var roomName = ""
    @State private var showRoom = false
    @State private var selectedMember: GroupMember?
    @State private var pendingKick: GroupMember?
    @State private var summaries: [String: RosterSummary] = [:]
    @State private var showVoiceDebug = false
    @State private var showSettings = false
    @State private var showOverview = false
    @State private var showFriendInvite = false
    @State private var showMembersMenu = false

    var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }

    var body: some View {
      ZStack(alignment: .topTrailing) {
        ScrollView {
            if let alan {
                VStack(alignment: .leading, spacing: 16) {
                    alanHeaderBanner(alan)
                    roomPanel(title: "METİN ODALARI", icon: "door.left.hand.open") {
                        let textRooms = alan.rooms.filter { !$0.isVoice }
                        ForEach(textRooms) { room in
                            textRoomRow(alan: alan, room: room)
                        }
                        if alan.rooms.count < KodeLimits.roomsPerAlanMax, alan.canModerate(model.kodeID) {
                            Button { showRoom = true } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(model.palette.accent)
                                        .frame(width: 36, height: 36)
                                        .background(model.palette.accent.opacity(0.14))
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    Text("Oda ekle")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(model.palette.accent)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 12)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                    roomPanel(title: "SES ODALARI", icon: "speaker.wave.2.fill") {
                        let voiceRooms = alan.rooms.filter(\.isVoice)
                        if voiceRooms.isEmpty {
                            Text("Ses odası yok")
                                .font(KODEType.caption)
                                .foregroundStyle(model.palette.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 14)
                        }
                        ForEach(voiceRooms) { room in
                            voiceRoomBlock(alan: alan, room: room)
                        }
                    }
                }
                .padding(.vertical, 12)
                .padding(.bottom, 8)
            }
        }
        .scrollDisabled(showMembersMenu)
        if showMembersMenu, let alan {
            Color.black.opacity(0.18)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { showMembersMenu = false } }
                .transition(.opacity)
            membersDropdown(alan)
                .padding(.top, 8)
                .padding(.trailing, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
      }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let alan {
                inviteButtons(alan)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity)
                    .kozChrome(.bottom)
            }
        }
        .background(KozBackdrop())
        .navigationTitle(alan?.name ?? "Alan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button { showOverview = true } label: {
                    HStack(spacing: 8) {
                        if let alan {
                            AlanIconView(alan: alan, size: 28)
                        }
                        Text(alan?.name ?? "Alan")
                            .font(.headline)
                            .foregroundStyle(model.palette.text)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Alan ayarları")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        showMembersMenu.toggle()
                    }
                } label: {
                    Image(systemName: "person.2.fill")
                        .foregroundStyle(showMembersMenu ? model.palette.accent : model.palette.text)
                }
                .accessibilityLabel("Üyeler")
            }
        }
        .kodeScrollChrome()
        .task(id: alanID) {
            while !Task.isCancelled {
                await refreshSummaries()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
        .onAppear {
            model.viewingAlanID = alanID
            model.viewingAlanDetail = true
            if model.pendingAlanSettingsID == alanID { showOverview = true }
        }
        .onDisappear {
            model.viewingAlanDetail = false
        }
        .sheet(isPresented: $showOverview) {
            if let alan {
                AlanGenelBakisSheet(alan: alan, summaries: summaries, selectedRoomID: selectedRoomID ?? .constant(nil))
            }
        }
        .sheet(isPresented: $showFriendInvite) {
            if let alan {
                AlanFriendInviteSheet(alan: alan)
            }
        }
        .sheet(item: $selectedMember) { member in
            NavigationStack {
                VStack(spacing: 12) {
                    KozProfileHero(personID: member.id, name: member.displayName)
                    Text(member.displayName).font(.title3.weight(.semibold))
                    Text(member.role.turkishLabel).foregroundStyle(model.palette.secondary)
                    Text(model.memberActivity(for: member))
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                    if let contact = model.contacts.first(where: { $0.id == member.id }) {
                        Button("Mesaj gönder") {
                            model.pendingOpenChatID = contact.id
                            model.selectedTab = 0
                            selectedMember = nil
                        }
                        .buttonStyle(KODEPrimaryButtonStyle())
                    }
                    if let alan, alan.canModerate(model.kodeID), member.id != model.kodeID, member.role == .member || (alan.canAdminister(model.kodeID) && member.role != .admin) {
                        Button("Üyeyi çıkar", role: .destructive) { pendingKick = member }
                    }
                }
                .padding(24)
                .navigationTitle("Üye")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { selectedMember = nil } } }
            }
            .presentationDetents([.large])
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

    private func roomPanel<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(model.palette.accent)
                Text(title)
                    .font(.caption.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(model.palette.secondary)
            }
            .padding(.horizontal, 4)
            VStack(spacing: 8) {
                content()
            }
            .padding(8)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(model.palette.hairline, lineWidth: 1)
            )
        }
        .padding(.horizontal, 16)
    }

    private func textRoomRow(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        let unread = model.roomUnreadCount(alanID: alan.id, roomID: room.id)
        return Button {
            if let selectedRoomID {
                selectedRoomID.wrappedValue = room.id
            } else {
                model.pendingOpenRoomID = room.id
            }
        } label: {
            HStack(spacing: 12) {
                KozRoomGlyph(size: 18, active: unread > 0)
                    .frame(width: 36, height: 36)
                    .background(unread > 0 ? model.palette.accent.opacity(0.16) : model.palette.elevated)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(room.name)
                    .font(unread > 0 ? .body.weight(.bold) : .body.weight(.medium))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if unread > 0 {
                    Text(unread > 99 ? "99+" : "\(unread)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color(hex: "FF7A6B"))
                        .clipShape(Capsule())
                        .accessibilityLabel("\(unread) okunmamış")
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.secondary)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(model.palette.elevated.opacity(unread > 0 ? 1 : 0.7))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(unread > 0 ? model.palette.accent.opacity(0.45) : model.palette.hairline.opacity(0.7), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(room.name)
    }

    private func voiceRoomBlock(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        let summary = summaries[room.id]
        let joined = model.activeCall?.contactID == CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(joined ? model.palette.onAccent : model.palette.accent)
                    .frame(width: 36, height: 36)
                    .background(joined ? model.palette.accent : model.palette.accent.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(room.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                    .onLongPressGesture {
                        if model.showsVoiceDebug { showVoiceDebug.toggle() }
                    }
                Spacer(minLength: 8)
                if joined {
                    Button("Ayrıl") { model.endCall() }
                        .buttonStyle(KODEPillButtonStyle(role: .destructiveFilled))
                } else {
                    Button("Sese katıl") { model.startAlanRoomCall(alan: alan, room: room) }
                        .buttonStyle(KODEPillButtonStyle(role: .primary))
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 58)
            .contentShape(Rectangle())
            .onTapGesture {
                // Tapping anywhere on the voice room row joins, like the "Sese katıl" button.
                if !joined { model.startAlanRoomCall(alan: alan, room: room) }
            }
            if showVoiceDebug, joined {
                Text(model.voiceDebugLine)
                    .font(.caption2.monospaced())
                    .foregroundStyle(model.palette.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
            let identities = voiceIdentities(summary)
            if !identities.isEmpty {
                ForEach(orderedVoiceMembers(identities), id: \.self) { identity in
                    voiceMemberRow(identity: identity, alan: alan, roomID: room.id, joinedHere: joined)
                }
            } else if let summary, summary.count > 0 {
                Text("\(summary.count) kişi seste")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
        }
        .background(model.palette.elevated.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(joined ? model.palette.accent.opacity(0.55) : model.palette.hairline.opacity(0.7), lineWidth: 1)
        )
    }

    private func inviteButtons(_ alan: KodeAlan) -> some View {
        HStack(spacing: 10) {
            if isAdmin(alan) {
                Button { showFriendInvite = true } label: {
                    Label("Alana Davet Et", systemImage: "person.badge.plus")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .buttonStyle(KODEPrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func membersDropdown(_ alan: KodeAlan) -> some View {
        let admins = alan.members.filter { $0.role == .admin }
        let members = alan.members.filter { $0.role != .admin }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Üyeler")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(model.palette.text)
                Spacer()
                Text("\(alan.members.count) üye")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            Rectangle().fill(model.palette.hairline).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !admins.isEmpty {
                        dropdownSectionTitle("YÖNETİCİ")
                        ForEach(admins) { member in
                            memberRow(member, alan: alan)
                        }
                    }
                    if !members.isEmpty {
                        dropdownSectionTitle("ÜYELER")
                        ForEach(members) { member in
                            memberRow(member, alan: alan)
                        }
                    }
                    if model.alanKodiEnabled(alan.id) {
                        dropdownSectionTitle("BOT")
                        AlanKodiMemberRow(compact: true)
                    }
                }
                .padding(.bottom, 6)
            }
        }
        .frame(width: min(320, UIScreen.main.bounds.width - 24))
        .frame(height: min(membersDropdownHeight(admins: admins.count, members: members.count + (model.alanKodiEnabled(alan.id) ? 1 : 0)), min(UIScreen.main.bounds.height * 0.55, 440)))
        .background(model.palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(model.palette.hairline, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }

    private func membersDropdownHeight(admins: Int, members: Int) -> CGFloat {
        var height: CGFloat = 45 + 6
        if admins > 0 { height += 26 + CGFloat(admins) * KODESpace.listMinRow }
        if members > 0 { height += 26 + CGFloat(members) * KODESpace.listMinRow }
        return height
    }

    private func dropdownSectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.caption2.weight(.bold))
            .tracking(0.8)
            .foregroundStyle(model.palette.secondary)
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 2)
    }

    private func voiceIdentities(_ summary: RosterSummary?) -> [String] {
        if let summary, !summary.identities.isEmpty { return summary.identities }
        return []
    }

    private func orderedVoiceMembers(_ identities: [String]) -> [String] {
        let mine = identities.filter { $0 == model.localCallIdentity }
        let others = identities.filter { $0 != model.localCallIdentity }
        return mine + others
    }

    private func voiceMemberRow(identity: String, alan: KodeAlan, roomID: String, joinedHere: Bool) -> some View {
        let name = participantHandle(identity, alan: alan)
        let isSelf = identity == model.localCallIdentity
        return HStack(spacing: 8) {
            KAvatar(name: name, callIdentity: identity, size: 22, speaking: model.speakingIDs.contains(identity))
            Text(name)
                .font(.caption)
                .foregroundStyle(model.palette.text)
                .lineLimit(1)
            if model.isParticipantMuted(identity) {
                Image(systemName: "mic.slash.fill")
                    .font(.caption2)
                    .foregroundStyle(Color.red)
            }
            Spacer()
            if isSelf && joinedHere {
                Button {
                    model.setCallMuted(!model.callMuted)
                } label: {
                    Image(systemName: model.callMuted ? "mic.slash.fill" : "mic.fill")
                        .font(.caption)
                        .foregroundStyle(model.callMuted ? Color.red : model.palette.text)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Mikrofon")
                CallAudioRouteButton(compact: true)
                Button {
                    model.toggleCallDeafened()
                } label: {
                    Image(systemName: model.callDeafened ? "speaker.slash.fill" : "speaker.wave.2")
                        .font(.caption)
                        .foregroundStyle(model.callDeafened ? model.palette.accent : model.palette.text)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Sessiz")
            }
        }
        .contextMenu {
            if !isSelf, alan.canModerate(model.kodeID) {
                Button("Sustur") { model.moderateAlanVoice(alan: alan, roomID: roomID, target: identity, action: "mute") }
                Button("Masadan çıkar", role: .destructive) { model.moderateAlanVoice(alan: alan, roomID: roomID, target: identity, action: "kick") }
            }
        }
        .padding(.leading, 28)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
    }

    private func memberRow(_ member: GroupMember, alan: KodeAlan) -> some View {
        Button {
            showMembersMenu = false
            selectedMember = member
        } label: {
            HStack(spacing: 10) {
                KAvatar(name: member.displayName, personID: member.id, size: 34)
                    .overlay(alignment: .bottomTrailing) { MemberPresenceBadge(memberID: member.id, size: 10) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(member.displayName)
                            .foregroundStyle(member.role == .admin ? model.palette.accent : model.palette.text)
                        AlanRoleBadge(role: member.role)
                    }
                    Text(model.memberActivity(for: member))
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, KODESpace.listRow)
            .frame(minHeight: KODESpace.listMinRow)
            .kozListRowFrame()
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
        }
        .buttonStyle(KODEPressButtonStyle())
        .contextMenu {
            if alan.canAdminister(model.kodeID), member.id != model.kodeID {
                if member.role != .moderator {
                    Button("Moderatör yap") { model.setAlanMemberRole(member.id, alanID: alan.id, role: .moderator) }
                }
                if member.role == .moderator {
                    Button("Moderatörlüğü kaldır") { model.setAlanMemberRole(member.id, alanID: alan.id, role: .member) }
                }
                Button(member.role == .admin ? "Üye yap" : "Yönetici yap") {
                    model.setAlanMemberRole(member.id, alanID: alan.id, role: member.role == .admin ? .member : .admin)
                }
            }
            if alan.canModerate(model.kodeID), member.id != model.kodeID, member.role == .member || alan.canAdminister(model.kodeID) && member.role != .admin {
                Button("Üyeyi çıkar", role: .destructive) { pendingKick = member }
            }
        }
    }

    private func isAdmin(_ alan: KodeAlan) -> Bool {
        alan.members.first(where: { $0.id == model.kodeID })?.role == .admin
    }

    private func participantName(_ identity: String, alan: KodeAlan) -> String {
        if let member = alan.members.first(where: { member in
            member.id == identity || model.relayIdentity(for: member.signingPub) == identity
        }) {
            return member.displayName
        }
        return model.callDisplayName(for: identity)
    }

    private func participantHandle(_ identity: String, alan: KodeAlan) -> String {
        if identity == model.localCallIdentity || identity == model.kodeID {
            let username = UserDefaults.standard.string(forKey: "kode.username") ?? ""
            if !username.isEmpty { return "@\(username)" }
        }
        if let member = alan.members.first(where: { model.relayIdentity(for: $0.signingPub) == identity || $0.id == identity }),
           let username = model.contacts.first(where: { $0.id == member.id })?.username,
           !username.isEmpty {
            return "@\(username)"
        }
        return participantName(identity, alan: alan)
    }

    private func alanHeaderBanner(_ alan: KodeAlan) -> some View {
        VStack(spacing: 0) {
            if let image = model.displayedAlanCoverImage(alan) {
                AlanCoverFill(image: image)
                    .overlay(alignment: .bottom) {
                        LinearGradient(colors: [.clear, model.palette.surface], startPoint: .top, endPoint: .bottom)
                            .frame(height: 48)
                    }
            }
            HStack(spacing: 12) {
                AlanIconView(alan: alan, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(alan.name)
                        .font(KODEType.headline)
                        .foregroundStyle(model.palette.text)
                    Text(alan.detail.isEmpty ? "\(alan.members.count) üye" : alan.detail)
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.horizontal, 14)
    }

    private func refreshSummaries() async {
        guard let alan else { return }
        for room in alan.rooms {
            summaries[room.id] = await model.refreshRoomSummary(alanID: alan.id, roomID: room.id)
        }
    }
}

struct AlanFriendInviteSheet: View {
    let alan: KodeAlan

    var body: some View {
        KozAlanInviteView(alan: alan)
    }
}

struct FriendInvitePicker: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let title: String
    let remaining: Int
    let candidates: [Contact]
    @Binding var selected: Set<String>
    var onSend: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if candidates.isEmpty {
                        KODEEmptyState(
                            icon: "person.2",
                            title: "Davet edilecek arkadaş yok",
                            detail: "Önce bir arkadaş ekleyin. Zaten üye olanlar listede görünmez."
                        )
                    } else {
                        Text("En fazla \(remaining) kişi daha eklenebilir.")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                        KODEGroupedCard(title: "Arkadaşlar") {
                            ForEach(candidates) { contact in
                                Button {
                                    toggle(contact.id)
                                } label: {
                                    HStack(spacing: 12) {
                                        KAvatar(name: contact.shownName, personID: contact.id, size: 36)
                                        Text(contact.shownName).foregroundStyle(model.palette.text)
                                        Spacer()
                                        Image(systemName: selected.contains(contact.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selected.contains(contact.id) ? model.palette.accent : model.palette.secondary)
                                    }
                                    .padding(14)
                                }
                                .buttonStyle(KODEPressButtonStyle())
                                .disabled(!selected.contains(contact.id) && selected.count >= remaining)
                                KODEHairline()
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(KozBackdrop())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button("Gönder", action: onSend)
                            .disabled(selected.isEmpty)
                        KCloseButton()
                    }
                }
            }
        }
    }

    private func toggle(_ id: String) {
        if selected.contains(id) {
            selected.remove(id)
        } else if selected.count < remaining {
            selected.insert(id)
        }
    }
}

struct AlanMemberColumn: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    @State private var pendingKick: GroupMember?
    @State private var roleTarget: GroupMember?

    private var liveAlan: KodeAlan {
        model.alanlar.first(where: { $0.id == alan.id }) ?? alan
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                KODEGroupedCard(title: "Yönetici") {
                    ForEach(liveAlan.members.filter { $0.role == .admin }) { member in
                        memberLine(member)
                    }
                }
                let onlineMembers = liveAlan.members.filter { $0.role != .admin }
                if !onlineMembers.isEmpty {
                    KODEGroupedCard(title: "Çevrimiçi") {
                        ForEach(onlineMembers) { member in
                            memberLine(member)
                        }
                    }
                }
                if model.alanKodiEnabled(liveAlan.id) {
                    KODEGroupedCard(title: "Bot") {
                        AlanKodiMemberRow(compact: false)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .background(KozBackdrop())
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

    private func memberLine(_ member: GroupMember) -> some View {
        HStack(spacing: 8) {
            KAvatar(name: member.displayName, personID: member.id, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(member.role == .admin ? model.palette.accent : model.palette.text)
                Text(model.memberActivity(for: member))
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
            if liveAlan.canAdminister(model.kodeID), member.id != model.kodeID, member.role != .admin {
                Button("Rol ver") { roleTarget = member }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Koz.apricot)
            }
            if canKick(member) {
                Button { pendingKick = member } label: {
                    Image(systemName: "person.fill.xmark")
                        .foregroundStyle(Koz.danger)
                }
                .accessibilityLabel("\(member.displayName) kişisini çıkar")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .kozListRowFrame()
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
    }

    private func canKick(_ member: GroupMember) -> Bool {
        guard liveAlan.canModerate(model.kodeID), member.id != model.kodeID, member.role != .admin else { return false }
        if liveAlan.canAdminister(model.kodeID) { return true }
        return member.role == .member
    }
}

struct AlanRoomChatScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alanID: String
    let roomID: String
    var showsMemberToggle = false
    var showMembers: Binding<Bool>? = nil
    var embedded = false
    var selectedRoomID: Binding<String?>? = nil
    var onAddRoom: (() -> Void)? = nil
    var aboveComposer: AnyView? = nil
    @State private var voiceRoom: KodeAlanRoom?
    @State private var voiceCount = 0
    @State private var showInfo = false
    @State private var draftBridge = ChatDraftBridge()
    @State private var composerEmpty = true
    @State private var alanComposerDraft = ""
    @State private var alanChatColumnHeight: CGFloat = 0
    @State private var alanTableHeight: CGFloat = 0
    @ObservedObject private var alanKeyboard = KODEKeyboardGate.shared
    @State private var draftSaveTask: Task<Void, Never>?
    @State private var replyTo: ChatMessage?
    @FocusState private var composerFocused: Bool
    @State private var alanKeyboardTick = 0
    @State private var scroll = ChatScrollState()
    @State private var scrollPositionID: String?
    @State private var showAttach = false
    @State private var showDrawer = false
    @State private var showStickerDrawer = false
    @State private var showGIF = false
    @State private var showCamera = false
    @State private var showGallery = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var pendingMedia: [PendingMedia] = []
    @State private var showMediaPreview = false
    @State private var preparingMedia = false
    @State private var holding = false
    @State private var cancelArmed = false
    @State private var recordStartedAt: Date?
    @StateObject private var telsizSession = TelsizComposerSession()

    var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }
    var room: KodeAlanRoom? { alan?.rooms.first(where: { $0.id == roomID }) }
    var threadID: String { CallChrome.alanRoomContactID(alanID: alanID, roomID: roomID) }

    private var alanCommandListOpen: Bool {
        alanKeyboard.isOpen && AlanKodi.looksLikeSlash(alanComposerDraft)
    }

    private var alanCommandListHeight: CGFloat {
        let table = alanTableHeight > 0 ? alanTableHeight : (aboveComposer == nil ? 0 : AlanKodiCommandListLayout.compactTableReserve)
        let available = alanChatColumnHeight > 0 ? alanChatColumnHeight : 280
        return AlanKodiCommandListLayout.listHeight(available: available, table: table)
    }

    var body: some View {
        if let alan, let room {
            VStack(spacing: 0) {
                if !embedded {
                    header(alan: alan, room: room)
                }
                pinnedStrip
                alanPlayBanners(alan: alan, room: room)
                if let voiceRoom, voiceCount > 0, !embedded || voiceRoom.id != model.masaRoom(for: alan)?.id {
                    voiceBanner(alan: alan, room: voiceRoom, count: voiceCount)
                }
                messageList(alan: alan)
                VStack(spacing: 0) {
                    if let aboveComposer, !showDrawer, !showStickerDrawer, !showGIF {
                        aboveComposer
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                            .background {
                                GeometryReader { geo in
                                    Color.clear.preference(key: AlanChatTableHeightKey.self, value: geo.size.height)
                                }
                            }
                    }
                    if let line = model.typingPreview(for: threadID) {
                        HStack(spacing: 8) {
                            KAvatar(name: model.typingPreview(for: threadID) ?? "D", size: 18)
                            Text(line)
                                .font(KODEType.caption)
                                .foregroundStyle(model.palette.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                    }
                    if showDrawer {
                        EmojiStickerDrawer(onEmoji: { emoji in
                            draftBridge.append(emoji)
                        })
                    }
                    if showStickerDrawer {
                        SparkStickerPickerDrawer(onSparkSticker: { sticker in
                            model.sendAlanSparkSticker(sticker, alan: alan, room: room, replyTo: replyTo?.id)
                            replyTo = nil
                            showStickerDrawer = false
                        }, onMistikSticker: { sticker in
                            model.sendAlanMistikSticker(sticker, alan: alan, room: room, replyTo: replyTo?.id)
                            replyTo = nil
                            showStickerDrawer = false
                        })
                    }
                    if showGIF {
                        GIFDrawer { gif in
                            let url = gif.sendURL
                            model.sendAlanRoomText(url, alan: alan, room: room, replyTo: replyTo?.id, gif: true)
                            replyTo = nil
                            showGIF = false
                        }
                    }
                    AlanKodiComposerAccessory(alan: alan, draft: alanComposerDraft, maxHeight: alanCommandListHeight) { command in
                        draftBridge.replace(command)
                        alanComposerDraft = command
                        composerEmpty = command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    }
                    composer(room: room, alan: alan)
                }
                .kozChrome(.bottom)
            }
            .background {
                if embedded { Color.clear } else { KozBackdrop() }
            }
            .background {
                GeometryReader { geo in
                    Color.clear.preference(key: AlanChatColumnHeightKey.self, value: geo.size.height)
                }
            }
            .onPreferenceChange(AlanChatColumnHeightKey.self) { alanChatColumnHeight = $0 }
            .onPreferenceChange(AlanChatTableHeightKey.self) { alanTableHeight = $0 }
            .environment(\.alanKodiCommandListOpen, alanCommandListOpen)
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.visible, for: .tabBar)
            .onAppear {
                if !embedded { model.enterConversationChrome("alan:\(threadID)") }
                model.viewingAlanID = alanID
                model.viewingAlanDetail = false
                model.activeChatID = threadID
                model.markChatRead(threadID)
                if draftBridge.text.isEmpty, let saved = model.chatDrafts[threadID] {
                    draftBridge.replace(saved)
                    composerEmpty = saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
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
            .onDisappear {
                if !embedded { model.leaveConversationChrome("alan:\(threadID)") }
                if model.activeChatID == threadID { model.activeChatID = nil }
                model.saveDraft(draftBridge.text, threadID: threadID, immediate: true)
                model.markChatRead(threadID)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                if scroll.follow { alanKeyboardTick += 1 }
            }
            .sheet(isPresented: $showInfo) {
                ThreadSettingsSheet(threadID: threadID, members: alan.members, retention: room.retention, shareHistory: room.shareHistory)
            }
            .sheet(isPresented: $showAttach) {
                AlanAttachSheet(
                    onGallery: {
                        showAttach = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showGallery = true }
                    },
                    onCamera: {
                        showAttach = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showCamera = true }
                    },
                    onGIF: {
                        showAttach = false
                        showGIF = true
                        showDrawer = false
                    }
                )
                .presentationDetents([.height(280)])
                .presentationDragIndicator(.visible)
                .presentationBackground(model.palette.background)
            }
            .photosPicker(isPresented: $showGallery, selection: $pickerItems, maxSelectionCount: 1, matching: .images)
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                preparingMedia = true
                showMediaPreview = true
                Task { await loadPicked(items) }
            }
            .sheet(isPresented: $showMediaPreview) {
                MediaSendPreview(items: $pendingMedia, preparing: preparingMedia, ghost: false) { prepared in
                    Task {
                        guard let data = prepared ?? pendingMedia.first?.data else { return }
                        await model.sendEncryptedMedia(data: data, name: "photo.jpg", video: false, contact: nil, threadID: threadID)
                        pendingMedia = []
                    }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker(allowsEditing: false) { data in
                    pendingMedia = [PendingMedia(data: data, name: "photo.jpg", video: false)]
                    preparingMedia = false
                    showMediaPreview = true
                }
                .ignoresSafeArea()
            }
        } else {
            KODEEmptyState(icon: "door.left.hand.open", title: "Oda bulunamadı", detail: "Bu oda artık bu cihazda yok.")
        }
    }

    private func header(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 10) {
            if !showsMemberToggle {
                Button { model.pendingOpenRoomID = nil } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                        Text(alan.name)
                            .font(.body)
                            .lineLimit(1)
                    }
                    .foregroundStyle(model.palette.text)
                    .frame(minHeight: 44)
                }
                .accessibilityLabel(alan.name)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    KozRoomGlyph(size: 15, active: true)
                    Text(alanRoomDisplayName(room.name))
                        .font(.headline)
                        .foregroundStyle(model.palette.text)
                }
                Text("\(alan.name) › \(alanRoomDisplayName(room.name))")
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
        .kozChrome(.top)
        .contentShape(Rectangle())
        .zIndex(2)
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
                    KODEEmojiText(first.text, size: 12, relativeTo: .caption)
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
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Koz.fold(14, sharp: 5).fill(Koz.ember.opacity(0.10)))
                .overlay(Koz.fold(14, sharp: 5).stroke(Koz.ember.opacity(0.28), lineWidth: 1))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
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
            Button(model.activeCall?.contactID == CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id) ? "Bağlı" : "Katıl") {
                model.startAlanRoomCall(alan: alan, room: room)
            }
            .buttonStyle(KODEPillButtonStyle(role: .primary))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(model.palette.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func messageList(alan: KodeAlan) -> some View {
        let thread = (model.messages(for: threadID) + model.callTimelineMessages(for: threadID)).sorted { $0.createdAt < $1.createdAt }
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(thread.enumerated()), id: \.element.id) { index, message in
                        if let call = model.callRecord(forTimelineMessage: message) {
                            CallSystemLine(call: call)
                                .id(message.id)
                        } else {
                            roomBubble(message, alan: alan, collapsed: isCollapsed(thread, at: index))
                                .id(message.id)
                        }
                    }
                    ChatBottomAnchor()
                }
                .scrollTargetLayout()
                .padding(12)
            }
            .kozChatKeyboardDismiss()
            .chatBottomPin(
                lastID: thread.last?.id,
                lastCount: thread.count,
                lastOutgoing: thread.last?.outgoing == true,
                keyboardTick: alanKeyboardTick,
                proxy: proxy,
                follow: $scroll.follow,
                pendingNew: $scroll.pendingNew,
                positionID: $scrollPositionID
            )
            .kodeScrollChrome(unread: scroll.pendingNew, chat: true, awayFromLatest: !scroll.follow)
            .clipped()
        }
    }

    @ViewBuilder
    private func alanPlayBanners(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        let state = model.alanKodiPlay[alan.id]
        if state?.rulesOn == true, state?.rulesAccepted == false {
            VStack(alignment: .leading, spacing: 8) {
                Text("Alan kuralları")
                    .font(.caption.weight(.bold))
                Text(state?.rulesText ?? "")
                    .font(.caption)
                Button("Kuralları kabul ediyorum") { model.acceptAlanRules(alan) }
                    .font(.caption.weight(.semibold))
            }
            .padding(12)
        }
        if room.id == (alan.chatRooms.first ?? alan.rooms.first)?.id, state?.giveawayOpen == true {
            HStack {
                Text(state?.giveawayPrize.isEmpty == false ? "Çekiliş: \(state?.giveawayPrize ?? "")" : "Çekiliş açık")
                    .font(.caption)
                Spacer()
                Button("Katıl") { model.joinAlanGiveaway(alan) }
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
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

    @ViewBuilder
    private func roomBubble(_ message: ChatMessage, alan: KodeAlan, collapsed: Bool) -> some View {
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        let kodi = model.showsAlanKodiCard(message, alan: alan)
        if kodi {
            AlanKodiRoomCardHost(message: message, time: Self.time(message.createdAt))
        } else if meta?.alanLightning == true {
            Text(message.text)
                .font(KozFont.body(12.5, relativeTo: .caption))
                .foregroundStyle(Koz.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        } else {
        let sender = message.outgoing ? (model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName) : (meta?.senderName ?? "Üye")
        let member = alan.members.first(where: { $0.id == (meta?.senderID ?? (message.outgoing ? model.kodeID : "")) })
        let admin = member?.role == .admin
        HStack(alignment: .top, spacing: 10) {
            if collapsed {
                Color.clear.frame(width: 36, height: 1)
            } else {
                KozAvatarLink(personID: message.outgoing ? model.kodeID : senderID(message), name: sender) {
                    KAvatar(name: sender, personID: message.outgoing ? model.kodeID : senderID(message), size: 36)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                if !collapsed {
                    HStack(spacing: 6) {
                        Text(sender)
                            .font(KozFont.body(12.5, weight: .bold, relativeTo: .caption))
                            .foregroundStyle(admin ? Koz.apricot : Koz.paper)
                            .lineLimit(1)
                        AlanRoleBadge(role: member?.role ?? .member)
                        Text(Self.time(message.createdAt))
                            .font(KozFont.mono(10))
                            .foregroundStyle(Koz.dim)
                        if message.outgoing, message.status != .failed {
                            KODEStatusGlyph(
                                kind: (message.status == .read && !model.settings.readReceipts) ? .delivered : message.status.kodeGlyph,
                                size: 11,
                                lit: message.status == .read && model.settings.readReceipts
                            )
                        }
                    }
                }
                roomBody(message)
                if collapsed, message.outgoing, message.status != .failed {
                    HStack(spacing: 5) {
                        Text(Self.time(message.createdAt))
                            .font(KozFont.mono(10))
                            .foregroundStyle(Koz.dim)
                        KODEStatusGlyph(
                            kind: (message.status == .read && !model.settings.readReceipts) ? .delivered : message.status.kodeGlyph,
                            size: 11,
                            lit: message.status == .read && model.settings.readReceipts
                        )
                    }
                }
                if message.outgoing && message.status == .failed {
                    KozRetryButton { model.retryFailed(message) }
                }
                if let reaction = message.reaction, !ChatTimeline.isLightning(message) {
                    KODEEmojiReaction(reaction: reaction, id: message.id)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Koz.raised)
                        .clipShape(Capsule())
                }
            }
            Spacer(minLength: 12)
        }
        .padding(.vertical, collapsed ? 2 : 8)
        .onTapGesture(count: 2) {
            model.reactThread(message, emoji: "❤️")
            KODEHaptics.soft()
        }
        .contextMenu {
            Button("Yanıtla") { replyTo = message }
            if model.canPinThread(threadID) {
                Button("Sabitle") { model.togglePinnedThreadMessage(message.id, threadID: threadID) }
            }
            Button("Kopyala") { UIPasteboard.general.string = message.text }
            if !message.outgoing, model.canModerateThread(threadID) {
                Button("Herkesten sil", role: .destructive) { model.deleteMessageForEveryone(message) }
            }
        }
        }
    }

    @ViewBuilder
    private func roomBody(_ message: ChatMessage) -> some View {
        if message.kind == .destructedVoice {
            Text(TelsizLifecycle.destroyedCopy)
                .italic()
                .foregroundStyle(model.palette.secondary)
        } else if message.outgoing && message.text == TelsizLifecycle.listenedCopy {
            Text(TelsizLifecycle.listenedCopy)
                .italic()
                .foregroundStyle(model.palette.secondary)
        } else if message.kind == .voice || ChatRenderRules.isVoiceMedia(message.text) {
            VoiceNoteBubble(message: message)
        } else if let sticker = KODEStickerWire.parseAny(message.text) {
            SparkStickerBubble(sticker: sticker, outgoing: message.outgoing)
        } else if MediaCard.parse(message.text) != nil {
            MediaBubble(message: message)
        } else if ChatKodeLink.isRemoteMediaMessage(message.text) {
            GIFBubble(url: GIFProxy.displayURL(message.text))
        } else if message.payloadJSON?.contains("\"deleted\":true") == true {
            Text("Bu mesaj silindi")
                .italic()
                .foregroundStyle(model.palette.secondary)
        } else if message.kind == .text, let code = ChatKodeLink.alanCode(in: message.text) {
            let extra = ChatKodeLink.textWithoutAlanLink(in: message.text)
            VStack(alignment: .leading, spacing: 6) {
                if !extra.isEmpty {
                    KODEEmojiText(extra, size: CGFloat(model.settings.fontSize), relativeTo: nil)
                        .font(.system(size: model.settings.fontSize))
                        .foregroundStyle(model.palette.text)
                }
                AlanLinkInviteCard(message: message, code: code, persistStatus: false)
            }
        } else if JumboEmoji.isJumbo(message.text) {
            KODEJumboEmoji(text: message.text, size: 42, id: message.id)
        } else if ChatRenderRules.showsAsPlainText(kind: message.kind.rawValue, text: message.text) {
            KODEEmojiText(message.text, size: CGFloat(model.settings.fontSize))
                .font(KozFont.body(CGFloat(model.settings.fontSize)))
                .foregroundStyle(message.outgoing ? Koz.bubbleMineText : Koz.paper)
                .modifier(KozBubble(outgoing: message.outgoing, compact: true))
        } else {
            Text("Medya")
                .font(.caption)
                .foregroundStyle(model.palette.secondary)
        }
    }

    private func alanRoomStrip(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 6) {
            ForEach(alan.chatRooms) { item in
                Button {
                    selectedRoomID?.wrappedValue = item.id
                } label: {
                    Text(alanRoomDisplayName(item.name))
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .foregroundStyle(item.id == room.id ? model.palette.text : model.palette.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(item.id == room.id ? model.palette.elevated : model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(item.id == room.id ? Color(hex: "E5E7EB") : model.palette.hairline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func composer(room: KodeAlanRoom, alan: KodeAlan) -> some View {
        VStack(spacing: 8) {
            if let replyTo {
                KozReplyPreview(
                    message: replyTo,
                    sender: replyTo.outgoing ? "Sen" : "Yanıt",
                    onJump: {},
                    onClose: { self.replyTo = nil }
                )
            }
            HStack(spacing: 8) {
                Button { showAttach = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Ekle")
                Button { showDrawer.toggle(); showStickerDrawer = false; showGIF = false } label: {
                    Image(systemName: "face.smiling")
                }
                .accessibilityLabel("Emoji")
                Button { showStickerDrawer.toggle(); showDrawer = false; showGIF = false } label: {
                    Image(systemName: "seal")
                        .foregroundStyle(showStickerDrawer ? Koz.apricot : Koz.muted)
                }
                .accessibilityLabel("Çıkartma")
                IsolatedChatTextField(
                    placeholder: "\(alanRoomDisplayName(room.name)) odasına yaz…",
                    seed: model.chatDrafts[threadID] ?? "",
                    bridge: draftBridge,
                    focused: $composerFocused,
                    onChange: { value in
                        let empty = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        if empty != composerEmpty { composerEmpty = empty }
                        if alanComposerDraft != value { alanComposerDraft = value }
                        if model.alanKodiComposerHint != nil { model.alanKodiComposerHint = nil }
                        draftSaveTask?.cancel()
                        draftSaveTask = ChatDraftIO.scheduleSave {
                            model.saveDraft(value, threadID: threadID)
                        }
                    }
                )
                .font(KozFont.body(14.5))
                Button { showGIF.toggle(); showDrawer = false; showStickerDrawer = false } label: {
                    Text("GIF")
                        .font(KODEType.micro.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Capsule().stroke(model.palette.hairline))
                }
                AlanLightningComposerButton(alan: alan, room: room)
                if telsizSession.phase == .idle {
                    TelsizInlineButton(session: telsizSession)
                }
                Button {
                    let draft = draftBridge.text
                    let reply = replyTo?.id
                    Task { @MainActor in
                        let consumed = await model.submitAlanRoomComposer(draft, alan: alan, room: room, replyTo: reply)
                        guard consumed else { return }
                        draftBridge.replace("")
                        alanComposerDraft = ""
                        composerEmpty = true
                        model.saveDraft("", threadID: threadID)
                        replyTo = nil
                        scroll.follow = true
                        scroll.pendingNew = 0
                    }
                } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(model.palette.accent)
                }
                .disabled(composerEmpty)
            }
            .foregroundStyle(model.palette.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .kozCard(radius: 20, folded: true, stroke: Koz.lineStrong)
            .contentShape(Rectangle())
            .onTapGesture { composerFocused = true }
            .padding(.horizontal, 12)
            if telsizSession.phase != .idle {
                TelsizComposerPanel(threadID: threadID, replyTo: replyTo?.id, onSent: {
                    replyTo = nil
                }, session: telsizSession, liveOnly: true)
            }
        }
        .padding(.vertical, 10)
    }

    private func loadPicked(_ items: [PhotosPickerItem]) async {
        var loaded: [PendingMedia] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty {
                loaded.append(PendingMedia(data: data, name: "photo.jpg", video: false))
            }
        }
        pendingMedia = loaded
        preparingMedia = false
        showMediaPreview = !loaded.isEmpty
        pickerItems = []
    }

    private static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

private struct AlanLightningComposerButton: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let room: KodeAlanRoom

    var body: some View {
        let targets = model.alanLightningTargets(alan)
        let empty = targets.isEmpty
        Button {
            model.sendAlanTableLightning(alan: alan, room: room)
        } label: {
            Image(systemName: "bolt.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(empty ? Koz.dim : Koz.spark)
                .frame(width: 32, height: 32)
        }
        .disabled(empty)
        .accessibilityLabel(empty ? "Masada kimse yok" : "Lightning")
    }
}

private struct AlanChatColumnHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct AlanChatTableHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct AlanAttachSheet: View {
    @EnvironmentObject var model: AppModel
    var onGallery: () -> Void
    var onCamera: () -> Void
    var onGIF: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ekle")
                .font(KODEType.headline)
                .foregroundStyle(model.palette.text)
            attachRow("Fotoğraf / Galeri", "photo.on.rectangle", onGallery)
            attachRow("Kamera", "camera", onCamera)
            attachRow("GIF", "gift", onGIF)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(KozBackdrop())
    }

    private func attachRow(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(model.palette.accent)
                    .frame(width: 28)
                Text(title)
                    .foregroundStyle(model.palette.text)
                Spacer()
            }
            .padding(14)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct RoomVoiceBubble: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage

    var body: some View {
        let playing = model.playingVoiceID == message.id && model.voicePlaybackPlaying
        Button {
            model.playRoomVoice(message)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .foregroundStyle(model.palette.onAccent)
                    .frame(width: 32, height: 32)
                    .background(model.palette.accent)
                    .clipShape(Circle())
                Text("Sesli mesaj")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.text)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(model.palette.elevated)
            .clipShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

/// Alan avatar inside the empty-center ornate invite frame.
struct AlanFramedAvatar: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    var size: CGFloat = 72

    private var character: SparkCharacterID? {
        alan.sparkAvatarCharacter ?? alan.iconFrameStyle.flatMap { SparkFrameStyle(rawValue: $0)?.character }
    }

    private var frameStyle: SparkFrameStyle? {
        guard let character else { return nil }
        return SparkFrameStyle.resolved(alan.iconFrameStyle, for: character)
    }

    var body: some View {
        let inner = size * 0.72
        ZStack {
            AlanIconView(alan: alan, size: inner)
            if character != nil || frameStyle != nil {
                SparkAlanInviteFrame(
                    character: character,
                    frameStyle: frameStyle,
                    size: size,
                    animated: !model.pausesAmbientMotion
                )
            }
        }
        .frame(width: size, height: size)
    }
}

struct AlanIconView: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    var size: CGFloat = 52

    var body: some View {
        Group {
            if let ch = alan.sparkAvatarCharacter {
                SparkAlanEmblemBadge(
                    character: ch,
                    size: size,
                    animated: !model.pausesAmbientMotion
                )
            } else if let data = alan.iconJPEG, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(String(alan.name.prefix(1)).uppercased())
                    .font(KozFont.display(max(12, size * 0.42)))
                    .foregroundStyle(Koz.onEmber)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Koz.emberGradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct AlanSettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alanID: String
    @State private var nameDraft = ""
    @State private var detailDraft = ""
    @State private var iconJPEG: Data?
    @State private var coverJPEG: Data?
    @State private var coverSourceJPEG: Data?
    @State private var coverEdit: AlanCoverEdit = .unchanged
    @State private var coverCropItem: AlanCoverCropItem?
    @State private var iconStyle: String?
    @State private var frameStyleRaw: String?
    @State private var inviteCardStyleRaw: String?
    @State private var pickerItem: PhotosPickerItem?
    @State private var coverPickerItem: PhotosPickerItem?
    @State private var roomName = ""
    @State private var roomKind = "text"
    @State private var showAddRoom = false
    @State private var renameRoom: KodeAlanRoom?
    @State private var renameDraft = ""
    @State private var deleteRoom: KodeAlanRoom?
    @State private var selectedMember: GroupMember?
    @State private var pendingKick: GroupMember?
    @State private var confirmLeave = false
    @State private var confirmDelete = false
    @State private var profileSaved = false
    @State private var showAlanKodi = false
    var embedded = false
    @Binding var photoEditorOpen: Bool

    init(alanID: String, embedded: Bool = false, photoEditorOpen: Binding<Bool> = .constant(false)) {
        self.alanID = alanID
        self.embedded = embedded
        _photoEditorOpen = photoEditorOpen
    }

    private var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }
    private var isAdmin: Bool { alan?.canAdminister(model.kodeID) == true }
    private var canModerate: Bool { alan?.canModerate(model.kodeID) == true }

    var body: some View {
        if embedded {
            settingsBody
        } else {
            NavigationStack { settingsBody }
        }
    }

    private var alanPhotoEditor: some View {
        NavigationStack {
            ScrollView {
                if let alan { alanPhotoCard(alan) }
            }
            .background(KozBackdrop())
            .navigationTitle("Avatar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    KODESaveButton(saved: profileSaved) { saveProfile() }
                }
                ToolbarItem(placement: .cancellationAction) {
                    KCloseButton { photoEditorOpen = false }
                }
            }
        }
    }

    private var settingsScroll: some View {
        ScrollView {
            if let alan {
                VStack(alignment: .leading, spacing: 0) {
                    if !embedded {
                        identityPreview(alan)
                        genelCard(alan)
                    }
                    if !embedded {
                        Text("Görünüm")
                            .font(.headline)
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                    }
                    identityEditor(alan)
                    if !embedded { roomsCard(alan) }
                    DisclosureGroup("Bildirimler") { notifyCard(alan) }
                        .padding(.horizontal, 16)
                    DisclosureGroup("Alan Kodi") { alanKodiCard(alan) }
                        .padding(.horizontal, 16)
                    DisclosureGroup("Alan işlemleri") { dangerCard(alan) }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }
                .padding(.vertical, embedded ? 0 : 12)
            } else {
                KODEEmptyState(icon: "square.grid.2x2", title: "Alan bulunamadı", detail: "Bu alan artık bu cihazda yok.")
            }
        }
    }

    private var settingsBody: some View {
        settingsAlerts(settingsBase)
    }

    private var settingsBase: some View {
        settingsDraftWatch(settingsChrome)
    }

    private var settingsChrome: some View {
            settingsScroll
            .background {
                if embedded { Color.clear } else { KozBackdrop() }
            }
            .navigationTitle(embedded ? "" : "Alan ayarları")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .topBarTrailing) { KCloseButton() }
                }
                if isAdmin {
                    ToolbarItem(placement: .confirmationAction) {
                        KODESaveButton(saved: profileSaved) {
                            saveProfile()
                        }
                    }
                }
            }
            .onAppear {
                load()
                model.syncAlanKodi()
            }
            .onDisappear { if embedded, isAdmin, !profileSaved { saveProfile() } }
            .sheet(isPresented: $photoEditorOpen) {
                alanPhotoEditor
            }
    }

    private func settingsDraftWatch<V: View>(_ content: V) -> some View {
        content
            .onChange(of: nameDraft) { _, _ in profileSaved = false }
            .onChange(of: detailDraft) { _, _ in profileSaved = false }
            .onChange(of: iconJPEG) { _, _ in profileSaved = false }
            .onChange(of: iconStyle) { old, _ in
                profileSaved = false
                // A card that was only following the previous avatar must follow the new one.
                if let previous = SparkCharacterID.from(presetRaw: old),
                   inviteCardStyleRaw == previous.defaultInviteCardStyle.rawValue {
                    inviteCardStyleRaw = nil
                }
            }
            .onChange(of: coverJPEG) { _, _ in profileSaved = false }
            .onChange(of: frameStyleRaw) { _, _ in profileSaved = false }
            .onChange(of: inviteCardStyleRaw) { _, _ in profileSaved = false }
            .onChange(of: pickerItem) { _, item in
                Task { await loadIcon(item) }
            }
            .onChange(of: coverPickerItem) { _, item in
                Task { await loadCover(item) }
            }
            .sheet(item: $coverCropItem) { item in
                AlanCoverCropSheet(source: item.data) { cropped in
                    coverSourceJPEG = cropped
                    coverJPEG = MediaSanitizer.alanCoverPreviewJPEG(from: cropped) ?? cropped
                    coverEdit = .replace(cropped)
                    coverCropItem = nil
                } onCancel: {
                    coverCropItem = nil
                }
            }
    }

    private func settingsAlerts<V: View>(_ content: V) -> some View {
        content
            .alert("Oda ekle", isPresented: $showAddRoom) {
                TextField("Oda adı", text: $roomName)
                Button("Ekle") {
                    model.addAlanRoom(alanID: alanID, name: roomName, kind: roomKind)
                    roomName = ""
                }
                Button("Vazgeç", role: .cancel) { roomName = "" }
            }
            .alert("Odayı yeniden adlandır", isPresented: Binding(get: { renameRoom != nil }, set: { if !$0 { renameRoom = nil } })) {
                TextField("Oda adı", text: $renameDraft)
                Button("Kaydet") {
                    if let renameRoom { model.renameAlanRoom(alanID: alanID, roomID: renameRoom.id, name: renameDraft) }
                    renameRoom = nil
                }
                Button("Vazgeç", role: .cancel) { renameRoom = nil }
            }
            .confirmationDialog("Odayı sil", isPresented: Binding(get: { deleteRoom != nil }, set: { if !$0 { deleteRoom = nil } }), titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    if let deleteRoom { model.deleteAlanRoom(alanID: alanID, roomID: deleteRoom.id) }
                    deleteRoom = nil
                }
                Button("Vazgeç", role: .cancel) { deleteRoom = nil }
            }
            .sheet(item: $selectedMember) { member in
                memberSheet(member)
            }
            .sheet(isPresented: $showAlanKodi) {
                AlanKodiChatView(alanID: alanID)
            }
            .modifier(AlanSettingsDialogs(
                pendingKick: $pendingKick,
                confirmLeave: $confirmLeave,
                confirmDelete: $confirmDelete,
                selectedMember: $selectedMember,
                alan: alan,
                onKick: { member in model.kickAlanMember(member.id, alan: memberAlan(member)) },
                onLeave: { if let alan { model.leaveAlan(alan) }; dismiss() },
                onDelete: { if let alan { model.destroyAlan(alan) }; dismiss() }
            ))
    }

    private func memberAlan(_ member: GroupMember) -> KodeAlan {
        alan ?? KodeAlan(id: alanID, name: "", key: Data(), inviteCode: "", members: [member], rooms: [], createdAt: Date())
    }
}

private struct AlanSettingsDialogs: ViewModifier {
    @Binding var pendingKick: GroupMember?
    @Binding var confirmLeave: Bool
    @Binding var confirmDelete: Bool
    @Binding var selectedMember: GroupMember?
    var alan: KodeAlan?
    var onKick: (GroupMember) -> Void
    var onLeave: () -> Void
    var onDelete: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Üyeyi çıkar", isPresented: Binding(get: { pendingKick != nil }, set: { if !$0 { pendingKick = nil } }), titleVisibility: .visible) {
                Button("Çıkar", role: .destructive) {
                    if let member = pendingKick { onKick(member) }
                    pendingKick = nil
                    selectedMember = nil
                }
                Button("Vazgeç", role: .cancel) { pendingKick = nil }
            }
            .confirmationDialog("Alan'dan ayrıl", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Ayrıl", role: .destructive) { onLeave() }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Alan'ı sil", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) { onDelete() }
                Button("Vazgeç", role: .cancel) {}
            }
    }
}

extension AlanSettingsView {
    @ViewBuilder
    func alanKodiCard(_ alan: KodeAlan) -> some View {
        if isAdmin || (canModerate && model.alanKodiEnabled(alan.id)) {
            KODEGroupedCard(title: "Alan Kodi") {
                VStack(alignment: .leading, spacing: 10) {
                    if isAdmin, !model.alanKodiEnabled(alan.id) {
                        Button("Alan Kodi ekle") { model.setAlanKodiEnabled(alan, on: true) }
                            .font(.subheadline.weight(.semibold))
                        Text("Eklenince üye listesinde BOT olarak görünür. Yönetici ve moderatör kendi özel panelinden komut verir.")
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                    } else if model.alanKodiEnabled(alan.id) {
                        Text("Alan Kodi bu Alan'da ekli.")
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                    }
                    if isAdmin, AlanKodi.removalEnabled, model.alanKodiEnabled(alan.id) {
                        Button("Alan Kodi'yi kaldır") { model.setAlanKodiEnabled(alan, on: false) }
                            .font(.subheadline.weight(.semibold))
                    }
                    if model.canUseAlanKodi(alan) {
                        Button("Alan Kodi panelini aç") { showAlanKodi = true }
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(14)
                .foregroundStyle(model.palette.text)
            }
        }
    }

    private func pendingCoverPreview(_ alan: KodeAlan) -> Data? {
        coverEdit.previewData(
            pending: coverJPEG,
            storedHQ: alan.coverObjectID.flatMap { model.alanCoverHQ[$0] },
            storedPreview: coverJPEG
        )
    }

    private func identityPreview(_ alan: KodeAlan) -> some View {
        let preview = previewAlan(alan)
        return VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                AlanCoverFill(image: pendingCoverPreview(alan).flatMap { UIImage(data: $0) })
                LinearGradient(colors: [.clear, Koz.surface.opacity(0.7), Koz.ink], startPoint: .center, endPoint: .bottom)
            }
            AlanFramedAvatar(alan: preview, size: 84)
                .offset(y: -28)
                .padding(.bottom, -20)
            VStack(spacing: 4) {
                Text(nameDraft.isEmpty ? alan.name : nameDraft)
                    .font(KozFont.display(22))
                    .foregroundStyle(Koz.paper)
                Text(detailDraft.isEmpty ? "Açıklama yok" : detailDraft)
                    .font(KozFont.body(13, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .background(Koz.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Koz.line, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func genelCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Genel") {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Ad", text: $nameDraft)
                    .disabled(!isAdmin)
                KODEHairline()
                TextField("Açıklama", text: $detailDraft, axis: .vertical)
                    .disabled(!isAdmin)
            }
            .padding(14)
            .foregroundStyle(model.palette.text)
        }
    }

    private var ownsMistik: Bool {
        model.ownedSparkItems.contains(SparkStoreCatalog.mistikAvatarItemID)
    }

    private func identityEditor(_ alan: KodeAlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !embedded { alanPhotoCard(alan) }
            if embedded {
                DisclosureGroup("Kapak") { alanCoverCard(alan) }
                    .padding(.horizontal, 16)
                DisclosureGroup("Davet kartı çerçevesi") { alanFrameCard(alan) }
                    .padding(.horizontal, 16)
            } else {
                alanCoverCard(alan)
                alanFrameCard(alan)
            }
        }
    }

    private func saveProfile() {
        guard let alan else { return }
        let name = embedded ? alan.name : nameDraft
        let detail = embedded ? alan.detail : detailDraft
        model.updateAlanProfile(alanID: alanID, name: name, detail: detail, iconJPEG: iconJPEG, iconStyle: iconStyle, coverJPEG: coverJPEG, iconFrameStyle: frameStyleRaw, inviteCardStyle: inviteCardStyleRaw, coverEdit: coverEdit)
        coverEdit = .unchanged
        profileSaved = true
    }

    /// Alan photo + animated Alan avatar. Visible to every member; only admins can change it.
    private func alanPhotoCard(_ alan: KodeAlan) -> some View {
        let preview = previewAlan(alan)
        let selectedSparkChar = SparkCharacterID.from(presetRaw: iconStyle)
        return KODEGroupedCard(title: "Alan fotoğrafı ve avatar") {
            VStack(spacing: 14) {
                AlanIconView(alan: preview, size: 96)
                Text(selectedSparkChar != nil ? "Hareketli \(selectedSparkChar!.displayName) avatarı kullanılıyor" : (iconJPEG != nil ? "Alan fotoğrafı kullanılıyor" : "Alan fotoğrafı yok"))
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
                if isAdmin {
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label(
                                iconJPEG != nil ? "Fotoğrafı değiştir" : "Alan fotoğrafı ekle",
                                systemImage: "photo.badge.plus"
                            )
                            .font(KODEType.caption.weight(.semibold))
                            .foregroundStyle(Koz.onEmber)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .padding(.horizontal, 14)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: "FFB36B"), model.palette.accent],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color(hex: "FFB36B").opacity(0.45), lineWidth: 1))
                        }
                    }
                    if iconJPEG != nil {
                        Button(role: .destructive) {
                            iconJPEG = nil
                        } label: {
                            Label("Alan fotoğrafını sil", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .destructive))
                    }
                    KODEHairline()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            alanAvatarChoice(
                                title: "Fotoğraf / harf",
                                selected: selectedSparkChar == nil,
                                locked: false
                            ) {
                                iconStyle = nil
                            } icon: {
                                Group {
                                    if let data = iconJPEG, let image = UIImage(data: data) {
                                        Image(uiImage: image).resizable().scaledToFill()
                                    } else {
                                        Text(String((nameDraft.isEmpty ? alan.name : nameDraft).prefix(1)).uppercased())
                                            .font(.title3.weight(.bold))
                                            .foregroundStyle(model.palette.onAccent)
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                            .background(model.palette.accent)
                                    }
                                }
                                .frame(width: 54, height: 54)
                                .clipShape(Circle())
                            }
                            .frame(width: 104)

                            ForEach(SparkCharacterID.availableCases.sorted { model.ownsSparkCharacter($0) && !model.ownsSparkCharacter($1) }) { ch in
                                let ownsChar = model.ownsSparkCharacter(ch)
                                alanAvatarChoice(
                                    title: ch.displayName,
                                    selected: selectedSparkChar == ch,
                                    locked: !ownsChar
                                ) {
                                    if ownsChar {
                                        iconStyle = ch.alanIconStyle
                                        iconJPEG = nil
                                    } else {
                                        model.showSpark = true
                                    }
                                } icon: {
                                    SparkAlanEmblemBadge(
                                        character: ch,
                                        size: 54,
                                        animated: !model.pausesAmbientMotion
                                    )
                                }
                                .frame(width: 112)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    Text(model.ownsAnySparkCharacter
                         ? "Her Spark karakter paketi kendi ek özel hareketli Alan avatarıyla gelir. Seçimini kaydetmek için Kaydet'e dokun."
                         : "Ek özel hareketli Alan avatarları Spark Mağazası'ndaki karakter paketleriyle açılır.")
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
        }
    }

    private func alanFrameCard(_ alan: KodeAlan) -> some View {
        let avatarCharacter = SparkCharacterID.from(presetRaw: iconStyle)
        let ownedCharacters = SparkCharacterID.availableCases.filter { model.ownsSparkCharacter($0) }
        let styles = [SparkInviteCardStyle.classic] + ownedCharacters.flatMap { SparkInviteCardStyle.styles(for: $0).filter(\.isPremium) }
        let selected = SparkInviteCardStyle.resolvedForDisplay(
            cardStyle: inviteCardStyleRaw,
            alanCharacter: avatarCharacter
        )
        return KODEGroupedCard(title: "Alan davet kartı") {
            VStack(alignment: .leading, spacing: 10) {
                InviteCard(
                    title: nameDraft.isEmpty ? alan.name : nameDraft,
                    detail: "Davet kartı önizlemesi",
                    initial: String((nameDraft.isEmpty ? alan.name : nameDraft).prefix(1)).uppercased(),
                    iconJPEG: iconJPEG,
                        coverJPEG: pendingCoverPreview(alan),
                        coverObjectID: coverEdit == .unchanged ? alan.coverObjectID : nil,
                        alanID: coverEdit == .unchanged ? alan.id : nil,
                    sparkAvatarCharacter: avatarCharacter,
                    sparkFrameStyle: avatarCharacter.map { SparkFrameStyle.resolved(frameStyleRaw, for: $0) },
                    sparkCardStyle: selected,
                    showsActions: false
                )
                .frame(maxWidth: .infinity)
                if ownedCharacters.isEmpty {
                    Text("Sahip olduğun bir Spark karakterinin kartını seçebilirsin. Kart, Alan avatarından bağımsızdır.")
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                } else {
                    Text("Kart seçimi Alan avatarından bağımsızdır. Seçmezsen kart, güncel Alan avatarını izler.")
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(styles) { style in
                            Button {
                                inviteCardStyleRaw = style.rawValue
                            } label: {
                                VStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Koz.layer)
                                        .frame(width: 72, height: 48)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(style == selected ? model.palette.accent : Koz.line, lineWidth: style == selected ? 2 : 1)
                                        )
                                    Text(style.title)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                }
                                .padding(8)
                                .background(style == selected ? model.palette.accent.opacity(0.22) : model.palette.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    private func alanAvatarChoice<Icon: View>(
        title: String,
        selected: Bool,
        locked: Bool,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    icon()
                    if locked {
                        Circle().fill(Color.black.opacity(0.45)).frame(width: 54, height: 54)
                        Image(systemName: "lock.fill")
                            .foregroundStyle(Color(hex: "F5B544"))
                            .shadow(color: Color(hex: "F5B544").opacity(0.8), radius: 6)
                    }
                }
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                if locked {
                    Text("Mağaza")
                        .font(.caption2)
                        .foregroundStyle(model.palette.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(8)
            .background(selected ? model.palette.accent.opacity(0.22) : model.palette.elevated)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func alanCoverCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Kapak fotoğrafı") {
            VStack(spacing: 12) {
                AlanCoverFill(image: coverJPEG.flatMap { UIImage(data: $0) }) {
                    ZStack {
                        Koz.raised
                        Text("Kapak yok")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                if isAdmin {
                    PhotosPicker(selection: $coverPickerItem, matching: .images) {
                        Label(coverJPEG == nil ? "Kapak fotoğrafı ekle" : "Kapağı değiştir", systemImage: "photo.on.rectangle")
                            .font(KODEType.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 38)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .primary))
                    if coverJPEG != nil {
                        Button(role: .destructive) { coverJPEG = nil; coverSourceJPEG = nil; coverEdit = .remove } label: {
                            Label("Kapağı sil", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .destructive))
                    }
                    if !model.ownedProfileCoverStyles.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(model.ownedAlanCoverChoices) { choice in
                                    Button {
                                        if let image = UIImage(named: choice.assetName),
                                           let data = image.jpegData(compressionQuality: 0.92) {
                                            coverSourceJPEG = data
                                            coverJPEG = MediaSanitizer.alanCoverPreviewJPEG(from: data) ?? data
                                            coverEdit = .replace(data)
                                        }
                                    } label: {
                                        Image(choice.assetName)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 92, height: 54)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(KODEPressButtonStyle())
                                    .accessibilityLabel(choice.title)
                                }
                            }
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    private func roomsCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Odalar") {
            VStack(spacing: 0) {
                ForEach(Array(alan.rooms.enumerated()), id: \.element.id) { index, room in
                    HStack(spacing: 10) {
                        Image(systemName: room.isVoice ? "speaker.wave.2.fill" : "door.left.hand.open")
                            .foregroundStyle(model.palette.accent)
                            .frame(width: 22)
                        Text(room.name).foregroundStyle(model.palette.text)
                        Spacer()
                        if canModerate {
                            Button {
                                model.shiftAlanRoom(alanID: alanID, roomID: room.id, delta: -1)
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 13, weight: .bold))
                                    .frame(width: 32, height: 32)
                            }
                            .disabled(index == 0)
                            .opacity(index == 0 ? 0.35 : 1)
                            .accessibilityLabel("Yukarı taşı")
                            Button {
                                model.shiftAlanRoom(alanID: alanID, roomID: room.id, delta: 1)
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 13, weight: .bold))
                                    .frame(width: 32, height: 32)
                            }
                            .disabled(index == alan.rooms.count - 1)
                            .opacity(index == alan.rooms.count - 1 ? 0.35 : 1)
                            .accessibilityLabel("Aşağı taşı")
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: KODESpace.listMinRow)
                    .contextMenu {
                        if isAdmin {
                            Button("Yeniden adlandır") {
                                renameDraft = room.name
                                renameRoom = room
                            }
                            Button("Sil", role: .destructive) { deleteRoom = room }
                        }
                    }
                    KODEHairline()
                }
                if canModerate, alan.rooms.count < KodeLimits.roomsPerAlanMax {
                    HStack {
                        Button("Metin odası ekle") { roomKind = "text"; showAddRoom = true }
                        Spacer()
                        Button("Ses odası ekle") { roomKind = "voice"; showAddRoom = true }
                    }
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
                    .padding(14)
                }
            }
        }
    }

    private func inviteCard(_ alan: KodeAlan) -> some View {
        let link = model.alanShareLink(alan)
        return KODEGroupedCard(title: "Davet") {
            VStack(spacing: 12) {
                if let image = QRRenderer.branded(from: link) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 168, height: 168)
                }
                Text(link)
                    .font(.caption.monospaced())
                    .foregroundStyle(model.palette.secondary)
                    .multilineTextAlignment(.center)
                HStack {
                    ShareLink(item: link) { Text("Paylaş") }
                    Button("Kopyala") {
                        UIPasteboard.general.string = link
                        model.toast = "Kopyalandı"
                    }
                    if isAdmin {
                        Button("Yenile") { model.rotateAlanInvite(alan) }
                    }
                }
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.accent)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
        }
    }

    private func notifyCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Bildirimler") {
            Toggle("Alanı sessize al", isOn: Binding(
                get: { model.isAlanMuted(alan) },
                set: { model.muteAlan(alan, muted: $0) }
            ))
            .padding(14)
            .tint(model.palette.accent)
        }
    }

    private func dangerCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Tehlikeli bölge") {
            VStack(spacing: 0) {
                Button("Alan'dan ayrıl", role: .destructive) { confirmLeave = true }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                if isAdmin {
                    KODEHairline()
                    Button("Alan'ı sil", role: .destructive) { confirmDelete = true }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            }
            .foregroundStyle(model.palette.danger)
        }
    }

    private func memberSheet(_ member: GroupMember) -> some View {
        NavigationStack {
            VStack(spacing: 14) {
                KozProfileHero(personID: member.id, name: member.displayName)
                    .padding(.horizontal, -24)
                    .padding(.top, -24)
                Text(member.displayName).font(.title3.weight(.semibold))
                Text(member.role.turkishLabel)
                    .foregroundStyle(model.palette.secondary)
                if let contact = model.contacts.first(where: { $0.id == member.id }) {
                    Button("Mesaj") {
                        model.pendingOpenChatID = contact.id
                        model.selectedTab = 0
                        selectedMember = nil
                        dismiss()
                    }
                    .buttonStyle(KODEPrimaryButtonStyle())
                }
                if isAdmin, member.id != model.kodeID {
                    if member.role != .moderator {
                        Button("Moderatör yap") {
                            model.setAlanMemberRole(member.id, alanID: alanID, role: .moderator)
                            selectedMember = nil
                        }
                    }
                    if member.role == .moderator {
                        Button("Moderatörlüğü kaldır") {
                            model.setAlanMemberRole(member.id, alanID: alanID, role: .member)
                            selectedMember = nil
                        }
                    }
                    Button(member.role == .admin ? "Üye yap" : "Yönetici yap") {
                        model.setAlanMemberRole(member.id, alanID: alanID, role: member.role == .admin ? .member : .admin)
                        selectedMember = nil
                    }
                }
                if canModerate, member.id != model.kodeID, member.role == .member || (isAdmin && member.role != .admin) {
                    Button("Üyeyi çıkar", role: .destructive) { pendingKick = member }
                }
                Spacer()
            }
            .padding(24)
            .navigationTitle("Üye")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { selectedMember = nil } } }
            .background(KozBackdrop())
        }
        .presentationDetents([.large])
    }

    private func previewAlan(_ alan: KodeAlan) -> KodeAlan {
        var copy = alan
        copy.name = nameDraft.isEmpty ? alan.name : nameDraft
        copy.detail = detailDraft
        copy.iconJPEG = iconJPEG
        copy.coverJPEG = coverJPEG
        copy.iconStyle = iconStyle
        copy.iconFrameStyle = frameStyleRaw
        copy.inviteCardStyle = inviteCardStyleRaw
        return copy
    }

    private func load() {
        guard let alan else { return }
        nameDraft = alan.name
        detailDraft = alan.detail
        iconJPEG = alan.iconJPEG
        coverJPEG = alan.coverJPEG
        coverSourceJPEG = alan.coverObjectID.flatMap { model.alanCoverHQ[$0] } ?? alan.coverJPEG
        coverEdit = .unchanged
        Task { await model.refreshAlanCover(alan) }
        iconStyle = alan.iconStyle
        frameStyleRaw = alan.iconFrameStyle
        inviteCardStyleRaw = alan.inviteCardStyle
        profileSaved = true
    }

    private func loadIcon(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let jpeg = MediaSanitizer.alanIconJPEG(from: data) else { return }
        await MainActor.run {
            iconJPEG = jpeg
            // Choosing a photo switches the Alan back from the animated avatar.
            iconStyle = nil
        }
    }

    private func loadCover(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
        await MainActor.run { coverCropItem = AlanCoverCropItem(data: data) }
    }
}

private struct AlanCoverCropItem: Identifiable {
    let id = UUID()
    let data: Data
}

private struct AlanCoverCropSheet: View {
    let source: Data
    var onCrop: (Data) -> Void
    var onCancel: () -> Void
    @State private var offset: CGSize = .zero
    @State private var dragStart: CGSize = .zero

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Kapağı 2:1 oranında kırp")
                    .font(.headline)
                GeometryReader { geo in
                    let width = geo.size.width
                    let height = width / 2
                    ZStack {
                        if let image = UIImage(data: source) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: width, height: height)
                                .offset(offset)
                                .gesture(
                                    DragGesture()
                                        .onChanged { value in
                                            offset = CGSize(
                                                width: dragStart.width + value.translation.width,
                                                height: dragStart.height + value.translation.height
                                            )
                                        }
                                        .onEnded { _ in dragStart = offset }
                                )
                        }
                    }
                    .frame(width: width, height: height)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .frame(height: 180)
                Text("Fotoğrafı sürükleyerek kadrajı seç. Kayıtta kapak yaklaşık 1600×800 olarak sıkıştırılır.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding(16)
            .navigationTitle("Kapak kırp")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kullan") {
                        if let cropped = croppedJPEG() { onCrop(cropped) }
                    }
                }
            }
        }
    }

    private func croppedJPEG() -> Data? {
        guard let image = UIImage(data: source) else { return nil }
        let target = CGSize(width: 1600, height: 800)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            let scale = max(target.width / max(image.size.width, 1), target.height / max(image.size.height, 1))
            let draw = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let origin = CGPoint(
                x: (target.width - draw.width) / 2 + offset.width * (target.width / 320),
                y: (target.height - draw.height) / 2 + offset.height * (target.height / 160)
            )
            image.draw(in: CGRect(origin: origin, size: draw))
        }
        return rendered.jpegData(compressionQuality: 0.9)
    }
}

struct AlanRoleBadge: View {
    let role: GroupRole
    var compact: Bool = false

    var body: some View {
        if role == .admin {
            Image(systemName: "crown.fill")
                .font(.system(size: compact ? 8 : 9, weight: .bold))
                .foregroundStyle(compact ? Koz.onEmber : Koz.spark)
                .frame(width: compact ? 16 : nil, height: compact ? 16 : nil)
                .background {
                    if compact { Circle().fill(Koz.spark) }
                }
                .offset(x: compact ? 3 : 0, y: compact ? -3 : 0)
                .accessibilityLabel("Yönetici")
        } else if role == .moderator {
            Image(systemName: "shield.fill")
                .font(.system(size: compact ? 8 : 9, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: compact ? 16 : nil, height: compact ? 16 : nil)
                .background {
                    if compact { Circle().fill(Color(red: 0.22, green: 0.48, blue: 0.78)) }
                }
                .offset(x: compact ? 3 : 0, y: compact ? -3 : 0)
                .accessibilityLabel("Moderatör")
        }
    }
}
