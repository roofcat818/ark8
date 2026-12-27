import SwiftUI
import PhotosUI
import KODECore

struct KodeFeedView: View {
    @EnvironmentObject var model: AppModel
    @State private var selected: KodeFeedItem?
    @State private var likesItem: KodeFeedItem?
    @State private var showShareSheet = false
    @State private var showNewPost = false
    @State private var showStoryCreator = false
    @State private var showActivity = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: KODESpace.md) {
                    Color.clear.frame(height: 1).id("feed-top")
                    stories
                    let posts = model.feedItems.filter { $0.kind != "story" && !$0.isExpired }
                    KODESectionHeader(title: "Gönderiler")
                    if model.feedLoading {
                        KODESkeletonRows()
                    } else if posts.isEmpty {
                        KODEEmptyState(
                            icon: "rectangle.stack",
                            title: "Akış henüz boş",
                            detail: "Yalnızca arkadaşların görür. İlk gönderini paylaş.",
                            actionTitle: "Paylaş",
                            action: { showShareSheet = true }
                        )
                    } else {
                        ForEach(posts) { item in
                            feedCard(item)
                        }
                    }
                }
                .padding(KODESpace.md)
            }
            .modifier(KODEScrollTopReader(proxy: proxy, anchor: "feed-top"))
            .kodeScrollChrome()
            }
            .background(model.palette.background.ignoresSafeArea())
            .kodeReadableWidth()
            .navigationTitle("Akış")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: model.showFeedActivity) { _, open in
                if open { showActivity = true; model.showFeedActivity = false }
            }
            .sheet(isPresented: $showActivity) {
                FeedActivityView()
            }
            .overlay(alignment: .bottomTrailing) {
                Button { showShareSheet = true } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(model.palette.onAccent)
                        .frame(width: 56, height: 56)
                        .background(model.palette.accent)
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
                }
                .padding(.trailing, 18)
                .padding(.bottom, 18)
                .accessibilityLabel("Paylaş")
            }
            .refreshable { await model.refreshFeed() }
            .fullScreenCover(item: $selected) { item in
                StoryViewer(startID: item.id)
            }
            .sheet(item: $likesItem) { item in
                FeedLikesSheet(item: item)
                    .presentationDetents([.medium, .large])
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
        .onAppear { Task { await model.refreshFeed() } }
        .onChange(of: model.selectedTab) { _, tab in
            if tab == 2 { Task { await model.refreshFeed() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("kode.openFeed"))) { note in
            guard let id = note.object as? String,
                  let item = model.feedItems.first(where: { $0.id == id }) else { return }
            if item.kind == "story" { selected = item }
        }
    }

    private var stories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KODESpace.sm) {
                Button {
                    if let own = model.feedItems.first(where: { $0.kind == "story" && !$0.isExpired && $0.authorID == model.kodeID }) {
                        selected = own
                    } else {
                        showStoryCreator = true
                    }
                } label: {
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottomTrailing) {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(model.palette.hairline, lineWidth: 2)
                                .frame(width: 62, height: 62)
                                .overlay {
                                    if let own = model.feedItems.first(where: { $0.kind == "story" && !$0.isExpired && $0.authorID == model.kodeID }),
                                       let data = own.imageJPEG, let image = UIImage(data: data) {
                                        Image(uiImage: image).resizable().scaledToFill().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    } else if let image = model.profileImage() {
                                        Image(uiImage: image).resizable().scaledToFill().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    } else {
                                        Text(String(model.ownFeedAuthorName().prefix(1))).font(.headline)
                                    }
                                }
                            Button { showStoryCreator = true } label: {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(model.palette.accent)
                                    .background(Circle().fill(model.palette.background))
                            }
                            .buttonStyle(KODEPressButtonStyle())
                        }
                        Text("Sen")
                            .font(KODEType.micro)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                ForEach(model.feedItems.filter { $0.kind == "story" && !$0.isExpired && $0.authorID != model.kodeID }) { story in
                    Button {
                        model.markStorySeen(story.id)
                        model.markFeedViewed(story)
                        selected = story
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .stroke(model.seenStoryIDs.contains(story.id) ? model.palette.hairline : Color(hex: "6EE7A8"), lineWidth: model.seenStoryIDs.contains(story.id) ? 1 : 2)
                                    .frame(width: 62, height: 62)
                                if let data = story.imageJPEG, let image = UIImage(data: data) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 56, height: 56)
                                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                } else {
                                    Text(String(story.authorName.prefix(1))).font(.headline)
                                }
                            }
                            Text(story.authorName)
                                .font(KODEType.micro)
                                .foregroundStyle(model.palette.secondary)
                                .lineLimit(1)
                                .frame(width: 68)
                            Text(FeedTTLLabel.text(kind: story.kind, expiresAt: story.expiresAt))
                                .font(KODEType.micro)
                                .foregroundStyle(Color(hex: "F5B544"))
                                .lineLimit(1)
                                .frame(width: 68)
                        }
                    }
                }
            }
        }
    }

    private func feedCard(_ item: KodeFeedItem) -> some View {
        KODECard {
            VStack(alignment: .leading, spacing: KODESpace.sm) {
                HStack(spacing: 10) {
                    FeedAuthorAvatar(item: item, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.shownFeedName(authorID: item.authorID, stored: item.authorName)).font(KODEType.headline).foregroundStyle(model.palette.text)
                        Text(FeedTTLLabel.text(kind: item.kind, expiresAt: item.expiresAt))
                            .font(KODEType.micro)
                            .foregroundStyle(Color(hex: "F5B544"))
                    }
                    Spacer()
                    Menu {
                        if item.authorID == model.kodeID {
                            Button("Sil", role: .destructive) { model.deleteFeedItem(item) }
                        }
                        Button("Link kopyala") {
                            UIPasteboard.general.string = "kode://feed/\(item.id)"
                            model.toast = "Kopyalandı"
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(model.palette.secondary)
                            .frame(width: 32, height: 32)
                    }
                }
                if let data = item.imageJPEG, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 240)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                }
                if !item.caption.isEmpty {
                    Text(item.caption).font(KODEType.body).foregroundStyle(model.palette.text)
                }
                HStack(spacing: 18) {
                    Button {
                        model.likeFeed(item)
                    } label: {
                        Label(item.liked ? "Beğenildi" : "Beğen", systemImage: item.liked ? "heart.fill" : "heart")
                    }
                    Button {
                        likesItem = item
                        Task { await model.refreshFeedReactions(item) }
                    } label: {
                        Text("\((model.feedItems.first(where: { $0.id == item.id })?.likeCount) ?? 0) beğeni")
                    }
                    if item.authorID != model.kodeID {
                        Button {
                            model.messageAuthor(about: item)
                        } label: {
                            Label("Mesaj gönder", systemImage: "paperplane")
                        }
                    }
                    Spacer()
                }
                .font(KODEType.caption)
                .foregroundStyle(item.liked ? model.palette.accent : model.palette.text)
            }
        }
        .onAppear {
            model.markFeedViewed(item)
            Task { await model.refreshFeedReactions(item) }
        }
    }
}

