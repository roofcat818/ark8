import SwiftUI
import UIKit
import KODECore

enum KWorldHubTab: String, CaseIterable, Identifiable {
    case akis = "Hikaye & Akış"
    case studyo = "Stüdyom"
    case magaza = "Mağaza"
    case gorevler = "Görevler"
    case yardimci = "Spark Yardımcısı"
    var id: String { rawValue }
}

enum KWorldScope: String {
    case arkadaslar
    case kworld
}

struct KWorldHubView: View {
    @EnvironmentObject var model: AppModel
    @State private var tab: KWorldHubTab = .akis
    @State private var scope: KWorldScope = .arkadaslar
    @State private var showSharePicker = false
    @State private var composerKind: CommunityCardKind?
    @State private var selectedStory: StoryPresentation?
    @State private var helperDraft = ""
    @State private var helperLog: [(cmd: String, reply: String)] = []
    @State private var signatureNote = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                header
                tabPills
                Group {
                    switch tab {
                    case .akis: akisBody
                    case .studyo: studyoBody
                    case .magaza: magazaBody
                    case .gorevler: QuestsHubView(embeddedInWorld: true)
                    case .yardimci: helperBody
                    }
                }
            }
            .padding(.top, 8)
            .background(Color(hex: "07080C").ignoresSafeArea())
            .kodeTabRoot()
        }
        .fullScreenCover(item: $selectedStory) { item in
            StoryViewer(startID: item.storyID, offersShareAtOwnEnd: item.opensOwnStories)
        }
        .sheet(item: $composerKind) { kind in
            CommunityCardComposer(kind: kind, scope: scope)
        }
        .task {
            await model.refreshFeed()
            await model.refreshWorldStories(reset: true)
            await model.refreshQuestState()
        }
        .onChange(of: model.selectedTab) { _, next in
            if next == 1 {
                Task {
                    await model.refreshFeed()
                    await model.refreshWorldStories(reset: true)
                }
            }
        }
        .onChange(of: model.worldHubScopeKWorld) { _, kworld in
            scope = kworld ? .kworld : .arkadaslar
            tab = .akis
        }
        .onChange(of: model.worldHubOpenStudio) { _, open in
            if open {
                tab = .studyo
                model.worldHubOpenStudio = false
            }
        }
        .onChange(of: model.worldHubRequestedTab) { _, requested in
            applyRequestedTab(requested)
        }
        .onAppear {
            if model.worldHubOpenStudio {
                tab = .studyo
                model.worldHubOpenStudio = false
            }
            applyRequestedTab(model.worldHubRequestedTab)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("KODE World")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Text("Topluluk & Spark Evreni · Sv. \(model.questState.level)")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "A1A7B5"))
            }
            Spacer()
            HStack(spacing: 8) {
                Text("\(SparkPoints.displayText(fifths: model.sparkBalanceFifths)) Spark")
                    .font(.caption.weight(.heavy))
                    .kodeFitLabel()
                    .foregroundStyle(Color(hex: "FDE68A"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(hex: "140D22"))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(
                                LinearGradient(colors: [Color(hex: "A855F7"), Color(hex: "EC4899"), Color(hex: "F59E0B")], startPoint: .leading, endPoint: .trailing),
                                lineWidth: 1.5
                            )
                    )
                EmptyView()
            }
        }
        .padding(.horizontal, 16)
    }

    private var tabPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(KWorldHubTab.allCases) { item in
                    let on = tab == item
                    let sparky = item == .magaza || item == .studyo
                    Button {
                        tab = item
                    } label: {
                        Text(item.rawValue)
                            .font(.caption.weight(.heavy))
                            .kodeFitLabel()
                            .foregroundStyle(on ? (sparky ? Color(hex: "FDF4FF") : Color(hex: "2DD4BF")) : Color(hex: "A1A7B5"))
                            .padding(.horizontal, 11)
                            .frame(height: 31)
                            .background(on ? (sparky ? Color(hex: "1D1133") : Color(hex: "112A2B")) : Color(hex: "101218"))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(on ? (sparky ? Color(hex: "C084FC") : Color(hex: "2DD4BF")) : Color(hex: "242938"), lineWidth: 1)
                            )
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var akisBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    scopeButton("Arkadaşlar · 24sa (+1)", on: scope == .arkadaslar, accent: Color(hex: "2DD4BF")) {
                        scope = .arkadaslar
                        model.worldHubScopeKWorld = false
                    }
                    scopeButton("KODE World · 12sa (+0,2)", on: scope == .kworld, accent: Color(hex: "F0ABFC")) {
                        scope = .kworld
                        model.worldHubScopeKWorld = true
                    }
                }
                storyStrip
                if showSharePicker { sharePicker }
                Text(scope == .arkadaslar ? "GÖNDERİLER & TOPLULUK KARTLARI (24SA)" : "KODE WORLD TOPLULUK AKIŞI (12SA)")
                    .font(.system(size: 10.5, weight: .heavy))
                    .tracking(0.6)
                    .foregroundStyle(Color(hex: "6E7585"))
                if scope == .arkadaslar {
                    friendsFeed
                } else {
                    worldFeed
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 88)
        }
    }

    private func scopeButton(_ title: String, on: Bool, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.heavy))
                .foregroundStyle(on ? Color(hex: "F3F4F6") : Color(hex: "A1A7B5"))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(on ? Color(hex: "181C26") : Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(on ? accent : Color(hex: "242938"), lineWidth: 1)
                )
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var storyStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(scope == .arkadaslar ? "ARKADAŞ HİKAYELERİ · 24SA" : "KODE WORLD HİKAYELERİ · 12SA AÇIK")
                    .font(.system(size: 10.5, weight: .heavy))
                    .tracking(0.6)
                    .foregroundStyle(Color(hex: "6E7585"))
                Spacer()
                Button { showSharePicker = true } label: {
                    HStack(spacing: 3) {
                        KODEIcon(kind: .plus, size: 13, stroke: 1.8)
                        Text("Paylaş")
                            .font(.system(size: 11, weight: .heavy))
                    }
                    .foregroundStyle(Color(hex: "2DD4BF"))
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    Button { showSharePicker = true } label: {
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color(hex: "2DD4BF"), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                                .frame(width: 58, height: 58)
                                .overlay { KODEIcon(kind: .plus, size: 20).foregroundStyle(Color(hex: "2DD4BF")) }
                            Text("Ekle")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(Color(hex: "A1A7B5"))
                        }
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    if scope == .arkadaslar {
                        ForEach(friendStories) { item in
                            storyBubble(
                                name: model.shownFeedName(authorID: item.authorID, stored: item.authorName),
                                tag: CommunityCardWire.card(from: item.caption).map(storyTag) ?? ttlTag(item.expiresAt),
                                personID: item.authorID,
                                imageJPEG: item.imageJPEG
                            ) {
                                selectedStory = StoryPresentation(storyID: item.id, opensOwnStories: item.authorID == model.kodeID)
                            }
                        }
                    } else {
                        ForEach(model.worldStories) { story in
                            storyBubble(
                                name: story.authorName,
                                tag: CommunityCardWire.card(from: story.caption).map(storyTag) ?? ttlTag(story.expiresAt),
                                personID: story.authorID,
                                imageJPEG: story.imageJPEG
                            ) {
                                model.showWorldViewer = true
                            }
                        }
                    }
                }
            }
        }
    }

    private var friendStories: [KodeFeedItem] {
        model.feedItems.filter { $0.kind == "story" && !$0.isExpired }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private func storyTag(_ card: CommunityCardPayload) -> String {
        switch card.kind {
        case .masaJump: return "MASA"
        case .alanInvite: return "ALAN"
        case .preFind: return "PRE"
        }
    }

    private func ttlTag(_ date: Date) -> String {
        let hours = max(0, Int(date.timeIntervalSinceNow / 3600))
        return hours > 0 ? "\(hours)sa" : "1sa"
    }

    private func storyBubble(name: String, tag: String, personID: String? = nil, imageJPEG: Data? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack(alignment: .bottom) {
                    if let imageJPEG, let image = UIImage(data: imageJPEG) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        KAvatar(name: name, personID: personID, size: 54, animated: true)
                    }
                    Text(tag)
                        .font(.system(size: 8.5, weight: .heavy))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                        .padding(.horizontal, 4)
                        .background(Color(hex: "07080C").opacity(0.72))
                }
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(
                            LinearGradient(colors: [Color(hex: "A855F7"), Color(hex: "EC4899"), Color(hex: "F59E0B")], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 2
                        )
                )
                Text(name)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center)
                    .frame(width: 68)
            }
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var sharePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(scope == .arkadaslar ? "Arkadaşlar'a (24sa) Ne Paylaşalım?" : "KODE World'e (12sa) Ne Paylaşalım?")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                Spacer()
                Button { showSharePicker = false } label: {
                    Image(systemName: "xmark")
                        .foregroundStyle(Color(hex: "A1A7B5"))
                }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                shareTile("Hikaye / Gönderi") {
                    showSharePicker = false
                    model.storyAudienceWorld = scope == .kworld
                    model.showFeedCreateSheet = true
                }
                shareTile("Masaya Zıpla") { composerKind = .masaJump }
                shareTile("Oyun Arkadaşı Bul") { composerKind = .preFind }
                shareTile("Alan Daveti") { composerKind = .alanInvite }
            }
        }
        .padding(10)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(hex: "1E5654"), lineWidth: 1)
        )
    }

    private func shareTile(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            showSharePicker = false
            action()
        } label: {
            Text(title)
                .font(.caption.weight(.heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9)
                .background(Color(hex: "181C26"))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var friendsFeed: some View {
        let posts = model.feedItems.filter { $0.kind != "story" && !$0.isExpired }
        return VStack(spacing: 10) {
            if posts.isEmpty {
                KODEEmptyState(icon: "rectangle.stack", title: "Akış henüz boş", detail: "Arkadaşlarınla ilk anını paylaşmak için Paylaş'a dokun.")
            } else {
                ForEach(posts) { item in
                    CommunityFeedCard(item: item)
                }
            }
        }
    }

    private var worldFeed: some View {
        VStack(spacing: 10) {
            if model.worldStories.isEmpty {
                KODEEmptyState(icon: "globe", title: "KODE World henüz boş", detail: "12 saatlik herkese açık hikâye veya topluluk kartı paylaş.")
            } else {
                ForEach(model.worldStories) { story in
                    WorldCommunityFeedCard(story: story)
                }
            }
        }
    }

    private func applyRequestedTab(_ requested: String?) {
        guard let requested else { return }
        switch requested {
        case "studyo": tab = .studyo
        case "magaza": tab = .magaza
        case "gorevler": tab = .gorevler
        case "yardimci": tab = .yardimci
        default: tab = .akis
        }
        model.worldHubRequestedTab = nil
    }

    private var studyoBody: some View {
        SparkStoreSheet(embedded: true, initialTab: .studio)
    }

    private var legacyStudyoBody: some View {
        let motion = model.sparkAvatarMotionEnabled
        let klasikOwned = model.ownedSparkItems.contains(SparkStoreCatalog.sparkAvatarItemID)
        return ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    characterPick("Klasik Spark (Ücretsiz)", on: model.profile.avatarPreset == .spark) {
                        if klasikOwned { model.equipSparkAvatar() }
                    }
                    if model.ownsSparkCharacter(.mistik) {
                        characterPick("Sparkle Mıstık", on: model.activeSparkCharacter == .mistik) {
                            model.equipSparkAvatar(itemID: SparkCharacterID.mistik.storeItemID)
                        }
                    }
                }
                VStack(spacing: 8) {
                    KODEMascotAvatar(
                        style: model.activeSparkCharacter == .mistik ? .mistik : .spark,
                        size: 106,
                        accent: Color(hex: "2DD4BF"),
                        animated: motion
                    )
                    Text(model.activeSparkCharacter == .mistik ? "Sparkle Mıstık" : "Klasik Spark · Evre \(max(1, min(3, model.questState.level)))")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(.white)
                    Text(model.activeSparkCharacter == .mistik ? "Koleksiyon Karakteri · Kozmik Gece" : "Satın alınamaz · Yalnızca Spark görevleriyle büyür")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "A1A7B5"))
                    Text("\(ProfileLevelCalculator.title(for: model.questState.level)) · \(model.questState.currentLevelXP)/\(model.questState.nextLevelXP) XP")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                }
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(Color(hex: "110F1B"))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    Text("DOKUNSAL & SESLİ İMZA")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                    Toggle("Sesli İmza", isOn: Binding(
                        get: { UserDefaults.standard.object(forKey: "kode.sparkSignatureEnabled") as? Bool ?? true },
                        set: { UserDefaults.standard.set($0, forKey: "kode.sparkSignatureEnabled") }
                    ))
                    .tint(Color(hex: "2DD4BF"))
                    .foregroundStyle(.white)
                    HStack {
                        Button("Sesli İmza") {
                            SparkSignatureEngine.shared.playSparkla(character: model.activeSparkCharacter)
                            signatureNote = model.activeSparkCharacter == .mistik
                                ? "Sparkle Mıstık: Çift yıldız tınısı"
                                : "Klasik Spark: Kısa kristal çınlama"
                        }
                        Button("Dokunma Ritmi") {
                            SparkSignatureEngine.shared.playSparkla(character: model.activeSparkCharacter)
                            signatureNote = model.activeSparkCharacter == .mistik
                                ? "Dokunsal: Çift hafif kıvılcım ritmi"
                                : "Dokunsal: Tek net darbe"
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    if !signatureNote.isEmpty {
                        Text(signatureNote).font(.caption).foregroundStyle(Color(hex: "FDE68A"))
                    }
                }
                .padding(12)
                .background(Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 88)
        }
    }

    private func characterPick(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.heavy))
                .foregroundStyle(on ? Color(hex: "FDE68A") : Color(hex: "A1A7B5"))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(on ? Color(hex: "21190B") : Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(on ? Color(hex: "F59E0B") : Color(hex: "242938"), lineWidth: 1))
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var magazaBody: some View {
        SparkStoreSheet(embedded: true, initialTab: .store)
    }

    private var helperBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    KODEMascotAvatar(
                        style: model.activeSparkCharacter == .mistik ? .mistik : .spark,
                        size: 46,
                        accent: Color(hex: "2DD4BF"),
                        animated: model.sparkAvatarMotionEnabled
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Spark Yardımcısı")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(.white)
                        Text("Sıfır maliyetli komutlar · Mesaj özeti tutmaz")
                            .font(.caption)
                            .foregroundStyle(Color(hex: "2DD4BF"))
                    }
                }
                .padding(12)
                .background(Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                    ForEach(SparkHelper.commands, id: \.cmd) { item in
                        Button {
                            runHelper(item.cmd)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.cmd).font(.caption.weight(.heavy)).foregroundStyle(Color(hex: "2DD4BF"))
                                Text(item.label).font(.caption).foregroundStyle(Color(hex: "A1A7B5"))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color(hex: "181C26"))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                }

                HStack {
                    TextField("/gorevler", text: $helperDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Sor") { runHelper(helperDraft) }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                }
                .padding(10)
                .background(Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                ForEach(Array(helperLog.enumerated()), id: \.offset) { _, entry in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.cmd).font(.caption.weight(.heavy)).foregroundStyle(Color(hex: "2DD4BF"))
                        Text(entry.reply).font(.subheadline).foregroundStyle(.white)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "101218"))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 88)
        }
    }

    private func runHelper(_ raw: String) {
        let cmd = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        let reply = SparkHelper.reply(
            command: cmd,
            voice: SparkHelperVoice.from(character: model.activeSparkCharacter),
            context: model.sparkHelperContext()
        )
        helperLog.append((cmd, reply))
        helperDraft = ""
    }
}

