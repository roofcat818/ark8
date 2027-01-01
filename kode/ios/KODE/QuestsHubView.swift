import SwiftUI
import KODECore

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

    private var tabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HubTab.allCases) { tab in
                    KozChip(title: tab.rawValue, selected: selectedTab == tab) { selectedTab = tab }
                }
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !inHub, KODELevelDisplay.isVisible {
                    levelBanner
                } else if !inHub {
                    levelHiddenSummary
                }

                if !inHub { tabStrip }

                switch selectedTab {
                case .quests:
                    if inHub, KODELevelDisplay.isVisible {
                        levelBanner
                    } else if inHub {
                        levelHiddenSummary
                    }
                    questsSection
                case .characters:
                    characterProgressionSection
                case .sparkHistory:
                    sparkHistoryAndWishlistSection
                }
            }
            .kozContentInsets()
        }
        .modifier(WorldHubHeaderInset(enabled: inHub, accessory: tabStrip.padding(.horizontal, KozLayout.gutter)))
        .background(KozBackdrop())
        .navigationTitle("Görevler ve Gelişim")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.refreshQuestState()
            await model.refreshSparkHistory()
        }
    }

    // MARK: - Level Banner

    /// Invite and activity stay visible while level chrome is switched off.
    private var levelHiddenSummary: some View {
        let s = model.questState
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                statChip(icon: "person.badge.plus", text: "\(s.referralCount) davet")
                statChip(icon: "waveform", text: "\(s.alanLiveSeconds / 60) dk Alan")
                statChip(icon: "phone.fill", text: "\(s.voiceCallSeconds / 60) dk Arama")
            }
            if !kodeAdi.isEmpty {
                Text("Davet kodun @\(kodeAdi)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kozCard(radius: 18, stroke: model.palette.hairline)
    }

    private var levelBanner: some View {
        let s = model.questState
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Koz.spark.opacity(0.32), Koz.teal.opacity(0.12)],
                                center: .center,
                                startRadius: 6,
                                endRadius: 30
                            )
                        )
                        .frame(width: 56, height: 56)
                        .overlay(Circle().stroke(Koz.spark.opacity(0.55), lineWidth: 1.4))
                    VStack(spacing: 0) {
                        Text("SEVİYE")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Koz.spark)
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
                                colors: [Koz.teal, Koz.ok, Koz.spark],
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
                            .foregroundStyle(Koz.ok)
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
                        .foregroundStyle(Koz.onEmber)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Koz.ok)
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
                .foregroundStyle(Koz.ok)
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(model.palette.secondary)
        }
    }

    // MARK: - Tab 1: Quests

    private var questsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Başlangıç Görevleri", subtitle: KODELevelDisplay.isVisible ? "Klasik Spark avatarını aç ve ilk XP'lerini kazan." : "Klasik Spark avatarını aç.")
            if starterQuests.isEmpty {
                emptyBox("Görevler yükleniyor…")
            } else {
                ForEach(starterQuests) { quest in
                    questCard(quest)
                }
            }

            sectionHeader("Büyüyen Görevler", subtitle: KODELevelDisplay.isVisible ? "Hedefler tamamlandıkça katlanarak büyür ve profil seviyeni artırır." : "Hedefler tamamlandıkça katlanarak büyür.")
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
                                .foregroundStyle(Koz.ok)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Koz.teal.opacity(0.16))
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
                            .fill(quest.claimed ? Koz.ok : (quest.claimable ? Koz.teal : Koz.spark))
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
                        .foregroundStyle(Koz.teal)
                    Text("Tamamlandı")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Koz.teal)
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
        .kozCard(radius: 18, stroke: busy ? Koz.spark.opacity(0.8) : (quest.claimable || celebratedQuestID == quest.id ? Koz.teal.opacity(0.55) : model.palette.hairline))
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
        let reward = classic ? "Klasik Spark" : (quest.rewardSparks > 0 ? "+\(quest.rewardSparks) Spark" : (KODELevelDisplay.isVisible ? "+\(quest.rewardXP) XP" : "Ödül alındı"))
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
                    .foregroundStyle(Koz.onEmber)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Koz.spark)
                    .clipShape(Capsule())
            } else if quest.rewardSparks > 0 {
                Text("+\(quest.rewardSparks) Spark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Koz.spark)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Koz.spark.opacity(0.16))
                    .clipShape(Capsule())
            }
            if KODELevelDisplay.isVisible {
                Text("+\(quest.rewardXP) XP")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Koz.ok)
            }
        }
    }

    // MARK: - Tab 2: Character Progression

    private var characterProgressionSection: some View {
        let motionAllowed = !model.pausesAmbientMotion
        return VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                "Karakter Geliştirme",
                subtitle: KODELevelDisplay.isVisible ? "Profil seviyen arttıkça her Spark karakteri kendine özgü aksesuarlar ve hareketler açar." : "Sahip olduğun Spark karakterlerinin aksesuarları ve hareketleri."
            )

            ForEach(SparkCharacterID.availableCases.sorted { model.ownsSparkCharacter($0) && !model.ownsSparkCharacter($1) }) { character in
                let owned = model.ownsSparkCharacter(character)
                let upgrades = SparkCharacterUpgrade.upgrades(for: character)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        SparkCharacterBadge(
                            character: character,
                            size: 60,
                            animated: motionAllowed,
                            interactive: false,
                            frameStyle: model.profile.frameStyle(for: character)
                        )
                        .frame(width: 72, height: 72)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(character.displayName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(model.palette.text)
                                if let rarity = character.rarityLabel {
                                    Text(rarity)
                                        .font(.system(size: 9, weight: .heavy))
                                        .foregroundStyle(Koz.onEmber)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(character.primaryColor)
                                        .clipShape(Capsule())
                                }
                            }
                            Text(owned ? "Sahipsin · Açık geliştirme: \(upgrades.filter { $0.isUnlocked(atLevel: model.questState.level) }.count)/\(upgrades.count)" : "Mağazadan alındığında geliştirmeler aktif olur")
                                .font(KODEType.caption)
                                .foregroundStyle(owned ? Koz.ok : model.palette.secondary)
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
                                        .foregroundStyle(active ? Koz.onEmber : model.palette.secondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(active ? Koz.teal : model.palette.elevated)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(KODEPressButtonStyle())
                            } else {
                                Text(KODELevelDisplay.isVisible ? "Sv. \(upgrade.requiredLevel)" : "Kilitli")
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
                summaryTile(title: "Mevcut", value: "\(model.sparkCount)", accent: Koz.spark)
                summaryTile(title: "Kazanılan", value: "+\(model.sparkEarnedTotal)", accent: Koz.teal)
                summaryTile(title: "Harcanan", value: "-\(model.sparkSpentTotal)", accent: Koz.alert)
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
                                .foregroundStyle(canAfford ? Koz.teal : model.palette.secondary)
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
                            .stroke(canAfford ? Koz.teal.opacity(0.45) : model.palette.hairline, lineWidth: 1)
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
                                .foregroundStyle(entry.isEarned ? Koz.teal : Koz.alert)
                                .frame(width: 32, height: 32)
                                .background((entry.isEarned ? Koz.teal : Koz.alert).opacity(0.14))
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
                                    .foregroundStyle(entry.isEarned ? Koz.ok : Koz.alert)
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
