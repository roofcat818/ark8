import SwiftUI
import PhotosUI
import KODECore

struct KodeFeedView: View {
    @EnvironmentObject var model: AppModel
    @State private var selected: KodeFeedItem?
    @State private var showShareSheet = false
    @State private var showNewPost = false
    @State private var showStoryCreator = false
    @State private var showActivity = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: KODESpace.md) {
                    KODEScreenTitle(title: "Akış")
                        .id("feed-top")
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
            .background(model.palette.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    AccountAvatarButton()
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showActivity = true } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "bell")
                            if model.unreadActivityCount > 0 {
                                Text(model.unreadActivityCount > 9 ? "9+" : "\(model.unreadActivityCount)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(model.palette.onAccent)
                                    .padding(3)
                                    .background(model.palette.accent)
                                    .clipShape(Circle())
                                    .offset(x: 8, y: -8)
                            }
                        }
                    }
                    .accessibilityLabel("Bildirimler")
                }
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
                if item.kind == "story" {
                    StoryViewer(item: item)
                } else {
                    FeedDetailSheet(item: item)
                }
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
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("kode.openFeed"))) { note in
            guard let id = note.object as? String,
                  let item = model.feedItems.first(where: { $0.id == id }) else { return }
            selected = item
        }
    }

    private var stories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KODESpace.sm) {
                Button { showStoryCreator = true } label: {
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottomTrailing) {
                            Circle()
                                .stroke(model.palette.hairline, lineWidth: 2)
                                .frame(width: 62, height: 62)
                                .overlay(Text(String((model.profile.displayName.isEmpty ? "K" : model.profile.displayName).prefix(1))).font(.headline))
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(model.palette.accent)
                                .background(Circle().fill(model.palette.background))
                        }
                        Text("Hikayen")
                            .font(KODEType.micro)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                ForEach(model.feedItems.filter { $0.kind == "story" && !$0.isExpired }) { story in
                    Button {
                        model.markFeedViewed(story)
                        selected = story
                    } label: {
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
                    Circle()
                        .fill(model.palette.elevated)
                        .frame(width: 40, height: 40)
                        .overlay(Text(String(item.authorName.prefix(1))).font(KODEType.headline))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.authorName).font(KODEType.headline).foregroundStyle(model.palette.text)
                        Text(FeedTTLLabel.text(kind: item.kind, expiresAt: item.expiresAt))
                            .font(KODEType.micro)
                            .foregroundStyle(model.palette.secondary)
                    }
                    Spacer()
                    Image(systemName: "ellipsis")
                        .foregroundStyle(model.palette.secondary)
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
                        selected = item
                    } label: {
                        Label(item.comments.isEmpty ? "Yorum" : "\(item.comments.count)", systemImage: "bubble.right")
                    }
                    Spacer()
                }
                .font(KODEType.caption)
                .foregroundStyle(item.liked ? model.palette.accent : model.palette.text)
            }
        }
        .onAppear { Task { await model.refreshFeedReactions(item) } }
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
            Button("Kapat") { dismiss() }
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
                                .scaleEffect(photoScale)
                                .rotationEffect(.degrees(Double(photoRotation)))
                                .frame(maxWidth: .infinity)
                                .frame(height: 220)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                                .gesture(MagnificationGesture().onChanged { photoScale = min(3, max(1, $0)) })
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
                        HStack {
                            Button("Döndür") { photoRotation = (photoRotation + 90) % 360 }
                            Button("Sıfırla") {
                                photoRotation = 0
                                photoScale = 1
                            }
                        }
                        .font(KODEType.caption.weight(.semibold))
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
                ToolbarItem(placement: .cancellationAction) {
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
                    TextField("Yazı", text: $overlay, axis: .vertical)
                        .font(.custom(fontName, size: textSize))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(textColor)
                        .shadow(color: .black.opacity(0.55), radius: 4)
                        .padding(.horizontal, 28)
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
                        tool(fillScreen ? "Sığdır" : "Doldur") { fillScreen.toggle() }
                        tool("rotate.right") { rotation += .degrees(90) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                Spacer()
                if photoJPEG != nil {
                    editorChrome
                }
            }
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

    private var editorChrome: some View {
        VStack(spacing: 10) {
            if editingOverlay {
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
                            Circle().fill(color).frame(width: 26, height: 26)
                                .overlay(Circle().stroke(.white.opacity(colorIndex == index ? 1 : 0.2), lineWidth: 2))
                        }
                    }
                    Slider(value: $textSize, in: 18...48)
                        .tint(model.palette.accent)
                }
                .padding(.horizontal, 16)
            }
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
                    .font: UIFont(name: fontName, size: textSize * 2) ?? UIFont.boldSystemFont(ofSize: textSize * 2),
                    .foregroundColor: UIColor(textColor),
                    .paragraphStyle: paragraph,
                ]
                (text as NSString).draw(in: CGRect(x: 80, y: canvas.height * 0.42, width: canvas.width - 160, height: 280), withAttributes: attrs)
            }
        }
        return rendered.jpegData(compressionQuality: 0.78)
    }
}