struct CommunityFeedCard: View {
    @EnvironmentObject var model: AppModel
    let item: KodeFeedItem
    @State private var likesItem: KodeFeedItem?

    var body: some View {
        let decoded = CommunityCardWire.decode(item.caption)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(model.shownFeedName(authorID: item.authorID, stored: item.authorName))
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(.white)
                Text(FeedTTLLabel.text(kind: item.kind, expiresAt: item.expiresAt))
                    .font(.caption2)
                    .foregroundStyle(Color(hex: "A1A7B5"))
                Spacer()
                if let card = decoded.card {
                    Text(card.kind.badge)
                        .font(.system(size: 9.5, weight: .heavy))
                        .foregroundStyle(card.kind == .masaJump ? Color(hex: "2DD4BF") : (card.kind == .preFind ? Color(hex: "FDE68A") : Color(hex: "F0ABFC")))
                }
            }
            if let data = item.imageJPEG, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 180)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if !decoded.caption.isEmpty {
                Text(decoded.caption)
                    .font(.subheadline)
                    .foregroundStyle(.white)
            }
            if let card = decoded.card {
                CommunityCardActionRow(card: card, authorID: item.authorID)
            }
            HStack {
                Text("\((item.likeCount ?? (item.liked ? 1 : 0))) Spark")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "A1A7B5"))
                Spacer()
                FeedSparkControl(item: model.feedItems.first(where: { $0.id == item.id }) ?? item) {
                    likesItem = item
                }
            }
        }
        .padding(12)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: "242938"), lineWidth: 1))
        .sheet(item: $likesItem) { FeedLikesSheet(item: $0) }
    }
}

