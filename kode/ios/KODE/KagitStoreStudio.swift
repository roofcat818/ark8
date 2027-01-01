import SwiftUI
import KODECore

struct KagitStoreScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var filter: SparkStoreSheet.StoreFilter = .all
    @State private var detail: SparkCharacterID?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                KagitBackButton(label: "Geri") { dismiss() }
                Text("Mağaza")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                Spacer()
                SparkEmblemView(size: 22, animated: !model.pausesAmbientMotion, showHalo: false)
                Text(SparkPoints.displayText(fifths: model.sparkBalanceFifths))
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Kagit.gold)
                Text(model.sparkWishlist.isEmpty ? "İstek" : "İstek \(model.sparkWishlist.count)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Kagit.sheet))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            HStack(spacing: 8) {
                ForEach(SparkStoreSheet.StoreFilter.allCases) { item in
                    Button(item.rawValue) { filter = item }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(filter == item ? Kagit.sheet : Kagit.muted)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(filter == item ? Kagit.ink : Color.clear))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(packs) { character in
                        Button { detail = character } label: { packTile(character) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
        }
        .background(Kagit.paper.ignoresSafeArea())
        .sheet(item: $detail) { character in
            KagitPackDetail(character: character, busy: busy) {
                buy(character)
            }
            .environmentObject(model)
        }
    }

    private var packs: [SparkCharacterID] {
        switch filter {
        case .all: return SparkCharacterID.availableCases
        case .rare: return SparkCharacterID.rareCases
        case .ozel: return SparkCharacterID.ozelCases
        case .standard: return SparkCharacterID.standardCases
        }
    }

    private func packTile(_ character: SparkCharacterID) -> some View {
        let owned = model.ownsSparkCharacter(character)
        let price = model.sparkCatalog.first(where: { $0.id == character.storeItemID })?.price ?? character.price
        return VStack(alignment: .leading, spacing: 4) {
            if let tag = character.rarityLabel {
                Text(tag)
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(Kagit.clay)
            }
            SparkCharacterBadge(
                character: character,
                size: 36,
                animated: !model.pausesAmbientMotion,
                frameStyle: character.defaultFrameStyle,
                level: model.questState.level
            )
            .frame(maxWidth: .infinity)
            Text(character.displayName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Kagit.ink)
                .lineLimit(1)
            Text(owned ? "sahip" : packLine(character))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Kagit.muted)
                .lineLimit(1)
            HStack {
                Spacer()
                Text("\(price)")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Kagit.gold)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Kagit.sheet))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
    }

    private func packLine(_ character: SparkCharacterID) -> String {
        if model.isWishlisted(character.storeItemID) { return "istek listesinde" }
        let frames = SparkFrameStyle.styles(for: character).count
        let covers = SparkProfileCoverStyle.covers(for: character).count
        return "\(frames) çerçeve · \(covers) kapak"
    }

    private func buy(_ character: SparkCharacterID) {
        guard !busy else { return }
        busy = true
        Task {
            _ = await model.purchaseSparkItem(character.storeItemID)
            busy = false
            detail = nil
        }
    }
}

