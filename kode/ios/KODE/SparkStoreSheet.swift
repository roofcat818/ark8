import SwiftUI
import KODECore

struct SparkStoreSheet: View {
    @EnvironmentObject var model: AppModel
    @State private var buyingItemID: String? = nil
    @State private var unlockedCharacter: SparkCharacterID? = nil
    @State private var expandedCharacter: SparkCharacterID? = nil
    @State private var playingAudioCharacter: SparkCharacterID? = nil

    private var ownedCharacterCount: Int {
        SparkCharacterID.allCases.filter { model.ownsSparkCharacter($0) }.count
    }

    var body: some View {
        ZStack {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 20) {
                        balanceHero
                        Text("Gönderi ve hikâye Spark’ları bu bakiyede birikir. KODE World hikâyelerine gelen her 5 Spark 1 puan olarak eklenir; kalanlar bir sonraki puan için birikir. Her karakter paketi bağımsızdır ve aldığın ürünler sende kalır.")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 6)
                        charactersSection
                        classicSection
                    }
                    .padding(18)
                }
                .background(model.palette.background.ignoresSafeArea())
                .navigationTitle("Spark Mağazası")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { model.showSpark = false } } }
                .task { await model.refreshSparkStore() }
            }

            if let ch = unlockedCharacter {
                SparkUnlockCelebrationOverlay(
                    character: ch,
                    reduceMotionSetting: model.settings.reduceMotion
                ) {
                    withAnimation(.easeOut(duration: 0.25)) {
                        unlockedCharacter = nil
                    }
                }
                .transition(.opacity)
                .zIndex(20)
            }
        }
    }

    private var balanceHero: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                SparkGlowMark(size: 68)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Spark bakiyen")
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                    Text(SparkPoints.displayText(fifths: model.sparkBalanceFifths))
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundStyle(model.palette.text)
                        .monospacedDigit()
                        .shadow(color: Color(hex: "F5B544").opacity(0.6), radius: 12)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Koleksiyon")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                    Text("\(ownedCharacterCount)/\(SparkCharacterID.allCases.count) Karakter")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "F5B544"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(hex: "F5B544").opacity(0.14))
                        .clipShape(Capsule())
                }
            }

            if SparkPoints.remainderFifths(fifths: model.sparkBalanceFifths) > 0 {
                VStack(spacing: 6) {
                    SparkPointProgressBar(fifths: model.sparkBalanceFifths, width: 220, height: 7)
                    Text("Sonraki puana \(SparkPoints.remainderFifths(fifths: model.sparkBalanceFifths))/5 · KODE World’den gelen her 5 Spark 1 puan")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(model.palette.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [model.palette.elevated, Color(hex: "171E30")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(Color(hex: "F5B544").opacity(0.42), lineWidth: 1)
                )
        )
        .shadow(color: Color(hex: "F5B544").opacity(0.20), radius: 16)
    }

    private var charactersSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Spark Karakterleri")
                    .font(KODEType.headline)
                    .foregroundStyle(model.palette.text)
                Spacer()
                Text("Dokun ve önizle")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(model.palette.secondary)
            }

            ForEach(SparkCharacterID.allCases) { ch in
                let catalogEntry = model.sparkCatalog.first(where: { $0.id == ch.storeItemID })
                    ?? SparkStoreItem(id: ch.storeItemID, title: ch.displayName, detail: ch.bundleDetail, price: ch.price)
                characterShowcaseCard(character: ch, item: catalogEntry)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var classicSection: some View {
        let classic = model.sparkCatalog.first(where: { $0.id == SparkStoreCatalog.sparkAvatarItemID })
            ?? SparkStoreItem(
                id: SparkStoreCatalog.sparkAvatarItemID,
                title: "Spark avatar",
                detail: "Animasyonlu profil ve kendi çerçevesi",
                price: SparkStoreCatalog.sparkAvatarPrice
            )
        return VStack(alignment: .leading, spacing: 10) {
            Text("Klasik")
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
            storeRow(classic)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func characterShowcaseCard(character: SparkCharacterID, item: SparkStoreItem) -> some View {
        let owned = model.ownsSparkCharacter(character)
        let using = owned && model.profile.avatarPreset.sparkCharacter == character && model.profile.photoFile == nil
        let expanded = expandedCharacter == character
        let primary = character.primaryColor
        let secondary = character.secondaryColor
        let isNew = character == .duman || character == .pera

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                SparkCharacterBadge(
                    character: character,
                    size: 90,
                    animated: !model.settings.reduceMotion,
                    interactive: true,
                    frameStyle: model.profile.frameStyle(for: character)
                )
                .frame(width: 94, height: 94)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(character.displayName)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(model.palette.text)
                        if isNew {
                            Text("YENİ")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(Color(hex: "0B111C"))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(
                                    LinearGradient(colors: [primary, secondary], startPoint: .leading, endPoint: .trailing)
                                )
                                .clipShape(Capsule())
                        }
                        if using {
                            Text("AKTİF")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(Color(hex: "0B111C"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(hex: "22C55E"))
                                .clipShape(Capsule())
                        }
                    }

                    Text(character.tagline)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(model.palette.text.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Label("\(item.price) Spark", systemImage: "sparkle")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(primary)
                        if owned && !using {
                            Text("· Sahipsin")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color(hex: "6EE7A8"))
                        }
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 2)
            }

            // Feature pills
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    perkPill("10 Çıkartma", color: primary)
                    perkPill("4 Özel Çerçeve", color: secondary)
                    perkPill("Alan Avatarı", color: Color(hex: "6EE7A8"))
                }
                HStack(spacing: 6) {
                    perkPill("3 Davet Kartı", color: Color(hex: "F5B544"))
                    perkPill("Özel Titreşim", color: Color(hex: "FF6B9D"))
                    perkPill("Arama & Zil", color: Color(hex: "38BDF8"))
                }
            }

            // Interactive preview controls + Buy/Use CTA
            HStack(spacing: 8) {
                Button {
                    playingAudioCharacter = character
                    model.haptics.playSparkCharacterRingtonePreview(character)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) {
                        if playingAudioCharacter == character {
                            playingAudioCharacter = nil
                        }
                    }
                } label: {
                    Label(playingAudioCharacter == character ? "Çalıyor…" : "Zili Dinle", systemImage: playingAudioCharacter == character ? "waveform" : "speaker.wave.2.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(model.palette.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(model.palette.elevated)
                        .clipShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        expandedCharacter = expanded ? nil : character
                    }
                } label: {
                    Label(expanded ? "Gizle" : "İçerik", systemImage: expanded ? "chevron.up" : "sparkles.rectangle.stack")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(primary.opacity(0.14))
                        .clipShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())

                Spacer()

                Button {
                    Task { await act(on: item, owned: owned, using: using) }
                } label: {
                    Text(buttonTitle(owned: owned, using: using))
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(
                            using
                            ? AnyShapeStyle(model.palette.elevated)
                            : AnyShapeStyle(LinearGradient(colors: [primary, secondary], startPoint: .leading, endPoint: .trailing))
                        )
                        .foregroundStyle(using ? model.palette.text : Color(hex: "0B111C"))
                        .clipShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())
                .disabled(buyingItemID != nil || using)
            }

            if expanded {
                VStack(alignment: .leading, spacing: 10) {
                    KODEHairline()
                    Text("Paket İçeriği Önizlemesi")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(model.palette.secondary)

                    // 4 Circular frames preview
                    HStack(spacing: 10) {
                        ForEach(SparkFrameStyle.styles(for: character)) { frame in
                            VStack(spacing: 4) {
                                SparkCharacterBadge(character: character, size: 48, animated: !model.settings.reduceMotion, frameStyle: frame)
                                Text(frame.title)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(model.palette.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    // 10 Stickers strip
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(SparkSticker.all(for: character)) { st in
                                VStack(spacing: 3) {
                                    Image(st.assetName)
                                        .resizable()
                                        .interpolation(.high)
                                        .scaledToFit()
                                        .frame(width: 52, height: 52)
                                    Text(st.caption)
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(model.palette.text)
                                        .lineLimit(1)
                                }
                                .frame(width: 68)
                                .padding(.vertical, 6)
                                .background(model.palette.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }

                    Text("Profil > Spark Stüdyosu’ndan çerçeve, davet kartı ve animasyonunu istediğin zaman özelleştirebilirsin.")
                        .font(.caption2)
                        .foregroundStyle(model.palette.secondary)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: character.accentColors.map { $0.opacity(using ? 0.85 : 0.50) },
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: using ? 1.6 : 1.1
                )
        )
    }

    private func perkPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }

    private func storeRow(_ item: SparkStoreItem) -> some View {
        let owned = model.ownedSparkItems.contains(item.id)
        let using = owned && model.profile.avatarPreset == .spark && model.profile.photoFile == nil
        return HStack(spacing: 14) {
            ZStack {
                KODEMascotAvatar(style: .spark, size: 70, accent: model.palette.accent, animated: !model.settings.reduceMotion)
                AvatarFrameRing(frameID: "spark", size: 70, animated: !model.settings.reduceMotion)
            }
            .frame(width: 82, height: 82)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(model.palette.text)
                Text(item.detail)
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                Text("\(item.price) Spark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "F5B544"))
            }
            Spacer()
            Button {
                Task { await act(on: item, owned: owned, using: using) }
            } label: {
                Text(buttonTitle(owned: owned, using: using))
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(using ? model.palette.elevated : model.palette.accent)
                    .foregroundStyle(using ? model.palette.text : model.palette.onAccent)
                    .clipShape(Capsule())
            }
            .buttonStyle(KODEPressButtonStyle())
            .disabled(buyingItemID != nil || using)
        }
        .padding(14)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func buttonTitle(owned: Bool, using: Bool) -> String {
        if using { return "Aktif" }
        if owned { return "Kullan" }
        return "Satın al"
    }

    private func act(on item: SparkStoreItem, owned: Bool, using: Bool) async {
        guard !using else { return }
        buyingItemID = item.id
        defer { buyingItemID = nil }
        if owned {
            model.equipSparkAvatar(itemID: item.id)
        } else {
            let unlocked = await model.purchaseSparkItem(item.id)
            if unlocked, let ch = SparkStoreCatalog.character(forItemID: item.id) {
                withAnimation(.easeOut(duration: 0.25)) {
                    unlockedCharacter = ch
                }
            }
        }
    }
}

struct SparkStoreItem: Identifiable, Equatable {
    var id: String
    var title: String
    var detail: String
    var price: Int
}
