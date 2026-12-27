import SwiftUI
import PhotosUI
import KODECore

struct KodeFeedView: View {
    @EnvironmentObject var model: AppModel
    @State private var pickerItem: PhotosPickerItem?
    @State private var caption = ""
    @State private var asStory = false
    @State private var selected: KodeFeedItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KODESpace.md) {
                    stories
                    composer
                    if model.feedItems.filter({ !$0.isExpired }).isEmpty {
                        KODEEmptyState(
                            icon: "rectangle.stack",
                            title: "Akış henüz boş",
                            detail: "Yalnızca arkadaşların görür. Hikâyeler 12 saat, gönderiler 24 saat sonra silinir."
                        )
                    } else {
                        ForEach(model.feedItems.filter { !$0.isExpired }) { item in
                            feedCard(item)
                        }
                    }
                }
                .padding(KODESpace.md)
            }
            .background(model.palette.background)
            .navigationTitle("KODE Feed")
            .kodeHeaderChrome()
            .refreshable { await model.refreshFeed() }
            .sheet(item: $selected) { item in
                FeedDetailSheet(item: item)
            }
        }
        .task { await model.refreshFeed() }
    }

    private var stories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KODESpace.sm) {
                ForEach(model.feedItems.filter { $0.kind == "story" && !$0.isExpired }) { story in
                    Button { selected = story } label: {
                        VStack(spacing: 6) {
                            Circle()
                                .stroke(model.palette.accent, lineWidth: 2)
                                .frame(width: 62, height: 62)
                                .overlay(Text(String(story.authorName.prefix(1))).font(.headline))
                            Text(story.authorName)
                                .font(KODEType.micro)
                                .foregroundStyle(model.palette.secondary)
                                .lineLimit(1)
                                .frame(width: 68)
                            Text(FeedTTLLabel.text(kind: "story", expiresAt: story.expiresAt))
                                .font(.system(size: 10))
                                .foregroundStyle(model.palette.secondary)
                                .frame(width: 72)
                        }
                    }
                }
            }
        }
    }

    private var composer: some View {
        KODECard {
            VStack(alignment: .leading, spacing: KODESpace.sm) {
                TextField("Ne paylaşmak istersin?", text: $caption, axis: .vertical)
                Toggle("Hikâye (12 saat)", isOn: $asStory)
                HStack {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Fotoğraf", systemImage: "photo")
                    }
                    Spacer()
                    Button("Paylaş") {
                        Task {
                            var jpeg: Data?
                            if let pickerItem, let data = try? await pickerItem.loadTransferable(type: Data.self) {
                                jpeg = MediaSanitizer.stripEXIF(from: data)
                            }
                            await model.publishFeed(caption: caption, imageJPEG: jpeg, story: asStory)
                            caption = ""
                            pickerItem = nil
                        }
                    }
                    .disabled(caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pickerItem == nil)
                }
            }
        }
    }

    private func feedCard(_ item: KodeFeedItem) -> some View {
        KODECard {
            VStack(alignment: .leading, spacing: KODESpace.sm) {
                HStack {
                    Text(item.authorName).font(KODEType.headline)
                    Spacer()
                    Text(FeedTTLLabel.text(kind: item.kind, expiresAt: item.expiresAt))
                        .font(KODEType.micro)
                        .foregroundStyle(model.palette.secondary)
                }
                if let data = item.imageJPEG, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxHeight: 280)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: KODERadius.sm, style: .continuous))
                }
                if !item.caption.isEmpty {
                    Text(item.caption).foregroundStyle(model.palette.text)
                }
                HStack(spacing: KODESpace.md) {
                    Button(item.liked ? "Beğenildi" : "Beğen") { model.likeFeed(item) }
                    Button("Yorum") { selected = item }
                    Spacer()
                    Text("\(item.viewCount) görüntüleme")
                        .font(KODEType.micro)
                        .foregroundStyle(model.palette.secondary)
                }
                .font(KODEType.caption)
            }
        }
        .onAppear { model.markFeedViewed(item) }
    }
}

struct FeedDetailSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: KodeFeedItem
    @State private var comment = ""

    var live: KodeFeedItem { model.feedItems.first(where: { $0.id == item.id }) ?? item }

    var body: some View {
        NavigationStack {
            List {
                Text(live.caption)
                ForEach(live.comments) { row in
                    VStack(alignment: .leading) {
                        Text(row.authorName).font(.caption.weight(.semibold))
                        Text(row.text)
                    }
                }
                HStack {
                    TextField("Yorum yaz", text: $comment)
                    Button("Gönder") {
                        model.commentFeed(live, text: comment)
                        comment = ""
                    }
                }
            }
            .navigationTitle("Gönderi")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
        }
    }
}
