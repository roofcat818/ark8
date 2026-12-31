import SwiftUI
import PhotosUI
import CoreImage
import CoreImage.CIFilterBuiltins
import KODECore

struct KodeFeedView: View {
    @EnvironmentObject var model: AppModel
    @State private var selected: StoryPresentation?
    @State private var photoPreview: FeedPhotoPresentation?
    @State private var likesItem: KodeFeedItem?
    @State private var reportItem: KodeFeedItem?
    @State private var blockItem: KodeFeedItem?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: KODESpace.listSection) {
                    Color.clear.frame(height: 1).id("feed-top")
                    stories
                    KozFeedNudge()
                    let posts = model.feedItems.filter { $0.kind != "story" && !$0.isExpired }
                    KODESectionHeader(title: "Gönderiler")
                    if model.feedLoading {
                        KODESkeletonRows()
                    } else if posts.isEmpty {
                        KODEEmptyState(
                            icon: "rectangle.stack",
                            title: "Akış henüz boş",
                            detail: "Arkadaşlarınla ilk anını paylaşmak için üstteki artıya dokun."
                        )
                    } else {
                        ForEach(posts) { item in
                            feedCard(item)
                        }
                    }
                }
                .kozContentInsets(bottom: KozLayout.fabClearance)
            }
            .modifier(KODEScrollTopReader(proxy: proxy, anchor: "feed-top"))
            .modifier(WorldHubHeaderInset(enabled: true, accessory: EmptyView()))
            .kodeScrollChrome()
            }
            .background(KozBackdrop())
            .kodeReadableWidth()
            .kodeTabRoot()
            .refreshable { await model.refreshFeed() }
            .modifier(FeedSafetyDialogs(report: $reportItem, block: $blockItem))
            .background {
                Color.clear
                    .sheet(item: $likesItem) { item in
                        FeedLikesSheet(item: item)
                            .presentationDetents([.medium, .large])
                    }
            }
        }
        .fullScreenCover(item: fullScreenCoverBinding) { cover in
            switch cover {
            case .story(let item):
                StoryViewer(startID: item.storyID, offersShareAtOwnEnd: item.opensOwnStories)
            case .world:
                WorldStoryViewer()
            case .photo(let preview):
                PhotoViewer(image: preview.image)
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
            if item.kind == "story" {
                model.showWorldViewer = false
                selected = StoryPresentation(
                    storyID: item.id,
                    opensOwnStories: item.authorID == model.kodeID
                )
            }
        }
    }

    /// Single fullScreenCover binding so SwiftUI never stacks two fullScreenCover
    /// modifiers on the same view node (which can drop subsequent re-presentations).
    private var fullScreenCoverBinding: Binding<FeedFullScreenCover?> {
        Binding(
            get: {
                if let photoPreview { return .photo(photoPreview) }
                if let selected { return .story(selected) }
                return nil
            },
            set: { newValue in
                switch newValue {
                case .story(let presentation):
                    model.showWorldViewer = false
                    photoPreview = nil
                    selected = presentation
                case .world:
                    selected = nil
                    photoPreview = nil
                    model.showWorldViewer = true
                case .photo(let preview):
                    selected = nil
                    photoPreview = preview
                case nil:
                    selected = nil
                    photoPreview = nil
                }
            }
        )
    }

    private struct FriendStoryGroup: Identifiable {
        var id: String { authorID }
        let authorID: String
        let authorName: String
        let items: [KodeFeedItem]
        let latest: KodeFeedItem
        let firstUnseen: KodeFeedItem?
        var allSeen: Bool { firstUnseen == nil }
    }

    private var friendStories: [KodeFeedItem] {
        model.feedItems.filter { $0.kind == "story" && !$0.isExpired && $0.authorID != model.kodeID }
    }

    /// Groups friend stories by person into a single bubble (like Instagram), with each person's
    /// stories ordered chronologically (oldest -> newest) and unseen friends surfaced first.
    private var friendStoryGroups: [FriendStoryGroup] {
        let byID = KodeDictionary.fromPairs(friendStories.map { ($0.id, $0) })
        let slots = WorldStories.groupByAuthor(
            friendStories.map { (id: $0.id, authorID: $0.authorID, createdAt: $0.createdAt) }
        )
        let groups: [FriendStoryGroup] = slots.compactMap { slot in
            let items = slot.storyIDs.compactMap { byID[$0] }
            guard let latest = items.last else { return nil }
            let unseen = items.first(where: { !model.seenStoryIDs.contains($0.id) })
            return FriendStoryGroup(
                authorID: slot.authorID,
                authorName: latest.authorName,
                items: items,
                latest: latest,
                firstUnseen: unseen
            )
        }
        return groups.sorted { lhs, rhs in
            if lhs.allSeen != rhs.allSeen { return !lhs.allSeen && rhs.allSeen }
            return lhs.latest.createdAt > rhs.latest.createdAt
        }
    }

    private var ownActiveStories: [KodeFeedItem] {
        model.feedItems
            .filter { $0.kind == "story" && !$0.isExpired && $0.authorID == model.kodeID }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var ownActiveStory: KodeFeedItem? {
        ownActiveStories.first
    }

    private var stories: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                KozLabel(text: "Hikâyeler")
                Spacer()
                KODEWorldPill {
                    KODEHaptics.tap()
                    withAnimation(.easeInOut(duration: 0.22)) { model.showWorldViewer = true }
                }
                .accessibilityLabel("KODE World hikâyeleri")
            }
            .padding(.horizontal, 6)

            // Clean, frameless story rail: Sen -> grouped friend story bubbles (1 bubble per friend).
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ownStoryBubble
                    if !friendStoryGroups.isEmpty {
                        Rectangle()
                            .fill(model.palette.hairline)
                            .frame(width: 1, height: 48)
                            .padding(.top, 6)
                        ForEach(friendStoryGroups) { group in
                            friendStoryGroupBubble(group)
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            }
        }
    }

    private var ownStoryBubble: some View {
        ownStoryBubbleButton
            .overlay(alignment: .top) {
                Button {
                    KODEHaptics.tap()
                    model.showStoryCreator = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Koz.onEmber)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Koz.emberGradient))
                        .overlay(Circle().stroke(Koz.ink, lineWidth: 2))
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                }
                .buttonStyle(KODEPressButtonStyle())
                .offset(x: 22, y: 36)
                .accessibilityLabel("Hikâye ekle")
            }
    }

    private var ownStoryBubbleButton: some View {
        Button {
            KODEHaptics.tap()
            if let own = ownActiveStory {
                model.showWorldViewer = false
                selected = StoryPresentation(storyID: own.id, opensOwnStories: true)
            } else {
                model.showStoryCreator = true
            }
        } label: {
            VStack(spacing: 6) {
                KAvatar(
                    name: model.ownFeedAuthorName(),
                    personID: model.kodeID,
                    size: 58,
                    staticRender: true
                )
                .allowsHitTesting(false)
                .overlay(alignment: .topLeading) {
                    if ownActiveStory != nil {
                        OwnStorySparkMark(side: 16)
                            .offset(x: -3, y: -2)
                    }
                }
                Text("Sen")
                    .font(KODEType.micro.weight(ownActiveStory != nil ? .semibold : .medium))
                    .foregroundStyle(ownActiveStory != nil ? model.palette.text : model.palette.secondary)
                    .lineLimit(1)
                    .frame(width: 64)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private static func compactStoryTTL(expiresAt: Date, now: Date = Date()) -> String {
        let remaining = max(0, Int(expiresAt.timeIntervalSince(now)))
        if remaining >= 3600 {
            return "\(remaining / 3600) sa"
        }
        let mins = max(1, remaining / 60)
        return "\(mins) dk"
    }

    private func friendStoryGroupBubble(_ group: FriendStoryGroup) -> some View {
        let targetStory = group.firstUnseen ?? group.latest
        let shownName = model.shownFeedName(authorID: group.authorID, stored: group.authorName)
        let hasUnseen = !group.allSeen
        return Button {
            KODEHaptics.tap()
            model.markStorySeen(targetStory.id)
            model.markFeedViewed(targetStory)
            model.showWorldViewer = false
            selected = StoryPresentation(storyID: targetStory.id, opensOwnStories: false)
        } label: {
            VStack(spacing: 5) {
                KAvatar(
                    name: shownName,
                    personID: group.authorID,
                    size: 56,
                    staticRender: true
                )
                .allowsHitTesting(false)
                .opacity(hasUnseen ? 1.0 : 0.56)

                HStack(spacing: 4) {
                    if hasUnseen {
                        Circle()
                            .fill(KODESparkPalette.gradient)
                            .frame(width: 6, height: 6)
                    }
                    if group.items.contains(where: \.isCloseFriendsStory) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color(hex: "FF7A6B"))
                    }
                    Text(shownName)
                        .font(KODEType.micro.weight(hasUnseen ? .semibold : .regular))
                        .foregroundStyle(hasUnseen ? model.palette.text : model.palette.secondary)
                        .lineLimit(1)
                }
                .frame(width: 72)

                if hasUnseen {
                    Capsule()
                        .fill(KODESparkPalette.gradient)
                        .frame(width: 22, height: 2.5)
                } else {
                    Color.clear.frame(width: 22, height: 2.5)
                }

                let ttlText = Self.compactStoryTTL(expiresAt: group.latest.expiresAt)
                HStack(spacing: 3) {
                    Image(systemName: "hourglass")
                        .font(.system(size: 8.5, weight: .semibold))
                    Text(ttlText)
                        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                        .lineLimit(1)
                }
                .foregroundStyle(hasUnseen ? Color(hex: "F5B544") : model.palette.secondary.opacity(0.8))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill((hasUnseen ? Color(hex: "F5B544") : model.palette.secondary).opacity(0.12))
                )
                .accessibilityLabel("\(ttlText) sonra silinir")
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func feedCard(_ item: KodeFeedItem) -> some View {
        KODECard {
            VStack(alignment: .leading, spacing: KODESpace.sm) {
                HStack(spacing: 10) {
                    KozAvatarLink(personID: item.authorID, name: model.shownFeedName(authorID: item.authorID, stored: item.authorName)) {
                    FeedAuthorAvatar(item: item, size: 40)
                }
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
                        if item.authorID != model.kodeID {
                            Button("Şikayet et", systemImage: "exclamationmark.triangle") { reportItem = item }
                            Button("Engelle", systemImage: "hand.raised", role: .destructive) { blockItem = item }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(model.palette.secondary)
                            .frame(width: 32, height: 32)
                    }
                }
                if let data = item.imageJPEG, let image = UIImage(data: data) {
                    FeedPostPhotoView(image: image) {
                        photoPreview = FeedPhotoPresentation(image: image)
                    }
                }
                if !item.caption.isEmpty {
                    KODEEmojiText(item.caption, size: 15).font(KODEType.body).foregroundStyle(model.palette.text)
                }
                let liveItem = model.feedItems.first(where: { $0.id == item.id }) ?? item
                HStack(spacing: 10) {
                    FeedSparkControl(item: liveItem) {
                        likesItem = liveItem
                        Task { await model.refreshFeedReactions(liveItem) }
                    }
                    if !WorldStories.isOwnStory(authorID: liveItem.authorID, ownIdentity: model.kodeID) {
                        Button {
                            KODEHaptics.tap()
                            model.messageAuthor(about: liveItem)
                        } label: {
                            Label("Mesaj gönder", systemImage: "paperplane")
                                .lineLimit(1)
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .secondary))
                    }
                    Spacer(minLength: 0)
                }
                .zIndex(1)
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
        KAvatar(name: model.shownFeedName(authorID: item.authorID, stored: item.authorName), personID: model.canonicalPersonID(item.authorID), size: size, staticRender: true)
            .frame(width: size, height: size)
    }
}

struct FeedShareSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var onPost: () -> Void
    var onStory: () -> Void
    @State private var pickingAudience = false
    @State private var pendingStoryQuick: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pickingAudience ? FeedShareCopy.audienceTitle : FeedShareCopy.chooseKind)
                        .font(KozFont.display(24))
                        .foregroundStyle(Koz.paper)
                    Text(pickingAudience ? "Hikâyen seçtiğin kitleye gider." : "Hikâye 12 saat, gönderi 24 saat durur.")
                        .font(KozFont.body(13, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                }
                Spacer()
                KCloseButton { dismiss() }
            }
            if pickingAudience {
                audienceCard(
                    title: FeedShareCopy.audienceFriends,
                    detail: FeedShareCopy.audienceFriendsDetail,
                    icon: "person.2.fill",
                    glow: Koz.apricot
                ) {
                    model.storyAudienceWorld = false
                    finishStory()
                }
                audienceCard(
                    title: FeedShareCopy.audienceWorld,
                    detail: FeedShareCopy.audienceWorldDetail,
                    icon: "globe.europe.africa.fill",
                    glow: Koz.ember
                ) {
                    if model.worldRulesAccepted {
                        model.storyAudienceWorld = true
                        finishStory()
                    } else {
                        model.showWorldRules = true
                    }
                }
            } else {
                shareCard(
                    title: FeedShareCopy.storyCard,
                    detail: FeedShareCopy.storyCardDetail,
                    illustration: .story
                ) {
                    pendingStoryQuick = nil
                    pickingAudience = true
                } actions: {
                    quickChip("Kamera", icon: "camera.fill") {
                        pendingStoryQuick = "camera"
                        pickingAudience = true
                    }
                    quickChip("Galeri", icon: "photo.on.rectangle") {
                        pendingStoryQuick = "gallery"
                        pickingAudience = true
                    }
                }
                shareCard(
                    title: FeedShareCopy.postCard,
                    detail: FeedShareCopy.postCardDetail,
                    illustration: .post
                ) {
                    model.storyAudienceWorld = false
                    model.pendingPostStart = "text"
                    onPost()
                } actions: {
                    quickChip("Yazı", icon: "text.alignleft") {
                        model.pendingPostStart = "text"
                        onPost()
                    }
                    quickChip("Fotoğraf", icon: "photo") {
                        model.pendingPostStart = "gallery"
                        onPost()
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(KozBackdrop())
        .sheet(isPresented: $model.showWorldRules) {
            WorldRulesSheet {
                model.showWorldRules = false
                model.storyAudienceWorld = true
                finishStory()
            }
        }
    }

    private func finishStory() {
        model.pendingStoryStart = pendingStoryQuick
        onStory()
    }

    private enum ShareArt { case story, post }

    private func shareCard<Actions: View>(
        title: String,
        detail: String,
        illustration: ShareArt,
        action: @escaping () -> Void,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: action) {
                HStack(spacing: 14) {
                    shareIllustration(illustration)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(KozFont.heading(20))
                            .foregroundStyle(Koz.paper)
                        Text(detail)
                            .font(KozFont.body(13, relativeTo: .caption))
                            .foregroundStyle(Koz.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Koz.dim)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
            HStack(spacing: 8) { actions() }
        }
        .padding(16)
        .background(Koz.fold(22, sharp: 8).fill(Koz.surface))
        .overlay(Koz.fold(22, sharp: 8).stroke(Koz.lineStrong, lineWidth: 1))
        .shadow(color: Koz.ember.opacity(0.16), radius: 16, y: 8)
    }

    private func shareIllustration(_ kind: ShareArt) -> some View {
        ZStack {
            Koz.fold(18, sharp: 6)
                .fill(kind == .story ? Koz.ember.opacity(0.22) : Koz.water.opacity(0.18))
                .frame(width: 72, height: 72)
            if kind == .story {
                Circle()
                    .stroke(Koz.emberGradient, lineWidth: 3)
                    .frame(width: 42, height: 42)
                Circle()
                    .fill(Koz.apricot.opacity(0.85))
                    .frame(width: 28, height: 28)
            } else {
                Koz.fold(8, sharp: 3)
                    .fill(Koz.raised)
                    .frame(width: 40, height: 32)
                    .overlay(alignment: .topLeading) {
                        Capsule().fill(Koz.apricot).frame(width: 18, height: 3).padding(7)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Capsule().fill(Koz.muted).frame(width: 26, height: 3).padding(.leading, 7).padding(.bottom, 8)
                    }
            }
        }
    }

    private func quickChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).font(KozFont.body(13, weight: .semibold, relativeTo: .caption))
            }
            .foregroundStyle(Koz.paper)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(Capsule().fill(Koz.layer))
            .overlay(Capsule().stroke(Koz.line, lineWidth: 1))
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func audienceCard(title: String, detail: String, icon: String, glow: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                if title == FeedShareCopy.audienceWorld {
                    KODEWorldStoryRing(size: 36)
                } else {
                    Image(systemName: icon)
                        .font(.title)
                        .foregroundStyle(glow)
                }
                Text(title).font(KozFont.heading(18)).foregroundStyle(Koz.paper)
                Text(detail).font(KozFont.body(13, relativeTo: .caption)).foregroundStyle(Koz.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Koz.fold(22, sharp: 8).fill(Koz.surface))
            .overlay(Koz.fold(22, sharp: 8).stroke(glow.opacity(0.55), lineWidth: 1.2))
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct NewPostView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var photoJPEG: Data?
    @State private var showCamera = false
    @State private var showGallery = false
    @State private var publishing = false
    @State private var publishError: String?
    @State private var photoRatio: PostPhotoRatio = .original
    /// Where the crop sits along the overflowing axis (0...1, 0.5 = centered).
    @State private var cropFocus = CGPoint(x: 0.5, y: 0.5)
    @State private var cropDragStart: CGPoint?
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
                        postPhotoPreview(image)
                        postPhotoRatioBar()
                    }
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label(FeedShareCopy.photo, systemImage: "photo")
                                .font(KODEType.caption.weight(.semibold))
                                .foregroundStyle(Color(hex: "FFB36B"))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .frame(minHeight: 36)
                                .background(model.palette.accent.opacity(0.16))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(model.palette.accent.opacity(0.4), lineWidth: 1))
                        }
                        Button {
                            showCamera = true
                        } label: {
                            Label(FeedShareCopy.camera, systemImage: "camera")
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .secondary))
                    }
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
                                .buttonStyle(KODEPillButtonStyle(role: .accentTint))
                        }
                    }
                }
                .padding(KODESpace.md)
            }
            .background(KozBackdrop())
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
            .photosPicker(isPresented: $showGallery, selection: $pickerItem, matching: .images)
            .onChange(of: pickerItem) { _, item in
                Task {
                    guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                    photoJPEG = MediaSanitizer.feedJPEG(from: data) ?? MediaSanitizer.stripEXIF(from: data)
                    resetPhotoRatio()
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker(allowsEditing: false) { data in
                    photoJPEG = MediaSanitizer.feedJPEG(from: data) ?? MediaSanitizer.stripEXIF(from: data)
                    resetPhotoRatio()
                }
                .ignoresSafeArea()
            }
            .onAppear {
                captionFocused = model.pendingPostStart != "gallery" && model.pendingPostStart != "camera"
                switch model.pendingPostStart {
                case "camera":
                    showCamera = true
                case "gallery":
                    showGallery = true
                default:
                    break
                }
                model.pendingPostStart = nil
            }
        }
    }

    // MARK: - Post photo ratio (1:1, 4:5, Orijinal)

    private func uprightSize(_ image: UIImage) -> CGSize {
        CGSize(width: max(image.size.width, 1), height: max(image.size.height, 1))
    }

    private func cropRect(for image: UIImage) -> PostPhotoCropRect {
        let size = uprightSize(image)
        return PostPhotoCrop.rect(
            imageWidth: Double(size.width),
            imageHeight: Double(size.height),
            ratio: photoRatio,
            focusX: Double(cropFocus.x),
            focusY: Double(cropFocus.y)
        )
    }

    private func canReframe(_ image: UIImage) -> Bool {
        let size = uprightSize(image)
        return PostPhotoCrop.canReframe(imageWidth: Double(size.width), imageHeight: Double(size.height), ratio: photoRatio)
    }

    /// Lays the photo out so that exactly the crop rect fills the preview frame.
    /// Uses the same rect as `renderedPostPhoto()`, so the preview matches the upload.
    private func postPhotoPreview(_ image: UIImage) -> some View {
        let crop = cropRect(for: image)
        let aspect = CGFloat(crop.width / max(crop.height, 1))
        let reframe = canReframe(image)
        let size = uprightSize(image)
        return Color.clear
            .aspectRatio(aspect, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(maxHeight: Self.previewMaxHeight)
            .overlay {
        GeometryReader { outer in
            let width = outer.size.width
            let height = outer.size.height
            let scale = width / CGFloat(max(crop.width, 1))
            ZStack(alignment: .topLeading) {
                Image(uiImage: image)
                    .resizable()
                    .frame(width: size.width * scale, height: size.height * scale)
                    .offset(x: -CGFloat(crop.x) * scale, y: -CGFloat(crop.y) * scale)
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .clipped()
            .overlay(alignment: .bottom) {
                if reframe {
                    Label("Konumu ayarlamak için sürükle", systemImage: "hand.draw")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Koz.paper)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Koz.ink.opacity(0.72))
                        .clipShape(Capsule())
                        .padding(.bottom, 10)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous)
                    .stroke(model.palette.hairline, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(cropDragGesture(image: image, previewScale: scale), including: reframe ? .all : .none)
            .frame(width: outer.size.width, height: outer.size.height)
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: photoRatio)
        }
            }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityLabel("Gönderi fotoğrafı, \(photoRatio.title)")
    }

    private static let previewMaxHeight: CGFloat = 380

    private func cropDragGesture(image: UIImage, previewScale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let start = cropDragStart ?? cropFocus
                if cropDragStart == nil { cropDragStart = start }
                let size = uprightSize(image)
                let next = PostPhotoCrop.focus(
                    afterDraggingFrom: (x: Double(start.x), y: Double(start.y)),
                    translation: (x: Double(value.translation.width), y: Double(value.translation.height)),
                    imageWidth: Double(size.width),
                    imageHeight: Double(size.height),
                    ratio: photoRatio,
                    previewScale: Double(previewScale)
                )
                cropFocus = CGPoint(x: next.x, y: next.y)
            }
            .onEnded { _ in cropDragStart = nil }
    }

    private func postPhotoRatioBar() -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(PostPhotoRatio.allCases) { ratio in
                    let selected = ratio == photoRatio
                    Button {
                        guard ratio != photoRatio else { return }
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            photoRatio = ratio
                            cropFocus = CGPoint(x: 0.5, y: 0.5)
                        }
                    } label: {
                        Text(ratio.title)
                            .frame(minWidth: 34)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: selected ? .primary : .secondary))
                    .accessibilityLabel("Oran \(ratio.title)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Spacer(minLength: 8)
            Button {
                photoJPEG = nil
                pickerItem = nil
                resetPhotoRatio()
            } label: {
                Text("Kaldır")
            }
            .buttonStyle(KODEPillButtonStyle(role: .destructive))
        }
    }

    private func resetPhotoRatio() {
        photoRatio = .original
        cropFocus = CGPoint(x: 0.5, y: 0.5)
        cropDragStart = nil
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

    /// Crops the photo to the selected ratio. `UIImage.draw` applies EXIF orientation,
    /// and the crop rect is computed in that upright coordinate space.
    private func renderedPostPhoto() -> Data? {
        guard let photoJPEG, let image = UIImage(data: photoJPEG) else { return photoJPEG }
        guard photoRatio != .original else { return photoJPEG }
        let crop = cropRect(for: image)
        let output = CGSize(width: max(1, crop.width.rounded()), height: max(1, crop.height.rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = image.scale
        format.opaque = true
        let size = uprightSize(image)
        let rendered = UIGraphicsImageRenderer(size: output, format: format).image { _ in
            image.draw(in: CGRect(
                x: -CGFloat(crop.x),
                y: -CGFloat(crop.y),
                width: size.width,
                height: size.height
            ))
        }
        guard let jpeg = rendered.jpegData(compressionQuality: 0.9) else { return photoJPEG }
        return MediaSanitizer.feedJPEG(from: jpeg) ?? jpeg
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
    @State private var showGallery = false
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
    @State private var textBackdrop = 1 // 0: gölge, 1: koyu kutu, 2: vurgu
    @State private var selectedFilter: StoryColorFilter = .original
    @State private var showFilters = false
    @State private var drawingMode = false
    @State private var strokes: [StoryStroke] = []
    @State private var activeStroke: StoryStroke?
    @State private var brushColorIndex = 0
    @State private var brushWidth: CGFloat = 5
    @State private var showWorldRulesGate = false
    @State private var showCloseFriendsPicker = false
    @State private var filteredPreview: UIImage?
    @State private var publishAlanInvite = false
    @State private var selectedInviteAlanID: String?
    @State private var showAlanInvitePicker = false
    private var textColor: Color { colors[colorIndex] }
    private var brushColor: Color { colors[brushColorIndex] }

    private let fonts = ["AvenirNext-DemiBold", "Georgia-Bold", "Menlo-Bold", "Noteworthy-Bold", "HelveticaNeue-Medium"]
    private let colors: [Color] = [.white, Color(hex: "6EE7A8"), Color(hex: "F5B544"), Color(hex: "F87171"), .cyan, .pink, .black]
    private let quickEmojis = ["🔥", "✨", "❤️", "😂", "😍", "🎉", "🌙", "⚡", "🇹🇷", "🎵", "📸", "💯", "👏", "🙌", "🥳", "😎", "🫶", "💫", "🌿", "☕️"]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let photoJPEG, let baseImage = UIImage(data: photoJPEG) {
                let shownImage = filteredPreview ?? baseImage
                GeometryReader { geo in
                    ZStack {
                        Image(uiImage: shownImage)
                            .resizable()
                            .aspectRatio(contentMode: fillScreen ? .fill : .fit)
                            .scaleEffect(scale)
                            .rotationEffect(rotation)
                            .offset(offset)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .gesture(drawingMode ? nil : dragGesture.simultaneously(with: magnifyGesture))
                            .onTapGesture(count: 2) {
                                guard !drawingMode else { return }
                                withAnimation(.spring(response: 0.28)) {
                                    scale = 1
                                    rotation = .zero
                                    offset = .zero
                                }
                            }

                        // Freehand drawing canvas
                        Canvas { ctx, size in
                            for stroke in strokes + (activeStroke.map { [$0] } ?? []) {
                                guard stroke.points.count > 1 else { continue }
                                var path = Path()
                                let first = CGPoint(x: stroke.points[0].x * size.width, y: stroke.points[0].y * size.height)
                                path.move(to: first)
                                for pt in stroke.points.dropFirst() {
                                    path.addLine(to: CGPoint(x: pt.x * size.width, y: pt.y * size.height))
                                }
                                ctx.stroke(
                                    path,
                                    with: .color(stroke.color),
                                    style: StrokeStyle(lineWidth: stroke.width, lineCap: .round, lineJoin: .round)
                                )
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .allowsHitTesting(drawingMode)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    guard drawingMode, geo.size.width > 0, geo.size.height > 0 else { return }
                                    let norm = CGPoint(
                                        x: min(1, max(0, value.location.x / geo.size.width)),
                                        y: min(1, max(0, value.location.y / geo.size.height))
                                    )
                                    if activeStroke == nil {
                                        activeStroke = StoryStroke(points: [norm], color: brushColor, width: brushWidth)
                                    } else {
                                        activeStroke?.points.append(norm)
                                    }
                                }
                                .onEnded { _ in
                                    if let finished = activeStroke, finished.points.count > 1 {
                                        strokes.append(finished)
                                    }
                                    activeStroke = nil
                                }
                        )
                    }
                }
                .ignoresSafeArea()

                if editingOverlay || !overlay.isEmpty {
                    Group {
                        if editingOverlay {
                            TextField("Yazı ekle…", text: $overlay, axis: .vertical)
                        } else {
                            KODEEmojiText(overlay, size: textSize * textScale, relativeTo: nil)
                        }
                    }
                    .font(.custom(fontName, size: textSize * textScale))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(textBackdrop == 2 ? Koz.ink : textColor)
                    .padding(.horizontal, textBackdrop == 0 ? 16 : 16)
                    .padding(.vertical, textBackdrop == 0 ? 6 : 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                textBackdrop == 1
                                    ? Color.black.opacity(0.62)
                                    : (textBackdrop == 2 ? textColor.opacity(0.92) : Color.clear)
                            )
                    )
                    .shadow(color: textBackdrop == 0 ? .black.opacity(0.75) : .clear, radius: 5)
                    .padding(.horizontal, 24)
                    .contentShape(Rectangle())
                    .rotationEffect(textRotation)
                    .offset(textOffset)
                    .allowsHitTesting(!drawingMode)
                    .highPriorityGesture(textDrag.simultaneously(with: textMagnify).simultaneously(with: textRotate))
                    .onTapGesture {
                        if !drawingMode { editingOverlay = true }
                    }
                }

                ForEach($stickers) { $sticker in
                    Group {
                        if let emoji = sticker.emoji {
                            KODEEmojiGlyph(emoji: emoji, size: 48 * sticker.scale)
                        } else {
                            Image(systemName: sticker.symbol)
                                .font(.system(size: 42 * sticker.scale, weight: .bold))
                                .foregroundStyle(model.palette.accent)
                        }
                    }
                    .rotationEffect(sticker.rotation)
                    .offset(sticker.offset)
                    .contentShape(Rectangle())
                    .allowsHitTesting(!drawingMode)
                    .highPriorityGesture(stickerGesture($sticker))
                }
            } else {
                VStack(spacing: KODESpace.md) {
                    ZStack {
                        Circle()
                            .fill(Color(hex: "FF7A6B").opacity(0.16))
                            .frame(width: 82, height: 82)
                        if model.storyAudienceWorld {
                            KODEWorldStoryRing(size: 52)
                        } else {
                            Image(systemName: "sparkles.rectangle.stack")
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundStyle(Color(hex: "FFB36B"))
                        }
                    }
                    Text(model.storyAudienceWorld ? "KODE World Hikâyesi" : "Hikâye Oluştur")
                        .font(KODEType.title)
                        .foregroundStyle(.white)
                    Text(model.storyAudienceWorld
                         ? "12 saat boyunca herkese açık kalır. Metin, emoji, çizim ve filtre ekleyebilirsin."
                         : "Bir fotoğraf seç veya çek. Yalnızca arkadaşların 12 saat boyunca görür.")
                        .font(KODEType.caption)
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                    audienceTogglePill
                    HStack(spacing: KODESpace.md) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("Galeri", systemImage: "photo.on.rectangle")
                                .font(KODEType.caption.weight(.semibold))
                                .foregroundStyle(Koz.onEmber)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .frame(minHeight: 40)
                                .background(
                                    LinearGradient(
                                        colors: [Color(hex: "FFB36B"), model.palette.accent],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(Color(hex: "FFB36B").opacity(0.45), lineWidth: 1))
                        }
                        Button { showCamera = true } label: {
                            Label("Kamera", systemImage: "camera.fill")
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .secondary))
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 28)
            }

            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(.black.opacity(0.55))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Kapat")
                    Spacer()
                    if photoJPEG != nil {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                tool("Aa", active: editingOverlay) {
                                    drawingMode = false
                                    showFilters = false
                                    editingOverlay.toggle()
                                }
                                tool("face.smiling", active: showStickers) {
                                    drawingMode = false
                                    editingOverlay = false
                                    showStickers = true
                                }
                                tool("scribble.variable", active: drawingMode) {
                                    editingOverlay = false
                                    showFilters = false
                                    drawingMode.toggle()
                                }
                                tool("camera.filters", active: showFilters || selectedFilter != .original) {
                                    drawingMode = false
                                    editingOverlay = false
                                    showFilters.toggle()
                                }
                                tool(fillScreen ? "Sığdır" : "Doldur", active: fillScreen) { fillScreen.toggle() }
                                tool("rotate.right", active: false) { rotation += .degrees(90) }
                                if !stickers.isEmpty || !strokes.isEmpty {
                                    tool("arrow.uturn.backward", active: false) {
                                        if drawingMode, !strokes.isEmpty {
                                            strokes.removeLast()
                                        } else if !strokes.isEmpty {
                                            strokes.removeLast()
                                        } else if !stickers.isEmpty {
                                            stickers.removeLast()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)

                if photoJPEG != nil, editingOverlay {
                    storyTools
                } else if photoJPEG != nil, drawingMode {
                    drawingTools
                } else if photoJPEG != nil, showFilters {
                    filterTools
                }

                Spacer()
                    .allowsHitTesting(false)
            }
            .allowsHitTesting(true)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if photoJPEG != nil, !editingOverlay {
                VStack(spacing: 8) {
                    if let publishError {
                        HStack {
                            Text(publishError)
                                .font(.caption)
                                .foregroundStyle(Color(hex: "F87171"))
                            Spacer()
                            Button("Yeniden dene") { shareStory() }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color(hex: "FFB36B"))
                        }
                    }
                    HStack(spacing: 10) {
                        audienceTogglePill
                        Button(action: shareStory) {
                            HStack(spacing: 6) {
                                if publishing {
                                    ProgressView().tint(Koz.ink)
                                }
                                Text(publishing ? "Yükleniyor…" : (model.storyAudienceWorld ? "World’de paylaş" : (model.storyAudienceCloseFriends ? "Yakın Arkadaşlarla paylaş" : "Hikâyende paylaş")))
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(Koz.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: "FFB36B"), Color(hex: "FF7A6B")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(Capsule())
                        }
                        .disabled(publishing)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(.ultraThinMaterial)
            }
        }
        .sheet(isPresented: $showCloseFriendsPicker) {
            CloseFriendsPickerSheet()
                .environmentObject(model)
        }
        .confirmationDialog("Hangi Alan için?", isPresented: $showAlanInvitePicker, titleVisibility: .visible) {
            ForEach(model.adminAlanlar()) { alan in
                Button(alan.name) {
                    selectedInviteAlanID = alan.id
                    publishAlanInvite = true
                }
            }
            Button("Vazgeç", role: .cancel) {
                publishAlanInvite = false
            }
        }
        .sheet(isPresented: $showStickers) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Emojiler")
                            .font(KODEType.caption.weight(.semibold))
                            .foregroundStyle(model.palette.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 56))], spacing: 10) {
                            ForEach(quickEmojis, id: \.self) { emoji in
                                Button {
                                    stickers.append(StorySticker(symbol: "", emoji: emoji))
                                    showStickers = false
                                } label: {
                                    KODEEmojiGlyph(emoji: emoji, size: 34)
                                        .frame(width: 56, height: 56)
                                        .background(model.palette.elevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }
                        Text("KODE Çıkartmaları")
                            .font(KODEType.caption.weight(.semibold))
                            .foregroundStyle(model.palette.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 88))], spacing: 12) {
                            ForEach(KODEStickers.all, id: \.1) { item in
                                Button {
                                    stickers.append(StorySticker(symbol: item.1))
                                    showStickers = false
                                } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: item.1).font(.title)
                                        Text(item.0)
                                            .font(KozFont.body(13, weight: .semibold, relativeTo: .caption))
                                            .lineLimit(2)
                                            .multilineTextAlignment(.center)
                                    }
                                    .foregroundStyle(model.palette.text)
                                    .frame(width: 92, height: 92)
                                    .background(model.palette.elevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .background(KozBackdrop())
                .navigationTitle("Emoji ve Çıkartma")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { showStickers = false } } }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showWorldRulesGate) {
            WorldRulesSheet {
                showWorldRulesGate = false
                model.storyAudienceWorld = true
            }
            .presentationDetents([.medium])
        }
        .onChange(of: pickerItem) { _, item in
            Task {
                guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                photoJPEG = MediaSanitizer.feedJPEG(from: data, maxSide: 1600, maxBytes: 900_000) ?? MediaSanitizer.stripEXIF(from: data)
                scale = 1
                rotation = .zero
                offset = .zero
                selectedFilter = .original
                updateFilteredPreview()
            }
        }
        .onChange(of: selectedFilter) { _, _ in
            updateFilteredPreview()
        }
        .photosPicker(isPresented: $showGallery, selection: $pickerItem, matching: .images)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(allowsEditing: false) { data in
                photoJPEG = MediaSanitizer.feedJPEG(from: data, maxSide: 1600, maxBytes: 900_000) ?? MediaSanitizer.stripEXIF(from: data)
                selectedFilter = .original
                updateFilteredPreview()
            }
            .ignoresSafeArea()
        }
        .onAppear {
            switch model.pendingStoryStart {
            case "camera":
                showCamera = true
            case "gallery":
                showGallery = true
            default:
                break
            }
            model.pendingStoryStart = nil
        }
    }

    private var selectedInviteAlan: KodeAlan? {
        let admins = model.adminAlanlar()
        if admins.count == 1 { return admins[0] }
        return admins.first(where: { $0.id == selectedInviteAlanID })
    }

    @ViewBuilder
    private var alanInviteControls: some View {
        let admins = model.adminAlanlar()
        if !admins.isEmpty {
            Button {
                if publishAlanInvite {
                    publishAlanInvite = false
                    selectedInviteAlanID = nil
                } else if admins.count == 1 {
                    selectedInviteAlanID = admins[0].id
                    publishAlanInvite = true
                } else {
                    showAlanInvitePicker = true
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: publishAlanInvite ? "checkmark.circle.fill" : "link")
                    Text(publishAlanInvite ? "Alan daveti: \(selectedInviteAlan?.name ?? "Alan")" : "Alan daveti yayınla")
                        .lineLimit(1)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(publishAlanInvite ? Koz.onEmber : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(publishAlanInvite ? Color(hex: "FFB36B") : Color(hex: "1D2338").opacity(0.92))
                .clipShape(Capsule())
            }
            .buttonStyle(KODEPressButtonStyle())
        }
    }

    private var audienceTogglePill: some View {
        HStack(spacing: 6) {
            Button {
                if model.storyAudienceWorld {
                    model.storyAudienceWorld = false
                    model.storyAudienceCloseFriends = false
                } else if model.storyAudienceCloseFriends {
                    model.storyAudienceCloseFriends = false
                    if model.worldRulesAccepted {
                        model.storyAudienceWorld = true
                    } else {
                        showWorldRulesGate = true
                    }
                } else {
                    model.storyAudienceCloseFriends = true
                    if model.eligibleCloseFriends().isEmpty {
                        showCloseFriendsPicker = true
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    if model.storyAudienceWorld {
                        KODEWorldStoryRing(size: 18)
                    } else {
                        Image(systemName: model.storyAudienceCloseFriends ? "star.fill" : "person.2.fill")
                            .font(.caption.weight(.bold))
                    }
                    Text(model.storyAudienceWorld ? "KODE World" : (model.storyAudienceCloseFriends ? "Yakın (\(model.eligibleCloseFriends().count))" : "Arkadaşlar"))
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle((model.storyAudienceWorld || model.storyAudienceCloseFriends) ? Color(hex: "FFB36B") : .white)
                .padding(.horizontal, 11)
                .padding(.vertical, 11)
                .background(Color(hex: "1D2338").opacity(0.92))
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(
                        (model.storyAudienceWorld || model.storyAudienceCloseFriends) ? Color(hex: "FF7A6B").opacity(0.75) : Color.white.opacity(0.2),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(KODEPressButtonStyle())

            if model.storyAudienceCloseFriends && !model.storyAudienceWorld {
                Button {
                    showCloseFriendsPicker = true
                } label: {
                    Image(systemName: "person.badge.plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "FFB36B"))
                        .frame(width: 36, height: 36)
                        .background(Color(hex: "1D2338").opacity(0.92))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color(hex: "FF7A6B").opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Yakın arkadaşları düzenle")
            }
        }
    }

    private var storyTools: some View {
        VStack(spacing: 8) {
            HStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(fonts, id: \.self) { name in
                            Button(name.split(separator: "-").first.map(String.init) ?? name) { fontName = name }
                                .font(.custom(name, size: 14))
                                .foregroundStyle(fontName == name ? Color(hex: "FFB36B") : .white)
                        }
                    }
                    .padding(.horizontal, 14)
                }
                Button(textBackdrop == 0 ? "Gölge" : (textBackdrop == 1 ? "Kutu" : "Vurgu")) {
                    textBackdrop = (textBackdrop + 1) % 3
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.18))
                .clipShape(Capsule())
                Button("Bitti") { editingOverlay = false }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "FFB36B"))
                    .padding(.trailing, 14)
            }
            HStack(spacing: 10) {
                ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                    Button { colorIndex = index } label: {
                        Circle().fill(color).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(.white.opacity(colorIndex == index ? 1 : 0.25), lineWidth: 2))
                    }
                }
                Slider(value: $textSize, in: 18...48)
                    .tint(Color(hex: "FFB36B"))
            }
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 10)
        .background(.black.opacity(0.62))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12)
    }

    private var drawingTools: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                    Button { brushColorIndex = index } label: {
                        Circle().fill(color).frame(width: 24, height: 24)
                            .overlay(Circle().stroke(.white.opacity(brushColorIndex == index ? 1 : 0.25), lineWidth: 2.2))
                    }
                }
                Spacer()
                Button(brushWidth <= 4 ? "İnce" : (brushWidth <= 7 ? "Orta" : "Kalın")) {
                    brushWidth = brushWidth <= 4 ? 6 : (brushWidth <= 7 ? 11 : 3)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.18))
                .clipShape(Capsule())
                if !strokes.isEmpty {
                    Button("Temizle") { strokes.removeAll() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(hex: "F87171"))
                }
                Button("Bitti") { drawingMode = false }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "FFB36B"))
            }
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 10)
        .background(.black.opacity(0.62))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12)
    }

    private var filterTools: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(StoryColorFilter.allCases) { filter in
                    Button {
                        selectedFilter = filter
                    } label: {
                        Text(filter.turkishLabel)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(selectedFilter == filter ? Koz.ink : .white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selectedFilter == filter ? Color(hex: "FFB36B") : Color.black.opacity(0.55))
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private func updateFilteredPreview() {
        guard let photoJPEG, let image = UIImage(data: photoJPEG) else {
            filteredPreview = nil
            return
        }
        filteredPreview = selectedFilter.apply(to: image)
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
                    .buttonStyle(KODEPillButtonStyle(role: .accentTint))
            }
            Button(action: shareStory) {
                Text(publishing ? "Yükleniyor" : "Hikayende paylaş")
            }
            .buttonStyle(KODEPrimaryButtonStyle())
            .opacity(publishing ? 0.55 : 1)
            .disabled(photoJPEG == nil || publishing)
            .padding(.horizontal, 20)
            Button("Vazgeç") { dismiss() }
                .buttonStyle(KODESecondaryButtonStyle())
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .background(.black.opacity(0.45))
    }

    private func tool(_ title: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if title.contains(".") {
                    Image(systemName: title)
                } else {
                    Text(title)
                }
            }
        }
        .buttonStyle(KODEPillButtonStyle(role: active ? .primary : .secondary))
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
            let inviteAlan = publishAlanInvite ? selectedInviteAlan : nil
            if publishAlanInvite && inviteAlan == nil {
                publishing = false
                showAlanInvitePicker = true
                return
            }
            let ok: Bool
            if model.storyAudienceWorld {
                ok = await model.publishWorldStory(caption: overlay, imageJPEG: rendered, alanInvite: inviteAlan)
            } else if model.storyAudienceCloseFriends {
                ok = await model.publishCloseFriendsStory(caption: overlay, imageJPEG: rendered, alanInvite: inviteAlan)
            } else {
                ok = await model.publishFeed(caption: overlay, imageJPEG: rendered, story: true, alanInvite: inviteAlan)
            }
            publishing = false
            if ok { dismiss() }
            else { publishError = model.toast ?? "Hikâye yüklenemedi. Yeniden deneyin." }
        }
    }

    private func renderStory(_ data: Data) -> Data? {
        guard let rawImage = UIImage(data: data) else { return nil }
        let image = selectedFilter.apply(to: rawImage)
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
            let origin = CGPoint(x: (canvas.width - draw.width) / 2 + offset.width * 2.5, y: (canvas.height - draw.height) / 2 + offset.height * 2.5)
            let ctx = UIGraphicsGetCurrentContext()
            ctx?.saveGState()
            ctx?.translateBy(x: canvas.width / 2, y: canvas.height / 2)
            ctx?.rotate(by: CGFloat(rotation.radians))
            ctx?.translateBy(x: -canvas.width / 2, y: -canvas.height / 2)
            image.draw(in: CGRect(origin: origin, size: draw))
            ctx?.restoreGState()

            // Freehand strokes
            for stroke in strokes where stroke.points.count > 1 {
                ctx?.saveGState()
                ctx?.setStrokeColor(UIColor(stroke.color).cgColor)
                ctx?.setLineWidth(stroke.width * 2.6)
                ctx?.setLineCap(.round)
                ctx?.setLineJoin(.round)
                let first = CGPoint(x: stroke.points[0].x * canvas.width, y: stroke.points[0].y * canvas.height)
                ctx?.move(to: first)
                for pt in stroke.points.dropFirst() {
                    ctx?.addLine(to: CGPoint(x: pt.x * canvas.width, y: pt.y * canvas.height))
                }
                ctx?.strokePath()
                ctx?.restoreGState()
            }

            // Text overlay with backdrop
            let text = overlay.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                let uiFont = UIFont(name: fontName, size: textSize * textScale * 2.2) ?? UIFont.boldSystemFont(ofSize: textSize * textScale * 2.2)
                let fgColor = textBackdrop == 2 ? UIColor(red: 0.043, green: 0.067, blue: 0.11, alpha: 1) : UIColor(textColor)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: uiFont,
                    .foregroundColor: fgColor,
                    .paragraphStyle: paragraph,
                ]
                let maxBox = CGSize(width: canvas.width - 180, height: 420)
                let styled = KODEEmojiRenderer.attributedString(text, attributes: attrs, fontSize: uiFont.pointSize, enabled: model.settings.kodeEmoji)
                let bounds = styled.boundingRect(with: maxBox, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                let padX: CGFloat = 32
                let padY: CGFloat = 18
                let boxRect = CGRect(
                    x: -(bounds.width / 2 + padX),
                    y: -(bounds.height / 2 + padY),
                    width: bounds.width + padX * 2,
                    height: bounds.height + padY * 2
                )
                ctx?.saveGState()
                ctx?.translateBy(x: canvas.width / 2 + textOffset.width * 2.2, y: canvas.height * 0.48 + textOffset.height * 2.2)
                ctx?.rotate(by: CGFloat(textRotation.radians))
                if textBackdrop == 1 {
                    UIColor.black.withAlphaComponent(0.62).setFill()
                    UIBezierPath(roundedRect: boxRect, cornerRadius: 24).fill()
                } else if textBackdrop == 2 {
                    UIColor(textColor).withAlphaComponent(0.92).setFill()
                    UIBezierPath(roundedRect: boxRect, cornerRadius: 24).fill()
                }
                styled.draw(
                    with: CGRect(x: -bounds.width / 2, y: -bounds.height / 2, width: bounds.width, height: bounds.height + 8),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                ctx?.restoreGState()
            }

            // Emoji & SF Symbol stickers
            for sticker in stickers {
                ctx?.saveGState()
                ctx?.translateBy(x: canvas.width / 2 + sticker.offset.width * 2.2, y: canvas.height / 2 + sticker.offset.height * 2.2)
                ctx?.rotate(by: CGFloat(sticker.rotation.radians))
                if let emoji = sticker.emoji {
                    if model.settings.kodeEmoji, let image = KODEEmojiStore.shared.image(for: emoji, large: true) {
                        let side = 104 * sticker.scale * 1.25
                        image.draw(in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
                    } else {
                        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 104 * sticker.scale)]
                        let sz = (emoji as NSString).size(withAttributes: attrs)
                        (emoji as NSString).draw(at: CGPoint(x: -sz.width / 2, y: -sz.height / 2), withAttributes: attrs)
                    }
                } else {
                    let config = UIImage.SymbolConfiguration(pointSize: 84 * sticker.scale, weight: .bold)
                    if let sym = UIImage(systemName: sticker.symbol, withConfiguration: config)?.withTintColor(UIColor(model.palette.accent), renderingMode: .alwaysOriginal) {
                        sym.draw(in: CGRect(x: -sym.size.width / 2, y: -sym.size.height / 2, width: sym.size.width, height: sym.size.height))
                    }
                }
                ctx?.restoreGState()
            }
        }
        return rendered.jpegData(compressionQuality: 0.80)
    }
}

