import SwiftUI
import KODECore

struct WorldStory: Identifiable, Equatable {
    var id: String
    var authorID: String
    var authorName: String
    var caption: String
    var imageJPEG: Data?
    var createdAt: Date
    var expiresAt: Date
    var sparkCount: Int = 0
    var sparkedByMe: Bool = false
    var isOwn: Bool? = nil
}

struct WorldRulesSheet: View {
    @EnvironmentObject var model: AppModel
    var onAccept: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(hex: "FF7A6B").opacity(0.16))
                            .frame(width: 44, height: 44)
                        KODEWorldIcon(size: 28)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("KODE World Kuralları")
                            .font(KODEType.title)
                            .foregroundStyle(model.palette.text)
                        Text("12 saatlik herkese açık hikâyeler")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                Text("KODE World herkese açık hikâyeler içindir. Uygunsuz içerik, taciz, spam ve şiddet yasaktır. Bildirilen içerik incelenir ve 3 şikâyette otomatik gizlenir. Sıfır tolerans geçerlidir.")
                    .font(KODEType.body)
                    .foregroundStyle(model.palette.secondary)
                Spacer()
                Button("Kabul ediyorum") {
                    model.acceptWorldRules()
                    onAccept()
                }
                .buttonStyle(KODEPrimaryButtonStyle())
            }
            .padding(24)
            .background(KozBackdrop())
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { model.showWorldRules = false } } }
        }
    }
}