struct StoryViewer: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: KodeFeedItem

    var live: KodeFeedItem { model.feedItems.first(where: { $0.id == item.id }) ?? item }
    @State private var showAudience = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let data = live.imageJPEG, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
            }
            VStack {
                HStack {
                    Text(live.authorName).font(.headline).foregroundStyle(.white)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.55))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Kapat")
                }
                .padding()
                Spacer()
                HStack {
                    Button {
                        model.likeFeed(live)
                    } label: {
                        Label(live.liked ? "Beğenildi" : "Beğen", systemImage: live.liked ? "heart.fill" : "heart")
                            .foregroundStyle(model.palette.accent)
                    }
                    Spacer()
                    if live.authorID == model.kodeID {
                        Button("Kim baktı") { showAudience = true }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                }
                .padding(20)
            }
        }
        .task { await model.refreshFeedReactions(live) }
        .sheet(isPresented: $showAudience) {
            StoryAudienceView(item: live)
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
                Section("Beğenenler") {
                    let likers = model.storyAudience[item.id]?.likers ?? []
                    if likers.isEmpty { Text("Henüz beğeni yok").foregroundStyle(model.palette.secondary) }
                    ForEach(likers, id: \.self) { Text($0) }
                }
                Section("Görenler") {
                    let viewers = model.storyAudience[item.id]?.viewers ?? []
                    if viewers.isEmpty { Text("Henüz görüntüleme yok").foregroundStyle(model.palette.secondary) }
                    ForEach(viewers, id: \.self) { Text($0) }
                }
            }
            .navigationTitle("Hikâye")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
        }
    }
}

struct FeedActivityView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var groups: [(String, [FeedActivityItem])] {
        Dictionary(grouping: model.feedActivity, by: \.postID)
            .map { ($0.key, $0.value) }
            .sorted { ($0.1.first?.createdAt ?? .distantPast) > ($1.1.first?.createdAt ?? .distantPast) }
    }

    var body: some View {
        NavigationStack {
            List {
                if groups.isEmpty {
                    KODEEmptyState(
                        icon: "bell",
                        title: "Henüz bildirim yok",
                        detail: "Beğeniler burada toplanır."
                    )
                    .listRowBackground(Color.clear)
                }
                ForEach(groups, id: \.0) { postID, rows in
                    Button {
                        if let item = model.feedItems.first(where: { $0.id == postID }) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                NotificationCenter.default.post(name: Notification.Name("kode.openFeed"), object: item.id)
                            }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(model.palette.elevated)
                                .frame(width: 40, height: 40)
                                .overlay(Text(String((rows.first?.actorName ?? "?").prefix(1))).font(.headline))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(activityTitle(rows))
                                    .font(.subheadline)
                                    .foregroundStyle(model.palette.text)
                                Text(model.feedItems.first(where: { $0.id == postID })?.kind == "story" ? "Hikâye" : "Gönderi")
                                    .font(.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                            Spacer()
                            Image(systemName: "heart.fill")
                                .foregroundStyle(model.palette.accent)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Bildirimler")
            .kodeScrollChrome()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
            .onAppear { model.markActivityRead() }
        }
    }

    private func activityTitle(_ rows: [FeedActivityItem]) -> String {
        let names = rows.map(\.actorName)
        if rows[0].kind == "mention" { return "\(names[0]) senden bahsetti" }
        if names.count == 1 { return "\(names[0]) \(rows[0].text.contains("hikâye") ? "hikâyeni beğendi" : "gönderini beğendi")" }
        if names.count == 2 { return "\(names[0]) ve \(names[1]) beğendi" }
        return "\(names[0]), \(names[1]) ve \(names.count - 2) kişi beğendi"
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
