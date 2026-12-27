import SwiftUI
import PhotosUI
import KODECore

struct KodeFeedView: View {
    @EnvironmentObject var model: AppModel
    @State private var selected: KodeFeedItem?
    @State private var showShareSheet = false
    @State private var showNewPost = false
    @State private var showStoryCreator = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KODESpace.md) {
                    stories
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
            .kodeHeaderChrome { showShareSheet = true }
            .refreshable { await model.refreshFeed() }
            .sheet(item: $selected) { item in
                FeedDetailSheet(item: item)
            }
            .sheet(isPresented: $showShareSheet) {
                FeedShareSheet(
                    onPost: {
                        showShareSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showNewPost = true }
                    },
                    onStory: {
                        showShareSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showStoryCreator = true }
                    }
                )
                .presentationDetents([.height(248)])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showNewPost) {
                NewPostView()
            }
            .fullScreenCover(isPresented: $showStoryCreator) {
                StoryCreatorView()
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
                            ZStack {
                                Circle()
                                    .stroke(model.palette.accent, lineWidth: 2)
                                    .frame(width: 62, height: 62)
                                if let data = story.imageJPEG, let image = UIImage(data: data) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 56, height: 56)
                                        .clipShape(Circle())
                                } else {
                                    Text(String(story.authorName.prefix(1))).font(.headline)
                                }
                            }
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

struct FeedShareSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var onPost: () -> Void
    var onStory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: KODESpace.md) {
            Text(FeedShareCopy.sheetTitle)
                .font(KODEType.headline)
                .foregroundStyle(model.palette.text)
            shareRow(title: FeedShareCopy.postOption, icon: "square.and.pencil", action: onPost)
            shareRow(title: FeedShareCopy.storyOption, icon: "circle.dashed", action: onStory)
            Text(FeedShareCopy.friendsOnly)
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
            Spacer(minLength: 0)
        }
        .padding(KODESpace.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(model.palette.background)
    }

    private func shareRow(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: KODESpace.sm) {
                Image(systemName: icon)
                    .foregroundStyle(model.palette.accent)
                    .frame(width: 28)
                Text(title)
                    .font(KODEType.body)
                    .foregroundStyle(model.palette.text)
                Spacer()
            }
            .padding(KODESpace.md)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
        }
    }
}

struct NewPostView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var photoJPEG: Data?
    @State private var showCamera = false
    @State private var publishing = false

    private var canShare: Bool {
        !publishing && (!caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || photoJPEG != nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KODESpace.md) {
                    HStack(spacing: KODESpace.sm) {
                        ProfileAvatarView(size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.profile.displayName.isEmpty ? model.kodeID : model.profile.displayName)
                                .font(KODEType.headline)
                                .foregroundStyle(model.palette.text)
                            Text(FeedShareCopy.friendsOnly)
                                .font(KODEType.caption)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                    TextField("Ne paylaşmak istersin?", text: $caption, axis: .vertical)
                        .font(KODEType.body)
                        .foregroundStyle(model.palette.text)
                        .lineLimit(4...10)
                    if let photoJPEG, let image = UIImage(data: photoJPEG) {
                        ZStack(alignment: .topTrailing) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 220)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                            Button {
                                self.photoJPEG = nil
                                pickerItem = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(.white, .black.opacity(0.55))
                            }
                            .padding(8)
                            .accessibilityLabel("Fotoğrafı kaldır")
                        }
                    }
                    HStack(spacing: KODESpace.md) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label(FeedShareCopy.photo, systemImage: "photo")
                        }
                        Button {
                            showCamera = true
                        } label: {
                            Label(FeedShareCopy.camera, systemImage: "camera")
                        }
                    }
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
                    Text(FeedShareCopy.postTTL)
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                }
                .padding(KODESpace.md)
            }
            .background(model.palette.background)
            .navigationTitle(FeedShareCopy.newPostTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FeedShareCopy.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(FeedShareCopy.share) {
                        publishing = true
                        Task {
                            let ok = await model.publishFeed(caption: caption, imageJPEG: photoJPEG, story: false)
                            publishing = false
                            if ok { dismiss() }
                        }
                    }
                    .disabled(!canShare)
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: pickerItem) { _, item in
                Task {
                    guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                    photoJPEG = MediaSanitizer.stripEXIF(from: data)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker(allowsEditing: false) { data in
                    photoJPEG = MediaSanitizer.stripEXIF(from: data)
                }
                .ignoresSafeArea()
            }
        }
    }
}