struct WorldStoryViewer: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var onClose: (() -> Void)? = nil

    private func closeViewer() {
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }

    @State private var authorIndex = 0
    @State private var storyIndex = 0
    @State private var progress: CGFloat = 0
    @State private var manualPaused = false
    @State private var holdPaused = false
    @State private var dragDown: CGFloat = 0
    @State private var horizontalDrag: CGFloat = 0
    @State private var reportTarget: WorldStory?
    @State private var showComposer = false
    @State private var showRulesBeforeShare = false
    @State private var captionExpanded = false
    @State private var showAuthorCard = false

    private let storyDuration: TimeInterval = 6.0
    private let tickInterval: TimeInterval = 0.05

    private var slots: [WorldStories.AuthorSlot] {
        WorldStories.groupByAuthor(model.worldStories.map { ($0.id, $0.authorID, $0.createdAt) })
    }

    private var storiesByID: [String: WorldStory] {
        KodeDictionary.fromPairs(model.worldStories.map { ($0.id, $0) })
    }

    private var currentSlot: WorldStories.AuthorSlot? {
        guard !slots.isEmpty else { return nil }
        return slots[min(max(0, authorIndex), slots.count - 1)]
    }

    private var currentStories: [WorldStory] {
        (currentSlot?.storyIDs ?? []).compactMap { storiesByID[$0] }
    }

    private var currentStory: WorldStory? {
        guard !currentStories.isEmpty else { return nil }
        return currentStories[min(max(0, storyIndex), currentStories.count - 1)]
    }

    private var isPaused: Bool {
        manualPaused || holdPaused || reportTarget != nil || showComposer || showRulesBeforeShare || showAuthorCard
    }

    private var globalStoryPosition: (current: Int, total: Int) {
        let total = slots.reduce(0) { $0 + $1.storyIDs.count }
        guard total > 0 else { return (0, 0) }
        var before = 0
        for i in 0..<min(authorIndex, slots.count) {
            before += slots[i].storyIDs.count
        }
        return (min(total, before + storyIndex + 1), total)
    }

    var body: some View {
        ZStack {
            Color(hex: "05080F")
                .opacity(max(0.25, 1.0 - Double(dragDown / 420)))
                .ignoresSafeArea()

            if slots.isEmpty {
                emptyWorldView
            } else if let story = currentStory {
                storyStage(story)
                    .offset(x: horizontalDrag * 0.35, y: max(0, dragDown))
                    .scaleEffect(max(0.88, 1.0 - dragDown / 1600))
                    .clipShape(RoundedRectangle(cornerRadius: dragDown > 12 ? 26 : 0, style: .continuous))
                    .gesture(stageDragGesture)
            }
        }
        .task {
            await model.refreshWorldStories(reset: true)
            clampCursor()
            prefetchCurrent()
        }
        .task(id: "\(authorIndex)-\(storyIndex)-\(slots.count)") {
            clampCursor()
            prefetchCurrent()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(tickInterval * 1_000_000_000))
                guard !Task.isCancelled else { break }
                guard !isPaused, currentStory?.imageJPEG != nil, !slots.isEmpty else { continue }
                let step = CGFloat(tickInterval / storyDuration)
                if progress + step >= 1.0 {
                    advanceNext(autoDismiss: true)
                } else {
                    progress += step
                }
            }
        }
        .confirmationDialog("Şikayet et", isPresented: Binding(
            get: { reportTarget != nil },
            set: { if !$0 { reportTarget = nil } }
        ), titleVisibility: .visible) {
            ForEach(WorldStories.reasons, id: \.self) { reason in
                Button(WorldStories.turkishReason(reason)) {
                    if let target = reportTarget {
                        Task {
                            await model.reportWorldStory(target, reason: reason)
                            clampCursor()
                        }
                    }
                    reportTarget = nil
                }
            }
            Button("Vazgeç", role: .cancel) { reportTarget = nil }
        }
        .sheet(isPresented: $showRulesBeforeShare) {
            WorldRulesSheet {
                showRulesBeforeShare = false
                model.storyAudienceWorld = true
                showComposer = true
            }
            .presentationDetents([.medium])
        }
        .fullScreenCover(isPresented: $showComposer, onDismiss: {
            Task {
                await model.refreshWorldStories(reset: true)
                clampCursor()
            }
        }) {
            KodeTermsGate { StoryCreatorView() }
        }
    }

    private func storyStage(_ story: WorldStory) -> some View {
        GeometryReader { geo in
            ZStack {
                // Full-bleed story image
                if let data = story.imageJPEG, let image = UIImage(data: data) {
                    let inviteStory = model.storyInviteCode(in: story.caption) != nil
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: inviteStory ? .fit : .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    ZStack {
                        LinearGradient(
                            colors: [Koz.ink, Koz.surface],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        VStack(spacing: 12) {
                            KODEWorldIcon(size: 40)
                            ProgressView().tint(Color(hex: "FFB36B"))
                            Text("Hikâye yükleniyor…")
                                .font(KozFont.body(12.5, relativeTo: .caption))
                                .foregroundStyle(Color(hex: "A9AFC8"))
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }

                // Top & bottom cinematic scrims
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [.black.opacity(0.68), .black.opacity(0.22), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 170)
                    Spacer()
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.35), .black.opacity(0.78)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 220)
                }
                .allowsHitTesting(false)
                .opacity(holdPaused ? 0.15 : 1)
                .animation(.easeInOut(duration: 0.18), value: holdPaused)

                // Tap left / right zones + long-press to pause
                HStack(spacing: 0) {
                    Color.clear
                        .contentShape(Rectangle())
                        .frame(width: geo.size.width * 0.30)
                        .onTapGesture {
                            KODEHaptics.tap()
                            stepBackward()
                        }
                    Color.clear
                        .contentShape(Rectangle())
                        .frame(width: geo.size.width * 0.70)
                        .onTapGesture {
                            KODEHaptics.tap()
                            advanceNext(autoDismiss: true)
                        }
                }
                .onLongPressGesture(minimumDuration: 0.22, maximumDistance: 40, pressing: { pressing in
                    holdPaused = pressing
                }, perform: {})

                if let code = model.storyInviteCode(in: story.caption), StoryInviteHotspot.parse(storyID: story.id) == nil {
                    AlanLinkInviteCard(
                        message: ChatMessage(
                            id: story.id,
                            contactID: story.authorID,
                            kind: .text,
                            text: "Alan daveti",
                            audioFile: nil,
                            mediaFile: nil,
                            outgoing: false,
                            createdAt: story.createdAt,
                            expiresAt: story.expiresAt,
                            status: .delivered,
                            replyTo: nil,
                            reaction: nil,
                            listened: true,
                            collapsed: false
                        ),
                        code: code,
                        persistStatus: false
                    )
                }
                if let code = model.storyInviteCode(in: story.caption),
                   let hotspot = StoryInviteHotspot.parse(storyID: story.id),
                   let data = story.imageJPEG, let image = UIImage(data: data) {
                    StoryInviteHotspotButton(hotspot: hotspot, imageSize: image.size, fill: false) {
                        model.jumpToAlanInvite(code: code)
                        closeViewer()
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }

                // Top progress bars + author header
                VStack(spacing: 10) {
                    progressBars(count: currentStories.count)
                        .padding(.horizontal, 12)
                        .padding(.top, 10)

                    authorHeader(story)
                        .padding(.horizontal, 14)

                    if manualPaused || holdPaused {
                        HStack(spacing: 6) {
                            Image(systemName: "pause.fill")
                                .font(.caption2.weight(.bold))
                            Text("Duraklatıldı")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                        .transition(.opacity)
                    }

                    Spacer()

                    // Bottom caption & Instagram-grade helper dock
                    bottomOverlay(story)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                }
                .opacity(holdPaused ? 0.12 : 1)
                .animation(.easeInOut(duration: 0.18), value: holdPaused)
            }
        }
    }

    private func progressBars(count: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<max(1, count), id: \.self) { idx in
                GeometryReader { barGeo in
                    let fill: CGFloat = idx < storyIndex ? 1.0 : (idx == storyIndex ? min(1.0, max(0, progress)) : 0.0)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.white.opacity(0.28))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "FFB36B"), Color(hex: "FF7A6B")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: barGeo.size.width * fill)
                    }
                }
                .frame(height: 3.2)
            }
        }
    }

    private func authorHeader(_ story: WorldStory) -> some View {
        HStack(spacing: 10) {
            KozAvatarLink(
                personID: model.isOwnWorldStory(story) ? model.kodeID : model.canonicalPersonID(story.authorID),
                name: story.authorName,
                onPresentationChange: { showAuthorCard = $0 }
            ) {
                KAvatar(
                    name: story.authorName,
                    personID: model.isOwnWorldStory(story) ? model.kodeID : model.canonicalPersonID(story.authorID),
                    size: 36,
                    staticRender: true
                )
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(story.authorName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(WorldStories.relativeAgeTurkish(createdAt: story.createdAt))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
                HStack(spacing: 6) {
                    Label { Text("KODE World hikâyesi") } icon: { KODEWorldStoryRing(size: 14) }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(hex: "FFB36B"))
                    Text("·")
                        .foregroundStyle(.white.opacity(0.45))
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(
                            model.isOwnWorldStory(story)
                                ? FeedTTLLabel.authorRemaining(expiresAt: story.expiresAt, now: context.date)
                                : FeedTTLLabel.text(kind: "story", expiresAt: story.expiresAt, now: context.date)
                        )
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color(hex: "F5B544"))
                    }
                }
            }
            Spacer(minLength: 4)
            Menu {
                if model.isOwnWorldStory(story) {
                    Button("Hikâyeyi sil", systemImage: "trash", role: .destructive) {
                        Task {
                            await model.deleteWorldStory(story)
                            clampCursor()
                        }
                    }
                } else {
                    Button("Şikayet et", systemImage: "exclamationmark.triangle") {
                        reportTarget = story
                    }
                    Button("Yazarı engelle", systemImage: "hand.raised", role: .destructive) {
                        Task {
                            await model.blockWorldAuthor(story.authorID)
                            clampCursor()
                        }
                    }
                }
                Button("Yenile", systemImage: "arrow.clockwise") {
                    Task {
                        await model.refreshWorldStories(reset: true)
                        clampCursor()
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.black.opacity(0.46))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 1))
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Seçenekler")

            Button {
                closeViewer()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.black.opacity(0.46))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 1))
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Kapat")
        }
    }

    private func bottomOverlay(_ story: WorldStory) -> some View {
        let pos = globalStoryPosition
        return VStack(alignment: .leading, spacing: 10) {
            if let code = model.storyInviteCode(in: story.caption), !code.isEmpty,
               StoryInviteHotspot.parse(storyID: story.id) == nil {
                Button {
                    model.jumpToAlanInvite(code: code)
                    closeViewer()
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
                .accessibilityLabel("Alan'a katıl")
            }
            let visibleCaption = model.visibleStoryCaption(story.caption)
            if !visibleCaption.isEmpty {
                KODEEmojiText(visibleCaption, size: 15, relativeTo: .subheadline)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .lineLimit(captionExpanded ? 8 : 2)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) { captionExpanded.toggle() }
                    }
            }

            HStack(spacing: 8) {
                helperIconButton("chevron.left", label: "Önceki hikâye", disabled: authorIndex == 0 && storyIndex == 0) {
                    KODEHaptics.tap()
                    stepBackward()
                }
                helperIconButton(manualPaused ? "play.fill" : "pause.fill", label: manualPaused ? "Devam et" : "Duraklat") {
                    KODEHaptics.tap()
                    manualPaused.toggle()
                }
                helperIconButton("chevron.right", label: "Sonraki hikâye") {
                    KODEHaptics.tap()
                    advanceNext(autoDismiss: true)
                }

                Spacer(minLength: 4)

                worldSparkControl(story)

                if pos.total > 0 {
                    Text("\(pos.current) / \(pos.total)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.42))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
        }
    }

    @ViewBuilder
    private func worldSparkControl(_ story: WorldStory) -> some View {
        let live = model.worldStories.first(where: { $0.id == story.id }) ?? story
        if model.isOwnWorldStory(live) {
            EmptyView()
        } else {
            Button {
                KODEHaptics.tap()
                model.sparkWorldStory(live)
            } label: {
                KozSparkOrb(side: 42, count: live.sparkCount, active: live.sparkedByMe)
                    .contentShape(Circle())
            }
            .buttonStyle(KODEPressButtonStyle())
            .disabled(live.sparkedByMe)
            .accessibilityLabel(live.sparkedByMe ? "Spark’landı" : "Spark gönder")
        }
    }

    private func helperIconButton(_ symbol: String, label: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white.opacity(disabled ? 0.35 : 0.95))
                .frame(width: 38, height: 38)
                .background(.black.opacity(0.38))
                .clipShape(Circle())
                .overlay(Circle().stroke(.white.opacity(0.14), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    private var emptyWorldView: some View {
        VStack(spacing: 18) {
            HStack {
                Label { Text("KODE World hikâyeleri") } icon: { KODEWorldStoryRing(size: 22) }
                    .font(.headline)
                    .foregroundStyle(Color(hex: "FFB36B"))
                Spacer()
                KCloseButton { closeViewer() }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)

            Spacer()

            ZStack {
                Circle()
                    .fill(Color(hex: "FF7A6B").opacity(0.15))
                    .frame(width: 88, height: 88)
                KODEWorldIcon(size: 50)
            }
            Text(model.worldLoading ? "KODE World yükleniyor…" : "KODE World'de henüz hikâye yok")
                .font(KODEType.title)
                .foregroundStyle(.white)
            Text("Herkese açık 12 saatlik hikâyeni paylaş ve ilk anı başlat.")
                .font(KODEType.caption)
                .foregroundStyle(Color(hex: "A9AFC8"))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            if model.worldLoading {
                ProgressView().tint(Color(hex: "FFB36B"))
            } else {
                HStack(spacing: 12) {
                    Button {
                        openWorldShare()
                    } label: {
                        Label("Hikâye paylaş", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .primary))

                    Button {
                        Task { await model.refreshWorldStories(reset: true) }
                    } label: {
                        Label("Yenile", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .secondary))
                }
            }

            Spacer()
        }
    }

    private var stageDragGesture: some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if abs(dy) > abs(dx), dy > 0 {
                    dragDown = dy
                    horizontalDrag = 0
                } else if abs(dx) > abs(dy) {
                    horizontalDrag = dx
                    dragDown = 0
                }
            }
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if dy > 110 && abs(dy) > abs(dx) {
                    closeViewer()
                } else if dx < -60 && abs(dx) > abs(dy) {
                    KODEHaptics.tap()
                    switchAuthor(delta: 1)
                } else if dx > 60 && abs(dx) > abs(dy) {
                    KODEHaptics.tap()
                    switchAuthor(delta: -1)
                }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    dragDown = 0
                    horizontalDrag = 0
                }
            }
    }

    private func openWorldShare() {
        if model.worldRulesAccepted {
            model.storyAudienceWorld = true
            showComposer = true
        } else {
            showRulesBeforeShare = true
        }
    }

    private func switchAuthor(delta: Int) {
        let next = authorIndex + delta
        if next >= 0 && next < slots.count {
            authorIndex = next
            storyIndex = 0
            progress = 0
            captionExpanded = false
            prefetchCurrent()
        } else if delta > 0 {
            closeViewer()
        }
    }

    private func advanceNext(autoDismiss: Bool) {
        let current = WorldStories.Cursor(authorIndex: authorIndex, storyIndex: storyIndex)
        if let next = WorldStories.stepNext(from: current, in: slots) {
            authorIndex = next.authorIndex
            storyIndex = next.storyIndex
            progress = 0
            captionExpanded = false
            prefetchCurrent()
        } else if autoDismiss {
            closeViewer()
        }
    }

    private func stepBackward() {
        if progress > 0.22 {
            progress = 0
            return
        }
        let current = WorldStories.Cursor(authorIndex: authorIndex, storyIndex: storyIndex)
        let prev = WorldStories.stepPrevious(from: current, in: slots)
        authorIndex = prev.authorIndex
        storyIndex = prev.storyIndex
        progress = 0
        captionExpanded = false
        prefetchCurrent()
    }

    private func clampCursor() {
        guard !slots.isEmpty else {
            authorIndex = 0
            storyIndex = 0
            progress = 0
            return
        }
        if authorIndex >= slots.count {
            authorIndex = max(0, slots.count - 1)
            storyIndex = 0
            progress = 0
        }
        let count = slots[authorIndex].storyIDs.count
        if storyIndex >= count {
            storyIndex = max(0, count - 1)
            progress = 0
        }
    }

    private func prefetchCurrent() {
        guard let id = currentStory?.id else { return }
        Task { await model.prefetchWorld(around: id) }
    }
}