struct WorldCommunityFeedCard: View {
    @EnvironmentObject var model: AppModel
    let story: WorldStory

    var body: some View {
        let decoded = CommunityCardWire.decode(story.caption)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(story.authorName).font(.subheadline.weight(.heavy)).foregroundStyle(.white)
                Spacer()
                if let card = decoded.card {
                    Text(card.kind.badge)
                        .font(.system(size: 9.5, weight: .heavy))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                }
            }
            if let data = story.imageJPEG, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 180)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if !decoded.caption.isEmpty {
                Text(decoded.caption).font(.subheadline).foregroundStyle(.white)
            }
            if let card = decoded.card {
                CommunityCardActionRow(card: card, authorID: story.authorID)
            }
            Button {
                model.sparkWorldStory(story)
            } label: {
                Text(story.sparkedByMe ? "Sparkladın" : "Sparkla (+0,2)")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(story.sparkedByMe ? Color(hex: "F0ABFC") : Color(hex: "FDE68A"))
            }
            .disabled(story.sparkedByMe)
        }
        .padding(12)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: "242938"), lineWidth: 1))
        .task { await model.prefetchWorld(around: story.id) }
    }
}

struct CommunityCardActionRow: View {
    @EnvironmentObject var model: AppModel
    let card: CommunityCardPayload
    var authorID: String

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title).font(.subheadline.weight(.heavy)).foregroundStyle(.white)
                Text(card.meta).font(.caption).foregroundStyle(Color(hex: "A1A7B5"))
            }
            Spacer()
            Button(card.kind == .preFind ? "Oyun Arkadaşı Bul" : card.cta) { model.openCommunityCard(card, authorID: authorID) }
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color(hex: "042423"))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color(hex: "2DD4BF"))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            if card.kind == .preFind {
                Button("Mesaj At") { model.messageCommunityAuthor(authorID) }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
            }
        }
        .padding(10)
        .background(Color(hex: "181C26"))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