enum StoryColorFilter: String, CaseIterable, Identifiable {
    case original, gece, canli, sicak, mono
    var id: String { rawValue }
    var turkishLabel: String {
        switch self {
        case .original: return "Orijinal"
        case .gece: return "Gece"
        case .canli: return "Canlı"
        case .sicak: return "Sıcak"
        case .mono: return "S/B"
        }
    }

    func apply(to image: UIImage) -> UIImage {
        guard self != .original, let ci = CIImage(image: image) else { return image }
        let out: CIImage?
        switch self {
        case .original:
            return image
        case .gece:
            let f = CIFilter.colorControls()
            f.inputImage = ci
            f.saturation = 0.88
            f.contrast = 1.14
            f.brightness = -0.05
            out = f.outputImage
        case .canli:
            let f = CIFilter.vibrance()
            f.inputImage = ci
            f.amount = 0.75
            out = f.outputImage
        case .sicak:
            let f = CIFilter.temperatureAndTint()
            f.inputImage = ci
            f.neutral = CIVector(x: 6500, y: 0)
            f.targetNeutral = CIVector(x: 5200, y: 0)
            out = f.outputImage
        case .mono:
            let f = CIFilter.photoEffectMono()
            f.inputImage = ci
            out = f.outputImage
        }
        guard let output = out,
              let cg = CIContext().createCGImage(output, from: output.extent) else {
            return image
        }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }
}

