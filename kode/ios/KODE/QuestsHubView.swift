import SwiftUI
import KODECore

// MARK: - Compact Profile Level & Quests Card (lives right under Profile Card in Profil tab)

struct ProfileLevelCard: View {
    @EnvironmentObject var model: AppModel

    private var state: QuestStateSnapshot { model.questState }

    var body: some View {
        NavigationLink {
            QuestsHubView()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "F5B544").opacity(0.26), Color(hex: "2DD4BF").opacity(0.18)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 42, height: 42)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color(hex: "F5B544").opacity(0.45), lineWidth: 1)
                            )
                        VStack(spacing: 0) {
                            Text("SV")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Color(hex: "F5B544"))
                            Text("\(state.level)")
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                                .foregroundStyle(model.palette.text)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Görevler ve Seviye")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(model.palette.text)
                            if state.claimableCount > 0 {
                                Text("\(state.claimableCount) ödül")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color(hex: "1E1420"))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color(hex: "2DD4BF"))
                                    .clipShape(Capsule())
                            }
                        }
                        Text("\(ProfileLevelCalculator.title(for: state.level)) · \(state.currentLevelXP)/\(state.nextLevelXP) XP")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(model.palette.elevated)
                            .frame(height: 7)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "2DD4BF"), Color(hex: "6EE7A8"), Color(hex: "F5B544")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(8, geo.size.width * CGFloat(state.progress)), height: 7)
                    }
                }
                .frame(height: 7)
            }
            .padding(14)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        state.claimableCount > 0 ? Color(hex: "2DD4BF").opacity(0.45) : model.palette.hairline,
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}

// MARK: - Dedicated Quests, Character Progression, Spark History & Wishlist Hub

struct QuestsHubView: View {
    enum HubTab: String, CaseIterable, Identifiable {
        case quests = "Görevler"
        case characters = "Karakterler"
        case sparkHistory = "Spark & İstek"
        var id: String { rawValue }
    }

    @EnvironmentObject var model: AppModel
    @State private var selectedTab: HubTab
    @State private var claimingQuestID: String?
    @State private var buyingItemID: String?
    @State private var copiedInvite = false

    @State private var celebratedQuestID: String?
    @State private var celebratedReward = ""
    var inHub = false

    init(initialTab: HubTab = .quests, inHub: Bool = false) {
        _selectedTab = State(initialValue: initialTab)
        self.inHub = inHub
    }

    private var kodeAdi: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    private var starterQuests: [QuestItem] {
        model.questState.quests.filter { $0.kind == .starter }
    }

    private var recurringQuests: [QuestItem] {
        model.questState.quests.filter { $0.kind == .recurring }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !inHub {
                    levelBanner
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(HubTab.allCases) { tab in
                            KozChip(title: tab.rawValue, selected: selectedTab == tab) { selectedTab = tab }
                        }
                    }
                }

