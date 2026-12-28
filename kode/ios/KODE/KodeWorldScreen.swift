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
        }
        .padding(.horizontal, 16)
    }

    private var panes: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(WorldPane.allCases, id: \.self) { item in
                    Button {
                        pane = item
                    } label: {
                        Text(item.rawValue)
                            .font(.caption.weight(.bold))
                            .kodeFitLabel()
                            .foregroundStyle(pane == item ? Color(hex: "2DD4BF") : Color(hex: "A1A7B5"))
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(pane == item ? Color(hex: "112A2B") : Color(hex: "101218"))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var akis: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    scopeChip("Arkadaşlar", on: !kworld) { kworld = false }
                    scopeChip("K-WORLD", on: kworld) { kworld = true }
                    Spacer()
                    Button("Paylaş") { model.showFeedCreateSheet = true }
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
                if kworld {
                    ForEach(model.worldStories) { story in
                        Button {
                            model.worldViewerStartAuthorID = story.authorID
                            model.showWorldViewer = true
                        } label: {
                            storyBubble(name: story.authorName, personID: story.authorID)
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                } else {
                    ForEach(model.feedItems.filter { $0.kind == "story" && !$0.isExpired }) { item in
                        storyBubble(name: item.authorName, personID: item.authorID)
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

    private func storyBubble(name: String, personID: String) -> some View {
        VStack(spacing: 4) {
            KAvatar(name: name, personID: personID, size: 44, animated: false, staticRender: true)
                .overlay(Circle().stroke(Color(hex: "C084FC"), lineWidth: 2).padding(-3))
            Text(name)
                .font(.caption2)
                .foregroundStyle(Color(hex: "F3F4F6"))
                .lineLimit(1)
                .frame(width: 64)
        }
    }

    private func feedCard(_ item: KodeFeedItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.authorName)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color(hex: "F3F4F6"))
            if let data = item.imageJPEG, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 180)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Text(item.visibleCaption)
                .font(.subheadline)
                .foregroundStyle(Color(hex: "F3F4F6"))
            Button(item.liked ? "Sparklandı" : "Sparkla") { model.sparkFeed(item) }
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color(hex: "C084FC"))
        }
        .padding(12)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func worldCard(_ story: WorldStory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(story.authorName)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color(hex: "F3F4F6"))
            Text(story.visibleCaption)
                .font(.subheadline)
                .foregroundStyle(Color(hex: "F3F4F6"))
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
