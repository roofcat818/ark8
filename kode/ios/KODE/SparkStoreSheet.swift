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
        case classic = "Klasik"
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
    @State private var expandedBundle: SparkCharacterID?
    @State private var previewingRingtone: SparkCharacterID?
    @State private var showSparkHistory = false

    private var ownedCharacterCount: Int {
        SparkCharacterID.allCases.filter { model.ownsSparkCharacter($0) }.count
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

                        if activeTab == .store {
                            storeContent
                        } else {
                            studioContent
                        }
                        if inHub {
                            balanceHeader
                        }
                    }
                        .frame(width: max(0, proxy.size.width - 32), alignment: .leading)
                        .padding(16)
                        .padding(.bottom, 16)
                    }
                }
                .background(model.palette.background.ignoresSafeArea())

                if let ch = celebratingCharacter {
                    SparkUnlockCelebrationOverlay(
                        character: ch,
                        reduceMotionSetting: model.settings.reduceMotion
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
                        stopRingtonePreview()
                        dismiss()
                    }
                }
            }
            .task {
                if let active = model.activeSparkCharacter {
                    studioCharacter = active
                } else if let firstOwned = SparkCharacterID.allCases.first(where: { model.ownsSparkCharacter($0) }) {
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
            .onDisappear {
                stopRingtonePreview()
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
                    SparkEmblemView(size: 46, animated: !model.settings.reduceMotion, showHalo: true)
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
            Text("Paylaşımlarına gelen her beğeni 1 Spark, KODE Dünya’daki her Spark +0,2 Spark kazandırır. Satın aldığın tüm Spark karakterlerini, profil kapaklarını, çerçevelerini ve Alan davet kartlarını Stüdyom sekmesinden anında yönetebilirsin.")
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

                RareSparkIntroBanner(reduceMotion: model.settings.reduceMotion)

                ForEach(SparkCharacterID.rareCases) { character in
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

                ForEach(SparkCharacterID.ozelCases) { character in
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

                ForEach(SparkCharacterID.standardCases) { character in
                    characterStoreCard(character)
                }
            }

            if storeFilter == .all || storeFilter == .classic {
                storeSectionHeader(
                    title: "KLASİK SPARK",
                    badge: "Başlangıç",
                    titleColor: model.palette.secondary,
                    badgeColor: model.palette.secondary
                )
                .padding(.top, storeFilter == .all ? 4 : 0)

                classicSparkCard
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
        let isExpanded = expandedBundle == character
        let isPlaying = previewingRingtone == character
        let borderCol = borderColor(for: character)
        let frames = SparkFrameStyle.styles(for: character)
        let cards = SparkInviteCardStyle.styles(for: character)
        let stickers = SparkSticker.all(for: character)

        return VStack(alignment: .leading, spacing: 12) {
            // Header: avatar + title/badges/price + tagline
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 5) {
                    if character == .yanki {
                        RareHeroProfileScene(
                            character: character,
                            frameStyle: owned ? model.profile.frameStyle(for: character) : character.defaultFrameStyle,
                            size: 68,
                            animated: !model.settings.reduceMotion,
                            interactive: true,
                            showcase: true
                        )
                        .padding(.bottom, 6)
                    } else {
                        SparkCharacterBadge(
                            character: character,
                            size: 68,
                            animated: !model.settings.reduceMotion,
                            interactive: true,
                            frameStyle: owned ? model.profile.frameStyle(for: character) : character.defaultFrameStyle
                        )
                    }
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
                                .foregroundStyle(Color(hex: "0C0F1B"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(character.isOzel ? Color(hex: "2DD4BF") : Color(hex: "F5B544")))
                        }
                        if owned {
                            Text(using ? "Aktif" : "Sahipsin")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color(hex: "1E1420"))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(using ? model.palette.accent : borderCol)
                                .clipShape(Capsule())
                        }
                        Spacer(minLength: 4)
                        if !owned {
                            HStack(spacing: 3) {
                                Image(systemName: "sparkles")
                                    .font(.caption2.weight(.bold))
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

                    Text(character.bundleDetail)
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .lineLimit(isExpanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Compact summary + preview utility row
            HStack(spacing: 8) {
                Button {
                    toggleRingtonePreview(character)
                } label: {
                    Label(isPlaying ? "Durdur" : "Zil Sesi", systemImage: isPlaying ? "stop.fill" : "speaker.wave.2.fill")
                        .lineLimit(1)
                }
                .buttonStyle(KODEPillButtonStyle(role: isPlaying ? .accentTint : .secondary))

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        expandedBundle = isExpanded ? nil : character
                    }
                } label: {
                    Label(isExpanded ? "Gizle" : "Paketi İncele", systemImage: isExpanded ? "chevron.up" : "eye.fill")
                        .lineLimit(1)
                }
                .buttonStyle(KODEPillButtonStyle(role: .secondary))

                Spacer(minLength: 0)

                Text("\(frames.count) çerçeve · \(stickers.count) çıkartma")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(model.palette.secondary)
                    .lineLimit(1)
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

            if isExpanded {
                let coverStyle = character.defaultProfileCoverStyle
                VStack(alignment: .leading, spacing: 12) {
                    KODEHairline()

                    // Feature pills (derived counts)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            featurePill("Büyük Profil Avatarı", icon: "sparkles")
                            featurePill("Özel Profil Kapağı", icon: "photo.fill")
                            featurePill("Ek Alan Arması", icon: "shield.lefthalf.filled")
                            featurePill("\(frames.count) Çerçeve", icon: "circle.dashed")
                            featurePill("\(cards.count) Davet Kartı", icon: "rectangle.stack.fill")
                            featurePill("\(stickers.count) Çıkartma", icon: "face.smiling.inverse")
                            featurePill("Özel Zil Sesi", icon: "music.note")
                            featurePill("Arama Sahnesi", icon: "phone.fill")
                        }
                    }

                    // Ek Özel Alan Avatarı highlight
                    HStack(spacing: 10) {
                        SparkAlanEmblemBadge(character: character, size: 38, animated: !model.settings.reduceMotion)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ek Özel Alan Avatarı: \(character.alanEmblemTitle)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(model.palette.text)
                            Text("Profil avatarından bağımsız, Alanlara özel hareketli arma pakete dahil.")
                                .font(.caption2)
                                .foregroundStyle(model.palette.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(model.palette.elevated.opacity(0.75))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Text("Özel Profil Kapağı ve Büyük Profil Avatarı")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(model.palette.secondary)
                    ZStack(alignment: .bottomLeading) {
                        SparkProfileCoverView(
                            style: coverStyle,
                            height: 112,
                            animated: !model.settings.reduceMotion,
                            fadeToColor: model.palette.elevated
                        )
                        HStack(spacing: 12) {
                            SparkCharacterBadge(
                                character: character,
                                size: 58,
                                animated: !model.settings.reduceMotion,
                                interactive: false,
                                frameStyle: character.defaultFrameStyle
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(coverStyle.title)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color(hex: "F5EDE1"))
                                Text(coverStyle.subtitle)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Color(hex: "F5EDE1").opacity(0.85))
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(borderCol.opacity(0.45), lineWidth: 1)
                    )

                    if character.isOzel {
                        OzelPosePicker(character: character)
                    }

                    Text("\(frames.count) Özel Profil Çerçevesi")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(model.palette.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(frames) { frame in
                                VStack(spacing: 4) {
                                    SparkCharacterBadge(
                                        character: character,
                                        size: 48,
                                        animated: false,
                                        interactive: false,
                                        frameStyle: frame
                                    )
                                    Text(frame.title)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                }
                                .frame(width: 74)
                            }
                        }
                    }

                    Text("\(stickers.count) Özgün Çıkartma")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(model.palette.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                        ForEach(stickers) { sticker in
                            VStack(spacing: 3) {
                                Image(sticker.assetName)
                                    .resizable()
                                    .scaledToFit()
                                    .sakalLife(sticker.assetName)
                                    .frame(width: 44, height: 44)
                                Text(sticker.caption)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(model.palette.secondary)
                                    .lineLimit(1)
                            }
                            .padding(4)
                            .background(model.palette.elevated.opacity(0.6))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(16)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(using ? borderCol : borderCol.opacity(0.32), lineWidth: using ? 1.8 : 1)
        )
    }

    private var classicSparkCard: some View {
        let itemID = SparkStoreCatalog.sparkAvatarItemID
        let owned = model.ownedSparkItems.contains(itemID)
        let using = owned && model.profile.avatarPreset == .spark
        let price = model.sparkCatalog.first(where: { $0.id == itemID })?.price ?? SparkStoreCatalog.sparkAvatarPrice
        let canAfford = model.sparkCount >= price

        return HStack(spacing: 14) {
            ZStack {
                KODEMascotAvatar(style: .spark, size: 54, accent: model.palette.accent, animated: !model.settings.reduceMotion)
                AvatarFrameRing(frameID: "spark", size: 54, animated: !model.settings.reduceMotion)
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
                        .foregroundStyle(using ? model.palette.accent : Color(hex: "1E1420"))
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
        let selectedCard = owned ? model.profile.inviteCardStyle(for: ch) : .classic
        let isUsingChar = owned && model.profile.avatarPreset.sparkCharacter == ch
        let isPlaying = previewingRingtone == ch
        let accent = accentGradient(for: ch)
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
                        ForEach(SparkCharacterID.allCases) { item in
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
                                            animated: !model.settings.reduceMotion && model.profile.avatarAnimated,
                                            interactive: false,
                                            frameStyle: itemOwned ? model.profile.frameStyle(for: item) : item.defaultFrameStyle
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

                // Animation & Profile Cover controls for active Spark profile avatar
                if model.ownsAnySparkCharacter {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Profil avatarı", selection: Binding(
                            get: { model.profile.avatarAnimated },
                            set: { model.setAvatarAnimated($0) }
                        )) {
                            Text("Animasyonlu").tag(true)
                            Text("Hareketsiz").tag(false)
                        }
                        .pickerStyle(.segmented)
                        Text("Yalnızca profil avatarı ve kapağının hareketini açar veya kapatır; özel Alan avatarı, arama sahnesi, Lightning ve çıkartmalar her zaman çalışır.")
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)

                        if model.activeSparkCharacter != nil {
                            KODEHairline()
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
                            Text("Karaktere özel profil kapağı yalnızca Spark avatarı kullanırken profil kartında görünür.")
                                .font(.caption2)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                    .padding(12)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }

            // 2. Selected Character Hero Card (Profile + Exclusive Alan Emblem + Sound/Haptic Test)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    VStack(spacing: 4) {
                        if ch.isRare {
                            RareHeroProfileScene(
                                character: ch,
                                frameStyle: selectedFrame,
                                size: 74,
                                animated: !model.settings.reduceMotion && model.profile.avatarAnimated,
                                interactive: true,
                                showcase: true
                            )
                        } else {
                            SparkCharacterBadge(
                                character: ch,
                                size: 68,
                                animated: !model.settings.reduceMotion && model.profile.avatarAnimated,
                                interactive: true,
                                frameStyle: selectedFrame
                            )
                        }
                        Text("Profil Avatarı")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(model.palette.secondary)
                    }

                    VStack(spacing: 4) {
                        SparkAlanEmblemBadge(
                            character: ch,
                            size: 68,
                            animated: !model.settings.reduceMotion
                        )
                        Text("Alan Arması")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color(hex: "F5B544"))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(ch.displayName)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(model.palette.text)
                        Text(owned
                             ? """
Çerçeve: \(selectedFrame.title)
Davet Kartı: \(selectedCard.title)
Alan Arması: \(ch.alanEmblemTitle)
"""
                             : "Bu karakterin çerçeve, kart, özel Alan arması ve çıkartmalarını açmak için Mağaza’dan satın al.")
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }

                // Quick actions: Equip / Test Ringtone / Test Vibration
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
                        toggleRingtonePreview(ch)
                    } label: {
                        Label(isPlaying ? "Durdur" : "Zil Sesi", systemImage: isPlaying ? "stop.fill" : "music.note")
                            .lineLimit(1)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: isPlaying ? .accentTint : .secondary))

                    Button {
                        if ch == .mistik {
                            model.haptics.playMistikNudgeBurst()
                        } else {
                            model.haptics.sparkCharacterNudgeBurst(ch)
                            model.haptics.playSparkCharacterNudgeSound(ch)
                        }
                    } label: {
                        Label("Lightning", systemImage: "iphone.radiowaves.left.and.right")
                            .lineLimit(1)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .secondary))
                }
            }
            .padding(14)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(borderCol.opacity(0.38), lineWidth: 1))

            if ch.isOzel {
                OzelPosePicker(character: ch)
            }

            // 2b. Call Screen Animation + Fixed Answered Wallpaper Picker (selectable across owned characters!)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("ARAMA EKRANI VE DUVAR KÂĞIDI")
                        .font(KODEType.micro.weight(.bold))
                        .foregroundStyle(model.palette.secondary)
                        .tracking(0.8)
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { model.profile.callWallpaperEnabled },
                            set: { model.setCallWallpaperEnabled($0) }
                        )
                    )
                    .labelsHidden()
                    .tint(model.palette.accent)
                }

                if model.profile.callWallpaperEnabled {
                    let activeCallTheme = model.activeCallWallpaper ?? ch.defaultCallWallpaperStyle
                    HStack(spacing: 10) {
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: 118)
                            .overlay {
                                ZStack {
                                    SparkCallBackdrop(character: activeCallTheme.character, wallpaperStyle: activeCallTheme, quiet: model.settings.reduceMotion, settled: false)
                                    SparkCallStageView(character: activeCallTheme.character, size: 68, quiet: model.settings.reduceMotion, ringing: true, settled: false, ozelPose: model.profile.ozelPose(for: activeCallTheme.character), ozelFrame: model.profile.frameStyle(for: activeCallTheme.character))
                                    VStack {
                                        Spacer()
                                        Text("Çalarken")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.black.opacity(0.55))
                                            .clipShape(Capsule())
                                            .padding(.bottom, 6)
                                    }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(model.palette.hairline, lineWidth: 1))

                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: 118)
                            .overlay {
                                ZStack {
                                    Image(activeCallTheme.assetName)
                                        .resizable()
                                        .scaledToFill()
                                        .sakalLife(activeCallTheme.assetName)
                                    Color(hex: "0C0F1B").opacity(0.28)
                                    VStack(spacing: 4) {
                                        SparkCharacterBadge(character: activeCallTheme.character, size: 42, animated: false, interactive: false)
                                        Text("00:42")
                                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(.white.opacity(0.9))
                                    }
                                    VStack {
                                        Spacer()
                                        Text("Açılınca (Duvar Kâğıdı)")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.black.opacity(0.55))
                                            .clipShape(Capsule())
                                            .padding(.bottom, 6)
                                    }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(model.palette.hairline, lineWidth: 1))
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(SparkCallWallpaperStyle.allCases) { style in
                                let styleOwned = model.ownsSparkCharacter(style.character)
                                let selected = model.activeCallWallpaper == style
                                Button {
                                    model.setCallWallpaperStyle(style)
                                } label: {
                                    VStack(spacing: 6) {
                                        Color.clear
                                            .frame(width: 92, height: 54)
                                            .overlay {
                                                Image(style.assetName)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .sakalLife(style.assetName)
                                            }
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            .overlay(alignment: .topTrailing) {
                                                if !styleOwned {
                                                    Image(systemName: "lock.fill")
                                                        .font(.system(size: 10, weight: .bold))
                                                        .foregroundStyle(Color(hex: "F5B544"))
                                                        .padding(4)
                                                        .background(Color.black.opacity(0.65))
                                                        .clipShape(Circle())
                                                        .padding(4)
                                                } else if selected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .font(.system(size: 13, weight: .bold))
                                                        .foregroundStyle(model.palette.accent)
                                                        .background(Circle().fill(Color(hex: "0C0F1B")))
                                                        .padding(4)
                                                }
                                            }
                                        Text(style.title)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(model.palette.text)
                                            .lineLimit(1)
                                        Text(style.character.displayName)
                                            .font(.system(size: 9))
                                            .foregroundStyle(selected ? model.palette.accent : model.palette.secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 92)
                                    .padding(7)
                                    .background(model.palette.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(selected ? model.palette.accent : model.palette.hairline, lineWidth: selected ? 1.6 : 1)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .buttonStyle(KODEPressButtonStyle())
                            }
                        }
                    }

                    Text("Aramalarda karşı tarafın gördüğü hareketli arama sahnesi ve arama açılınca sabitlenen duvar kâğıdı.")
                        .font(.caption2)
                        .foregroundStyle(model.palette.secondary)
                }
            }

            // 3. Avatar Frame Picker (6 custom frames per character — 100% reliably tappable!)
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
                                SparkCharacterBadge(
                                    character: ch,
                                    size: 36,
                                    animated: false,
                                    interactive: false,
                                    frameStyle: frame
                                )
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

            // 4. Live Alan Invite Card Preview + Style Picker
            VStack(alignment: .leading, spacing: 10) {
                Text("ALAN DAVET KARTI TASARIMI")
                    .font(KODEType.micro.weight(.bold))
                    .foregroundStyle(model.palette.secondary)
                    .tracking(0.8)

                InviteCard(
                    title: "KODE Alanı",
                    detail: "12/\(KodeLimits.alanMembersMax) üye",
                    initial: "K",
                    mistikAvatar: ch == .mistik,
                    mistikFrameStyle: MistikFrameStyle.resolved(selectedFrame.rawValue),
                    cardStyle: MistikInviteCardStyle.resolved(selectedCard.rawValue),
                    sparkAvatarCharacter: ch,
                    sparkFrameStyle: selectedFrame,
                    sparkCardStyle: selectedCard,
                    statusText: "Yanıt bekleniyor",
                    showsActions: false
                )

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(SparkInviteCardStyle.styles(for: ch)) { style in
                        let locked = style.isPremium && !owned
                        let active = selectedCard == style
                        Button {
                            model.setSparkInviteCardStyle(style, for: ch)
                        } label: {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(swatch(for: style))
                                    .frame(width: 18, height: 18)
                                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(style.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                    Text(locked ? "Kilitli" : (active ? "Seçili" : "Kullan"))
                                        .font(.caption2)
                                        .foregroundStyle(active ? model.palette.accent : model.palette.secondary)
                                }
                                Spacer(minLength: 0)
                                if locked {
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

    private func featurePill(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(model.palette.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(model.palette.elevated)
            .clipShape(Capsule())
    }

    private func accentGradient(for character: SparkCharacterID) -> LinearGradient {
        switch character {
        case .mistik:
            return LinearGradient(colors: [MistikPalette.turquoise, MistikPalette.gold], startPoint: .leading, endPoint: .trailing)
        case .duman:
            return LinearGradient(colors: [DumanPalette.flame, DumanPalette.lime], startPoint: .leading, endPoint: .trailing)
        case .pera:
            return LinearGradient(colors: [PeraPalette.pink, PeraPalette.roseGold], startPoint: .leading, endPoint: .trailing)
        case .kaptan:
            return LinearGradient(colors: [KaptanPalette.paperGold, KaptanPalette.turquoise], startPoint: .leading, endPoint: .trailing)
        case .yanki:
            return LinearGradient(colors: [YankiPalette.cobalt, YankiPalette.roseHair], startPoint: .leading, endPoint: .trailing)
        case .lop, .minder, .sakal:
            return LinearGradient(colors: [OzelPalette.of(character).primary, OzelPalette.of(character).secondary], startPoint: .leading, endPoint: .trailing)
        }
    }

    private func borderColor(for character: SparkCharacterID) -> Color {
        switch character {
        case .mistik: return MistikPalette.turquoise
        case .duman: return DumanPalette.flame
        case .pera: return PeraPalette.pink
        case .kaptan: return KaptanPalette.paperGold
        case .yanki: return YankiPalette.cobalt
        case .lop, .minder, .sakal: return OzelPalette.of(character).primary
        }
    }

    private func swatch(for style: SparkInviteCardStyle) -> LinearGradient {
        switch style {
        case .classic: return LinearGradient(colors: [Color(hex: "334155"), Color(hex: "1E293B")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .mistikPrism: return LinearGradient(colors: [MistikPalette.turquoise, MistikPalette.hotPink], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .mistikAurora: return LinearGradient(colors: [Color(hex: "2DD4BF"), Color(hex: "38BDF8")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .mistikStardust: return LinearGradient(colors: [MistikPalette.gold, MistikPalette.orange], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dumanEmber: return LinearGradient(colors: [DumanPalette.flame, DumanPalette.burgundy], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dumanVelvet: return LinearGradient(colors: [DumanPalette.lime, DumanPalette.violet], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dumanCabaret: return LinearGradient(colors: [DumanPalette.burgundy, Color(hex: "F59E0B")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .peraRibbon: return LinearGradient(colors: [PeraPalette.crimson, PeraPalette.pink], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .peraMirror: return LinearGradient(colors: [PeraPalette.sky, PeraPalette.pink], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .peraPorcelain: return LinearGradient(colors: [PeraPalette.roseGold, Color(hex: "A855F7")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .kaptanOrigami: return LinearGradient(colors: [KaptanPalette.paperGold, KaptanPalette.turquoise], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .kaptanPiano: return LinearGradient(colors: [KaptanPalette.sunYellow, KaptanPalette.crimsonTie], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .kaptanTide: return LinearGradient(colors: [KaptanPalette.turquoise, KaptanPalette.emeraldBrow], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .yankiMirror: return LinearGradient(colors: [YankiPalette.cobalt, YankiPalette.waterGlow], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .yankiCat: return LinearGradient(colors: [Color(hex: "1E293B"), YankiPalette.catGold], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .yankiPetals: return LinearGradient(colors: [YankiPalette.crimsonPetal, YankiPalette.roseHair], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .lopLagoon, .lopTongue, .lopZigzag, .minderCushion, .minderLips, .minderDusk, .sakalGrove, .sakalCoffee, .sakalPurple:
            return LinearGradient(colors: OzelPalette.cardColors(style), startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private func toggleRingtonePreview(_ character: SparkCharacterID) {
        if previewingRingtone == character {
            stopRingtonePreview()
            return
        }
        stopRingtonePreview()
        previewingRingtone = character
        model.haptics.playSparkCharacterRingtonePreview(character)
    }

    private func stopRingtonePreview() {
        guard previewingRingtone != nil else { return }
        previewingRingtone = nil
        model.haptics.stopPlayback()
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
