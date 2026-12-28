import SwiftUI
import UIKit
import KODECore

private enum WorldPane: String, CaseIterable {
    case akis = "Hikaye & Akış"
    case studyo = "Stüdyom"
    case magaza = "Mağaza"
    case gorevler = "Görevler"
    case yardimci = "Spark Yardımcısı"
}

struct KodeWorldScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var pane: WorldPane = .akis
    @State private var kworld = false
    @State private var helperDraft = ""
    @State private var helperLog: [(String, String)] = []
    @State private var showShare = false
    @State private var showPost = false
    @State private var showStory = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                header
                panes
                Group {
                    switch pane {
                    case .akis: akis
                    case .studyo: SparkStoreSheet(embedded: true, initialTab: .studio)
                    case .magaza: SparkStoreSheet(embedded: true, initialTab: .store)
                    case .gorevler: gorevler
                    case .yardimci: helper
                    }
                }
            }
            .padding(.top, 8)
            .background(Color(hex: "07080C"))
            .kodeTabRoot()
        }
        .task {
            await model.refreshFeed()
            await model.refreshWorldStories(reset: true)
            await model.refreshQuestState()
        }
        .onChange(of: model.worldHubRequestedTab) { _, requested in
            apply(requested)
        }
        .onAppear { apply(model.worldHubRequestedTab) }
        .sheet(isPresented: $showShare) {
            FeedShareSheet(
                onPost: {
                    showShare = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showPost = true }
                },
                onStory: {
                    showShare = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showStory = true }
                }
            )
            .environmentObject(model)
        }
        .sheet(isPresented: $showPost) {
            NewPostView()
                .environmentObject(model)
        }
        .fullScreenCover(isPresented: $showStory) {
            StoryCreatorView()
                .environmentObject(model)
        }
    }

    private func openComposer() {
        model.storyAudienceWorld = kworld
        showShare = true
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("KODE World")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Text("Sv. \(model.questState.level)")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "A1A7B5"))
            }
            Spacer()
            Text("\(SparkPoints.displayText(fifths: model.sparkBalanceFifths)) Spark")
                .font(.caption.weight(.heavy))
                .kodeFitLabel()
                .foregroundStyle(Color(hex: "FDE68A"))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color(hex: "140D22"))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            Button(action: openComposer) {
                KODEIcon(kind: .plus, size: 16, stroke: 1.9, style: .chrome)
                    .frame(width: 36, height: 36)
                    .background(Color(hex: "101218"))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color(hex: "242938"), lineWidth: 1)
                    )
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Paylaş")
        }
        .padding(.horizontal, 16)
    }

    private var panes: some View {
        VStack(spacing: 6) {
            paneRow([.akis, .studyo, .magaza])
            paneRow([.gorevler, .yardimci])
        }
        .padding(.horizontal, 16)
    }

    private func paneRow(_ items: [WorldPane]) -> some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.self) { item in
                Button {
                    pane = item
                } label: {
                    Text(item.rawValue)
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(pane == item ? Color(hex: "2DD4BF") : Color(hex: "A1A7B5"))
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(pane == item ? Color(hex: "112A2B") : Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(KODEPressButtonStyle())
            }
        }
    }

    private var akis: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    scopeChip("Arkadaşlar", on: !kworld) { kworld = false }
                    scopeChip("KODE World", on: kworld) { kworld = true }
                    Spacer()
                    Button("Paylaş", action: openComposer)
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Color(hex: "042423"))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Color(hex: "2DD4BF"))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                storyStrip
                if kworld {
                    ForEach(model.worldStories) { story in
                        worldCard(story)
                    }
                } else {
                    ForEach(model.feedItems.filter { $0.kind != "story" && !$0.isExpired }) { item in
                        feedCard(item)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 96)
        }
    }

    private var storyStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button(action: openComposer) {
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color(hex: "2DD4BF"), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            .frame(width: 54, height: 54)
                            .overlay {
                                KODEIcon(kind: .plus, size: 18, stroke: 1.8)
                                    .foregroundStyle(Color(hex: "2DD4BF"))
                            }
                        Text("Ekle")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(hex: "A1A7B5"))
                    }
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Hikâye veya gönderi ekle")
                if kworld {
                    ForEach(worldStoryAuthors, id: \.authorID) { group in
                        Button {
                            model.worldViewerStartAuthorID = group.authorID
                            model.showWorldViewer = true
                        } label: {
                            storyBubble(name: group.name, personID: group.authorID)
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                } else {
                    ForEach(friendStoryAuthors, id: \.authorID) { group in
                        storyBubble(name: group.name, personID: group.authorID)
                    }
                }
            }
        }
    }

    private var gorevler: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                Text("Seviye \(model.questState.level)")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                ForEach(model.questState.quests) { quest in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(quest.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(hex: "F3F4F6"))
                        Text(quest.subtitle)
                            .font(.caption)
                            .foregroundStyle(Color(hex: "A1A7B5"))
                        Text("\(quest.progress)/\(quest.target)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Color(hex: "6E7585"))
                        if quest.claimable && !quest.claimed {
                            Button("Ödülü al") {
                                Task { _ = await model.claimQuestReward(quest) }
                            }
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(Color(hex: "2DD4BF"))
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "101218"))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 96)
        }
    }

    private var helper: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TextField("Spark Yardımcısı", text: $helperDraft)
                        .foregroundStyle(Color(hex: "F3F4F6"))
                    Button("Sor") {
                        let cmd = helperDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cmd.isEmpty else { return }
                        let reply = SparkHelper.reply(
                            command: cmd,
                            voice: SparkHelperVoice.from(character: model.activeSparkCharacter),
                            context: model.sparkHelperContext()
                        )
                        helperLog.append((cmd, reply))
                        helperDraft = ""
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                }
                .padding(10)
                .background(Color(hex: "101218"))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                ForEach(Array(helperLog.enumerated()), id: \.offset) { _, entry in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.0).font(.caption.weight(.heavy)).foregroundStyle(Color(hex: "2DD4BF"))
                        Text(entry.1).font(.subheadline).foregroundStyle(Color(hex: "F3F4F6"))
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "101218"))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 96)
        }
    }

    private func scopeChip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .kodeFitLabel()
                .foregroundStyle(on ? Color(hex: "2DD4BF") : Color(hex: "A1A7B5"))
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(on ? Color(hex: "112A2B") : Color(hex: "101218"))
                .clipShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private var worldStoryAuthors: [(authorID: String, name: String)] {
        var seen = Set<String>()
        var groups: [(String, String)] = []
        for story in model.worldStories where story.expiresAt > Date() {
            guard seen.insert(story.authorID).inserted else { continue }
            groups.append((story.authorID, model.shownFeedName(authorID: story.authorID, stored: story.authorName)))
        }
        return groups.map { (authorID: $0.0, name: $0.1) }
    }

    private var friendStoryAuthors: [(authorID: String, name: String)] {
        var seen = Set<String>()
        var groups: [(String, String)] = []
        for item in model.feedItems where item.kind == "story" && !item.isExpired {
            guard seen.insert(item.authorID).inserted else { continue }
            groups.append((item.authorID, model.shownFeedName(authorID: item.authorID, stored: item.authorName)))
        }
        return groups.map { (authorID: $0.0, name: $0.1) }
    }

    private func storyBubble(name: String, personID: String) -> some View {
        VStack(spacing: 4) {
            Group {
                if let contact = model.contacts.first(where: { $0.id == personID }) {
                    ContactAvatarView(contact: contact, size: 48, isAnimated: false, showsOnlineDot: false)
                } else {
                    KAvatar(name: name, personID: personID, size: 48, animated: false)
                }
            }
            .overlay(Circle().stroke(Color(hex: "C084FC"), lineWidth: 2).padding(-3))
            Text(name)
                .font(.caption2)
                .foregroundStyle(Color(hex: "F3F4F6"))
                .lineLimit(1)
                .frame(width: 68)
        }
    }

    private func feedCard(_ item: KodeFeedItem) -> some View {
        let decoded = CommunityCardWire.decode(item.caption)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                storyAvatar(name: model.shownFeedName(authorID: item.authorID, stored: item.authorName), personID: item.authorID, size: 32)
                Text(model.shownFeedName(authorID: item.authorID, stored: item.authorName))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: "F3F4F6"))
            }
            if let data = item.imageJPEG, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 180)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if !decoded.caption.isEmpty {
                Text(decoded.caption)
                    .font(.subheadline)
                    .foregroundStyle(Color(hex: "F3F4F6"))
            }
            if let card = decoded.card {
                CommunityCardActionRow(card: card, authorID: item.authorID)
            }
            Button(item.liked ? "Sparklandı" : "Sparkla") { model.sparkFeed(item) }
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color(hex: "C084FC"))
        }
        .padding(12)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func worldCard(_ story: WorldStory) -> some View {
        let decoded = CommunityCardWire.decode(story.caption)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                storyAvatar(name: model.shownFeedName(authorID: story.authorID, stored: story.authorName), personID: story.authorID, size: 32)
                Text(model.shownFeedName(authorID: story.authorID, stored: story.authorName))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: "F3F4F6"))
            }
            if !decoded.caption.isEmpty {
                Text(decoded.caption)
                    .font(.subheadline)
                    .foregroundStyle(Color(hex: "F3F4F6"))
            }
            if let card = decoded.card {
                CommunityCardActionRow(card: card, authorID: story.authorID)
            }
            Button {
                model.worldViewerStartAuthorID = story.authorID
                model.showWorldViewer = true
            } label: {
                Text("Hikâyeyi aç")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Color(hex: "2DD4BF"))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private func storyAvatar(name: String, personID: String, size: CGFloat) -> some View {
        if let contact = model.contacts.first(where: { $0.id == personID }) {
            ContactAvatarView(contact: contact, size: size, isAnimated: false, showsOnlineDot: false)
        } else {
            KAvatar(name: name, personID: personID, size: size, animated: false)
        }
    }

    private func apply(_ requested: String?) {
        guard let requested else { return }
        switch requested {
        case "studyo": pane = .studyo
        case "magaza": pane = .magaza
        case "gorevler": pane = .gorevler
        case "yardimci": pane = .yardimci
        default: pane = .akis
        }
        model.worldHubRequestedTab = nil
    }
}