struct CommunityCardComposer: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let kind: CommunityCardKind
    let scope: KWorldScope
    @State private var caption = ""
    @State private var game = "Valorant"
    @State private var rank = ""
    @State private var slots = "1"
    @State private var note = ""
    @State private var selectedAlanID: String = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(kind.badge).font(.caption.weight(.heavy)).foregroundStyle(Color(hex: "2DD4BF"))
                if kind != .preFind {
                    Picker("Alan", selection: $selectedAlanID) {
                        ForEach(model.alanlar) { alan in
                            Text(alan.name).tag(alan.id)
                        }
                    }
                } else {
                    TextField("Oyun", text: $game)
                    TextField("Rütbe", text: $rank)
                    TextField("Açık slot", text: $slots)
                    TextField("Kısa not", text: $note)
                }
                TextField("Paylaşım notu", text: $caption, axis: .vertical)
                Button(scope == .arkadaslar ? "Arkadaşlar'da paylaş" : "KODE World'de paylaş") {
                    Task { await publish() }
                }
                .buttonStyle(KODEPrimaryButtonStyle())
                Spacer()
            }
            .padding(16)
            .background(Color(hex: "07080C"))
            .navigationTitle("Paylaş")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .onAppear {
                if selectedAlanID.isEmpty { selectedAlanID = model.alanlar.first?.id ?? "" }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func publish() async {
        let alan = model.alanlar.first(where: { $0.id == selectedAlanID })
        let seated = alan.map { model.communitySeatCount(for: $0) } ?? 0
        let card: CommunityCardPayload
        switch kind {
        case .masaJump:
            card = CommunityCardPayload(
                kind: .masaJump,
                title: "\(alan?.name ?? "Canlı Masa") · Canlı Masa",
                meta: "\(seated)/8 koltuk dolu · Sesli & Kamera açık",
                alanID: alan?.id,
                alanName: alan?.name,
                inviteCode: alan?.inviteCode,
                seatCount: seated,
                seatMax: 8
            )
        case .alanInvite:
            card = CommunityCardPayload(
                kind: .alanInvite,
                title: alan?.name ?? "Alan Daveti",
                meta: "\(alan?.members.count ?? 0) üye · \(alan?.rooms.count ?? 0) oda",
                alanID: alan?.id,
                alanName: alan?.name,
                inviteCode: alan?.inviteCode
            )
        case .preFind:
            let open = Int(slots) ?? 1
            card = CommunityCardPayload(
                kind: .preFind,
                title: "\(game) · +\(open) Pre",
                meta: [rank, note].filter { !$0.isEmpty }.joined(separator: " · "),
                alanID: alan?.id,
                alanName: alan?.name,
                inviteCode: alan?.inviteCode,
                game: game,
                rank: rank,
                slots: open,
                note: note,
                authorID: model.kodeID
            )
        }
        let visible = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = kind == .masaJump ? "Masamı açtım, tek dokunuşla gelin!" : (kind == .preFind ? "Oyun için pre lazım." : "Alanımıza bekleriz!")
        let ok = await model.publishCommunityCard(
            caption: visible.isEmpty ? fallback : visible,
            card: card,
            world: scope == .kworld
        )
        if ok { dismiss() }
    }
}

extension CommunityCardKind: Identifiable {
    public var id: String { rawValue }
}
