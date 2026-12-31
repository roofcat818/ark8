import SwiftUI
import KODECore

struct SparkStoreSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    enum StoreTab: String, CaseIterable, Identifiable {
        case store = "Mağaza"
        case studio = "Stüdyom"
        var id: String { rawValue }
    }

    enum StoreFilter: String, CaseIterable, Identifiable {
        case all = "Tümü"
        case rare = "Nadir"
        case ozel = "Özel"
        case standard = "Karakterler"
        var id: String { rawValue }
    }

    var inHub = false
    @State private var activeTab: StoreTab

    init(inHub: Bool = false, startInStudio: Bool = false) {
        self.inHub = inHub
        _activeTab = State(initialValue: startInStudio ? .studio : .store)
    }
    @State private var storeFilter: StoreFilter = .all
    @State private var studioCharacter: SparkCharacterID = .mistik
    @State private var busyID: String?
    @State private var celebratingCharacter: SparkCharacterID?
    @State private var detailCharacter: SparkCharacterID?
    @State private var showSparkHistory = false
    @State private var studioPreviewAnimated = true
    private var studioMotion: Bool { !model.pausesAmbientMotion }

    private var ownedCharacterCount: Int {
        SparkCharacterID.availableCases.filter { model.ownsSparkCharacter($0) }.count
            + (model.ownedSparkItems.contains(SparkStoreCatalog.sparkAvatarItemID) ? 1 : 0)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GeometryReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                        if !inHub {
                            balanceHeader
                        }

                        if !inHub { modeSwitcher }

                        if activeTab == .store {
                            storeContent
                        } else {
                            studioContent
                        }
                    }
                        .frame(width: max(0, proxy.size.width - 32), alignment: .leading)
                        .padding(16)
                        .padding(.bottom, 16)
                    }
                }
                .modifier(WorldHubHeaderInset(enabled: inHub, accessory: modeSwitcher.padding(.horizontal, KozLayout.gutter)))
                .background(KozBackdrop())

                if let ch = celebratingCharacter {
                    SparkUnlockCelebrationOverlay(
                        character: ch,
                        reduceMotionSetting: model.pausesAmbientMotion
                    ) {
                        withAnimation(.easeOut(duration: 0.25)) {
                            celebratingCharacter = nil
                        }
                    }
                    .transition(.opacity)
                    .zIndex(50)
                }
            }
            .navigationTitle("Spark")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(EmbeddedTabRootChrome(embedded: inHub))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSparkHistory = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.caption.weight(.bold))
                            Text(model.sparkWishlist.isEmpty ? "Geçmiş" : "İstek (\(model.sparkWishlist.count))")
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(KODESparkPalette.gradient)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton {
                        dismiss()
                    }
                }
            }
            .task {
                if let active = model.activeSparkCharacter {
                    studioCharacter = active
                } else if let firstOwned = SparkCharacterID.availableCases.first(where: { model.ownsSparkCharacter($0) }) {
                    studioCharacter = firstOwned
                }
                await model.refreshSparkStore()
            }
            .sheet(isPresented: $showSparkHistory) {
                NavigationStack {
                    QuestsHubView(initialTab: .sparkHistory)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                KCloseButton { showSparkHistory = false }
                            }
                        }
                }
            }
            .sheet(item: $detailCharacter) { character in
                SparkPackDetailSheet(
                    character: character,
                    busy: busyID != nil,
                    onBuy: {
                        detailCharacter = nil
                        buyCharacter(character)
                    },
                    onStudio: {
                        detailCharacter = nil
                        studioCharacter = character
                        activeTab = .studio
                    }
                )
                .environmentObject(model)
            }
        }
    }

    private var modeSwitcher: some View {
                        // Mode switcher: Mağaza vs Stüdyom (all purchased Spark avatar settings right here!)
                        HStack(spacing: 8) {
                            KozChip(title: "Mağaza", selected: activeTab == .store) { activeTab = .store }
                            KozChip(title: ownedCharacterCount > 0 ? "Stüdyom (\(ownedCharacterCount))" : "Stüdyom", selected: activeTab == .studio) { activeTab = .studio }
                            Spacer(minLength: 0)
                            if inHub {
                                KozIconButton(icon: "clock.arrow.circlepath", label: "Spark geçmişi ve istek listesi", side: 32, tint: Koz.spark, badge: model.sparkWishlist.count) {
                                    showSparkHistory = true
                                }
                            }
                        }

    }

    // MARK: - Balance Header

    private var balanceHeader: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [KODESparkPalette.pink.opacity(0.34), KODESparkPalette.violet.opacity(0.22), KODESparkPalette.gold.opacity(0.12), Color.clear],
                                center: .center,
                                startRadius: 4,
                                endRadius: 34
                            )
                        )
                        .frame(width: 62, height: 62)
                    SparkEmblemView(size: 46, animated: !model.pausesAmbientMotion, showHalo: true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(SparkPoints.displayText(fifths: model.sparkBalanceFifths))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(model.palette.text)
                    Text("Toplam Spark bakiyen")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                }
                Spacer(minLength: 0)
            }
            Text("Paylaşımlarına gelen her beğeni 1 Spark, KODE World hikâyelerine gelen her Spark +0,2 Spark kazandırır. Satın aldığın tüm Spark karakterlerini, profil kapaklarını ve çerçevelerini Stüdyom sekmesinden anında yönetebilirsin.")
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [model.palette.surface, model.palette.elevated.opacity(0.85)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(KODESparkPalette.borderGradient, lineWidth: 1.2)
        )
    }

    // MARK: - Store Tab

    private var storeContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Category filter strip for a clean, scannable store
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(StoreFilter.allCases) { filter in
                        let selected = storeFilter == filter
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                storeFilter = filter
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if filter == .rare {
                                    Image(systemName: "crown.fill")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                Text(filter.rawValue)
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(selected ? model.palette.onAccent : model.palette.text)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? model.palette.accent : model.palette.surface)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(selected ? Color.clear : model.palette.hairline, lineWidth: 1)
                            )
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                }
            }

            if storeFilter == .all || storeFilter == .rare {
                storeSectionHeader(
                    title: "NADİR SPARK PAKETLERİ",
                    badge: "Özel Koleksiyon",
                    titleColor: Color(hex: "F5B544"),
                    badgeColor: Color(hex: "6EE7A8")
                )

                RareSparkIntroBanner(reduceMotion: model.pausesAmbientMotion)

                ForEach(ownedFirst(SparkCharacterID.rareCases)) { character in
                    characterStoreCard(character)
                }
            }

            if storeFilter == .all || storeFilter == .ozel {
                storeSectionHeader(
                    title: "ÖZEL SPARK PAKETLERİ",
                    badge: "\(SparkCharacterID.ozelCases.count) Paket",
                    titleColor: Color(hex: "2DD4BF"),
                    badgeColor: Color(hex: "2DD4BF")
                )
                .padding(.top, storeFilter == .all ? 4 : 0)

                ForEach(ownedFirst(SparkCharacterID.ozelCases)) { character in
                    characterStoreCard(character)
                }
            }

            if storeFilter == .all || storeFilter == .standard {
                storeSectionHeader(
                    title: "SPARK KARAKTER PAKETLERİ",
                    badge: "\(SparkCharacterID.standardCases.count) Paket",
                    titleColor: model.palette.secondary,
                    badgeColor: Color(hex: "F5B544")
                )
                .padding(.top, storeFilter == .all ? 4 : 0)

                ForEach(ownedFirst(SparkCharacterID.standardCases)) { character in
                    characterStoreCard(character)
                }
            }

        }
    }

    private func storeSectionHeader(title: String, badge: String, titleColor: Color, badgeColor: Color) -> some View {
        HStack {
            Text(title)
                .font(KODEType.micro.weight(.bold))
                .foregroundStyle(titleColor)
                .tracking(0.8)
            Spacer()
            Text(badge)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(badgeColor)
        }
    }

    private func characterStoreCard(_ character: SparkCharacterID) -> some View {
        let itemID = character.storeItemID
        let owned = model.ownsSparkCharacter(character)
        let using = owned && model.profile.avatarPreset.sparkCharacter == character
        let catalogPrice = model.sparkCatalog.first(where: { $0.id == itemID })?.price ?? character.price
        let canAfford = model.sparkCount >= catalogPrice
        let borderCol = borderColor(for: character)
        let frames = SparkFrameStyle.styles(for: character)
        let stickers = SparkSticker.all(for: character)
        let poses = OzelSparkPose.all(for: character).count

        return VStack(alignment: .leading, spacing: 12) {
            // Header: avatar + title/badges/price + tagline
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 5) {
                    SparkCharacterBadge(
                        character: character,
                        size: 68,
                        animated: !model.pausesAmbientMotion,
                        interactive: true,
                        frameStyle: owned ? model.profile.frameStyle(for: character) : character.defaultFrameStyle,
                        ozelPose: model.profile.profilePose(for: character),
                        level: model.questState.level
                    )
                    Text("Dokun ✨")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(borderCol.opacity(0.9))
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .center, spacing: 6) {
                        Text(character.displayName)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(model.palette.text)
                            .lineLimit(1)
                        if let rarity = character.rarityLabel {
                            Text(rarity)
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(Koz.ink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(character.isOzel ? Color(hex: "2DD4BF") : Color(hex: "F5B544")))
                        }
                        if owned {
                            Text(using ? "Aktif" : "Sahipsin")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Koz.onEmber)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(using ? model.palette.accent : borderCol)
                                .clipShape(Capsule())
                        }
                        Spacer(minLength: 4)
                        if !owned {
                            HStack(spacing: 3) {
                                SparkEmblemView(size: 12, animated: false, showHalo: false)
                                Text("\(catalogPrice)")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(Color(hex: "F5B544"))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color(hex: "F5B544").opacity(0.14))
                            .clipShape(Capsule())
                        }
                    }

                    Text(character.tagline)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(borderCol)
                        .lineLimit(1)

                    Text(SparkPackSummary.line(poses: poses, frames: frames.count, stickers: stickers.count))
                        .font(KozFont.body(12, weight: .medium, relativeTo: .caption))
                        .foregroundStyle(model.palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 8) {
                Button {
                    detailCharacter = character
                } label: {
                    Label("Paketi İncele", systemImage: "square.grid.2x2.fill")
                        .lineLimit(1)
                }
                .buttonStyle(KODEPillButtonStyle(role: .secondary))

                Spacer(minLength: 0)
            }

            // Primary action row (clean, never cramped)
            if owned {
                HStack(spacing: 8) {
                    if !using {
                        Button {
                            model.equipSparkAvatar(itemID: itemID)
                        } label: {
                            Label("Avatarı Kullan", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .accentTint))
                    }
                    Button {
                        studioCharacter = character
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            activeTab = .studio
                        }
                    } label: {
                        Label("Stüdyoda Özelleştir", systemImage: "slider.horizontal.3")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .primary))
                }
            } else {
                HStack(spacing: 8) {
                    Button {
                        model.toggleSparkWishlist(itemID: itemID)
                    } label: {
                        Image(systemName: model.isWishlisted(itemID) ? "heart.fill" : "heart")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(model.isWishlisted(itemID) ? Color(hex: "F87171") : model.palette.secondary)
                            .padding(10)
                            .background(model.palette.elevated)
                            .clipShape(Circle())
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    .accessibilityLabel(model.isWishlisted(itemID) ? "İstek listesinden çıkar" : "İstek listesine ekle")

                    Button {
                        buyCharacter(character)
                    } label: {
                        HStack(spacing: 6) {
                            if busyID == itemID {
                                ProgressView().scaleEffect(0.75)
                            }
                            Text(canAfford ? "\(catalogPrice) Spark ile Al" : "\(catalogPrice) Spark Gerekli")
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(busyID != nil || !canAfford)
                    .buttonStyle(KODESparkPillButtonStyle(active: canAfford))
                    .opacity(canAfford ? 1 : 0.65)
                }
            }

        }
        .padding(16)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(using ? borderCol : borderCol.opacity(0.32), lineWidth: using ? 1.8 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture { detailCharacter = character }
    }

    private var classicSparkCard: some View {
        let itemID = SparkStoreCatalog.sparkAvatarItemID
        let owned = model.ownedSparkItems.contains(itemID)
        let using = owned && model.profile.avatarPreset == .spark
        let price = model.sparkCatalog.first(where: { $0.id == itemID })?.price ?? SparkStoreCatalog.sparkAvatarPrice
        let canAfford = model.sparkCount >= price

        return HStack(spacing: 14) {
            ZStack {
                KODEMascotAvatar(style: .spark, size: 54, accent: model.palette.accent, animated: !model.pausesAmbientMotion)
                AvatarFrameRing(frameID: "spark", size: 54, animated: !model.pausesAmbientMotion)
            }
            .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 4) {
                Text("Klasik Spark Avatarı")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(model.palette.text)
                Text("Animasyonlu altın Spark profil avatarı. Bir arkadaşını davet ederek Görevler'den ücretsiz de açabilirsin.")
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer(minLength: 0)
            if owned {
                Button {
                    model.equipSparkAvatar(itemID: itemID)
                } label: {
                    Text(using ? "Kullanılıyor" : "Kullan")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(using ? model.palette.accent : Koz.onEmber)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(using ? model.palette.accent.opacity(0.16) : Color(hex: "F5B544"))
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                }
                .disabled(using)
                .buttonStyle(KODEPressButtonStyle())
            } else {
                HStack(spacing: 6) {
                    Button {
                        model.toggleSparkWishlist(itemID: itemID)
                    } label: {
                        Image(systemName: model.isWishlisted(itemID) ? "heart.fill" : "heart")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(model.isWishlisted(itemID) ? Color(hex: "F87171") : model.palette.secondary)
                            .padding(8)
                            .background(model.palette.elevated)
                            .clipShape(Circle())
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    Button {
                        buyClassicSpark()
                    } label: {
                        Text("\(price) Spark")
                            .lineLimit(1)
                    }
                    .disabled(busyID != nil || !canAfford)
                    .buttonStyle(KODESparkPillButtonStyle(active: canAfford))
                    .opacity(canAfford ? 1 : 0.65)
                }
            }
        }
        .padding(14)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(model.palette.hairline, lineWidth: 1))
    }

    // MARK: - Studio Tab (All Purchased Spark Avatar Settings Right Here!)

    private var studioContent: some View {
        let ch = studioCharacter
        let owned = model.ownsSparkCharacter(ch)
        let selectedFrame = model.profile.frameStyle(for: ch)
        let isUsingChar = owned && model.profile.avatarPreset.sparkCharacter == ch
        let borderCol = borderColor(for: ch)

        return VStack(alignment: .leading, spacing: 16) {
            // 1. Active Spark Avatar Selector (all owned Spark avatars)
            VStack(alignment: .leading, spacing: 10) {
                Text("AKTİF SPARK AVATARIN")
                    .font(KODEType.micro.weight(.bold))
                    .foregroundStyle(model.palette.secondary)
                    .tracking(0.8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(ownedFirst(SparkCharacterID.availableCases)) { item in
                            let itemOwned = model.ownsSparkCharacter(item)
                            let selected = studioCharacter == item
                            let activeProfile = itemOwned && model.profile.avatarPreset.sparkCharacter == item
                            Button {
                                studioCharacter = item
                                if itemOwned {
                                    model.equipSparkAvatar(itemID: item.storeItemID)
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    ZStack(alignment: .topTrailing) {
                                        SparkCharacterBadge(
                                            character: item,
                                            size: 56,
                                            animated: studioMotion,
                                            interactive: false,
                                            frameStyle: itemOwned ? model.profile.frameStyle(for: item) : item.defaultFrameStyle,
                                            ozelPose: model.profile.ozelPose(for: item),
                                            level: model.questState.level
                                        )
                                        if !itemOwned {
                                            Circle()
                                                .fill(Color.black.opacity(0.45))
                                                .frame(width: 56, height: 56)
                                                .overlay(Image(systemName: "lock.fill").foregroundStyle(Color(hex: "F5B544")))
                                        } else if activeProfile {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(model.palette.accent)
                                                .background(Circle().fill(model.palette.surface).frame(width: 14, height: 14))
                                        }
                                    }
                                    .allowsHitTesting(false)
                                    Text(item.displayName)
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                    Text(activeProfile ? "Aktif" : (itemOwned ? "Seç" : "Mağaza"))
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(activeProfile ? model.palette.accent : model.palette.secondary)
                                }
                                .frame(width: 96)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 6)
                                .background(selected ? borderColor(for: item).opacity(0.18) : model.palette.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(selected ? borderColor(for: item) : model.palette.hairline, lineWidth: selected ? 1.6 : 1)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                    }
                    .padding(.vertical, 2)
                }

                if !model.ownedProfileCoverStyles.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Profil Kapağı", isOn: Binding(
                            get: { model.profile.profileCoverEnabled },
                            set: { model.setProfileCoverEnabled($0) }
                        ))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(model.palette.text)
                        .tint(model.palette.accent)

                        if model.profile.profileCoverEnabled {
                            SparkProfileCoverPickerStrip { style in
                                model.setProfileCoverStyle(style)
                            }
                        }
                        Text("Her kapak, fotoğraf ve her karakter pozuyla birlikte kullanılabilir. Avatar karakteri kapaktan bağımsız kalır.")
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                    .padding(12)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }

            // 2. Selected Character Hero Card
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    VStack(spacing: 4) {
                        if ch.isRare {
                            RareHeroProfileScene(
                                character: ch,
                                frameStyle: selectedFrame,
                                size: 74,
                                animated: studioMotion,
                                interactive: true,
                                showcase: true,
                                level: model.questState.level
                            )
                            .id("studio-\(ch.rawValue)-\(model.profile.ozelPose(for: ch))-\(selectedFrame.rawValue)")
                        } else {
                            SparkCharacterBadge(
                                character: ch,
                                size: 68,
                                animated: studioMotion,
                                interactive: true,
                                frameStyle: selectedFrame,
                                ozelPose: model.profile.ozelPose(for: ch),
                                level: model.questState.level
                            )
                            .id("studio-\(ch.rawValue)-\(model.profile.ozelPose(for: ch))-\(selectedFrame.rawValue)")
                        }
                        Text("Profil Avatarı")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(model.palette.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(ch.displayName)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(model.palette.text)
                        Text(owned
                             ? "Çerçeve: \(selectedFrame.title)"
                             : "Bu karakterin çerçeve, kapak, poz ve çıkartmalarını açmak için Mağaza’dan satın al.")
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }

                // Quick actions: Equip / Lightning
                HStack(spacing: 8) {
                    if owned && !isUsingChar {
                        Button {
                            model.equipSparkAvatar(itemID: ch.storeItemID)
                        } label: {
                            Text("Avatar Olarak Seç")
                                .lineLimit(1)
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .primary))
                    } else if !owned {
                        Button {
                            withAnimation { activeTab = .store }
                        } label: {
                            Label("Mağazada Aç", systemImage: "sparkles")
                                .lineLimit(1)
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .primary))
                    }

                    Button {
                        model.haptics.nudgeBurst()
                        model.haptics.playNudgeSound()
                        model.haptics.playThunder(underlay: true)
                        model.haptics.thunderStrikes()
                        model.nudgeBurst = NudgeBurstState(
                            contactID: model.kodeID,
                            name: model.ownFeedAuthorName(),
                            trigger: (model.nudgeBurst?.trigger ?? 0) + 1,
                            spark: true,
                            mistik: ch == .mistik,
                            sparkCharacter: ch,
                            received: false
                        )
                        let trigger = model.nudgeBurst?.trigger
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.55) {
                            if model.nudgeBurst?.trigger == trigger { model.nudgeBurst = nil }
                        }
                    } label: {
                        Label("Lightning", systemImage: "bolt.fill")
                            .lineLimit(1)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .secondary))
                }
            }
            .padding(14)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(borderCol.opacity(0.38), lineWidth: 1))

            if !SparkProfilePose.all(for: ch).isEmpty {
                OzelPosePicker(character: ch)
            }

            // 3. Avatar Frame Picker (3 frames per character)
            VStack(alignment: .leading, spacing: 10) {
                Text("AVATAR ÇERÇEVESİ")
                    .font(KODEType.micro.weight(.bold))
                    .foregroundStyle(model.palette.secondary)
                    .tracking(0.8)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(SparkFrameStyle.styles(for: ch)) { frame in
                        let active = owned && selectedFrame == frame
                        Button {
                            model.setSparkFrameStyle(frame, for: ch)
                        } label: {
                            HStack(spacing: 10) {
                                storeFramePreview(character: ch, frame: frame, side: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(frame.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                    Text(owned ? (active ? "Seçili" : "Kullan") : "Kilitli")
                                        .font(.caption2)
                                        .foregroundStyle(active ? model.palette.accent : model.palette.secondary)
                                }
                                Spacer(minLength: 0)
                                if !owned {
                                    Image(systemName: "lock.fill")
                                        .font(.caption2)
                                        .foregroundStyle(Color(hex: "F5B544"))
                                } else if active {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.subheadline)
                                        .foregroundStyle(model.palette.accent)
                                }
                            }
                            .padding(10)
                            .background(model.palette.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(active ? model.palette.accent : model.palette.hairline, lineWidth: active ? 1.6 : 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                }
            }

            // 5. 10-Sticker Gallery Preview
            VStack(alignment: .leading, spacing: 10) {
                Text("10 ÖZGÜN ÇIKARTMA")
                    .font(KODEType.micro.weight(.bold))
                    .foregroundStyle(model.palette.secondary)
                    .tracking(0.8)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(SparkSticker.all(for: ch)) { sticker in
                        VStack(spacing: 4) {
                            Image(sticker.assetName)
                                .resizable()
                                .scaledToFit()
                                .sakalLife(sticker.assetName)
                                .frame(width: 50, height: 50)
                            Text(sticker.caption)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(model.palette.secondary)
                                .lineLimit(1)
                        }
                        .padding(6)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func storeFramePreview(character: SparkCharacterID, frame: SparkFrameStyle, side: CGFloat) -> some View {
        let face = model.profileFace(personID: model.kodeID, name: model.ownFeedAuthorName())
        if face == .photo {
            let canvas = SparkFrameMetrics.canvasSide(avatar: side)
            ZStack {
                ProfilePhotoFace(personID: model.kodeID, name: model.ownFeedAuthorName(), size: side)
                    .frame(width: side, height: side)
                    .clipShape(Circle())
                SparkFrameArt(style: frame, canvas: canvas, level: model.questState.level)
            }
            .frame(width: canvas, height: canvas)
        } else {
            SparkCharacterBadge(
                character: character,
                size: side,
                animated: false,
                interactive: false,
                frameStyle: frame,
                ozelPose: model.profile.ozelPose(for: character),
                level: model.questState.level
            )
        }
    }

    private func featurePill(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(model.palette.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(model.palette.elevated)
            .clipShape(Capsule())
    }

    private func borderColor(for character: SparkCharacterID) -> Color {
        switch character {
        case .mistik: return MistikPalette.turquoise
        case .duman: return DumanPalette.flame
        case .pera: return PeraPalette.pink
        case .kaptan: return KaptanPalette.paperGold
        case .lop, .minder, .sakal: return OzelPalette.of(character).primary
        }
    }

    private func buyCharacter(_ character: SparkCharacterID) {
        let itemID = character.storeItemID
        guard busyID == nil else { return }
        busyID = itemID
        Task {
            let ok = await model.purchaseSparkItem(itemID)
            busyID = nil
            if ok {
                studioCharacter = character
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    celebratingCharacter = character
                }
            }
        }
    }

    private func ownedFirst(_ items: [SparkCharacterID]) -> [SparkCharacterID] {
        items.sorted { model.ownsSparkCharacter($0) && !model.ownsSparkCharacter($1) }
    }

    private func buyClassicSpark() {
        let itemID = SparkStoreCatalog.sparkAvatarItemID
        guard busyID == nil else { return }
        busyID = itemID
        Task {
            _ = await model.purchaseSparkItem(itemID)
            busyID = nil
        }
    }
}

struct SparkStoreItem: Identifiable, Equatable {
    var id: String
    var title: String
    var detail: String
    var price: Int
}