struct KagitPackDetail: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let character: SparkCharacterID
    var busy: Bool
    var onBuy: () -> Void

    var body: some View {
        let owned = model.ownsSparkCharacter(character)
        let price = model.sparkCatalog.first(where: { $0.id == character.storeItemID })?.price ?? character.price
        let canAfford = model.sparkCount >= price
        VStack(spacing: 0) {
            HStack {
                KagitBackButton(label: "Mağaza") { dismiss() }
                Spacer()
                Button {
                    model.toggleSparkWishlist(itemID: character.storeItemID)
                } label: {
                    Image(systemName: model.isWishlisted(character.storeItemID) ? "heart.fill" : "heart")
                        .foregroundStyle(Kagit.clay)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Kagit.sheet))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                }
                .accessibilityLabel("İstek listesi")
            }
            .padding(.horizontal, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ZStack(alignment: .bottomLeading) {
                        SparkProfileCoverView(style: character.defaultProfileCoverStyle, height: 168, animated: !model.pausesAmbientMotion, fadeToColor: Kagit.ink, fill: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(character.displayName)
                                .font(.system(size: 24, weight: .heavy))
                                .foregroundStyle(Kagit.sheet)
                            Text(character.tagline)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(hex: "F0E2D4"))
                        }
                        .padding(14)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 168)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    Text("PAKETTE")
                        .font(.system(size: 12, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Kagit.muted)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(SparkProfilePose.all(for: character)) { pose in
                                thumb(pose.fullAsset)
                            }
                            ForEach(SparkProfileCoverStyle.covers(for: character)) { cover in
                                thumb(cover.assetName)
                            }
                            stickerPackTile(character)
                        }
                    }
                    Text("ÇERÇEVELER · SEVİYE YUVASI")
                        .font(.system(size: 12, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Kagit.muted)
                    HStack(spacing: 6) {
                        ForEach(SparkFrameStyle.styles(for: character)) { frame in
                            SparkCharacterBadge(
                                character: character,
                                size: 52,
                                animated: false,
                                frameStyle: frame,
                                level: model.questState.level
                            )
                        }
                    }
                    Text(character.bundleDetail)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Kagit.muted)
                }
                .padding(16)
            }
            Button(owned ? "Sahipsin" : (canAfford ? "\(price) Spark ile Al" : "\(price) Spark gerekli")) {
                if !owned { onBuy() }
            }
            .font(.system(size: 16, weight: .heavy))
            .foregroundStyle(Kagit.sheet)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(owned ? Kagit.ink : Kagit.clay))
            .disabled(owned || busy || !canAfford)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Kagit.paper.ignoresSafeArea())
    }

    private func thumb(_ asset: String) -> some View {
        Image(asset)
            .resizable()
            .scaledToFill()
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
    }

    /// Üç çıkartma yelpaze gibi üst üste durur; tek poz görseli değildir.
    private func stickerPackTile(_ character: SparkCharacterID) -> some View {
        let stickers = Array(SparkSticker.all(for: character).prefix(3))
        return ZStack {
            ForEach(Array(stickers.enumerated()), id: \.element.id) { index, sticker in
                Image(sticker.assetName)
                    .resizable()
                    .scaledToFit()
                    .padding(3)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Kagit.sheet))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                    .rotationEffect(.degrees(Double(index - 1) * 18))
                    .offset(x: CGFloat(index - 1) * 14, y: CGFloat(index == 1 ? -4 : 5))
            }
        }
        .frame(width: 72, height: 72)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Kagit.well))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
        .accessibilityLabel("\(SparkSticker.all(for: character).count) çıkartma")
    }
}