struct StoryStroke: Identifiable {
    var id = UUID()
    var points: [CGPoint]
    var color: Color
    var width: CGFloat
}

struct StorySticker: Identifiable {
    var id = UUID()
    var symbol: String
    var emoji: String? = nil
    var offset: CGSize = .zero
    var dragStart: CGSize = .zero
    var scale: CGFloat = 1
    var rotation: Angle = .zero
}

/// Unified full-screen presentation for KodeFeedView so only one fullScreenCover
/// modifier is attached to the view hierarchy.
private enum FeedFullScreenCover: Identifiable {
    case story(StoryPresentation)
    case world
    case photo(FeedPhotoPresentation)

    var id: String {
        switch self {
        case .story(let presentation): return "story-\(presentation.id.uuidString)"
        case .world: return "world"
        case .photo(let preview): return "photo-\(preview.id.uuidString)"
        }
    }
}

private struct FeedPhotoPresentation: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// Feed photo with a clamped aspect (4:5 … 1.91:1). Fill only when the clamp crops.
private struct FeedPostPhotoView: View {
    let image: UIImage
    var onTap: () -> Void

    private var displayAspect: CGFloat {
        let width = max(image.size.width, 1)
        let height = max(image.size.height, 1)
        return min(1.91, max(4.0 / 5.0, width / height))
    }