struct FeedAuthorAvatar: View {
    @EnvironmentObject var model: AppModel
    let item: KodeFeedItem
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let image = model.feedAuthorImage(item) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                KAvatar(name: model.shownFeedName(authorID: item.authorID, stored: item.authorName), size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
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
            KCloseButton()
                .font(KODEType.headline)
                .foregroundStyle(model.palette.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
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
    @State private var publishError: String?
    @State private var photoRotation = 0
    @State private var photoScale: CGFloat = 1
    @FocusState private var captionFocused: Bool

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
                            Text(model.ownFeedAuthorName())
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
                        .focused($captionFocused)
                        .lineLimit(3...8)
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture { captionFocused = true }
                    if let photoJPEG, let image = UIImage(data: photoJPEG) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .frame(maxHeight: 280)
                            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                        HStack(spacing: 8) {
                            ForEach(["1:1", "4:5", "Orijinal"], id: \.self) { ratio in
                                Button(ratio) { photoScale = 1 }
                                    .font(KODEType.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(model.palette.elevated)
                                    .clipShape(Capsule())
                            }
                            Spacer()
                            Button("Kaldır") {
                                self.photoJPEG = nil
                                pickerItem = nil
                            }
                            .font(KODEType.caption.weight(.semibold))
                        }
                        .foregroundStyle(model.palette.accent)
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
                    if publishing {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Gönderi yükleniyor…")
                                .font(KODEType.caption)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                    if let publishError {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(publishError)
                                .font(KODEType.caption)
                                .foregroundStyle(model.palette.danger)
                            Button("Yeniden dene") { sharePost() }
                                .font(KODEType.caption.weight(.semibold))
                                .foregroundStyle(model.palette.accent)
                        }
                    }
                }
                .padding(KODESpace.md)
            }
            .background(model.palette.background)
            .navigationTitle(FeedShareCopy.newPostTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(FeedShareCopy.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(publishing ? "Yükleniyor" : FeedShareCopy.share) {
                        sharePost()
                    }
                    .disabled(!canShare)
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: pickerItem) { _, item in
                Task {
                    guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                    photoJPEG = MediaSanitizer.feedJPEG(from: data) ?? MediaSanitizer.stripEXIF(from: data)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker(allowsEditing: false) { data in
                    photoJPEG = MediaSanitizer.feedJPEG(from: data) ?? MediaSanitizer.stripEXIF(from: data)
                }
                .ignoresSafeArea()
            }
            .onAppear { captionFocused = true }
        }
    }

    private func sharePost() {
        guard canShare else { return }
        publishing = true
        publishError = nil
        Task {
            let rendered = renderedPostPhoto()
            let ok = await model.publishFeed(caption: caption, imageJPEG: rendered, story: false)
            publishing = false
            if ok {
                dismiss()
            } else {
                publishError = model.toast ?? "Gönderi yüklenemedi. Yeniden deneyin."
            }
        }
    }

    private func renderedPostPhoto() -> Data? {
        guard let photoJPEG, let image = UIImage(data: photoJPEG) else { return photoJPEG }
        if photoRotation == 0, photoScale == 1 { return photoJPEG }
        let radians = CGFloat(photoRotation) * .pi / 180
        let rotated = abs(photoRotation % 180) == 90
        let size = rotated ? CGSize(width: image.size.height, height: image.size.width) : image.size
        let renderer = UIGraphicsImageRenderer(size: size)
        let rendered = renderer.image { ctx in
            ctx.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            ctx.cgContext.rotate(by: radians)
            ctx.cgContext.scaleBy(x: photoScale, y: photoScale)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2, width: image.size.width, height: image.size.height))
        }
        return MediaSanitizer.feedJPEG(from: rendered.jpegData(compressionQuality: 0.86) ?? photoJPEG) ?? photoJPEG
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
    @State private var publishError: String?
    @State private var fillScreen = false
    @State private var scale: CGFloat = 1
    @State private var rotation: Angle = .zero
    @State private var offset: CGSize = .zero
    @State private var fontName = "AvenirNext-DemiBold"
    @State private var colorIndex = 0
    @State private var textSize: CGFloat = 28
    @State private var textOffset: CGSize = .zero
    @State private var textScale: CGFloat = 1
    @State private var textRotation: Angle = .zero
    @State private var textDragStart: CGSize = .zero
    @State private var stickers: [StorySticker] = []
    @State private var showStickers = false
    private var textColor: Color { colors[colorIndex] }