struct KagitStudioScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var mix = false
    @State private var character: SparkCharacterID = .mistik
    @State private var pick: MixPick?

    private enum MixPick: String, Identifiable {
        case pose, frame, cover
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                KagitBackButton(label: "Geri") { dismiss() }
                Text("Stüdyo")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            HStack(spacing: 8) {
                modeChip("Hazır paket", on: !mix) { mix = false }
                modeChip("Karıştır", on: mix) { mix = true }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if mix {
                        mixPreview
                        mixRows
                        Button("Profilde kullan") { wearCurrent() }
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(Kagit.sheet)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Kagit.ink))
                    } else {
                        ForEach(owned) { item in
                            if item == character || item == owned.first {
                                packageCard(item, featured: true)
                            } else {
                                packageRow(item)
                            }
                        }
                        Text("KARIŞTIR · AYNI KARTI BOZMADAN")
                            .font(.system(size: 12, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(Kagit.muted)
                            .padding(.top, 4)
                        HStack(spacing: 8) {
                            mixChip("Poz", poseTitle(character))
                            mixChip("Çerçeve", model.profile.frameStyle(for: character).title)
                            mixChip("Kapak", currentCover(character).title)
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(Kagit.paper.ignoresSafeArea())
        .onAppear {
            if let active = model.activeSparkCharacter, model.ownsSparkCharacter(active) {
                character = active
            } else if let first = owned.first {
                character = first
            }
        }
        .sheet(item: $pick) { kind in
            mixPicker(kind)
                .environmentObject(model)
        }
    }

    private var owned: [SparkCharacterID] {
        SparkCharacterID.availableCases.filter { model.ownsSparkCharacter($0) }
    }

    private func modeChip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(on ? Kagit.sheet : Kagit.muted)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(on ? Kagit.ink : Color.clear))
    }

    private func packageCard(_ item: SparkCharacterID, featured: Bool) -> some View {
        let wearing = model.profile.avatarPreset.sparkCharacter == item
        let face: CGFloat = 52
        let canvas = SparkFrameMetrics.canvasSide(avatar: face)
        return VStack(spacing: 8) {
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    SparkProfileCoverView(style: currentCover(item), height: 148, animated: !model.pausesAmbientMotion, fadeToColor: Kagit.ink, fill: true)
                        .frame(maxWidth: .infinity)
                        .frame(height: 148)
                        .clipped()
                    Color.clear.frame(height: canvas / 2)
                }
                SparkCharacterBadge(
                    character: item,
                    size: face,
                    animated: !model.pausesAmbientMotion,
                    frameStyle: model.profile.frameStyle(for: item),
                    ozelPose: model.profile.ozelPose(for: item),
                    level: model.questState.level
                )
                .offset(y: 148 - canvas / 2)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 148 + canvas / 2)
            Text(item.displayName)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(Kagit.ink)
                .padding(.top, 8)
                .padding(.horizontal, 14)
            Text("\(poseTitle(item)) · \(model.profile.frameStyle(for: item).title) · \(currentCover(item).title)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Kagit.muted)
                .padding(.horizontal, 14)
            Text("Pakette \(SparkSticker.all(for: item).count) çıkartma")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Kagit.muted)
            if wearing {
                Text("Profilde")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Kagit.pine)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Capsule().fill(Kagit.well))
            }
            Button(wearing ? "Kullanılıyor" : "Kullan") {
                character = item
                wearPackage(item)
            }
            .font(.system(size: 15, weight: .heavy))
            .foregroundStyle(Kagit.sheet)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Kagit.ink))
            .padding(.horizontal, 14)
        }
        .padding(.bottom, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Kagit.sheet))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Kagit.line, lineWidth: 1))
        .onTapGesture { character = item }
    }

    private func packageRow(_ item: SparkCharacterID) -> some View {
        HStack(spacing: 10) {
            SparkCharacterBadge(
                character: item,
                size: 40,
                animated: !model.pausesAmbientMotion,
                frameStyle: item.defaultFrameStyle,
                level: model.questState.level
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Text("\(poseTitle(item)) · \(item.defaultFrameStyle.title) · \(item.defaultProfileCoverStyle.title)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Kagit.muted)
                    .lineLimit(1)
            }
            Spacer()
            Button("Kullan") {
                character = item
                wearPackage(item)
            }
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(Kagit.sheet)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Kagit.clay))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Kagit.sheet))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Kagit.line, lineWidth: 1))
    }

    private var mixPreview: some View {
        ZStack {
            SparkProfileCoverView(style: currentCover(character), height: 248, animated: !model.pausesAmbientMotion, fadeToColor: Kagit.ink, fill: true)
            SparkHeroProfileAvatar(
                character: character,
                frameStyle: model.profile.frameStyle(for: character),
                size: 132 * SparkFrameMetrics.holeRatio,
                animated: !model.pausesAmbientMotion,
                ozelPose: model.profile.ozelPose(for: character),
                level: model.questState.level
            )
        }
        .frame(height: 248)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var mixRows: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(owned) { item in
                        Button {
                            character = item
                        } label: {
                            VStack(spacing: 4) {
                                Image(KagitFace.asset(for: item))
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 48, height: 48)
                                Text(item.displayName)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Kagit.ink)
                                    .lineLimit(1)
                            }
                            .padding(6)
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(character == item ? Kagit.clay : Kagit.line, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            mixLine("Poz", poseTitle(character)) { pick = .pose }
            Text("ÇERÇEVELER · \(poseTitle(character).uppercased())")
                .font(.system(size: 12, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Kagit.muted)
                .padding(.top, 12)
            HStack(alignment: .top, spacing: 6) {
                ForEach(SparkFrameStyle.styles(for: character)) { frame in
                    let on = model.profile.frameStyle(for: character) == frame
                    Button {
                        model.setSparkFrameStyle(frame, for: character)
                    } label: {
                        VStack(spacing: 6) {
                            SparkCharacterBadge(
                                character: character,
                                size: 52,
                                animated: false,
                                frameStyle: frame,
                                ozelPose: model.profile.ozelPose(for: character),
                                level: model.questState.level
                            )
                            .overlay {
                                if on {
                                    Circle().stroke(Kagit.clay, lineWidth: 2).padding(-3)
                                }
                            }
                            Text(frame.title)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Kagit.ink)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("KAPAKLAR · AVATARDAN BAĞIMSIZ")
                .font(.system(size: 12, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Kagit.muted)
                .padding(.top, 12)
            HStack(spacing: 10) {
                ForEach(SparkProfileCoverStyle.covers(for: character)) { cover in
                    let on = currentCover(character) == cover
                    Button {
                        model.setProfileCoverStyle(cover)
                    } label: {
                        ZStack(alignment: .bottomLeading) {
                            Image(cover.assetName)
                                .resizable()
                                .scaledToFill()
                            Text(cover.title)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Kagit.sheet)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Kagit.ink.opacity(0.72)))
                                .padding(8)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 118)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(on ? Kagit.clay : Color.clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Seviye sayısı çerçevenin boyalı yuvasında durur. Kapak, profil fotoğrafıyla da kullanılabilir.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Kagit.muted)
                .padding(.top, 8)
        }
    }

    private func mixLine(_ title: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(Kagit.ink)
                Spacer()
                Text(value).font(.system(size: 13, weight: .medium)).foregroundStyle(Kagit.muted)
            }
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) { Rectangle().fill(Kagit.line).frame(height: 1) }
        }
        .buttonStyle(.plain)
    }

    private func mixChip(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11, weight: .bold)).foregroundStyle(Kagit.muted)
            Text(value).font(.system(size: 12, weight: .bold)).foregroundStyle(Kagit.ink).lineLimit(1)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Kagit.sheet))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Kagit.line, lineWidth: 1))
    }

    @ViewBuilder
    private func mixPicker(_ kind: MixPick) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(kind == .pose ? "Poz" : (kind == .frame ? "Çerçeve" : "Kapak"))
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                if kind == .pose {
                    ForEach(SparkProfilePose.all(for: character)) { pose in
                        Button(pose.title) {
                            model.setProfilePose(pose)
                            pick = nil
                        }
                        .foregroundStyle(Kagit.ink)
                    }
                }
            }
            .padding(16)
        }
        .background(Kagit.paper.ignoresSafeArea())
    }

    private func poseTitle(_ item: SparkCharacterID) -> String {
        SparkProfilePose.resolved(model.profile.ozelPose(for: item), for: item)?.title ?? "Poz"
    }

    private func currentCover(_ item: SparkCharacterID) -> SparkProfileCoverStyle {
        if let raw = model.profile.profileCoverStyle, let style = SparkProfileCoverStyle(rawValue: raw), style.character == item {
            return style
        }
        return item.defaultProfileCoverStyle
    }

    private func wearPackage(_ item: SparkCharacterID) {
        if let pose = SparkProfilePose.all(for: item).first {
            model.setProfilePose(pose)
        }
        model.setSparkFrameStyle(item.defaultFrameStyle, for: item)
        model.setProfileCoverStyle(item.defaultProfileCoverStyle)
        model.equipSparkAvatar(itemID: item.storeItemID)
    }

    private func wearCurrent() {
        model.equipSparkAvatar(itemID: character.storeItemID)
    }
}