    var body: some View {
        Color.clear
            .aspectRatio(displayAspect, contentMode: .fit)
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            .onTapGesture(perform: onTap)
            .accessibilityLabel("Gönderi fotoğrafı")
            .accessibilityAddTraits(.isButton)
    }
}

/// One presentation of the story viewer. A fresh UUID gives each opening a
/// distinct identity for fullScreenCover(item:).
private struct StoryPresentation: Identifiable {
    let id = UUID()
    let storyID: String
    let opensOwnStories: Bool
}

struct StoryViewer: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let startID: String
    /// True when opened from the "Sen" bubble: after the last own story an end
    /// card offers sharing a new story instead of closing straight away.
    var offersShareAtOwnEnd: Bool = false
    @State private var showOwnEndCard = false
    @State private var endCardShown = false
    @State private var replayTick = 0
    @State private var index = 0
    @State private var progress: CGFloat = 0
    @State private var paused = false
    @State private var dragDown: CGFloat = 0
    @State private var showAudience = false
    @State private var showAuthorCard = false
    @State private var reportItem: KodeFeedItem?
    @State private var blockItem: KodeFeedItem?
    @State private var reply = ""
    @State private var showEmojiTray = false
    @State private var floatingEmoji: String? = nil
    private let storyEmojis = StoryEmojiReactionRules.defaultEmojis

    private var stories: [KodeFeedItem] {
        let active = model.feedItems.filter { $0.kind == "story" && !$0.isExpired }
        if offersShareAtOwnEnd {
            return active
                .filter { $0.authorID == model.kodeID }
                .sorted { $0.createdAt < $1.createdAt }
        }
        let friendsOnly = active.filter { $0.authorID != model.kodeID }
        let byID = KodeDictionary.fromPairs(friendsOnly.map { ($0.id, $0) })
        let slots = WorldStories.groupByAuthor(
            friendsOnly.map { (id: $0.id, authorID: $0.authorID, createdAt: $0.createdAt) }
        )
        let ordered = slots.flatMap { slot in slot.storyIDs.compactMap { byID[$0] } }
        return ordered.isEmpty ? active : ordered
    }

    private var live: KodeFeedItem? {
        guard stories.indices.contains(index) else { return stories.first }
        return stories[index]
    }

    private func storyInviteCode(_ item: KodeFeedItem) -> String? {
        if let code = item.alanInviteCode, !code.isEmpty { return code }
        return model.storyInviteCode(in: item.caption)
    }

    private var currentAuthorStories: [KodeFeedItem] {
        guard let live else { return [] }
        return stories.filter { $0.authorID == live.authorID }
    }

    private var currentAuthorStoryIndex: Int {
        guard let live else { return 0 }
        return currentAuthorStories.firstIndex(where: { $0.id == live.id }) ?? 0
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
            if let live, let code = storyInviteCode(live), StoryInviteHotspot.parse(storyID: live.id) == nil {
                AlanLinkInviteCard(
                    message: ChatMessage(
                        id: live.id,
                        contactID: live.authorID,
                        kind: .text,
                        text: live.alanInviteName ?? "Alan daveti",
                        audioFile: nil,
                        mediaFile: nil,
                        outgoing: false,
                        createdAt: live.createdAt,
                        expiresAt: live.expiresAt,
                        status: .delivered,
                        replyTo: nil,
                        reaction: nil,
                        listened: true,
                        collapsed: false
                    ),
                    code: code,
                    persistStatus: false
                )
                .allowsHitTesting(true)
            }
            if let live, let code = storyInviteCode(live),
               let hotspot = StoryInviteHotspot.parse(storyID: live.id),
               let data = live.imageJPEG, let image = UIImage(data: data) {
                StoryInviteHotspotButton(hotspot: hotspot, imageSize: image.size, fill: false) {
                    model.jumpToAlanInvite(code: code)
                    dismiss()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            VStack(spacing: 10) {
                let authorStories = currentAuthorStories
                let authorIdx = currentAuthorStoryIndex
                HStack(spacing: 4) {
                    ForEach(authorStories.indices, id: \.self) { i in
                        GeometryReader { geo in
                            Capsule().fill(Color.white.opacity(0.28))
                            Capsule().fill(Color.white)
                                .frame(width: geo.size.width * (i < authorIdx ? 1 : (i == authorIdx ? progress : 0)))
                        }
                        .frame(height: 3)
                    }
                }
                .padding(.horizontal, 12)
                HStack(spacing: 10) {
                    if let live {
                        KozAvatarLink(
                            personID: live.authorID,
                            name: model.shownFeedName(authorID: live.authorID, stored: live.authorName),
                            onPresentationChange: { showAuthorCard = $0 }
                        ) {
                            FeedAuthorAvatar(item: live, size: 36)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(model.shownFeedName(authorID: live.authorID, stored: live.authorName))
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                if authorStories.count > 1 {
                                    Text("\(authorIdx + 1)/\(authorStories.count)")
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(Color(hex: "FFB36B"))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.white.opacity(0.14))
                                        .clipShape(Capsule())
                                }
                            }
                            HStack(spacing: 6) {
                                if live.authorID == model.kodeID {
                                    TimelineView(.periodic(from: .now, by: 30)) { context in
                                        Text(FeedTTLLabel.authorRemaining(expiresAt: live.expiresAt, now: context.date))
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(Color(hex: "F5B544"))
                                    }
                                } else {
                                    Text(WorldStories.relativeAgeTurkish(createdAt: live.createdAt))
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.72))
                                }
                                if live.isCloseFriendsStory {
                                    StoryCloseFriendsBadge()
                                }
                            }
                        }
                    }
                    Spacer()
                    if let live, live.authorID != model.kodeID {
                        Menu {
                            Button("Şikayet et", systemImage: "exclamationmark.triangle") { reportItem = live }
                            Button("Engelle", systemImage: "hand.raised", role: .destructive) { blockItem = live }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(.black.opacity(0.46))
                                .clipShape(Circle())
                        }
                        .accessibilityLabel("Seçenekler")
                    }
                    KCloseButton { dismiss() }
                }
                .padding(.horizontal, 16)
                Spacer()
                if let live, let summaries = model.storyAudience[live.id]?.emojiSummaries, !summaries.isEmpty {
                    StoryEmojiSummaryStrip(summaries: summaries) { emoji in
                        if live.authorID != model.kodeID {
                            model.reactStoryEmoji(emoji, on: live)
                            floatingEmoji = emoji
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                                if floatingEmoji == emoji { floatingEmoji = nil }
                            }
                        }
                    }
                }
                if let live, let code = storyInviteCode(live), StoryInviteHotspot.parse(storyID: live.id) == nil {
                    Button {
                        model.jumpToAlanInvite(code: code)
                        dismiss()
                    } label: {
                        Text("Katıl")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(Color(hex: "1E1420"))
                            .frame(maxWidth: .infinity)
                            .frame(height: KozStoryInviteMetrics.joinButtonHeight)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: "FFD7A1"), Color(hex: "FFB36B"), Color(hex: "FF8A4C")],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color(hex: "FFF4E6"), lineWidth: 1.5))
                            .shadow(color: Color.black.opacity(0.35), radius: 8, y: 3)
                    }
                    .padding(.horizontal, 16)
                    .accessibilityLabel(live.alanInviteName.map { "\($0) Alanına katıl" } ?? "Alan'a katıl")
                }
                HStack(spacing: 12) {
                    TextField("Yanıtla", text: $reply)
                        .font(KozFont.body(14))
                        .padding(.horizontal, 16)
                        .frame(height: 46)
                        .background(Capsule().fill(Koz.ink.opacity(0.55)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
                        .foregroundStyle(.white)
                        .onSubmit {
                            guard let live else { return }
                            model.sendStoryEmoji(reply, about: live)
                            reply = ""
                        }
                    if let live, WorldStories.canSpark(authorID: live.authorID, ownIdentity: model.kodeID, sparkedByMe: false) {
                        Button {
                            KODEHaptics.tap()
                            model.sparkStory(live)
                        } label: {
                            KozSparkOrb(side: 48, count: live.likeCount, active: live.liked)
                                .contentShape(Circle())
                        }
                        .buttonStyle(KODEPressButtonStyle())
                        .disabled(live.liked)
                        .accessibilityLabel(live.liked ? "Spark’landı" : "Spark")
                    } else if let live, (live.likeCount ?? 0) > 0 {
                        FeedSparkCount(count: live.likeCount ?? 0, prominent: true)
                    }
                    if live?.authorID != model.kodeID {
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
            if let floatingEmoji {
                KODEEmojiGlyph(emoji: floatingEmoji, size: 76)
                    .shadow(color: .black.opacity(0.45), radius: 12)
                    .transition(.scale.combined(with: .opacity))
                    .allowsHitTesting(false)
            }
            if showOwnEndCard {
                ownStoryEndCard
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            if showEmojiTray, let live, live.authorID != model.kodeID {
                HStack(spacing: 18) {
                    ForEach(storyEmojis, id: \.self) { emoji in
                        Button {
                            model.reactStoryEmoji(emoji, on: live)
                            floatingEmoji = emoji
                            showEmojiTray = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                                if floatingEmoji == emoji { floatingEmoji = nil }
                            }
                        } label: {
                            KODEEmojiGlyph(emoji: emoji, size: 34)
                                .scaleEffect(showEmojiTray ? 1.08 : 0.6)
                                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: showEmojiTray)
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
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: showOwnEndCard)
        .onAppear {
            showOwnEndCard = false
            endCardShown = false
            if stories.isEmpty {
                dismiss()
                return
            }
            index = stories.firstIndex(where: { $0.id == startID }) ?? 0
            if let live { model.markFeedViewed(live) }
        }
        .task(id: "\(index)-\(replayTick)") {
            guard !showOwnEndCard else { return }
            progress = 0
            if let live {
                model.markStorySeen(live.id)
                model.markFeedViewed(live)
                await model.refreshFeedReactions(live)
            }
            while progress < 1, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 50_000_000)
                if !paused && !showOwnEndCard && !showAudience && !showAuthorCard && reportItem == nil && blockItem == nil { progress += 0.01 }
            }
            if !Task.isCancelled, progress >= 1 { step(1) }
        }
        .sheet(isPresented: $showAudience) {
            if let live { StoryAudienceView(item: live) }
        }
        .modifier(FeedSafetyDialogs(report: $reportItem, block: $blockItem) { dismiss() })
    }

    private func step(_ delta: Int) {
        if showOwnEndCard {
            // Tapping back from the end card returns to the last own story.
            if delta < 0 {
                showOwnEndCard = false
                progress = 0
                replayTick += 1
            }
            return
        }
        let next = index + delta
        if delta > 0, shouldOfferShare(after: next) {
            progress = 1
            endCardShown = true
            showOwnEndCard = true
            return
        }
        if stories.indices.contains(next) {
            index = next
            progress = 0
        } else if delta > 0 {
            dismiss()
        }
    }

    private func shouldOfferShare(after next: Int) -> Bool {
        guard offersShareAtOwnEnd, !endCardShown, live?.authorID == model.kodeID else { return false }
        guard stories.indices.contains(next) else { return true }
        return stories[next].authorID != model.kodeID
    }

    private var ownStoryEndCard: some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
            VStack(spacing: 18) {
                ZStack(alignment: .bottomTrailing) {
                    KAvatar(name: model.ownFeedAuthorName(), personID: model.kodeID, size: 92, animated: true)
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Color(hex: "FF7A6B"))
                        .background(Circle().fill(Koz.ink).padding(3))
                        .offset(x: 4, y: 4)
                }
                VStack(spacing: 6) {
                    Text("Hikâyelerin bitti")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Yeni bir hikâye paylaşmak ister misin?")
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                }
                VStack(spacing: 10) {
                    Button {
                        KODEHaptics.tap()
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            model.showStoryCreator = true
                        }
                    } label: {
                        Label("Yeni hikâye ekle", systemImage: "plus")
                    }
                    .buttonStyle(KODEPrimaryButtonStyle())
                    Button {
                        dismiss()
                    } label: {
                        Text("Kapat")
                    }
                    .buttonStyle(KODESecondaryButtonStyle())
                }
                .padding(.top, 4)
            }
            .padding(26)
            .frame(maxWidth: 340)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Koz.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color(hex: "FFB36B").opacity(0.35), lineWidth: 1)
            )
            .padding(.horizontal, 28)
            VStack {
                HStack {
                    Spacer()
                    KCloseButton { dismiss() }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                Spacer()
            }
        }
        .contentShape(Rectangle())
    }
}

