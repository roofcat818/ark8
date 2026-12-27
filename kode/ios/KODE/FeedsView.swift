import SwiftUI
import UIKit
import KODECore

struct FeedItemDTO: Codable, Identifiable, Equatable {
    var id: String
    var source: String
    var title: String
    var author: String
    var videoUrl: String
    var embedUrl: String
    var playerUrl: String?
    var directStreamUrl: String?
    var thumbnailUrl: String
    var publishedAt: String
    var category: String
    var isShort: Bool

    var card: FeedVideoCard {
        FeedVideoCard(
            videoId: id,
            source: source,
            title: title,
            author: author,
            embedUrl: embedUrl,
            videoUrl: directStreamUrl ?? videoUrl,
            thumbnailUrl: thumbnailUrl,
            playerUrl: playerUrl ?? ""
        )
    }
}

struct FeedsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var category = "all"
    @State private var items: [FeedItemDTO] = []
    @State private var loading = false
    @State private var showAdd = false
    @State private var sourceDraft = ""
    @State private var shareItem: FeedItemDTO?
    @State private var selectedContacts: Set<String> = []
    @State private var page = 0
    @State private var skipToast = false

    private let categories = ["all", "gaming", "tech", "music", "science", "comedy"]

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                overlayBar
                if items.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Text(model.t("tab.feeds"))
                            .font(.title2.weight(.semibold))
                        Text(loading ? model.t("feeds.loading") : model.t("feeds.empty"))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .foregroundStyle(.white)
                    Spacer()
                } else {
                    TabView(selection: $page) {
                        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                            feedPage(item, index: index)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .padding(.bottom, 8)
                }
            }
            if skipToast {
                VStack {
                    Spacer()
                    Text("Bu video bölgede oynatılamıyor, sonrakine geçiliyor")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.72))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                        .padding(.bottom, 28)
                }
            }
        }
        .task { await reload() }
        .onChange(of: category) { _, _ in
            FeedPlayback.stopAll()
            Task { await reload() }
        }
        .onDisappear {
            FeedPlayback.stopAll()
        }
        .sheet(isPresented: $showAdd) { addSourceSheet }
        .sheet(item: $shareItem) { item in
            contactPicker(for: item)
        }
    }

    private var overlayBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(model.t("common.close")) {
                    FeedPlayback.stopAll()
                    if let item = items[safe: page] {
                        model.miniPlayer = item.card
                    }
                    dismiss()
                }
                .foregroundStyle(.white)
                Text(model.t("tab.feeds"))
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if category != "all" {
                    Button(model.t("feeds.add")) { showAdd = true }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(model.palette.accent)
                        .foregroundStyle(model.palette.onAccent)
                        .clipShape(Capsule())
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories, id: \.self) { key in
                        Button(model.t("feeds.\(key)")) { category = key }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(category == key ? model.palette.accent : Color.white.opacity(0.12))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(Color.black.opacity(0.72))
    }

    private func feedPage(_ item: FeedItemDTO, index: Int) -> some View {
        ZStack(alignment: .bottom) {
            KodeVideoPlayerView(card: item.card, fillsScreen: false, isActive: page == index) {
                skipFailed()
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(item.author)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer(minLength: 12)
                VStack(spacing: 14) {
                    feedAction(icon: "paperplane.fill", label: model.t("feeds.send.short"), crimson: true) {
                        selectedContacts = []
                        shareItem = item
                    }
                    feedAction(icon: sourceIcon(item.source), label: sourceLabel(item.source), crimson: false) {
                        if let url = URL(string: item.videoUrl) {
                            UIApplication.shared.open(url)
                        }
                    }
                    feedAction(icon: "pip.enter", label: "PiP", crimson: false) {
                        FeedPlayback.stopAll()
                        model.miniPlayer = item.card
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
    }

    private func skipFailed() {
        skipToast = true
        if page + 1 < items.count {
            page += 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { skipToast = false }
    }

    private func sourceLabel(_ source: String) -> String {
        switch source {
        case "dailymotion": return "Dailymotion"
        case "archive": return "Archive.org"
        case "peertube": return "PeerTube"
        default: return "YouTube"
        }
    }

    private func sourceIcon(_ source: String) -> String {
        switch source {
        case "dailymotion": return "play.tv.fill"
        case "archive": return "building.columns.fill"
        case "peertube": return "play.circle.fill"
        default: return "play.rectangle.fill"
        }
    }

    private func feedAction(icon: String, label: String, crimson: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(crimson ? model.palette.accent : Color.white.opacity(0.18))
                    .clipShape(Circle())
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
    }

    private var addSourceSheet: some View {
        NavigationStack {
            Form {
                TextField(model.t("feeds.add.placeholder"), text: $sourceDraft)
                Button(model.t("feeds.add")) {
                    Task { await addSource() }
                }
            }
            .navigationTitle(model.t("feeds.add"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.t("common.close")) { showAdd = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func contactPicker(for item: FeedItemDTO) -> some View {
        NavigationStack {
            List(model.contacts.filter { !$0.blocked }) { contact in
                Button {
                    if selectedContacts.contains(contact.id) {
                        selectedContacts.remove(contact.id)
                    } else {
                        selectedContacts.insert(contact.id)
                    }
                } label: {
                    HStack {
                        Text(contact.shownName)
                        Spacer()
                        if selectedContacts.contains(contact.id) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(model.palette.accent)
                        }
                    }
                }
            }
            .navigationTitle(model.t("feeds.send"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.t("common.close")) { shareItem = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.t("chat.send")) {
                        for id in selectedContacts {
                            if let contact = model.contacts.first(where: { $0.id == id }) {
                                model.sendFeedVideo(item.card, to: contact)
                            }
                        }
                        shareItem = nil
                    }
                    .disabled(selectedContacts.isEmpty)
                }
            }
        }
    }

    private func reload() async {
        loading = true
        defer { loading = false }
        items = await model.fetchFeeds(category: category)
        page = 0
    }

    private func addSource() async {
        let trimmed = sourceDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if await model.addFeedSource(trimmed) {
            sourceDraft = ""
            showAdd = false
            await reload()
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