struct StoryCreatorView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItem: PhotosPickerItem?
    @State private var photoJPEG: Data?
    @State private var overlay = ""
    @State private var editingOverlay = false
    @State private var showCamera = false
    @State private var publishing = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let photoJPEG, let image = UIImage(data: photoJPEG) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
                if editingOverlay || !overlay.isEmpty {
                    TextField(FeedShareCopy.overlayPlaceholder, text: $overlay, axis: .vertical)
                        .font(.system(size: 28, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.55), radius: 4)
                        .padding(.horizontal, 28)
                }
            } else {
                VStack(spacing: KODESpace.md) {
                    Text(FeedShareCopy.storyTitle)
                        .font(KODEType.title)
                        .foregroundStyle(.white)
                    Text(FeedShareCopy.friendsOnly)
                        .font(KODEType.caption)
                        .foregroundStyle(.white.opacity(0.7))
                    HStack(spacing: KODESpace.lg) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label(FeedShareCopy.photo, systemImage: "photo")
                        }
                        Button { showCamera = true } label: {
                            Label(FeedShareCopy.camera, systemImage: "camera")
                        }
                    }
                    .font(KODEType.headline)
                    .foregroundStyle(model.palette.accent)
                }
            }
            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(12)
                            .background(.black.opacity(0.35))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Kapat")
                    Spacer()
                    if photoJPEG != nil {
                        Button {
                            editingOverlay = true
                        } label: {
                            Text(FeedShareCopy.overlayPlaceholder)
                                .font(.headline)
                                .foregroundStyle(.white)
                                .padding(12)
                                .background(.black.opacity(0.35))
                                .clipShape(Circle())
                        }
                        .accessibilityLabel("Yazı ekle")
                    }
                }
                .padding(.horizontal, KODESpace.md)
                .padding(.top, KODESpace.sm)
                Spacer()
                VStack(spacing: KODESpace.sm) {
                    if photoJPEG != nil {
                        HStack(spacing: KODESpace.lg) {
                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Label(FeedShareCopy.photo, systemImage: "photo")
                            }
                            Button { showCamera = true } label: {
                                Label(FeedShareCopy.camera, systemImage: "camera")
                            }
                        }
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(.white)
                    }
                    Text(FeedShareCopy.storyTTL)
                        .font(KODEType.caption)
                        .foregroundStyle(.white.opacity(0.8))
                    Button {
                        publishing = true
                        Task {
                            guard let photoJPEG,
                                  let rendered = MediaSanitizer.storyJPEG(from: photoJPEG, overlay: overlay) else {
                                publishing = false
                                return
                            }
                            let ok = await model.publishFeed(caption: overlay, imageJPEG: rendered, story: true)
                            publishing = false
                            if ok { dismiss() }
                        }
                    } label: {
                        Text(FeedShareCopy.share)
                            .font(.headline)
                            .foregroundStyle(model.palette.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(photoJPEG == nil || publishing ? model.palette.accent.opacity(0.4) : model.palette.accent)
                            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                    }
                    .disabled(photoJPEG == nil || publishing)
                    .padding(.horizontal, KODESpace.lg)
                }
                .padding(.bottom, KODESpace.lg)
            }
        }
        .onChange(of: pickerItem) { _, item in
            Task {
                guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                photoJPEG = MediaSanitizer.stripEXIF(from: data)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(allowsEditing: false) { data in
                photoJPEG = MediaSanitizer.stripEXIF(from: data)
            }
            .ignoresSafeArea()
        }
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