    private let fonts = ["AvenirNext-DemiBold", "Georgia-Bold", "Menlo-Bold", "Noteworthy-Bold", "HelveticaNeue-Medium"]
    private let colors: [Color] = [.white, Color(red: 0.89, green: 0.64, blue: 0.23), .black, .pink, .cyan]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let photoJPEG, let image = UIImage(data: photoJPEG) {
                GeometryReader { geo in
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: fillScreen ? .fill : .fit)
                        .scaleEffect(scale)
                        .rotationEffect(rotation)
                        .offset(offset)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .gesture(dragGesture.simultaneously(with: magnifyGesture))
                }
                .ignoresSafeArea()
                if editingOverlay || !overlay.isEmpty {
                    Group {
                        if editingOverlay {
                            TextField("Yazı", text: $overlay, axis: .vertical)
                        } else {
                            Text(overlay)
                        }
                    }
                    .font(.custom(fontName, size: textSize * textScale))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(textColor)
                    .shadow(color: .black.opacity(0.55), radius: 4)
                    .padding(.horizontal, 28)
                    .contentShape(Rectangle())
                    .rotationEffect(textRotation)
                    .offset(textOffset)
                    .highPriorityGesture(textDrag.simultaneously(with: textMagnify).simultaneously(with: textRotate))
                    .onTapGesture { editingOverlay = true }
                }
                ForEach($stickers) { $sticker in
                    Image(systemName: sticker.symbol)
                        .font(.system(size: 42 * sticker.scale, weight: .bold))
                        .foregroundStyle(model.palette.accent)
                        .rotationEffect(sticker.rotation)
                        .offset(sticker.offset)
                        .contentShape(Rectangle())
                        .highPriorityGesture(stickerGesture($sticker))
                }
            } else {
                VStack(spacing: KODESpace.md) {
                    Image(systemName: "circle.dashed")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(model.palette.accent)
                    Text("Hikâye")
                        .font(KODEType.title)
                        .foregroundStyle(.white)
                    Text("Bir fotoğraf seç veya çek. Yalnızca arkadaşların görür.")
                        .font(KODEType.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                    HStack(spacing: KODESpace.lg) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("Fotoğraf", systemImage: "photo")
                        }
                        Button { showCamera = true } label: {
                            Label("Kamera", systemImage: "camera")
                        }
                    }
                    .font(KODEType.headline)
                    .foregroundStyle(model.palette.accent)
                }
                .padding(.horizontal, 28)
            }

            VStack(spacing: 0) {
                if photoJPEG != nil, editingOverlay {
                    storyTools
                }
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.55))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Kapat")
                    Spacer()
                    if photoJPEG != nil {
                        tool("Aa") { editingOverlay = true }
                        tool("star.fill") { showStickers = true }
                        tool(fillScreen ? "Sığdır" : "Doldur") { fillScreen.toggle() }
                        tool("rotate.right") { rotation += .degrees(90) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                Spacer()
                    .allowsHitTesting(false)
            }
            .allowsHitTesting(true)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if photoJPEG != nil, !editingOverlay {
                Button(action: shareStory) {
                    Text(publishing ? "Yükleniyor" : "Hikayende paylaş")
                        .font(.headline)
                        .foregroundStyle(model.palette.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(model.palette.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                .background(Color.black.opacity(0.35))
            }
        }
        .sheet(isPresented: $showStickers) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 16) {
                    ForEach(KODEStickers.all, id: \.1) { item in
                        Button {
                            stickers.append(StorySticker(symbol: item.1))
                            showStickers = false
                        } label: {
                            VStack {
                                Image(systemName: item.1).font(.title)
                                Text(item.0).font(.caption2)
                            }
                            .foregroundStyle(model.palette.text)
                            .frame(width: 72, height: 72)
                            .background(model.palette.elevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                .padding(16)
            }
            .background(model.palette.background)
            .presentationDetents([.medium])
        }
        .onChange(of: pickerItem) { _, item in
            Task {
                guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                photoJPEG = MediaSanitizer.feedJPEG(from: data, maxSide: 1600, maxBytes: 900_000) ?? data
                scale = 1
                rotation = .zero
                offset = .zero
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(allowsEditing: false) { data in
                photoJPEG = MediaSanitizer.feedJPEG(from: data, maxSide: 1600, maxBytes: 900_000) ?? data
            }
            .ignoresSafeArea()
        }
    }

    private var storyTools: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(fonts, id: \.self) { name in
                        Button(name.split(separator: "-").first.map(String.init) ?? name) { fontName = name }
                            .font(.custom(name, size: 14))
                            .foregroundStyle(fontName == name ? model.palette.accent : .white)
                    }
                }
                .padding(.horizontal, 16)
            }
            HStack(spacing: 12) {
                ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                    Button { colorIndex = index } label: {
                        Circle().fill(color).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(.white.opacity(colorIndex == index ? 1 : 0.2), lineWidth: 2))
                    }
                }
                Slider(value: $textSize, in: 18...48)
                    .tint(model.palette.accent)
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
        .background(.black.opacity(0.55))
    }

    private var editorChrome: some View {
        VStack(spacing: 10) {
            if publishing {
                HStack {
                    ProgressView().tint(.white)
                    Text("Hikâye yükleniyor…").foregroundStyle(.white)
                }
            }
            if let publishError {
                Text(publishError).font(.caption).foregroundStyle(.white)
                Button("Yeniden dene") { shareStory() }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
            }
            Button(action: shareStory) {
                Text(publishing ? "Yükleniyor" : "Hikayende paylaş")
                    .font(.headline)
                    .foregroundStyle(model.palette.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(publishing ? model.palette.accent.opacity(0.45) : model.palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .disabled(photoJPEG == nil || publishing)
            .padding(.horizontal, 20)
            Button("Vazgeç") { dismiss() }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .background(.black.opacity(0.45))
    }

    private func tool(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if title.contains(".") {
                    Image(systemName: title)
                } else {
                    Text(title).font(.caption.weight(.bold))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(.black.opacity(0.55))
            .clipShape(Capsule())
        }
    }

    private var textDrag: some Gesture {
        DragGesture()
            .onChanged { value in
                editingOverlay = false
                textOffset = CGSize(width: textDragStart.width + value.translation.width, height: textDragStart.height + value.translation.height)
            }
            .onEnded { _ in textDragStart = textOffset }
    }

    private var textMagnify: some Gesture {
        MagnificationGesture().onChanged { textScale = min(3, max(0.5, $0)) }
    }

    private var textRotate: some Gesture {
        RotationGesture().onChanged { textRotation = $0 }
    }

    private func stickerGesture(_ sticker: Binding<StorySticker>) -> some Gesture {
        DragGesture()
            .onChanged { sticker.wrappedValue.offset = CGSize(width: sticker.wrappedValue.dragStart.width + $0.translation.width, height: sticker.wrappedValue.dragStart.height + $0.translation.height) }
            .onEnded { _ in sticker.wrappedValue.dragStart = sticker.wrappedValue.offset }
            .simultaneously(with: MagnificationGesture().onChanged { sticker.wrappedValue.scale = min(3, max(0.5, $0)) })
            .simultaneously(with: RotationGesture().onChanged { sticker.wrappedValue.rotation = $0 })
    }

    private var dragGesture: some Gesture {
        DragGesture().onChanged { offset = $0.translation }
    }

    private var magnifyGesture: some Gesture {
        MagnificationGesture().onChanged { scale = min(4, max(0.6, $0)) }
    }

    private func shareStory() {
        guard let photoJPEG, !publishing else { return }
        publishing = true
        publishError = nil
        Task {
            let rendered = renderStory(photoJPEG) ?? photoJPEG
            let ok = await model.publishFeed(caption: overlay, imageJPEG: rendered, story: true)
            publishing = false
            if ok { dismiss() }
            else { publishError = model.toast ?? "Hikâye yüklenemedi. Yeniden deneyin." }
        }
    }

    private func renderStory(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let canvas = CGSize(width: 1080, height: 1920)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: canvas, format: format).image { _ in
            UIColor.black.setFill()
            UIRectFill(CGRect(origin: .zero, size: canvas))
            let imageSize = image.size
            let fit = min(canvas.width / imageSize.width, canvas.height / imageSize.height)
            let fill = max(canvas.width / imageSize.width, canvas.height / imageSize.height)
            let base = (fillScreen ? fill : fit) * scale
            let draw = CGSize(width: imageSize.width * base, height: imageSize.height * base)
            let origin = CGPoint(x: (canvas.width - draw.width) / 2 + offset.width, y: (canvas.height - draw.height) / 2 + offset.height)
            let ctx = UIGraphicsGetCurrentContext()
            ctx?.saveGState()
            ctx?.translateBy(x: canvas.width / 2, y: canvas.height / 2)
            ctx?.rotate(by: CGFloat(rotation.radians))
            ctx?.translateBy(x: -canvas.width / 2, y: -canvas.height / 2)
            image.draw(in: CGRect(origin: origin, size: draw))
            ctx?.restoreGState()
            let text = overlay.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont(name: fontName, size: textSize * textScale * 2) ?? UIFont.boldSystemFont(ofSize: textSize * textScale * 2),
                    .foregroundColor: UIColor(textColor),
                    .paragraphStyle: paragraph,
                ]
                let ctx = UIGraphicsGetCurrentContext()
                ctx?.saveGState()
                ctx?.translateBy(x: canvas.width / 2 + textOffset.width * 2, y: canvas.height * 0.48 + textOffset.height * 2)
                ctx?.rotate(by: CGFloat(textRotation.radians))
                (text as NSString).draw(in: CGRect(x: -canvas.width / 2 + 80, y: -80, width: canvas.width - 160, height: 220), withAttributes: attrs)
                ctx?.restoreGState()
            }
            for sticker in stickers {
                let ctx = UIGraphicsGetCurrentContext()
                ctx?.saveGState()
                ctx?.translateBy(x: canvas.width / 2 + sticker.offset.width * 2, y: canvas.height / 2 + sticker.offset.height * 2)
                ctx?.rotate(by: CGFloat(sticker.rotation.radians))
                let config = UIImage.SymbolConfiguration(pointSize: 84 * sticker.scale, weight: .bold)
                if let image = UIImage(systemName: sticker.symbol, withConfiguration: config)?.withTintColor(UIColor(model.palette.accent), renderingMode: .alwaysOriginal) {
                    image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2, width: image.size.width, height: image.size.height))
                }
                ctx?.restoreGState()
            }
        }
        return rendered.jpegData(compressionQuality: 0.78)
    }
}

