import SwiftUI
import KODECore

// MARK: - Shared pieces

struct SparkHelperCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = Koz.fold(18, sharp: 6)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                Text(title.uppercased(with: Locale(identifier: "tr_TR")))
                    .font(KozFont.mono(10.5, weight: .semibold))
                    .tracking(1.1)
            }
            .foregroundStyle(Koz.apricot)
            content()
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Koz.layer)
        .clipShape(shape)
        .overlay(shape.stroke(Koz.line, lineWidth: 1))
    }
}

struct SparkHelperButton: View {
    let title: String
    var primary = true
    var busy = false
    let action: () -> Void

    var body: some View {
        let shape = Koz.fold(11, sharp: 4)
        Button(action: action) {
            HStack(spacing: 5) {
                if busy {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(foreground)
                }
                Text(title)
                    .font(KozFont.body(12.5, weight: .bold, relativeTo: .caption))
                    .lineLimit(1)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background {
                if primary {
                    shape.fill(Koz.emberGradient)
                } else {
                    shape.fill(Koz.raised)
                }
            }
            .overlay(shape.stroke(primary ? Color.clear : Koz.lineStrong, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(KODEPressButtonStyle())
        .disabled(busy)
    }

    private var foreground: Color {
        primary ? Koz.onEmber : Koz.emberSoft
    }
}

struct SparkHelperChip: View {
    let cmd: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(cmd)
                    .font(KozFont.mono(11.5, weight: .semibold))
                    .foregroundStyle(Koz.emberSoft)
                Text(label)
                    .font(KozFont.body(12, weight: .medium, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
            }
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(minHeight: 30)
            .background(Capsule().fill(Koz.layer))
            .overlay(Capsule().stroke(Koz.ember.opacity(0.32), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct SparkHelperChipCloud: View {
    let items: [(cmd: String, label: String)]
    let onPick: (String) -> Void

    var body: some View {
        SparkHelperFlowLayout(spacing: 6) {
            ForEach(items, id: \.cmd) { item in
                SparkHelperChip(cmd: item.cmd, label: item.label) { onPick(item.cmd) }
            }
        }
    }
}

struct SparkHelperFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let result = arrange(subviews, width: width)
        return CGSize(width: proposal.width ?? result.size.width, height: result.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(subviews, width: bounds.width)
        for (index, origin) in result.origins.enumerated() {
            let point = CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y)
            subviews[index].place(at: point, anchor: .topLeading, proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return (origins, CGSize(width: maxX, height: y + rowHeight))
    }
}

private struct SparkHelperRowText: View {
    @EnvironmentObject var model: AppModel
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(KozFont.body(14.5, weight: .semibold, relativeTo: .subheadline))
                .foregroundStyle(Koz.paper)
                .lineLimit(2)
            if !detail.isEmpty {
                Text(detail)
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Quests

struct SparkHelperQuestsCard: View {
    @EnvironmentObject var model: AppModel
    var onClaimed: (String) -> Void = { _ in }
    @State private var claimingID: String?
    @State private var celebratedReward: String?

    var body: some View {
        let board = SparkHelperQuests.board(model.questState.quests)
        if !board.claimable.isEmpty || board.closest != nil || celebratedReward != nil {
            SparkHelperCard(title: "Görevler", icon: "checklist") {
                if let celebratedReward {
                    KozClaimDone(reward: celebratedReward)
                }
                ForEach(board.claimable) { quest in
                    claimRow(quest)
                }
                if let closest = board.closest {
                    closestBlock(closest)
                }
                ForEach(Array(board.others.prefix(3))) { quest in
                    questProgress(quest)
                }
                NavigationLink {
                    QuestsHubView()
                } label: {
                    Text("Tüm görevler")
                        .font(KozFont.body(12, weight: .semibold, relativeTo: .caption))
                        .foregroundStyle(Koz.ember)
                }
            }
            .overlay {
                if let celebratedReward {
                    KozRewardBurst(label: celebratedReward)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private func rewardText(_ quest: QuestItem) -> String {
        if !KODELevelDisplay.isVisible {
            return quest.rewardSparks > 0 ? "+\(quest.rewardSparks) Spark" : "Görev ödülü"
        }
        return quest.rewardSparks > 0 ? "+\(quest.rewardSparks) Spark · +\(quest.rewardXP) XP" : "+\(quest.rewardXP) XP"
    }

    private func claimRow(_ quest: QuestItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SparkHelperRowText(title: quest.title, detail: rewardText(quest))
            KozClaimButton(title: "Ödülü Al", icon: "gift.fill", busy: claimingID == quest.id, usesSpark: quest.rewardSparks > 0) {
                claim(quest)
            }
            .disabled(claimingID != nil)
        }
    }

    private func closestBlock(_ quest: QuestItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("BİTİRMEYE EN YAKIN")
                .font(KozFont.mono(10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Koz.apricot)
            questProgress(quest)
        }
        .padding(10)
        .background(Koz.ember.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Koz.ember.opacity(0.5), lineWidth: 1)
        )
    }

    private func questProgress(_ quest: QuestItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            SparkHelperRowText(title: quest.title, detail: "\(quest.progressLabel) · \(rewardText(quest))")
            ProgressView(value: quest.clampedProgressFraction)
                .tint(Koz.ember)
        }
    }

    private func claim(_ quest: QuestItem) {
        guard claimingID == nil else { return }
        KODEHaptics.tap()
        claimingID = quest.id
        let reward = quest.rewardSparks > 0 ? "+\(quest.rewardSparks) Spark" : (KODELevelDisplay.isVisible ? "+\(quest.rewardXP) XP" : "Ödül alındı")
        Task { @MainActor in
            let started = Date()
            let ok = await model.claimQuestReward(quest)
            let elapsed = Date().timeIntervalSince(started)
            if elapsed < 0.8 {
                try? await Task.sleep(nanoseconds: UInt64((0.8 - elapsed) * 1_000_000_000))
            }
            claimingID = nil
            guard ok else { return }
            onClaimed(reward)
            KODEHaptics.soft()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { celebratedReward = reward }
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if celebratedReward == reward {
                withAnimation(.easeOut(duration: 0.25)) { celebratedReward = nil }
            }
        }
    }
}

/// Collapsed result after an interactive Kodi card finishes.
struct SparkHelperResolvedNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(hex: "3DDC97"))
            Text(text)
                .font(KozFont.body(14, weight: .semibold, relativeTo: .subheadline))
                .foregroundStyle(Koz.paper)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "3DDC97").opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityLabel("Tamamlandı. \(text)")
    }
}

// MARK: - Alan invite

struct SparkHelperInviteCard: View {
    @EnvironmentObject var model: AppModel
    var onPicked: (String) -> Void = { _ in }

    var body: some View {
        let alanlar = model.invitableAlanlar()
        if !alanlar.isEmpty {
            SparkHelperCard(title: "Alan seç", icon: "person.badge.plus") {
                ForEach(alanlar) { alan in
                    Button {
                        model.presentAlanInvite(alanID: alan.id)
                        onPicked(alan.name)
                    } label: {
                        HStack(spacing: 10) {
                            SparkHelperRowText(title: alan.name, detail: "\(alan.members.count) üye · \(alan.rooms.count) oda")
                            Image(systemName: "chevron.right")
                                .font(KozFont.body(12, weight: .bold, relativeTo: .caption))
                                .foregroundStyle(Koz.ember)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
        }
    }
}

// MARK: - Tables

struct SparkHelperTablesCard: View {
    @EnvironmentObject var model: AppModel
    let tables: [SparkHelperTable]
    var onJoined: (String) -> Void = { _ in }

    var body: some View {
        if !tables.isEmpty {
            SparkHelperCard(title: "Canlı Masa", icon: "waveform") {
                ForEach(tables) { table in
                    row(table)
                }
            }
        }
    }

    private func row(_ table: SparkHelperTable) -> some View {
        let joined = model.hangoutAlanID == table.alanID && model.hangoutRoomID == table.roomID
        let full = table.seated >= KodeLimits.voiceParticipantsMax
        let place = table.isPrimary ? "Canlı Masa" : table.roomName
        return HStack(spacing: 10) {
            SparkHelperRowText(title: table.alanName, detail: "\(place) · \(table.seated)/\(KodeLimits.voiceParticipantsMax) koltuk")
            SparkHelperButton(title: joined ? "Dön" : (full ? "Dolu" : "Otur"), primary: !joined && !full) {
                KODEHaptics.light()
                model.joinSparkHelperTable(table)
                onJoined("\(table.alanName) masasına oturdun.")
            }
            .disabled(full && !joined)
        }
    }
}

// MARK: - Online friends

struct SparkHelperOnlineCard: View {
    @EnvironmentObject var model: AppModel
    let onChat: (Contact) -> Void
    let onProfile: (Contact) -> Void
    var onOpened: (String) -> Void = { _ in }

    var body: some View {
        let friends = model.sparkHelperOnlineFriends()
        if !friends.isEmpty {
            SparkHelperCard(title: "Çevrimiçi", icon: "circle.fill") {
                ForEach(friends) { friend in
                    row(friend)
                }
            }
        }
    }

    private func row(_ friend: Contact) -> some View {
        HStack(spacing: 10) {
            Button { onProfile(friend) } label: {
                HStack(spacing: 10) {
                    KAvatar(name: friend.shownName, personID: friend.id, size: 34, staticRender: true)
                        .allowsHitTesting(false)
                    SparkHelperRowText(title: friend.shownName, detail: friend.presenceLine)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("\(friend.shownName) profili")
            SparkHelperButton(title: "Mesaj", primary: false) {
                onChat(friend)
                onOpened("\(friend.shownName) ile sohbet açıldı.")
            }
        }
    }
}

// MARK: - Store

struct SparkHelperStoreCard: View {
    @EnvironmentObject var model: AppModel
    let targetQuery: String
    var onOpenedStore: () -> Void = {}
    @State private var pickedID: String?

    var body: some View {
        let items = model.sparkHelperStoreItems()
        let summary = SparkHelperStore.summary(
            items: items,
            balanceFifths: model.sparkBalanceFifths,
            wishlist: model.sparkWishlist,
            targetQuery: targetQuery,
            targetID: pickedID
        )
        SparkHelperCard(title: "Mağaza", icon: "bag") {
            if items.isEmpty {
                caption("Mağazadaki her şey zaten sende!")
            } else {
                affordableSection(summary.affordable)
                if let target = summary.target {
                    targetSection(target, missing: summary.missingFifths)
                }
                targetPicker(items, selected: summary.target?.id)
            }
            SparkHelperButton(title: "Mağazayı Aç") {
                model.showSpark = true
                onOpenedStore()
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(KozFont.body(12, relativeTo: .caption))
            .foregroundStyle(Koz.muted)
    }

    @ViewBuilder
    private func affordableSection(_ items: [SparkHelperStoreItem]) -> some View {
        if items.isEmpty {
            caption("Şu anki bakiyenle alabileceğin bir ürün yok.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                caption("Şimdi alabileceklerin")
                ForEach(items) { item in
                    HStack {
                        Text(item.title)
                            .font(KozFont.body(14.5, relativeTo: .subheadline))
                            .foregroundStyle(Koz.paper)
                        Spacer()
                        Text("\(item.price) Spark")
                            .font(KozFont.mono(11.5, weight: .semibold))
                            .foregroundStyle(Koz.spark)
                    }
                }
            }
        }
    }

    private func targetSection(_ target: SparkHelperStoreItem, missing: Int) -> some View {
        let total = max(1, target.price * SparkPoints.fifthsPerPoint)
        let fraction = min(1.0, Double(max(0, model.sparkBalanceFifths)) / Double(total))
        let detail = missing == 0
            ? "Bunu hemen alabilirsin!"
            : "\(SparkPoints.displayText(fifths: missing)) Spark kaldı"
        return VStack(alignment: .leading, spacing: 5) {
            SparkHelperRowText(title: "Hedef: \(target.title)", detail: detail)
            ProgressView(value: fraction)
                .tint(Koz.ember)
        }
        .padding(10)
        .background(Koz.ember.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func targetPicker(_ items: [SparkHelperStoreItem], selected: String?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items) { item in
                    KozChip(title: item.title, selected: item.id == selected) { pickedID = item.id }
                }
            }
        }
    }
}

// MARK: - Stories

struct SparkHelperStoriesCard: View {
    @EnvironmentObject var model: AppModel
    let onOpen: (String) -> Void
    var onOpened: (String) -> Void = { _ in }

    var body: some View {
        let groups = model.sparkHelperNewStories()
        if !groups.isEmpty {
            SparkHelperCard(title: "Yeni hikâyeler", icon: "circle.dashed") {
                ForEach(groups) { group in
                    Button {
                        onOpen(group.startID)
                        onOpened("\(group.authorName) hikâyesi açıldı.")
                    } label: {
                        HStack(spacing: 10) {
                            KAvatar(name: group.authorName, personID: group.authorID, size: 34, staticRender: true)
                                .allowsHitTesting(false)
                            SparkHelperRowText(title: group.authorName, detail: "\(group.unseenCount) yeni hikâye")
                            Image(systemName: "play.circle.fill")
                                .foregroundStyle(Koz.ember)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
        }
    }
}

// MARK: - Status

struct SparkHelperStatusCard: View {
    @EnvironmentObject var model: AppModel
    let onSave: (String) -> Void
    @State private var note = ""

    var body: some View {
        SparkHelperCard(title: "Durum mesajı", icon: "text.bubble") {
            HStack(spacing: 8) {
                TextField("Maçtayım", text: $note)
                    .font(KozFont.body(14))
                    .foregroundStyle(Koz.paper)
                    .tint(Koz.ember)
                    .padding(10)
                    .background(Koz.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Koz.line, lineWidth: 1))
                    .submitLabel(.done)
                    .onSubmit(save)
                    .onChange(of: note) { _, value in
                        if value.count > ProfileNotes.maxLength {
                            note = String(value.prefix(ProfileNotes.maxLength))
                        }
                    }
                SparkHelperButton(title: "Kaydet", action: save)
                    .disabled(ProfileNotes.clamp(note).isEmpty)
            }
            savedNotes
        }
    }

    private var savedNotes: some View {
        SparkHelperFlowLayout(spacing: 6) {
            ForEach(model.sparkHelperSavedNotes(), id: \.self) { saved in
                KozChip(title: saved.count > 28 ? String(saved.prefix(27)) + "…" : saved, selected: saved == model.ownNote) { commit(saved) }
            }
        }
    }

    private func save() {
        commit(note)
    }

    private func commit(_ raw: String) {
        let value = ProfileNotes.clamp(raw)
        guard !value.isEmpty else { return }
        note = ""
        KODEKeyboard.dismiss()
        onSave(value)
    }
}

// MARK: - Friend request

struct SparkHelperFriendCard: View {
    @EnvironmentObject var model: AppModel
    var seed: String = ""
    let onDone: (String) -> Void
    @State private var username = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        SparkHelperCard(title: "Arkadaş ekle", icon: "person.badge.plus") {
            HStack(spacing: 8) {
                TextField("nubuntu", text: $username)
                    .font(KozFont.body(14))
                    .foregroundStyle(Koz.paper)
                    .tint(Koz.ember)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(10)
                    .background(Koz.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Koz.line, lineWidth: 1))
                    .submitLabel(.send)
                    .onSubmit(send)
                SparkHelperButton(title: "Gönder", busy: busy, action: send)
                    .disabled(busy || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let problem {
                Text(problem)
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.danger)
            }
        }
        .onAppear {
            if username.isEmpty { username = seed }
        }
    }

    private func send() {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !busy else { return }
        busy = true
        problem = nil
        KODEKeyboard.dismiss()
        Task { @MainActor in
            let outcome = await model.performFriendRequest(username: name, reportExisting: true)
            busy = false
            switch outcome {
            case .sent(let shown):
                onDone("\(shown) kişisine arkadaşlık isteği gönderildi.")
            case .alreadyFriends(let shown):
                onDone("\(shown) ile zaten arkadaşsınız.")
            case .alreadySent(let shown):
                onDone("\(shown) kişisine istek zaten gönderilmiş.")
            case .incoming(let shown):
                onDone("\(shown) sana zaten istek göndermiş. Kişiler’den kabul edebilirsin.")
            case .notFound:
                problem = "Bu KODE adı bulunamadı."
            case .invalid:
                problem = "KODE adı geçersiz."
            case .ownUsername:
                problem = "Bu senin KODE adın."
            case .failed:
                problem = "İstek gönderilemedi. Bir daha dene."
            }
        }
    }
}