                switch selectedTab {
                case .quests:
                    questsSection
                case .characters:
                    characterProgressionSection
                case .sparkHistory:
                    sparkHistoryAndWishlistSection
                }
                if inHub {
                    levelBanner
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, inHub ? 4 : 16)
            .padding(.bottom, 40)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle("Görevler ve Gelişim")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.refreshQuestState()
            await model.refreshSparkHistory()
        }
    }

    // MARK: - Level Banner

    private var levelBanner: some View {
        let s = model.questState
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: "F5B544").opacity(0.32), Color(hex: "2DD4BF").opacity(0.12)],
                                center: .center,
                                startRadius: 6,
                                endRadius: 30
                            )
                        )
                        .frame(width: 56, height: 56)
                        .overlay(Circle().stroke(Color(hex: "F5B544").opacity(0.55), lineWidth: 1.4))
                    VStack(spacing: 0) {
                        Text("SEVİYE")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color(hex: "F5B544"))
                        Text("\(s.level)")
                            .font(.system(size: 21, weight: .heavy, design: .rounded))
                            .foregroundStyle(model.palette.text)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(ProfileLevelCalculator.title(for: s.level))
                        .font(.headline)
                        .foregroundStyle(model.palette.text)
                    Text("Toplam \(s.xp) XP · Sonraki seviye: \(s.currentLevelXP)/\(s.nextLevelXP) XP")
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                    HStack(spacing: 10) {
                        statChip(icon: "person.badge.plus", text: "\(s.referralCount) davet")
                        statChip(icon: "waveform", text: "\(s.alanLiveSeconds / 60) dk Alan")
                        statChip(icon: "phone.fill", text: "\(s.voiceCallSeconds / 60) dk Arama")
                    }
                    .padding(.top, 2)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(model.palette.elevated).frame(height: 8)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "2DD4BF"), Color(hex: "6EE7A8"), Color(hex: "F5B544")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(10, geo.size.width * CGFloat(s.progress)), height: 8)
                }
            }
            .frame(height: 8)

            if !kodeAdi.isEmpty {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Davet Kodun (KODE ADI)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(model.palette.secondary)
                        Text("@\(kodeAdi)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(hex: "6EE7A8"))
                    }
                    Spacer()
                    Button {
                        UIPasteboard.general.string = "@\(kodeAdi)"
                        copiedInvite = true
                        model.toast = "Davet kodun kopyalandı: @\(kodeAdi)"
                        Task {
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            copiedInvite = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: copiedInvite ? "checkmark" : "doc.on.doc")
                                .font(.caption.weight(.bold))
                            Text(copiedInvite ? "Kopyalandı" : "Kopyala")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(Color(hex: "1E1420"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(hex: "6EE7A8"))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
                .padding(10)
                .background(model.palette.elevated)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(model.palette.hairline, lineWidth: 1)
        )
    }

    private func statChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(hex: "6EE7A8"))
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(model.palette.secondary)
        }
    }

    // MARK: - Tab 1: Quests

    private var questsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Başlangıç Görevleri", subtitle: "Klasik Spark avatarını aç ve ilk XP'lerini kazan.")
            if starterQuests.isEmpty {
                emptyBox("Görevler yükleniyor…")
            } else {
                ForEach(starterQuests) { quest in
                    questCard(quest)
                }
            }

            sectionHeader("Büyüyen Görevler", subtitle: "Hedefler tamamlandıkça katlanarak büyür ve profil seviyeni artırır.")
                .padding(.top, 6)
            if recurringQuests.isEmpty {
                emptyBox("Büyüyen görevler yükleniyor…")
            } else {
                ForEach(recurringQuests) { quest in
                    questCard(quest)
                }
            }
        }
    }

    private func questCard(_ quest: QuestItem) -> some View {
        let isClassicReward = quest.rewardItemID == SparkStoreCatalog.sparkAvatarItemID && !model.ownedSparkItems.contains(SparkStoreCatalog.sparkAvatarItemID)
        let busy = claimingQuestID == quest.id

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(quest.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(model.palette.text)
                        if quest.kind == .recurring {
                            Text("Aşama \(quest.tier)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color(hex: "6EE7A8"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(hex: "2DD4BF").opacity(0.16))
                                .clipShape(Capsule())
                        }
                    }
                    Text(quest.subtitle)
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                }
                Spacer(minLength: 8)
                rewardBadge(quest: quest, isClassicReward: isClassicReward)
            }

            HStack(spacing: 10) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(model.palette.elevated).frame(height: 6)
                        Capsule()
                            .fill(quest.claimed ? Color(hex: "6EE7A8") : (quest.claimable ? Color(hex: "2DD4BF") : Color(hex: "F5B544")))
                            .frame(width: max(6, geo.size.width * CGFloat(quest.clampedProgressFraction)), height: 6)
                    }
                }
                .frame(height: 6)

                Text(quest.progressLabel)
                    .font(KozFont.mono(10.5, weight: .medium))
                    .foregroundStyle(model.palette.secondary)
                    .monospacedDigit()
            }

            if celebratedQuestID == quest.id {
                KozClaimDone(reward: celebratedReward)
            } else if quest.claimed {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "2DD4BF"))
                    Text("Tamamlandı")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                }
            } else if quest.claimable || busy {
                KozClaimButton(
                    title: isClassicReward ? "Klasik Spark'ı Aç" : "Ödülü Al",
                    icon: isClassicReward ? "sparkles" : "gift.fill",
                    busy: busy,
                    usesSpark: isClassicReward || quest.rewardSparks > 0
                ) {
                    claim(quest, classic: isClassicReward)
                }
                .disabled(claimingQuestID != nil)
            }
        }
        .padding(14)
        .kozCard(radius: 18, stroke: busy ? Koz.spark.opacity(0.8) : (quest.claimable || celebratedQuestID == quest.id ? Color(hex: "2DD4BF").opacity(0.55) : model.palette.hairline))
        .shadow(color: busy ? Koz.spark.opacity(0.25) : .clear, radius: 12)
        .overlay {
            if celebratedQuestID == quest.id {
                KozRewardBurst(label: celebratedReward)
                    .allowsHitTesting(false)
            }
        }
    }

    private func claim(_ quest: QuestItem, classic: Bool) {
        guard claimingQuestID == nil else { return }
        KODEHaptics.tap()
        claimingQuestID = quest.id
        let reward = classic ? "Klasik Spark" : (quest.rewardSparks > 0 ? "+\(quest.rewardSparks) Spark" : "+\(quest.rewardXP) XP")
        Task {
            let started = Date()
            let ok = await model.claimQuestReward(quest)
            // Çok hızlı yanıtta da dolum animasyonu görünsün.
            let elapsed = Date().timeIntervalSince(started)
            if elapsed < 0.8 {
                try? await Task.sleep(nanoseconds: UInt64((0.8 - elapsed) * 1_000_000_000))
            }
            claimingQuestID = nil
            guard ok else { return }
            KODEHaptics.soft()
            celebratedReward = reward
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { celebratedQuestID = quest.id }
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if celebratedQuestID == quest.id {
                withAnimation(.easeOut(duration: 0.25)) { celebratedQuestID = nil }
            }
        }
    }

    private func rewardBadge(quest: QuestItem, isClassicReward: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            if isClassicReward {
                Text("Klasik Spark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hex: "1E1420"))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color(hex: "F5B544"))
                    .clipShape(Capsule())
            } else if quest.rewardSparks > 0 {
                Text("+\(quest.rewardSparks) Spark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hex: "F5B544"))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color(hex: "F5B544").opacity(0.16))
                    .clipShape(Capsule())
            }
            Text("+\(quest.rewardXP) XP")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(hex: "6EE7A8"))
        }
    }

    // MARK: - Tab 2: Character Progression

    private var characterProgressionSection: some View {
        let motionAllowed = !model.settings.reduceMotion && model.profile.avatarAnimated
        return VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                "Karakter Geliştirme",
                subtitle: "Profil seviyen arttıkça her Spark karakteri kendine özgü aksesuarlar ve hareketler açar."
            )

            ForEach(SparkCharacterID.allCases) { character in
                let owned = model.ownsSparkCharacter(character)
                let upgrades = SparkCharacterUpgrade.upgrades(for: character)
                let activeIDs = model.activeUpgradeIDs(for: character)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        ZStack {
                            SparkCharacterBadge(
                                character: character,
                                size: 60,
                                animated: motionAllowed,
                                interactive: false,
                                frameStyle: model.profile.frameStyle(for: character)
                            )
                            SparkCharacterUpgradeOverlay(
                                character: character,
                                activeUpgradeIDs: activeIDs,
                                size: 60,
                                animated: motionAllowed
                            )
                        }
                        .frame(width: 72, height: 72)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(character.displayName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(model.palette.text)
                                if let rarity = character.rarityLabel {
                                    Text(rarity)
                                        .font(.system(size: 9, weight: .heavy))
                                        .foregroundStyle(Color(hex: "1E1420"))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(character.primaryColor)
                                        .clipShape(Capsule())
                                }
                            }
                            Text(owned ? "Sahipsin · Açık geliştirme: \(upgrades.filter { $0.isUnlocked(atLevel: model.questState.level) }.count)/\(upgrades.count)" : "Mağazadan alındığında geliştirmeler aktif olur")
                                .font(KODEType.caption)
                                .foregroundStyle(owned ? Color(hex: "6EE7A8") : model.palette.secondary)
                        }
                        Spacer()
                    }

                    ForEach(upgrades) { upgrade in
                        let unlocked = upgrade.isUnlocked(atLevel: model.questState.level)
                        let active = model.isCharacterUpgradeActive(upgrade)
                        HStack(spacing: 10) {
                            Image(systemName: upgrade.symbolName)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(unlocked ? character.primaryColor : model.palette.secondary)
                                .frame(width: 30, height: 30)
                                .background((unlocked ? character.primaryColor : model.palette.secondary).opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(upgrade.title)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(model.palette.text)
                                    Text(upgrade.kind.turkishLabel)
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(character.secondaryColor)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(character.secondaryColor.opacity(0.14))
                                        .clipShape(Capsule())
                                }
                                Text(upgrade.detail)
                                    .font(.caption2)
                                    .foregroundStyle(model.palette.secondary)
                            }
                            Spacer(minLength: 6)
                            if unlocked {
                                Button {
                                    model.toggleCharacterUpgrade(upgrade)
                                } label: {
                                    Text(active ? "Açık" : "Kapalı")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(active ? Color(hex: "1E1420") : model.palette.secondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(active ? Color(hex: "2DD4BF") : model.palette.elevated)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(KODEPressButtonStyle())
                            } else {
                                Text("Sv. \(upgrade.requiredLevel)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(model.palette.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(model.palette.elevated)
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(10)
                        .background(model.palette.elevated.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .padding(14)
                .background(model.palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(character.primaryColor.opacity(owned ? 0.35 : 0.16), lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Tab 3: Spark History & Wishlist

    private var sparkHistoryAndWishlistSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                summaryTile(title: "Mevcut", value: "\(model.sparkCount)", accent: Color(hex: "F5B544"))
                summaryTile(title: "Kazanılan", value: "+\(model.sparkEarnedTotal)", accent: Color(hex: "2DD4BF"))
                summaryTile(title: "Harcanan", value: "-\(model.sparkSpentTotal)", accent: Color(hex: "F87171"))
            }

            sectionHeader("İstek Listesi", subtitle: "Beğendiğin ürünleri kaydet; puanın yetince hemen buradan alabilirsin.")
            if model.sparkWishlist.isEmpty {
                emptyBox("İstek listen boş. Spark Mağazası'ndan beğendiğin ürünleri kalp simgesiyle ekleyebilirsin.")
            } else {
                ForEach(model.sparkWishlist, id: \.self) { itemID in
                    let price = model.storeItemPrice(for: itemID)
                    let canAfford = model.sparkCount >= price
                    HStack(spacing: 12) {
                        if let ch = SparkCharacterID.from(itemID: itemID) {
                            SparkCharacterBadge(character: ch, size: 44, animated: false, interactive: false)
                        } else {
                            KODEMascotAvatar(style: .spark, size: 44, accent: model.palette.accent, animated: false)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(model.storeItemTitle(for: itemID))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(model.palette.text)
                            Text(canAfford ? "Puanın yeterli! (\(price) Spark)" : "\(price) Spark gerekiyor")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(canAfford ? Color(hex: "2DD4BF") : model.palette.secondary)
                        }
                        Spacer()
                        if canAfford {
                            Button {
                                buyingItemID = itemID
                                Task {
                                    _ = await model.purchaseSparkItem(itemID)
                                    await model.refreshSparkHistory()
                                    buyingItemID = nil
                                }
                            } label: {
                                Text(buyingItemID == itemID ? "…" : "Al")
                                    .lineLimit(1)
                            }
                            .disabled(buyingItemID != nil)
                            .buttonStyle(KODESparkPillButtonStyle(active: true))
                        }
                        Button {
                            model.toggleSparkWishlist(itemID: itemID)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(model.palette.secondary)
                                .padding(8)
                                .background(model.palette.elevated)
                                .clipShape(Circle())
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                    .padding(12)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(canAfford ? Color(hex: "2DD4BF").opacity(0.45) : model.palette.hairline, lineWidth: 1)
                    )
                }
            }

            sectionHeader("Spark Geçmişi", subtitle: "Kazandığın ve harcadığın tüm Spark hareketleri.")
                .padding(.top, 4)

            if model.sparkHistory.isEmpty {
                emptyBox("Henüz Spark geçmişi yok. Görevleri tamamlayarak veya paylaşımlardan Spark kazanabilirsin.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(model.sparkHistory.enumerated()), id: \.element.id) { idx, entry in
                        HStack(spacing: 12) {
                            Image(systemName: historyIcon(for: entry.kind))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(entry.isEarned ? Color(hex: "2DD4BF") : Color(hex: "F87171"))
                                .frame(width: 32, height: 32)
                                .background((entry.isEarned ? Color(hex: "2DD4BF") : Color(hex: "F87171")).opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.label)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(model.palette.text)
                                Text(entry.detail)
                                    .font(.caption2)
                                    .foregroundStyle(model.palette.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(entry.formattedDelta)
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(entry.isEarned ? Color(hex: "6EE7A8") : Color(hex: "F87171"))
                                Text(formattedDate(entry.at))
                                    .font(.system(size: 10))
                                    .foregroundStyle(model.palette.secondary)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        if idx < model.sparkHistory.count - 1 {
                            KODEHairline()
                        }
                    }
                }
                .background(model.palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(model.palette.hairline, lineWidth: 1)
                )
            }
        }
    }

    private func summaryTile(title: String, value: String, accent: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
            Text(value)
                .font(.headline.weight(.heavy))
                .foregroundStyle(accent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(model.palette.hairline, lineWidth: 1)
        )
    }

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(model.palette.text)
            Text(subtitle)
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
        }
    }

    private func emptyBox(_ text: String) -> some View {
        Text(text)
            .font(KODEType.caption)
            .foregroundStyle(model.palette.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(model.palette.hairline, lineWidth: 1)
            )
    }

    private func historyIcon(for kind: String) -> String {
        switch kind {
        case "quest_reward": return "gift.fill"
        case "quest_unlock": return "sparkles"
        case "store_purchase": return "bag.fill"
        case "world_spark": return "globe.europe.africa.fill"
        default: return "bolt.fill"
        }
    }

    private func formattedDate(_ ts: TimeInterval) -> String {
        guard ts > 0 else { return "" }
        let d = Date(timeIntervalSince1970: ts)
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMM HH:mm"
        return f.string(from: d)
    }
}

// MARK: - Bespoke Character Progression Visual Overlay (Distinct Accessories & Movements)

struct SparkCharacterUpgradeOverlay: View {
    var character: SparkCharacterID
    var activeUpgradeIDs: Set<String>
    var size: CGFloat
    var animated: Bool

    var body: some View {
        if activeUpgradeIDs.isEmpty {
            EmptyView()
        } else {
            TimelineView(.animation(minimumInterval: animated ? 1.0 / 20.0 : 60, paused: !animated)) { context in
                let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
                ZStack {
                    switch character {
                    case .mistik:
                        mistikUpgrades(t: t)
                    case .duman:
                        dumanUpgrades(t: t)
                    case .pera:
                        peraUpgrades(t: t)
                    case .kaptan:
                        kaptanUpgrades(t: t)
                    case .yanki:
                        yankiUpgrades(t: t)
                    case .lop, .minder, .sakal:
                        OzelUpgradeOverlay(character: character, activeUpgradeIDs: activeUpgradeIDs, size: size, t: t)
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private func mistikUpgrades(t: TimeInterval) -> some View {
        if activeUpgradeIDs.contains("mistik_prism_crown") {
            Image(systemName: "crown.fill")
                .font(.system(size: max(12, size * 0.18), weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: "22D3EE"), Color(hex: "F5B544"), Color(hex: "F472B6")],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .shadow(color: Color(hex: "22D3EE").opacity(0.7), radius: 5)
                .offset(y: -size * 0.56 + CGFloat(sin(t * 2.6) * 2.0))
        }
        if activeUpgradeIDs.contains("mistik_star_hop") {
            ForEach(0..<3, id: \.self) { i in
                let phase = t * 3.2 + Double(i) * 2.1
                Image(systemName: "sparkle")
                    .font(.system(size: max(8, size * 0.11), weight: .bold))
                    .foregroundStyle(Color(hex: "6EE7A8"))
                    .offset(
                        x: CGFloat(cos(phase) * Double(size * 0.48)),
                        y: CGFloat(-abs(sin(phase)) * Double(size * 0.24) + Double(size * 0.34))
                    )
                    .opacity(0.55 + 0.45 * abs(sin(phase)))
            }
        }
        if activeUpgradeIDs.contains("mistik_comet_orbit") {
            Circle()
                .strokeBorder(
                    AngularGradient(
                        colors: [Color(hex: "22D3EE"), Color.clear, Color(hex: "F472B6"), Color.clear],
                        center: .center,
                        angle: .degrees(t * 64)
                    ),
                    lineWidth: 2.2
                )
                .frame(width: size * 1.18, height: size * 1.18)
        }
    }

    @ViewBuilder
    private func dumanUpgrades(t: TimeInterval) -> some View {
        if activeUpgradeIDs.contains("duman_ember_monocle") {
            Circle()
                .stroke(Color(hex: "F5B544"), lineWidth: 1.8)
                .frame(width: size * 0.22, height: size * 0.22)
                .shadow(color: Color(hex: "FF7A2F").opacity(0.8), radius: 4)
                .offset(x: size * 0.16, y: -size * 0.08)
        }
        if activeUpgradeIDs.contains("duman_flame_sway") {
            ForEach(0..<3, id: \.self) { i in
                let rise = (t * 0.8 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                Image(systemName: "flame.fill")
                    .font(.system(size: max(9, size * 0.12)))
                    .foregroundStyle(i % 2 == 0 ? Color(hex: "FF7A2F") : Color(hex: "A855F7"))
                    .offset(
                        x: CGFloat(sin(rise * 6.28 + Double(i)) * Double(size * 0.18)) + size * 0.38,
                        y: CGFloat((0.5 - rise) * Double(size * 0.55))
                    )
                    .opacity(1.0 - rise)
            }
        }
        if activeUpgradeIDs.contains("duman_match_badge") {
            Image(systemName: "bolt.circle.fill")
                .font(.system(size: max(12, size * 0.18)))
                .foregroundStyle(Color(hex: "F5B544"))
                .shadow(color: Color(hex: "FF7A2F").opacity(0.75), radius: 4)
                .offset(x: -size * 0.42, y: -size * 0.42)
        }
    }

    @ViewBuilder
    private func peraUpgrades(t: TimeInterval) -> some View {
        if activeUpgradeIDs.contains("pera_silk_bow") {
            Image(systemName: "gift.fill")
                .font(.system(size: max(11, size * 0.17)))
                .foregroundStyle(Color(hex: "FF6B9D"))
                .shadow(color: Color(hex: "FFA4C4").opacity(0.75), radius: 4)
                .offset(x: size * 0.38, y: -size * 0.46)
                .rotationEffect(.degrees(sin(t * 2.0) * 6))
        }
        if activeUpgradeIDs.contains("pera_mirror_turn") {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .stroke(Color(hex: "38BDF8").opacity(0.65), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .frame(width: size * 1.12, height: size * 1.12)
                .rotationEffect(.degrees(sin(t * 1.7) * 14))
        }
        if activeUpgradeIDs.contains("pera_mirror_circlet") {
            HStack(spacing: size * 0.06) {
                ForEach(0..<3, id: \.self) { _ in
                    Image(systemName: "diamond.fill")
                        .font(.system(size: max(7, size * 0.09)))
                        .foregroundStyle(Color(hex: "FFF1E6"))
                }
            }
            .shadow(color: Color(hex: "FF6B9D").opacity(0.75), radius: 4)
            .offset(y: -size * 0.56)
        }
    }

    @ViewBuilder
    private func kaptanUpgrades(t: TimeInterval) -> some View {
        if activeUpgradeIDs.contains("kaptan_origami_cap") {
            Image(systemName: "paperplane.fill")
                .font(.system(size: max(12, size * 0.18)))
                .foregroundStyle(Color(hex: "F5B544"))
                .rotationEffect(.degrees(-25 + sin(t * 2.2) * 5))
                .shadow(color: Color(hex: "F5B544").opacity(0.65), radius: 4)
                .offset(y: -size * 0.56)
        }
        if activeUpgradeIDs.contains("kaptan_piano_wave") {
            ForEach(0..<2, id: \.self) { i in
                let phase = t * 2.4 + Double(i) * 3.1
                Image(systemName: i == 0 ? "music.note" : "music.quarternote.3")
                    .font(.system(size: max(10, size * 0.13), weight: .bold))
                    .foregroundStyle(Color(hex: "38BDF8"))
                    .offset(
                        x: CGFloat((i == 0 ? -1 : 1) * Double(size * 0.46)),
                        y: CGFloat(sin(phase) * Double(size * 0.16))
                    )
            }
        }
        if activeUpgradeIDs.contains("kaptan_compass_helm") {
            Image(systemName: "safari.fill")
                .font(.system(size: max(13, size * 0.19)))
                .foregroundStyle(Color(hex: "F5B544"))
                .rotationEffect(.degrees(t * 36))
                .offset(x: size * 0.44, y: size * 0.36)
        }
    }

    @ViewBuilder
    private func yankiUpgrades(t: TimeInterval) -> some View {
        if activeUpgradeIDs.contains("yanki_crimson_pin") {
            Image(systemName: "leaf.fill")
                .font(.system(size: max(11, size * 0.17)))
                .foregroundStyle(Color(hex: "F87171"))
                .rotationEffect(.degrees(22 + sin(t * 2.1) * 7))
                .offset(x: -size * 0.42, y: -size * 0.44)
        }
        if activeUpgradeIDs.contains("yanki_water_glide") {
            Circle()
                .stroke(Color(hex: "38BDF8").opacity(0.55), lineWidth: 1.8)
                .frame(width: size * (1.06 + CGFloat(sin(t * 2.2) * 0.05)), height: size * (1.06 + CGFloat(sin(t * 2.2) * 0.05)))
        }
        if activeUpgradeIDs.contains("yanki_night_cat") {
            Image(systemName: "moon.stars.fill")
                .font(.system(size: max(12, size * 0.18)))
                .foregroundStyle(Color(hex: "F5EDE1"))
                .shadow(color: Color(hex: "38BDF8").opacity(0.8), radius: 5)
                .offset(x: size * 0.44, y: -size * 0.40)
        }
    }
}