struct StorySticker: Identifiable {
    var id = UUID()
    var symbol: String
    var offset: CGSize = .zero
    var dragStart: CGSize = .zero
    var scale: CGFloat = 1
    var rotation: Angle = .zero
}

struct StoryViewer: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let startID: String
    @State private var index = 0
    @State private var progress: CGFloat = 0
    @State private var paused = false
    @State private var dragDown: CGFloat = 0
    @State private var showAudience = false
    @State private var reply = ""
    @State private var showEmojiTray = false
    private let storyEmojis = ["😍", "🔥", "😂", "❤️"]

    private var stories: [KodeFeedItem] {
        model.feedItems.filter { $0.kind == "story" && !$0.isExpired }
    }

    private var live: KodeFeedItem? {
        guard stories.indices.contains(index) else { return stories.first }
        return stories[index]
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let live, let data = live.imageJPEG, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).onTapGesture { step(-1) }
                Color.clear.contentShape(Rectangle()).onTapGesture { step(1) }
            }
            .padding(.top, 80)
            .padding(.bottom, 90)
            VStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(stories.indices, id: \.self) { i in
                        GeometryReader { geo in
                            Capsule().fill(Color.white.opacity(0.28))
                            Capsule().fill(Color.white)
                                .frame(width: geo.size.width * (i < index ? 1 : (i == index ? progress : 0)))
                        }
                        .frame(height: 3)
                    }
                }
                .padding(.horizontal, 12)
                HStack {
                    if let live {
                        FeedAuthorAvatar(item: live, size: 28)
                        Text(model.shownFeedName(authorID: live.authorID, stored: live.authorName))
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").foregroundStyle(.white).frame(width: 36, height: 36)
                    }
                }
                .padding(.horizontal, 16)
                Spacer()
                HStack(spacing: 12) {
                    TextField("Yanıtla", text: $reply)
                        .padding(10)
                        .background(.white.opacity(0.14))
                        .clipShape(Capsule())
                        .foregroundStyle(.white)
                        .onSubmit {
                            guard let live else { return }
                            model.sendStoryEmoji(reply, about: live)
                            reply = ""
                        }
                    if live?.authorID != model.kodeID {
                        Button {
                            if let live { model.sparkStory(live) }
                        } label: {
                            Image(systemName: live?.liked == true ? "sparkle" : "sparkles")
                                .font(.title2)
                                .foregroundStyle(model.palette.accent)
                        }
                        .accessibilityLabel("Kıvılcım")
                        Button { showEmojiTray.toggle() } label: {
                            Image(systemName: "face.smiling")
                                .font(.title2)
                                .foregroundStyle(.white)
                        }
                        .accessibilityLabel("Emoji")
                    }
                    if live?.authorID == model.kodeID {
                        Button { showAudience = true } label: {
                            Image(systemName: "eye").foregroundStyle(.white)
                        }
                        Button("Sil", role: .destructive) {
                            if let live { model.deleteFeedItem(live) }
                            dismiss()
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 18)
            }
            if showEmojiTray, let live, live.authorID != model.kodeID {
                HStack(spacing: 18) {
                    ForEach(storyEmojis, id: \.self) { emoji in
                        Button {
                            model.sendStoryEmoji(emoji, about: live)
                            showEmojiTray = false
                        } label: {
                            Text(emoji)
                                .font(.system(size: 34))
                                .scaleEffect(showEmojiTray ? 1 : 0.6)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(.black.opacity(0.55))
                .clipShape(Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 86)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(KODEMotion.fade, value: showEmojiTray)
        .offset(y: dragDown)
        .gesture(
            DragGesture()
                .onChanged { if $0.translation.height > 0 { dragDown = $0.translation.height } }
                .onEnded { if $0.translation.height > 120 { dismiss() } else { dragDown = 0 } }
        )
        .onLongPressGesture(minimumDuration: 0.15, pressing: { paused = $0 }, perform: {})
        .onAppear {
            index = stories.firstIndex(where: { $0.id == startID }) ?? 0
            if let live { model.markFeedViewed(live) }
        }
        .task(id: index) {
            progress = 0
            if let live {
                model.markFeedViewed(live)
                await model.refreshFeedReactions(live)
            }
            while progress < 1, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 50_000_000)
                if !paused { progress += 0.01 }
            }
            if progress >= 1 { step(1) }
        }
        .sheet(isPresented: $showAudience) {
            if let live { StoryAudienceView(item: live) }
        }
    }

    private func step(_ delta: Int) {
        let next = index + delta
        if stories.indices.contains(next) {
            index = next
            progress = 0
        } else if delta > 0 {
            dismiss()
        }
    }
}

struct StoryAudienceView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: KodeFeedItem

    var body: some View {
        NavigationStack {
            List {
                Section(item.kind == "story" ? "Kıvılcım" : "Beğenenler") {
                    let likers = model.storyAudience[item.id]?.likers ?? []
                    if likers.isEmpty { Text(item.kind == "story" ? "Henüz kıvılcım yok" : "Henüz beğeni yok").foregroundStyle(model.palette.secondary).listRowBackground(model.palette.surface) }
                    ForEach(likers, id: \.self) { name in
                        Label(name, systemImage: item.kind == "story" ? "sparkles" : "heart.fill")
                            .listRowBackground(model.palette.surface)
                    }
                }
                Section("Görenler") {
                    let viewers = model.storyAudience[item.id]?.viewers ?? []
                    if viewers.isEmpty { Text("Henüz görüntüleme yok").foregroundStyle(model.palette.secondary).listRowBackground(model.palette.surface) }
                    ForEach(viewers, id: \.self) { name in
                        Label(name, systemImage: "eye")
                            .listRowBackground(model.palette.surface)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .listStyle(.insetGrouped)
            .task { await model.refreshFeedReactions(item) }
            .navigationTitle("Görüntüleyenler")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
    }
}

struct FeedLikesSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: KodeFeedItem

    var body: some View {
        NavigationStack {
            List {
                let likers = model.storyAudience[item.id]?.likers ?? []
                if likers.isEmpty {
                    Text("Henüz beğeni yok").foregroundStyle(model.palette.secondary)
                        .listRowBackground(model.palette.surface)
                }
                ForEach(likers, id: \.self) { name in
                    Label(name, systemImage: "heart.fill")
                        .listRowBackground(model.palette.surface)
                }
                Section("Görenler") {
                    let viewers = model.storyAudience[item.id]?.viewers ?? []
                    if viewers.isEmpty {
                        Text("Henüz görüntüleme yok").foregroundStyle(model.palette.secondary)
                            .listRowBackground(model.palette.surface)
                    }
                    ForEach(viewers, id: \.self) { name in
                        Label(name, systemImage: "eye")
                            .listRowBackground(model.palette.surface)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .listStyle(.insetGrouped)
            .navigationTitle("Görüntüleyenler")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .task { await model.refreshFeedReactions(item) }
        }
    }
}

struct FeedActivityView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var groups: [(String, [FeedActivityItem])] {
        Dictionary(grouping: model.feedActivity, by: \.postID)
            .map { ($0.key, $0.value) }
            .sorted { lhs, rhs in
                let leftUnread = lhs.1.contains { !$0.read }
                let rightUnread = rhs.1.contains { !$0.read }
                if leftUnread != rightUnread { return leftUnread && !rightUnread }
                return (lhs.1.first?.createdAt ?? .distantPast) > (rhs.1.first?.createdAt ?? .distantPast)
            }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    let missed = model.calls.filter(\.missed)
                    if groups.isEmpty && missed.isEmpty {
                        KODEEmptyState(
                            icon: "bell",
                            title: "Henüz bildirim yok",
                            detail: "Beğeniler, arkadaşlık istekleri ve cevapsız aramalar burada toplanır."
                        )
                    }
                    if !missed.isEmpty {
                        KODEGroupedCard(title: "Aramalar") {
                            ForEach(missed) { call in
                                Button {
                                    model.pendingOpenChatID = call.contactID
                                    model.selectedTab = 0
                                    dismiss()
                                } label: {
                                    KODEPersonRow(name: call.contactName, subtitle: "Sohbete gider")
                                }
                                .buttonStyle(KODEPressButtonStyle())
                                KODEHairline()
                            }
                        }
                    }
                    if !groups.isEmpty {
                        KODEGroupedCard(title: "Bildirimler") {
                            ForEach(groups, id: \.0) { postID, rows in
                                VStack(alignment: .leading, spacing: 8) {
                                    Button {
                                        model.markActivityRead(postID: postID)
                                        if rows.first?.kind == "friend" {
                                            model.selectedTab = 1
                                            dismiss()
                                        } else if rows.first?.kind == "alanInvite" || rows.first?.kind == "groupInvite" {
                                            if let actor = rows.first?.actorID {
                                                model.pendingOpenChatID = actor
                                                model.selectedTab = 0
                                            }
                                            dismiss()
                                        } else if let item = model.feedItems.first(where: { $0.id == postID }) {
                                            dismiss()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                                NotificationCenter.default.post(name: Notification.Name("kode.openFeed"), object: item.id)
                                            }
                                        }
                                    } label: {
                                        KODEPersonRow(
                                            name: rows.first?.actorName ?? "KODE",
                                            subtitle: "\(activityTitle(rows)) · \(activityDestination(rows))",
                                            unread: rows.contains(where: { !$0.read }) ? 1 : 0
                                        )
                                        .opacity(rows.allSatisfy(\.read) ? 0.55 : 1)
                                    }
                                    .buttonStyle(KODEPressButtonStyle())
                                    if rows.first?.kind == "friend", let contact = model.contacts.first(where: { $0.id == postID && $0.friendship == "pendingIn" }) {
                                        HStack(spacing: 8) {
                                            Button("Kabul et") { model.acceptFriend(contact) }
                                                .buttonStyle(KODEPrimaryButtonStyle())
                                            Button("Reddet") { model.declineFriend(contact) }
                                                .buttonStyle(KODESecondaryButtonStyle())
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.bottom, 10)
                                    }
                                    if (rows.first?.kind == "alanInvite" || rows.first?.kind == "groupInvite"),
                                       let invite = model.pendingInvites.first(where: { $0.id == postID && $0.status == "pending" && !$0.outgoing }) {
                                        HStack(spacing: 8) {
                                            Button("Katıl") { model.acceptInvite(invite) }
                                                .buttonStyle(KODEPrimaryButtonStyle())
                                            Button("Reddet") { model.declineInvite(invite) }
                                                .buttonStyle(KODESecondaryButtonStyle())
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.bottom, 10)
                                    }
                                }
                                .contextMenu {
                                    Button("Okundu yap") { model.markActivityRead() }
                                    Button("Sil", role: .destructive) {
                                        model.feedActivity.removeAll { $0.postID == postID }
                                    }
                                }
                                KODEHairline()
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle("Bildirimler")
            .kodeScrollChrome()
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
    }

    private func activityTitle(_ rows: [FeedActivityItem]) -> String {
        let names = rows.map(\.actorName)
        if rows[0].kind == "friend" { return "Arkadaşlık isteği" }
        if rows[0].kind == "alanInvite" || rows[0].kind == "groupInvite" { return rows[0].text }
        if rows[0].kind == "mention" { return "\(names[0]) senden bahsetti" }
        if rows[0].kind == "comment" { return rows[0].text }
        if rows[0].kind == "spark" { return "\(names[0]) hikâyene kıvılcım gönderdi" }
        if names.count == 1 { return "\(names[0]) \(rows[0].text.contains("hikâye") || rows[0].text.contains("kıvılcım") ? "hikâyene kıvılcım gönderdi" : "gönderini beğendi")" }
        if names.count == 2 { return "\(names[0]) ve \(names[1]) beğendi" }
        return "\(names[0]), \(names[1]) ve \(names.count - 2) kişi beğendi"
    }

    private func activityDestination(_ rows: [FeedActivityItem]) -> String {
        if rows.first?.kind == "friend" { return "Kişilere gider" }
        if rows.first?.kind == "alanInvite" || rows.first?.kind == "groupInvite" { return "Sohbete gider" }
        return "Akışa gider"
    }
}

struct FeedCommentSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: KodeFeedItem
    @State private var comment = ""
    @FocusState private var focused: Bool

    var live: KodeFeedItem { model.feedItems.first(where: { $0.id == item.id }) ?? item }

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(model.palette.hairline).frame(width: 36, height: 4).padding(.top, 8)
            HStack {
                Text("Yorumlar").font(KODEType.headline)
                Spacer()
                KCloseButton()
            }
            .padding(16)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if live.comments.isEmpty {
                        Text("İlk yorumu sen yaz.")
                            .foregroundStyle(model.palette.secondary)
                            .padding(.horizontal, 16)
                    }
                    ForEach(live.comments) { row in
                        HStack(alignment: .top, spacing: 10) {
                            Circle()
                                .fill(model.palette.elevated)
                                .frame(width: 34, height: 34)
                                .overlay(Text(String(row.authorName.prefix(1))).font(.caption.weight(.bold)))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(row.authorName).font(.subheadline.weight(.semibold))
                                    Text(row.createdAt, style: .time)
                                        .font(.caption2)
                                        .foregroundStyle(model.palette.secondary)
                                }
                                Text(row.text).font(.subheadline)
                            }
                        }
                        .padding(.horizontal, 16)
                        .contextMenu {
                            Button("Kopyala") {
                                UIPasteboard.general.string = row.text
                                model.toast = "Kopyalandı"
                            }
                            if row.authorID == model.kodeID || live.authorID == model.kodeID {
                                Button("Sil", role: .destructive) { model.deleteFeedComment(row, from: live) }
                            }
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            .kodeScrollChrome()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 8) {
                TextField("Yorum yaz", text: $comment)
                    .focused($focused)
                    .padding(10)
                    .background(model.palette.elevated)
                    .clipShape(Capsule())
                Button("Gönder") {
                    model.commentFeed(live, text: comment)
                    comment = ""
                }
                .disabled(comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(12)
            .background(model.palette.surface)
        }
        .background(model.palette.background.ignoresSafeArea())
        .foregroundStyle(model.palette.text)
        .task { await model.refreshFeedReactions(live) }
        .onAppear {
            model.enterConversationChrome("comments:\(item.id)")
            focused = true
        }
        .onDisappear { model.leaveConversationChrome("comments:\(item.id)") }
    }
}
