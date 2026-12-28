import SwiftUI
import KODECore

struct SparkStoreSheet: View {
    @EnvironmentObject var model: AppModel
    @State private var buyingItemID: String? = nil
    @State private var showMistikUnlock = false

    var body: some View {
        ZStack {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 22) {
                        balanceHero
                        Text("Gönderi ve hikâye Spark’ları bu bakiyede birikir. Mağazadan aldığın ürünler Spark harcar ve sende kalır.")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 8)
                        storeSection
                    }
                    .padding(20)
                }
                .background(model.palette.background.ignoresSafeArea())
                .navigationTitle("Spark")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { model.showSpark = false } } }
                .task { await model.refreshSparkStore() }
            }

            if showMistikUnlock {
                MistikUnlockCelebrationOverlay(reduceMotionSetting: model.settings.reduceMotion) {
                    withAnimation(.easeOut(duration: 0.25)) {
                        showMistikUnlock = false
                    }
                }
                .transition(.opacity)
                .zIndex(20)
            }
        }
    }

    private var balanceHero: some View {
        VStack(spacing: 10) {
            SparkGlowMark(size: 84)
            Text("\(model.sparkCount)")
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(model.palette.text)
                .shadow(color: Color(hex: "F5B544").opacity(0.7), radius: 16)
            Text("Spark bakiyen")
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(model.palette.elevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color(hex: "F5B544").opacity(0.45), lineWidth: 1)
                )
        )
        .shadow(color: Color(hex: "F5B544").opacity(0.28), radius: 18)
    }

    private var storeSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Mağaza")
                .font(KODEType.headline)
                .foregroundStyle(model.palette.text)
            ForEach(model.sparkCatalog) { item in
                if item.id == SparkStoreCatalog.mistikAvatarItemID {
                    mistikStoreCard(item)
                } else {
                    storeRow(item)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func mistikStoreCard(_ item: SparkStoreItem) -> some View {
        let owned = model.ownedSparkItems.contains(item.id)
        let using = owned && model.profile.avatarPreset == .mistik && model.profile.photoFile == nil
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    MistikCharacterAvatar(size: 74, animated: !model.settings.reduceMotion, interactive: true)
                    MistikFrameRing(size: 74, animated: !model.settings.reduceMotion)
                }
                .frame(width: 92, height: 92)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(model.palette.text)
                        Text("YENİ")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(Color(hex: "0B111C"))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                LinearGradient(
                                    colors: [MistikPalette.turquoise, MistikPalette.orange],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .clipShape(Capsule())
                    }
                    Text(item.detail)
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(item.price) Spark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(MistikPalette.turquoise)
                }
                Spacer(minLength: 4)
            }

            HStack(spacing: 8) {
                perkPill("10 Çıkartma", color: MistikPalette.turquoise)
                perkPill("Arama Anim.", color: MistikPalette.orange)
                perkPill("Titreşim & Zil", color: MistikPalette.hotPink)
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
                            : AnyShapeStyle(LinearGradient(colors: [MistikPalette.turquoise, MistikPalette.orange], startPoint: .leading, endPoint: .trailing))
                        )
                        .foregroundStyle(using ? model.palette.text : Color.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())
                .disabled(buyingItemID != nil || using)
            }
        }
        .padding(14)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [MistikPalette.turquoise.opacity(0.6), MistikPalette.orange.opacity(0.55), MistikPalette.hotPink.opacity(0.5)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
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
                KODEMascotAvatar(style: .spark, size: 72, accent: model.palette.accent, animated: !model.settings.reduceMotion)
                AvatarFrameRing(frameID: "spark", size: 72, animated: !model.settings.reduceMotion)
            }
            .frame(width: 86, height: 86)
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
        if using { return "Sahipsin" }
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
            if unlocked && item.id == SparkStoreCatalog.mistikAvatarItemID {
                withAnimation(.easeOut(duration: 0.25)) {
                    showMistikUnlock = true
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