struct StoryAudienceView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let item: KodeFeedItem

    var body: some View {
        NavigationStack {
            List {
                sparkSection
                emojiSection
                Section("Görenler") {
                    let people = model.storyAudience[item.id]?.viewerPeople ?? []
                    let sparkIDs = Set((model.storyAudience[item.id]?.sparkers ?? []).map(\.id))
                    if people.isEmpty { Text("Henüz görüntüleme yok").foregroundStyle(model.palette.secondary).listRowBackground(model.palette.surface) }
                    ForEach(people) { person in
                        HStack(spacing: 10) {
                            KozAvatarLink(personID: person.id, name: person.name) {
                                KAvatar(name: person.name, personID: person.id, size: 32)
                            }
                            Text(person.name).foregroundStyle(model.palette.text)
                            Spacer()
                            if sparkIDs.contains(person.id) {
                                SparkGlowMark(size: 18)
                            }
                        }
                        .listRowBackground(model.palette.surface)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(KozBackdrop())
            .listStyle(.insetGrouped)
            .task { await model.refreshFeedReactions(item) }
            .navigationTitle("Görüntüleyenler")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
    }

    @ViewBuilder
    private var emojiSection: some View {
        let reactions = model.storyAudience[item.id]?.emojiReactions ?? []
        if !reactions.isEmpty {
            Section("Emoji Tepkileri") {
                ForEach(reactions) { reaction in
                    HStack(spacing: 10) {
                        KozAvatarLink(personID: reaction.id, name: reaction.name) {
                            KAvatar(name: reaction.name, personID: reaction.id, size: 32)
                        }
                        Text(reaction.name).foregroundStyle(model.palette.text)
                        Spacer()
                        KODEEmojiGlyph(emoji: reaction.emoji, size: 20)
                    }
                    .listRowBackground(model.palette.surface)
                }
            }
        }
    }

    private var sparkSection: some View {
        let sparkers = model.storyAudience[item.id]?.sparkers ?? []
        return Section {
            HStack(spacing: 10) {
                SparkGlowMark(size: 28)
                Text("Spark")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(model.palette.accent)
                Spacer()
                Text("\(sparkers.count)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(model.palette.text)
            }
            .padding(.vertical, 4)
            .listRowBackground(
                LinearGradient(
                    colors: [model.palette.accent.opacity(0.22), model.palette.surface],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            if sparkers.isEmpty {
                Text("Henüz Spark yok")
                    .foregroundStyle(model.palette.secondary)
                    .listRowBackground(model.palette.surface)
            }
            ForEach(sparkers) { person in
                HStack(spacing: 10) {
                    KozAvatarLink(personID: person.id, name: person.name) {
                        KAvatar(name: person.name, personID: person.id, size: 36)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(person.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(model.palette.text)
                        Text(sparkTime(person.createdAt))
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                    Spacer()
                    SparkGlowMark(size: 20)
                }
                .listRowBackground(model.palette.surface)
            }
        }
    }

    private func sparkTime(_ date: Date?) -> String {
        guard let date else { return "Spark" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

struct FeedSparkCount: View {
    @EnvironmentObject var model: AppModel
    let count: Int
    var prominent = false

    var body: some View {
        HStack(spacing: 6) {
            SparkGlowMark(size: prominent ? 22 : 18)
                .allowsHitTesting(false)
                .opacity(count == 0 ? 0.35 : 1)
            if count == 0 {
                Text("Henüz Spark yok")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            } else {
                Text("\(count)")
                    .font(prominent ? .headline.monospacedDigit() : .caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(model.palette.accent)
                    .shadow(color: model.palette.accent.opacity(0.55), radius: 6)
            }
        }
    }
}

struct FeedSparkControl: View {
    @EnvironmentObject var model: AppModel
    let item: KodeFeedItem
    var onCount: () -> Void

    var body: some View {
        let isOwn = WorldStories.isOwnStory(authorID: item.authorID, ownIdentity: model.kodeID)
        HStack(spacing: 8) {
            if isOwn {
                Button {
                    KODEHaptics.tap()
                    onCount()
                } label: {
                    FeedSparkCount(count: item.likeCount ?? 0, prominent: true)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(model.palette.elevated)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(model.palette.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())
            } else {
                Button {
                    KODEHaptics.tap()
                    model.sparkFeed(item)
                } label: {
                    KozSparkOrb(side: 36, active: item.liked)
                        .opacity(item.liked ? 1 : 0.85)
                        .contentShape(Circle())
                }
                .disabled(item.liked)
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel(item.liked ? "Spark’landı" : "Spark gönder")

                Button {
                    KODEHaptics.tap()
                    onCount()
                } label: {
                    HStack(spacing: 4) {
                        SparkEmblemView(size: 14, animated: false, showHalo: false)
                            .opacity((item.likeCount ?? 0) > 0 ? 1 : 0.55)
                        Text("\(item.likeCount ?? 0)")
                            .font(KODEType.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle((item.likeCount ?? 0) > 0 ? model.palette.accent : model.palette.secondary)
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36)
                    .background(model.palette.elevated)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(model.palette.hairline, lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("\(item.likeCount ?? 0) Spark")
            }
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
                let sparkers = model.storyAudience[item.id]?.sparkers ?? []
                if sparkers.isEmpty {
                    Text("Henüz Spark yok").foregroundStyle(model.palette.secondary)
                        .listRowBackground(model.palette.surface)
                }
                ForEach(sparkers) { person in
                    HStack(spacing: 10) {
                        KozAvatarLink(personID: person.id, name: person.name) {
                            KAvatar(name: person.name, personID: person.id, size: 34)
                        }
                        Text(person.name).foregroundStyle(model.palette.text)
                        Spacer()
                        SparkEmblemView(size: 16, animated: false, showHalo: false)
                    }
                    .listRowBackground(model.palette.surface)
                }
                Section("Görenler") {
                    let viewers = model.storyAudience[item.id]?.viewers ?? []
                    if viewers.isEmpty {
                        Text("Henüz görüntüleme yok").foregroundStyle(model.palette.secondary)
                            .listRowBackground(model.palette.surface)
                    }
                    let people = model.storyAudience[item.id]?.viewerPeople ?? []
                    if people.isEmpty {
                        ForEach(viewers, id: \.self) { name in
                            HStack(spacing: 10) {
                                KozAvatarLink(name: name) {
                                    KAvatar(name: name, size: 32)
                                }
                                Text(name).foregroundStyle(model.palette.text)
                            }
                            .listRowBackground(model.palette.surface)
                        }
                    } else {
                        ForEach(people) { person in
                            HStack(spacing: 10) {
                                KozAvatarLink(personID: person.id, name: person.name) {
                                    KAvatar(name: person.name, personID: person.id, size: 32)
                                }
                                Text(person.name).foregroundStyle(model.palette.text)
                            }
                            .listRowBackground(model.palette.surface)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(KozBackdrop())
            .listStyle(.insetGrouped)
            .navigationTitle("Spark")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            .task { await model.refreshFeedReactions(item) }
        }
    }
}

struct FeedActivityView: View {
    @EnvironmentObject var model: AppModel
    @State private var clearedItems: [FeedActivityItem] = []
    @State private var clearedMissedIDs: Set<String> = []
    @State private var undoToken: UUID?

    var groups: [(String, [FeedActivityItem])] {
        Dictionary(grouping: model.feedActivity.filter { NotificationCopy.belongsInInbox(kind: $0.kind) }, by: \.postID)
            .map { ($0.key, $0.value) }
            .sorted { lhs, rhs in
                let leftUnread = lhs.1.contains { !$0.read }
                let rightUnread = rhs.1.contains { !$0.read }
                if leftUnread != rightUnread { return leftUnread && !rightUnread }
                return (lhs.1.first?.createdAt ?? .distantPast) > (rhs.1.first?.createdAt ?? .distantPast)
            }
    }

    var body: some View {
        let rows = groups
        let unread = rows.filter { $0.1.contains { !$0.read } }.count
        VStack(spacing: 0) {
            header(unread: unread, empty: rows.isEmpty)
            if rows.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(rows, id: \.0) { postID, items in
                            notificationRow(postID: postID, rows: items)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KozBackdrop())
        .overlay(alignment: .bottom) {
            if undoToken != nil {
                undoBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: undoToken)
        .task(id: undoToken) {
            guard undoToken != nil else { return }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            undoToken = nil
            clearedItems = []
            clearedMissedIDs = []
        }
    }

    private func header(unread: Int, empty: Bool) -> some View {
        HStack(spacing: 12) {
            KozIconButton(icon: "chevron.left", label: "Geri") { model.showFeedActivity = false }
            VStack(alignment: .leading, spacing: 2) {
                Text("Bildirimler")
                    .font(KozFont.display(22))
                    .foregroundStyle(Koz.paper)
                if unread > 0 {
                    Text("\(unread) yeni")
                        .font(KozFont.body(12, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                }
            }
            Spacer()
            if !empty {
                Button(action: clearAll) {
                    HStack(spacing: 6) {
                        KozSweepGlyph(size: 16)
                        Text("Temizle").font(KozFont.body(13, weight: .bold, relativeTo: .subheadline))
                    }
                    .foregroundStyle(Koz.emberSoft)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(Koz.fold(19, sharp: 6).fill(Koz.ember.opacity(0.16)))
                    .overlay(Koz.fold(19, sharp: 6).stroke(Koz.ember.opacity(0.55), lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Bildirimleri temizle")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bell")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Koz.apricot)
                .frame(width: 72, height: 72)
                .kozCard(radius: 24, folded: true)
            Text("Henüz bildirim yok")
                .font(KozFont.display(20))
                .foregroundStyle(Koz.paper)
                .padding(.top, 6)
            Text("Her şey tertemiz.")
                .font(KozFont.body(13))
                .foregroundStyle(Koz.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var undoBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Koz.ok)
            Text("Bildirimler temizlendi")
                .font(KozFont.body(13.5, weight: .medium))
                .foregroundStyle(Koz.paper)
            Spacer()
            Button("Geri al") {
                model.restoreNotifications(clearedItems, missedCallIDs: clearedMissedIDs)
                clearedItems = []
                clearedMissedIDs = []
                undoToken = nil
            }
            .font(KozFont.body(14, weight: .bold))
            .foregroundStyle(Koz.apricot)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Koz.raised))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Koz.lineStrong, lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
    }

    private func clearAll() {
        KODEHaptics.tap()
        clearedItems = model.feedActivity
        clearedMissedIDs = Set(model.calls.filter(\.missed).map(\.id))
        model.clearNotifications()
        undoToken = UUID()
    }

    private func notificationRow(postID: String, rows: [FeedActivityItem]) -> some View {
        let item = rows[0]
        let unread = rows.contains { !$0.read }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                KozAvatarLink(personID: item.actorID, name: item.actorName) {
                    KAvatar(name: item.actorName, personID: item.actorID, size: 44, staticRender: true)
                }
                Button {
                    open(item, postID: postID)
                } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.actorName)
                                .font(KozFont.body(14.5, weight: .semibold))
                                .foregroundStyle(Koz.paper)
                                .lineLimit(1)
                            KODEEmojiText(NotificationCopy.action(kind: item.kind, text: item.text), size: 12.5, relativeTo: .caption)
                                .font(KozFont.body(12.5, relativeTo: .caption))
                                .foregroundStyle(Koz.muted)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 6) {
                            Text(NotificationCopy.relativeTime(from: item.createdAt))
                                .font(KozFont.mono(10.5))
                                .foregroundStyle(Koz.dim)
                            if unread {
                                Circle().fill(Koz.ember).frame(width: 7, height: 7)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            if item.kind == "friend", let contact = model.contacts.first(where: { $0.id == postID && $0.friendship == "pendingIn" }) {
                HStack(spacing: 8) {
                    KozButton(title: "Reddet", ghost: true, compact: true, expand: true) { model.declineFriend(contact) }
                    KozButton(title: "Kabul et", compact: true, expand: true) { model.acceptFriend(contact) }
                }
            }
        }
        .padding(12)
        .kozCard(radius: 20, folded: true)
        .opacity(unread ? 1 : 0.72)
    }

    private func open(_ item: FeedActivityItem, postID: String) {
        model.markActivityRead(postID: postID)
        model.showFeedActivity = false
        if item.kind == "friend" {
            model.selectedTab = 1
        } else if item.kind == "missed" || item.kind == "nudge" {
            model.pendingOpenChatID = item.actorID
            model.selectedTab = 0
        } else if let feed = model.feedItems.first(where: { $0.id == postID }) {
            model.worldHubSection = .feed
            model.selectedTab = 2
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                NotificationCenter.default.post(name: Notification.Name("kode.openFeed"), object: feed.id)
            }
        }
    }
}

