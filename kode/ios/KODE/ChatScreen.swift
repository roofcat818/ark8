import SwiftUI
import PhotosUI
import UIKit
import KODECore

struct ChatScreen: View {
    @EnvironmentObject var model: AppModel
    let contact: Contact
    var onLeave: (() -> Void)? = nil
    @State private var draftBridge = ChatDraftBridge()
    @State private var composerEmpty = true
    @State private var draftSaveTask: Task<Void, Never>?
    @State private var replyTo: ChatMessage?
    @State private var showDrawer = false
    @State private var showStickerDrawer = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var pendingMedia: [PendingMedia] = []
    @State private var showMediaPreview = false
    @State private var preparingMedia = false
    @State private var forwardMessage: ChatMessage?
    @State private var unreadAnchor: String?
    @State private var searchIndex = 0
    @State private var jumpID: String?
    @State private var holding = false
    @State private var cancelArmed = false
    @State private var lockedRecord = false
    @State private var recordStartedAt: Date?
    @State private var revealID: String?
    @State private var confirmClear = false
    @State private var confirmDelete = false
    @State private var editingNickname = false
    @State private var nicknameDraft = ""
    @State private var showContactDetail = false
    @State private var showPersonCard = false
    @State private var showVideoNote = false
    @State private var actionMessage: ChatMessage?
    @State private var showGIF = false
    @State private var revealedTimeID: String?
    @State private var scroll = ChatScrollState()
    @State private var scrollPositionID: String?
    @State private var editing: ChatMessage?
    @State private var showSearch = false
    @FocusState private var composerFocused: Bool
    @State private var keyboardScrollTick = 0
    @State private var swipeBackOffset: CGFloat = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            topChrome
            ScrollViewReader { proxy in
                ScrollView {
                    threadStack
                    .padding(12)
                }
                .kozChatKeyboardDismiss()
                .chatBottomPin(
                    lastID: visibleThread.last?.id,
                    lastCount: visibleThread.count,
                    lastOutgoing: visibleThread.last?.outgoing == true,
                    keyboardTick: keyboardScrollTick,
                    proxy: proxy,
                    follow: $scroll.follow,
                    pendingNew: $scroll.pendingNew,
                    positionID: $scrollPositionID
                )
                .onChange(of: jumpID) { _, id in
                    guard let id else { return }
                    ChatScroll.scrollTo(proxy, id: id)
                }
                .kodeScrollChrome(unread: scroll.pendingNew, chat: true, awayFromLatest: !scroll.follow)
                .clipped()
            }
            composerDock
        }
        .background(ChatBackdrop(kind: model.settings.chatBackground).ignoresSafeArea())
        .modifier(NudgeShakeModifier(trigger: model.activeChatID == contact.id ? model.nudgeShakeTrigger : 0))
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .offset(x: swipeBackOffset)
        .background(KODESwipeBack())
        .overlay(alignment: .leading) {
            VStack(spacing: 0) {
                Color.clear.frame(width: 28, height: 56).allowsHitTesting(false)
                KODEEdgeSwipeBackStrip(action: leaveChat) { value in
                    withAnimation(value == 0 ? .spring(response: 0.28, dampingFraction: 0.86) : nil) {
                        swipeBackOffset = value
                    }
                }
            }
            .frame(width: 28)
        }
        .animation(KODEMotion.snap, value: model.composerMode)
        .animation(KODEMotion.fade, value: model.typingContactID)
        .animation(KODEMotion.snap, value: showDrawer)
        .animation(KODEMotion.snap, value: showStickerDrawer)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            if scroll.follow { keyboardScrollTick += 1 }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSearch.toggle() } label: { Image(systemName: "magnifyingglass") }
            }
        }
        .safeAreaInset(edge: .top) {
            if showSearch {
                HStack {
                    TextField("Sohbette ara", text: $model.chatSearch)
                    Button("Sonraki") { jumpSearch() }
                        .font(.caption.weight(.semibold))
                }
                .padding(8)
                .background(model.palette.elevated)
            }
        }
        .onAppear {
            KODESignpost.event("chat-first-frame")
            model.enterConversationChrome("chat:\(contact.id)")
            model.activeChatID = contact.id
            model.composerMode = .keyboard
            if draftBridge.text.isEmpty, let saved = model.chatDrafts[contact.id] {
                draftBridge.replace(saved)
                composerEmpty = saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            Task { @MainActor in
                model.unhideChat(for: contact.id)
                unreadAnchor = model.firstUnreadID(in: contact.id)
                model.markChatRead(contact.id)
                model.noteUserActivity()
                model.consumePendingNudge(for: contact.id)
            }
        }
        .onDisappear {
            model.leaveConversationChrome("chat:\(contact.id)")
            model.saveDraft(draftBridge.text, threadID: contact.id, immediate: true)
            model.activeChatID = nil
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            preparingMedia = true
            showMediaPreview = true
            Task { await loadPicked(items) }
        }
        .sheet(isPresented: $showMediaPreview) {
            MediaSendPreview(items: $pendingMedia, preparing: preparingMedia) { prepared in
                Task { await sendPendingMedia(prepared: prepared) }
            }
        }
        .sheet(item: $forwardMessage) { message in
            ForwardPicker(message: message)
        }
        .confirmationDialog("Sohbeti temizle", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Sohbeti temizle", role: .destructive) { model.clearChat(contact) }
        }
        .confirmationDialog("Sohbeti sil", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Sohbeti sil", role: .destructive) { model.deleteChat(contact) }
        }
        .alert("Takma ad ver", isPresented: $editingNickname) {
            TextField("Takma ad", text: $nicknameDraft)
            Button("Kaydet") { model.setNickname(contact, nicknameDraft) }
            Button("Vazgeç", role: .cancel) {}
        }
        .sheet(isPresented: $showContactDetail) {
            ContactDetailSheet(contact: liveContact) {
                nicknameDraft = liveContact.localNickname
                editingNickname = true
            }
        }
        .sheet(isPresented: $showPersonCard) {
            KozPersonCard(personID: liveContact.id, name: model.displayName(for: liveContact))
                .environmentObject(model)
        }
        .overlay {
            if let actionMessage {
                MessageActionBar(
                    message: actionMessage,
                    onReact: { emoji in
                        model.react(actionMessage, emoji: emoji)
                        self.actionMessage = nil
                    },
                    onReply: {
                        replyTo = actionMessage
                        self.actionMessage = nil
                        KODEHaptics.soft()
                    },
                    onForward: {
                        forwardMessage = actionMessage
                        self.actionMessage = nil
                    },
                    onCopy: {
                        UIPasteboard.general.string = actionMessage.text
                        self.actionMessage = nil
                    },
                    onDismiss: { self.actionMessage = nil },
                    onEdit: actionMessage.outgoing ? {
                        editing = actionMessage
                        draftBridge.replace(actionMessage.text)
                        composerEmpty = actionMessage.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        self.actionMessage = nil
                    } : nil,
                    onDeleteMe: {
                        model.deleteMessageLocal(actionMessage)
                        self.actionMessage = nil
                    },
                    onDeleteAll: actionMessage.outgoing ? {
                        model.deleteMessageForEveryone(actionMessage)
                        self.actionMessage = nil
                    } : nil
                )
            }
        }
        .sheet(isPresented: $showVideoNote) {
            VideoNoteRecorderSheet(contact: contact, replyTo: replyTo?.id)
        }
    }

    private func inviteCard(_ message: ChatMessage) -> some View {
        let invite = model.pendingInvites.first(where: { $0.id == message.id })
        let kind = InviteCardDisplay.inferredKind(inviteKind: invite?.kind, messageText: message.text)
        let alan = invite?.alan.flatMap { card in
            model.alanlar.first(where: { $0.id == card.id }) ?? card
        }
        let group = invite?.group.flatMap { card in
            model.groups.first(where: { $0.id == card.id }) ?? card
        }
        let already: Bool = {
            if let alan { return model.alanlar.contains(where: { $0.id == alan.id }) }
            if let group { return model.groups.contains(where: { $0.id == group.id }) }
            return false
        }()
        let title = InviteCardDisplay.cleanTitle(explicitTitle: alan?.name ?? group?.name ?? invite?.title, messageText: message.text)
        let memberCount = alan?.members.count ?? group?.members.count
        let maxMembers = kind == "group" ? KodeLimits.groupMembersMax : KodeLimits.alanMembersMax
        let detail = InviteCardDisplay.detail(kind: kind, memberCount: memberCount, maxMembers: maxMembers)
        let inviteStatus = message.payloadJSON ?? invite?.status
        let status = InviteCardDisplay.statusText(
            outgoing: message.outgoing,
            messageStatus: message.status.rawValue,
            inviteStatus: inviteStatus,
            alreadyMember: already
        )
        let showsActions = InviteCardDisplay.showsActions(
            outgoing: message.outgoing,
            inviteStatus: inviteStatus,
            hasInvite: invite != nil,
            alreadyMember: already
        )
        let alanSparkChar = alan?.sparkAvatarCharacter
        let resolvedSparkCard = SparkInviteCardStyle.resolvedForDisplay(
            cardStyle: alan?.inviteCardStyle,
            alanCharacter: alanSparkChar
        )
        let resolvedSparkFrame = alanSparkChar.map { SparkFrameStyle.resolved(alan?.iconFrameStyle, for: $0) }
        let resolvedCardStyle = MistikInviteCardStyle.resolved(alan?.inviteCardStyle)
        let resolvedFrameStyle = MistikFrameStyle.resolved(alan?.iconFrameStyle)
        return InviteCard(
            title: title,
            detail: detail,
            initial: String(title.prefix(1)).uppercased(),
            iconJPEG: alan?.iconJPEG,
            coverJPEG: alan.flatMap { model.displayedAlanCover($0) } ?? alan?.coverJPEG,
            coverObjectID: alan?.coverObjectID,
            alanID: alan?.id,
            mistikAvatar: alan?.usesMistikAvatar ?? false,
            mistikFrameStyle: resolvedFrameStyle,
            cardStyle: resolvedCardStyle,
            sparkAvatarCharacter: alanSparkChar,
            sparkFrameStyle: resolvedSparkFrame,
            sparkCardStyle: resolvedSparkCard,
            statusText: status,
            statusIsError: message.outgoing && message.status == .failed,
            showsActions: showsActions,
            onJoin: { if let invite { model.acceptInvite(invite) } },
            onDecline: { if let invite { model.declineInvite(invite) } }
        )
    }

    private func alanInviteMeta(_ invite: PendingInvite?) -> String {
        guard let alan = invite?.alan else { return "Alan daveti" }
        return "Alan · \(alan.members.count)/\(KodeLimits.alanMembersMax) üye · \(alan.rooms.count) oda"
    }

    private func noticeRow(_ message: ChatMessage) -> some View {
        HStack {
            Text(message.text)
                .font(.subheadline)
                .foregroundStyle(model.palette.text)
            Spacer()
            Button("Yanıtla") {
                draftBridge.replace("")
                composerEmpty = true
                composerFocused = true
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(model.palette.accent)
        }
        .padding(12)
        .background(model.palette.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var threadStack: some View {
        let thread = visibleThread
        return LazyVStack(spacing: 4) {
            ForEach(Array(thread.enumerated()), id: \.element.id) { index, message in
                if ChatTimeline.showsDivider(in: thread, at: index) {
                    timeDivider(message.createdAt)
                }
                if message.id == unreadAnchor {
                    Text("Yeni mesajlar")
                        .font(KODEType.micro.weight(.bold))
                        .foregroundStyle(model.palette.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                bubble(
                    message,
                    showTicks: ChatTimeline.showsDeliveryTicks(in: thread, at: index)
                )
                .padding(.top, ChatTimeline.isGrouped(in: thread, at: index) ? 0 : 6)
                .id(message.id)
                .kodeSwipeToReply {
                replyTo = message
            }
            }
            ChatBottomAnchor()
        }
        .scrollTargetLayout()
    }

    private var visibleThread: [ChatMessage] {
        let messages = ChatTimeline.collapseScreenshotNotices(model.messages(for: contact.id))
        return ChatTimeline.collapseLightning((messages + model.callTimelineMessages(for: contact.id)).sorted { $0.createdAt < $1.createdAt })
    }

    @ViewBuilder
    private func bubbleFill(_ message: ChatMessage) -> some View {
        if searchHit(message) {
            if message.outgoing { Koz.apricot } else { Koz.raised }
        } else if message.outgoing {
            Koz.mineGradient
        } else {
            Koz.theirsGradient
        }
    }

    private func searchHit(_ message: ChatMessage) -> Bool {
        let q = model.chatSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        return showSearch && !q.isEmpty && message.text.localizedCaseInsensitiveContains(q)
    }

    private func jumpSearch() {
        let hits = visibleThread.filter { searchHit($0) }
        guard !hits.isEmpty else { return }
        searchIndex = (searchIndex + 1) % hits.count
        jumpID = hits[searchIndex].id
    }

    private func loadPicked(_ items: [PhotosPickerItem]) async {
        var loaded: [PendingMedia] = []
        for item in items {
            let video = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
            let data = await pickedData(item)
            guard let data, !data.isEmpty else { continue }
            loaded.append(PendingMedia(data: data, name: video ? "video.mp4" : "photo.jpg", video: video))
        }
        pendingMedia = loaded
        preparingMedia = false
        showMediaPreview = !loaded.isEmpty
        if loaded.isEmpty, !items.isEmpty {
            model.toast = "Fotoğraf okunamadı"
        }
        pickerItems = []
    }

    private func pickedData(_ item: PhotosPickerItem) async -> Data? {
        if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty { return data }
        if let picked = try? await item.loadTransferable(type: PickedPhoto.self) { return picked.data }
        return nil
    }

    private func sendPendingMedia(prepared: Data?) async {
        for item in pendingMedia {
            if item.video {
                await model.sendEncryptedMedia(data: item.data, name: item.name, video: true, contact: contact, threadID: nil)
            } else {
                _ = await model.sendViewOnce(imageData: prepared ?? item.data, caption: "", to: contact)
            }
        }
        pendingMedia = []
        preparingMedia = false
    }

    private var composerDock: some View {
        VStack(spacing: 0) {
            if showDrawer { EmojiStickerDrawer(onEmoji: { emoji in
                draftBridge.append(emoji)
            }) }
            if showStickerDrawer {
                SparkStickerPickerDrawer(onSparkSticker: { sticker in
                    model.sendSparkSticker(sticker, to: contact, replyTo: replyTo?.id)
                    replyTo = nil
                    showStickerDrawer = false
                    scroll.follow = true
                }, onMistikSticker: { sticker in
                    model.sendMistikSticker(sticker, to: contact, replyTo: replyTo?.id)
                    replyTo = nil
                    showStickerDrawer = false
                    scroll.follow = true
                })
            }
            if showGIF { GIFDrawer { gif in
                model.sendGIF(gif, to: contact)
                showGIF = false
                scroll.follow = true
            } }
            composer
        }
        .frame(maxWidth: .infinity)
        .background(Koz.surface)
        .kozChrome(.bottom)
    }

    private func nearingExpiry(_ message: ChatMessage) -> Bool {
        guard !model.keptMessageIDs.contains(message.id) else { return false }
        let remain = message.expiresAt.timeIntervalSinceNow
        return remain > 0 && remain <= 3 * 60 * 60
    }

    private var liveContact: Contact {
        model.contacts.first(where: { $0.id == contact.id }) ?? contact
    }

    private var headerStatus: String {
        if model.typingContactID == contact.id, model.settings.typingIndicator, model.typingState != .idle {
            return model.typingState.turkishLabel
        }
        if liveContact.displayedPresence == .offline {
            if !model.settings.hideLastSeen, let seen = liveContact.lastSeenAt {
                return "Son görülme \(Self.sentTime(seen))"
            }
            return "Çevrimdışı"
        }
        return liveContact.displayedPresence.pillLabel
    }

    private var headerNote: String {
        guard !liveContact.aboutHidden else { return headerStatus }
        let note = liveContact.presenceNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { return note }
        let bio = liveContact.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        if !bio.isEmpty { return bio }
        return headerStatus
    }

    private var headerShowsLastSeen: Bool {
        liveContact.displayedPresence == .offline && !model.settings.hideLastSeen && liveContact.lastSeenAt != nil && headerNote.hasPrefix("Son görülme")
    }

    private var headerNowPlaying: NowPlayingTrack? {
        guard !liveContact.aboutHidden, let track = liveContact.nowPlaying, track.isFresh else { return nil }
        return track
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: leaveChat) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sohbetler")
            Button {
                showPersonCard = true
            } label: {
                HStack(spacing: 10) {
                    ContactAvatarView(contact: liveContact, size: 36, isAnimated: !model.pausesAmbientMotion, showsOnlineDot: false)
                        .allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.displayName(for: liveContact))
                            .font(KozFont.display(16, relativeTo: .headline))
                            .foregroundStyle(Koz.paper)
                            .lineLimit(1)
                        if model.typingContactID == contact.id, model.settings.typingIndicator, model.typingState != .idle {
                            Text("yazıyor…")
                                .font(KozFont.body(12, relativeTo: .caption))
                                .foregroundStyle(Koz.apricot)
                                .lineLimit(1)
                        } else if let track = headerNowPlaying {
                            HStack(spacing: 4) {
                                if SpotifyBrand.isSpotify(track) {
                                    SpotifyIconMark(side: 12)
                                } else {
                                    Image(systemName: "music.note")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Koz.muted)
                                }
                                Text(SpotifyBrand.isSpotify(track) ? SpotifyBrand.metadata(track) : track.line.replacingOccurrences(of: "🎵 ", with: ""))
                                    .font(KozFont.body(12, relativeTo: .caption))
                                    .foregroundStyle(Koz.muted)
                                    .lineLimit(1)
                            }
                        } else {
                            HStack(spacing: 5) {
                                if headerShowsLastSeen {
                                    KODEStatusGlyph(kind: .lastSeen, size: 11)
                                }
                                Text(headerNote)
                                    .font(KozFont.body(12, relativeTo: .caption))
                                    .foregroundStyle(Koz.muted)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(model.displayName(for: liveContact)) profil kartı")
            chatCallButton(icon: "phone.fill", label: "Sesli arama") { model.startCall(with: contact) }
            chatCallButton(icon: "video.fill", label: "Görüntülü arama") {
                model.startCall(with: contact)
                model.toggleCallCamera()
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .zIndex(2)
    }

    private func leaveChat() {
        if model.pendingOpenChatID == contact.id { model.pendingOpenChatID = nil }
        if model.activeChatID == contact.id { model.activeChatID = nil }
        model.leaveConversationChrome("chat:\(contact.id)")
        if let onLeave {
            onLeave()
        } else {
            dismiss()
        }
    }

    private func chatCallButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Koz.paper)
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var topChrome: some View {
        VStack(spacing: 0) {
            header
            if model.friendshipNeedsRepair(contact.id) {
                HStack {
                    Text("Arkadaşlık yenilenmeli")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button("İsteği yeniden gönder") {
                        model.resendFriendRequest(contact)
                    }
                    .font(.caption.weight(.semibold))
                }
                .foregroundStyle(model.palette.text)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(model.palette.elevated)
            }
            if let pinned = model.pinnedMessage(for: contact.id) {
                PinnedMessageBanner(
                    message: pinned,
                    onTap: { jumpID = pinned.id },
                    onUnpin: { model.unpinMessage(in: contact.id) }
                )
            }
        }
        .kozChrome(.top)
        .zIndex(2)
    }

    private func timeDivider(_ date: Date) -> some View {
        Text(Self.dividerTime(date))
            .font(KozFont.mono(10.5, weight: .medium))
            .foregroundStyle(model.palette.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(model.palette.surface.opacity(0.7))
            .clipShape(Capsule())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }

    @ViewBuilder
    private func bubble(_ message: ChatMessage, showTicks: Bool) -> some View {
        let centered = ChatTimeline.isLightning(message)
        HStack {
            if message.outgoing && !centered { Spacer(minLength: 48) }
            VStack(alignment: centered ? .center : (message.outgoing ? .trailing : .leading), spacing: 4) {
                if let quote = model.quotedPreview(for: message) {
                    Button {
                        jumpID = message.replyTo
                    } label: {
                        HStack(spacing: 8) {
                            Capsule().fill(Koz.apricot).frame(width: 3)
                            KODEEmojiText(quote, size: 12, relativeTo: .caption)
                                .font(KozFont.body(12, relativeTo: .caption))
                                .foregroundStyle(Koz.muted)
                                .lineLimit(2)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Koz.layer)
                        .clipShape(Koz.fold(12, sharp: 4))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
                if let quote = message.payloadJSON.flatMap({ FeedQuoteWire.unpack(Data($0.utf8)) }) {
                    if quote.spark {
                        SparkNoticeBubble(quote: quote, outgoing: message.outgoing)
                    } else {
                        FeedQuoteCard(quote: quote)
                    }
                }
                if message.kind == .destructedVoice {
                    Text(TelsizLifecycle.destroyedCopy)
                        .italic()
                        .foregroundStyle(model.palette.secondary)
                        .padding(10)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                } else if message.kind == .voice || ChatRenderRules.isVoiceMedia(message.text) {
                    if message.outgoing && message.text == TelsizLifecycle.listenedCopy {
                        Text(TelsizLifecycle.listenedCopy)
                            .italic()
                            .foregroundStyle(model.palette.secondary)
                            .padding(10)
                            .background(model.palette.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        VoiceNoteBubble(message: message)
                    }
                } else if message.kind == .videoNote {
                    VideoNoteBubble(message: message)
                } else if message.kind == .text, let sticker = KODEStickerWire.parseAny(message.text) {
                    SparkStickerBubble(sticker: sticker, outgoing: message.outgoing)
                } else if message.kind == .text, ChatKodeLink.isRemoteMediaMessage(message.text) {
                    GIFBubble(url: GIFProxy.displayURL(message.text))
                } else if message.kind == .feedVideo {
                    Text(message.text.isEmpty ? "Video" : message.text)
                        .foregroundStyle(model.palette.text)
                } else if message.kind == .viewOncePhoto || message.kind == .viewOnceVideo {
                    ViewOnceCard(message: message, revealed: revealID == message.id) {
                        revealID = message.id
                        model.openViewOnce(message)
                    } onFinished: {
                        if revealID == message.id { revealID = nil }
                        model.consumeViewOnce(message)
                    }
                } else if ChatTimeline.isLightning(message) {
                    NudgeSystemLine(
                        message: message,
                        personID: message.outgoing ? model.kodeID : contact.id,
                        name: message.outgoing ? (model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName) : model.displayName(for: contact)
                    )
                } else if let call = model.callRecord(forTimelineMessage: message) {
                    CallSystemLine(call: call)
                } else if message.kind == .system {
                    Text(message.text)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(model.palette.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(model.palette.surface)
                        .clipShape(Capsule())
                        .frame(maxWidth: .infinity)
                } else if message.kind == .invite {
                    inviteCard(message)
                } else if message.payloadJSON.flatMap({ FeedQuoteWire.unpack(Data($0.utf8)) }) != nil {
                    EmptyView()
                } else if let username = ChatRenderRules.contactCardUsername(kind: message.kind.rawValue, payloadJSON: message.payloadJSON) {
                    ProfileLinkCard(username: username)
                } else if message.kind == .notice {
                    noticeRow(message)
                } else if message.payloadJSON?.contains("\"deleted\":true") == true {
                    Text("Bu mesaj silindi")
                        .italic()
                        .foregroundStyle(model.palette.secondary)
                        .padding(12)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                } else if let card = MediaCard.parse(message.text) {
                    if ChatRenderRules.isVoiceMedia(message.text) {
                        VoiceNoteBubble(message: message)
                    } else {
                        MediaBubble(message: message)
                            .accessibilityLabel(card.name)
                    }
                } else if message.kind == .text, let code = ChatKodeLink.alanCode(in: message.text) {
                    let extra = ChatKodeLink.textWithoutAlanLink(in: message.text)
                    VStack(alignment: message.outgoing ? .trailing : .leading, spacing: 6) {
                        if !extra.isEmpty {
                            ChatLinkedText(
                                text: extra,
                                outgoing: message.outgoing,
                                fontSize: model.settings.fontSize,
                                bold: model.settings.boldText
                            )
                            .modifier(KozBubble(outgoing: message.outgoing, compact: model.settings.bubbleDensity == "compact", highlighted: searchHit(message)))
                        }
                        AlanLinkInviteCard(message: message, code: code)
                    }
                } else if let preview = message.payloadJSON.flatMap({ LinkPreviewWire.unpack(Data($0.utf8)) }) {
                    VStack(alignment: message.outgoing ? .trailing : .leading, spacing: 6) {
                        ChatLinkedText(
                            text: preview.text,
                            outgoing: message.outgoing,
                            fontSize: model.settings.fontSize,
                            bold: false
                        )
                            .modifier(KozBubble(outgoing: message.outgoing, compact: model.settings.bubbleDensity == "compact", highlighted: searchHit(message)))
                        LinkPreviewCard(card: preview.preview)
                    }
                } else if message.kind == .text, message.payloadJSON.flatMap({ FeedQuoteWire.unpack(Data($0.utf8)) }) == nil, JumboEmoji.isJumbo(message.text) {
                    KODEJumboEmoji(text: message.text, size: 46, id: message.id)
                        .padding(.horizontal, 2)
                        .background(Color.clear)
                } else if !ChatRenderRules.showsAsPlainText(kind: message.kind.rawValue, text: message.text) {
                    Text("Medya")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .padding(10)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                        ChatLinkedText(
                            text: message.text,
                            outgoing: message.outgoing,
                            fontSize: model.settings.fontSize,
                            bold: model.settings.boldText
                        )
                            .modifier(KozBubble(outgoing: message.outgoing, compact: model.settings.bubbleDensity == "compact", highlighted: searchHit(message)))
                }
                if revealedTimeID == message.id || showTicks || message.outgoing {
                    HStack(spacing: 5) {
                        if revealedTimeID == message.id || message.outgoing {
                            Text(Self.sentTime(message.createdAt))
                        }
                        if message.outgoing {
                            if message.status == .failed {
                                KozRetryButton { model.retryFailed(message) }
                            } else {
                                KODEStatusGlyph(
                                    kind: (message.status == .read && !model.settings.readReceipts) ? .delivered : message.status.kodeGlyph,
                                    size: 12,
                                    lit: message.status == .read && model.settings.readReceipts
                                )
                            }
                        }
                    }
                    .font(KozFont.mono(10))
                    .foregroundStyle(model.palette.secondary)
                }
                if message.payloadJSON?.contains("\"edited\":true") == true {
                    Text("düzenlendi").font(.caption2).foregroundStyle(model.palette.secondary)
                }
                if nearingExpiry(message) {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                        Button("Silinmesin") { model.keepMessage(message) }
                    }
                    .font(.caption2)
                    .foregroundStyle(Color(hex: "F5B544"))
                }
                if let reaction = message.reaction, !ChatTimeline.isLightning(message) {
                    KODEEmojiReaction(reaction: reaction, id: message.id)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Koz.raised)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Koz.lineStrong, lineWidth: 1))
                        .padding(.top, 2)
                }
            }
            .onTapGesture(count: 2) {
                model.react(message, emoji: "❤️")
                KODEHaptics.soft()
            }
            .onTapGesture {
                revealedTimeID = revealedTimeID == message.id ? nil : message.id
            }
            .onLongPressGesture {
                KODEHaptics.soft()
                actionMessage = message
            }
            .contextMenu {
                Button("Yanıtla") { replyTo = message }
                Button {
                    model.togglePin(message: message)
                } label: {
                    Label(
                        model.isMessagePinned(message) ? "Sabitlemeyi Kaldır" : "Sabitle",
                        systemImage: model.isMessagePinned(message) ? "pin.slash" : "pin"
                    )
                }
                if message.kind == .text {
                    Button("Kopyala") {
                        UIPasteboard.general.string = message.text
                        model.toast = "Kopyalandı"
                    }
                }
                Button("İlet") { forwardMessage = message }
                Button("Tepki") { actionMessage = message }
                Button("Sil", role: .destructive) { model.deleteMessageLocal(message) }
            }
            .animation(KODEMotion.fade, value: message.collapsed)
            if !message.outgoing && !centered { Spacer(minLength: 48) }
        }
    }


    private var composer: some View {
        VStack(spacing: 8) {
            if let quote = model.pendingFeedQuote {
                FeedQuoteCard(quote: quote)
                    .overlay(alignment: .topTrailing) {
                        Button { model.pendingFeedQuote = nil } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                    }
                    .padding(.horizontal)
            }
            if let replyTo {
                KozReplyPreview(
                    message: replyTo,
                    sender: replyTo.outgoing ? "Sen" : model.displayName(for: contact),
                    onJump: { jumpID = replyTo.id },
                    onClose: { self.replyTo = nil }
                )
                .padding(.horizontal, 12)
            }
            TelsizComposerBar(contact: contact, replyTo: replyTo?.id) {
                replyTo = nil
            }
            HStack(alignment: .bottom, spacing: 8) {
                composerField
                sendButton
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .padding(.top, 8)
        .foregroundStyle(model.palette.text)
    }

    private var composerField: some View {
        let shape = Koz.fold(18, sharp: 6)
        return HStack(spacing: 6) {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 8, matching: .any(of: [.images, .videos])) {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Koz.muted)
                    .frame(width: 32, height: 36)
            }
            .accessibilityLabel("Medya ekle")
            Button { showDrawer.toggle(); showStickerDrawer = false; showGIF = false } label: {
                Image(systemName: "face.smiling")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(showDrawer ? Koz.apricot : Koz.muted)
                    .frame(width: 28, height: 36)
            }
            .accessibilityLabel("Emoji")
            Button { showStickerDrawer.toggle(); showDrawer = false; showGIF = false } label: {
                Image(systemName: "seal")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(showStickerDrawer ? Koz.apricot : Koz.muted)
                    .frame(width: 28, height: 36)
            }
            .accessibilityLabel("Çıkartma")
            IsolatedChatTextField(
                placeholder: "Mesaj yaz...",
                seed: model.chatDrafts[contact.id] ?? "",
                bridge: draftBridge,
                focused: $composerFocused,
                disablePredictive: model.settings.disablePredictiveKeyboard,
                onChange: handleDraftChange
            )
            .font(KozFont.body(15))
            Button { showGIF.toggle(); showDrawer = false; showStickerDrawer = false } label: {
                Text("GIF")
                    .font(KozFont.mono(10.5, weight: .semibold))
                    .foregroundStyle(showGIF ? Koz.apricot : Koz.paper)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Koz.layer))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Koz.lineStrong, lineWidth: 1))
            }
            .fixedSize()
            .accessibilityLabel("GIF")
        }
        .foregroundStyle(model.palette.text)
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.vertical, 6)
        .background(shape.fill(Koz.surface))
        .overlay(shape.stroke(Koz.lineStrong, lineWidth: 1))
        .contentShape(shape)
        .onTapGesture { composerFocused = true }
    }

    private var sendButton: some View {
        let empty = composerEmpty && model.pendingFeedQuote == nil
        let shape = Koz.fold(17, sharp: 6)
        return Button { sendDraft() } label: {
            Image(systemName: "paperplane.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Koz.onEmber)
                .frame(width: 48, height: 48)
                .background(shape.fill(Koz.emberGradient))
                .opacity(empty ? 0.5 : 1)
                .contentShape(shape)
        }
        .buttonStyle(KODEPressButtonStyle())
        .disabled(empty)
        .accessibilityLabel("Gönder")
    }

    private var radioGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !holding {
                    holding = true
                    cancelArmed = false
                    recordStartedAt = Date()
                    model.destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
                    model.sendActivity(.recordingAudio, to: contact)
                    KODEHaptics.soft()
                    if model.settings.radioChirp { model.haptics.chirp() }
                    try? model.haptics.startRecording()
                }
                let nextCancel = value.translation.width < -70 || value.translation.height < -70
                if nextCancel != cancelArmed {
                    cancelArmed = nextCancel
                    if nextCancel {
                        KODEHaptics.selection()
                    }
                }
                if value.translation.width > 80 { lockedRecord = true }
            }
            .onEnded { _ in
                holding = false
                recordStartedAt = nil
                if cancelArmed && !lockedRecord {
                    model.haptics.cancelRecording()
                    model.sendActivity(.idle, to: contact)
                    KODEHaptics.soft()
                } else if let recorded = model.haptics.stopRecording() {
                    model.sendVoice(recorded.data, to: contact, duration: recorded.duration, waveform: recorded.samples, replyTo: replyTo?.id)
                    replyTo = nil
                    KODEHaptics.soft()
                }
                lockedRecord = false
                cancelArmed = false
            }
    }

    private var waveformOverlay: some View {
        RadioRecordOverlay(
            startedAt: recordStartedAt ?? Date(),
            cancelArmed: cancelArmed,
            accent: model.palette.accent,
            danger: model.palette.danger,
            cancelHint: model.t("chat.slideCancel")
        )
    }

    private func composerChip(_ icon: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 42, height: 42)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
        }
    }

    private func sendDraft() {
        let draft = draftBridge.text
        if let editing {
            model.editMessage(editing, text: draft)
            self.editing = nil
        } else {
            model.sendText(draft, to: contact, replyTo: replyTo?.id)
        }
        draftBridge.replace("")
        composerEmpty = true
        replyTo = nil
        scroll.follow = true
        scroll.pendingNew = 0
        model.saveDraft("", threadID: contact.id)
        model.sendActivity(.idle, to: contact)
    }

    private func handleDraftChange(_ value: String) {
        let empty = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if empty != composerEmpty { composerEmpty = empty }
        if !empty {
            model.sendActivity(.typing, to: contact)
        } else {
            model.sendActivity(.idle, to: contact)
        }
        if model.settings.enterToSend, value.contains("\n") {
            sendDraft()
            return
        }
        draftSaveTask?.cancel()
        draftSaveTask = ChatDraftIO.scheduleSave {
            model.saveDraft(value, threadID: contact.id)
        }
    }

    private func handleIncoming(proxy: ScrollViewProxy, grew: Bool) {
        guard grew else { return }
        let last = model.messages(for: contact.id).last
        if last?.outgoing == true || scroll.follow {
            ChatScroll.scrollToBottom(proxy)
            scroll.pendingNew = 0
        } else if last?.outgoing == false {
            scroll.pendingNew += 1
        }
    }

    private static func sentTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private static func dividerTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        if Calendar.current.isDateInToday(date) {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.dateFormat = "d MMM HH:mm"
        }
        return formatter.string(from: date)
    }

}

struct RadioRecordOverlay: View {
    let startedAt: Date
    let cancelArmed: Bool
    let accent: Color
    let danger: Color
    var cancelHint: String = "← İptal"
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.38).ignoresSafeArea()
            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill((cancelArmed ? danger : accent).opacity(0.18))
                        .frame(width: 168, height: 168)
                        .scaleEffect(pulse ? 1.08 : 0.94)
                        .opacity(pulse ? 0.55 : 0.9)
                    Circle()
                        .stroke((cancelArmed ? danger : accent).opacity(0.85), lineWidth: 3)
                        .frame(width: 132, height: 132)
                    VStack(spacing: 6) {
                        Text(cancelArmed ? "İptal" : "Konuş")
                            .font(.headline)
                            .foregroundStyle(.white)
                        TimelineView(.periodic(from: startedAt, by: 0.2)) { context in
                            Text(VoiceNoteFormat.durationLabel(context.date.timeIntervalSince(startedAt)))
                                .font(.system(.title3, design: .monospaced).weight(.semibold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                Text(cancelArmed ? cancelHint : "\(cancelHint) · sağa kaydır: kilitle")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

struct VoiceNoteBubble: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage

    var body: some View {
        let playing = model.playingVoiceID == message.id && model.voicePlaybackPlaying
        let progress = model.playingVoiceID == message.id ? model.voicePlaybackProgress : 0
        let bars = message.waveform.isEmpty
            ? VoiceNoteFormat.fallbackBars(seed: message.id)
            : VoiceNoteFormat.normalizedBars(message.waveform)
        let tint = message.outgoing ? Koz.bubbleMineText : Koz.apricot
        HStack(spacing: 10) {
            Button {
                model.playVoice(message)
            } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(message.outgoing ? Koz.bubbleMineStart : Koz.onEmber)
                    .frame(width: 34, height: 34)
                    .background(message.outgoing ? Koz.bubbleMineText : Koz.water)
                    .clipShape(Circle())
            }
            .buttonStyle(KODEPressButtonStyle())
            GeometryReader { geo in
                let count = max(bars.count, 1)
                let spacing: CGFloat = 1.5
                let barWidth = max(1.5, (geo.size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
                HStack(alignment: .center, spacing: spacing) {
                    ForEach(Array(bars.enumerated()), id: \.offset) { index, value in
                        let filled = Double(index) / Double(max(bars.count - 1, 1)) <= progress
                        Capsule()
                            .fill(filled ? tint : (message.outgoing ? tint.opacity(0.3) : Koz.dim.opacity(0.7)))
                            .frame(width: barWidth, height: 8 + CGFloat(value) * 18)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .clipped()
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let width = max(geo.size.width, 1)
                            model.seekVoice(message, progress: Double(value.location.x / width))
                        }
                )
            }
            .frame(minWidth: 72, maxWidth: 132, minHeight: 28, maxHeight: 28)
            if !message.outgoing && !message.listened {
                Circle()
                    .fill(model.palette.accent)
                    .frame(width: 8, height: 8)
                    .accessibilityLabel("Dinlenmedi")
            }
            VStack(alignment: .trailing, spacing: 4) {
                Text(VoiceNoteFormat.durationLabel(message.duration))
                    .onAppear { model.resolveVoiceDuration(message) }
                    .font(KozFont.mono(11, weight: .medium))
                    .foregroundStyle(message.outgoing ? Koz.bubbleMineText : Koz.paper)
                    .lineLimit(1)
                Button {
                    model.cycleVoicePlaybackRate()
                } label: {
                    Text(rateLabel)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(message.outgoing ? Koz.bubbleMineText : Koz.paper)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(tint.opacity(0.16))
                        .clipShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            .frame(width: 46, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(message.outgoing ? Koz.mineGradient : Koz.theirsGradient)
        .clipShape(KODEBubbleShape(outgoing: message.outgoing))
        .overlay(KODEBubbleShape(outgoing: message.outgoing).stroke(message.outgoing ? Color.clear : Koz.bubbleTheirsLine, lineWidth: 1))
    }

    private var rateLabel: String {
        switch model.voicePlaybackRate {
        case 1.5: return "1.5×"
        case 2: return "2×"
        default: return "1×"
        }
    }
}

struct ViewOnceCard: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    let revealed: Bool
    var onOpen: () -> Void
    var onFinished: () -> Void

    var body: some View {
        Group {
            if message.viewOnceOpened {
                consumed
            } else if message.outgoing {
                waiting
            } else {
                sealed
                    .fullScreenCover(isPresented: Binding(
                        get: { revealed },
                        set: { if !$0 { onFinished() } }
                    )) {
                        ViewOnceViewer(message: message, onFinished: onFinished)
                    }
            }
        }
    }

    private var sealed: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(model.palette.accent.opacity(0.18))
                    .frame(width: 42, height: 42)
                Text("1")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(model.palette.accent)
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(model.palette.accent)
                    .offset(x: 12, y: 12)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(message.kind == .viewOnceVideo ? "Tek kullanımlık video" : ViewOncePhoto.bubbleLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                Text("Açmak için dokun")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 228)
        .background(model.palette.background)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(model.palette.accent.opacity(0.55), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture(perform: onOpen)
    }

    private var waiting: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal")
                .foregroundStyle(model.palette.accent)
            Text(ViewOncePhoto.bubbleLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(model.palette.surface)
        .clipShape(Capsule())
    }

    private var consumed: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(model.palette.accent)
            Text(ViewOncePhoto.openedLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(model.palette.surface)
        .clipShape(Capsule())
    }
}

struct ViewOnceViewer: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    var onFinished: () -> Void
    @State private var openedAt = Date()

    var body: some View {
        TimelineView(.periodic(from: openedAt, by: 0.05)) { context in
            let elapsed = context.date.timeIntervalSince(openedAt)
            let remain = max(0, 10 - elapsed)
            ZStack(alignment: .topTrailing) {
                media
                if model.screenCaptured || UIScreen.main.isCaptured {
                    ZStack {
                        Color.black
                        VStack(spacing: 8) {
                            Image(systemName: "eye.slash.fill")
                                .foregroundStyle(model.palette.accent)
                            Text("Ekran kaydı engellendi")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                countdown(remain: remain)
                    .padding(8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .onChange(of: remain <= 0) { _, done in
                if done { onFinished() }
            }
            .onTapGesture { onFinished() }
        }
        .onAppear { openedAt = Date() }
    }

    @ViewBuilder
    private var media: some View {
        if message.kind == .viewOncePhoto,
           let file = message.mediaFile,
           let data = model.vault.readBlob(file),
           let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else if message.kind == .viewOnceVideo {
            VideoNoteBubble(message: message, autoplay: true, onFinished: onFinished)
        } else {
            ZStack {
                model.palette.background
                Text(message.kind == .viewOnceVideo ? "Tek kullanımlık video" : "Tek kullanımlık fotoğraf")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
    }

    private func countdown(remain: TimeInterval) -> some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.2), lineWidth: 3)
            Circle()
                .trim(from: 0, to: remain / 10)
                .stroke(model.palette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(ceil(remain)))")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
        }
        .frame(width: 28, height: 28)
        .background(Color.black.opacity(0.45))
        .clipShape(Circle())
    }
}

struct GIFDrawer: View {
    @EnvironmentObject var model: AppModel
    var onPick: (GIFItem) -> Void
    @State private var query = ""
    @State private var items: [GIFItem] = []
    @State private var searchSeq = 0
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Search KLIPY", text: $query)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit {
                    let q = query
                    Task { await search(q) }
                }
            ScrollView {
                if items.isEmpty {
                    Group {
                        if loading {
                            ProgressView()
                        } else {
                            Text(items.isEmpty && !KlipyClient.shared.isConfigured ? "GIF şu an kullanılamıyor" : "GIF bulunamadı")
                                .font(.footnote)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 84)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(items) { item in
                            cell(item)
                                .id(item.id)
                        }
                    }
                }
            }
            .frame(maxHeight: 220)
            KlipyAttributionMark()
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(12)
        .task { await search("") }
    }

    private func cell(_ item: GIFItem) -> some View {
        Button {
            onPick(item)
        } label: {
            model.palette.elevated
                .frame(maxWidth: .infinity)
                .frame(height: 84)
                .overlay {
                    AnimatedGIFView(
                        url: item.thumbURL,
                        fallbackURL: item.previewUrl,
                        fill: true,
                        maxPixel: 200,
                        budget: 2 * 1024 * 1024,
                        placeholder: model.palette.elevated,
                        retryable: false
                    )
                    .allowsHitTesting(false)
                }
                .overlay(alignment: .bottomLeading) {
                    if !item.creator.isEmpty {
                        Text(item.creator)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.55))
                            .allowsHitTesting(false)
                    }
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel(item.title.isEmpty ? "GIF" : item.title)
    }

    @MainActor
    private func search(_ q: String) async {
        searchSeq += 1
        let seq = searchSeq
        loading = true
        let ready = await KlipyClient.shared.prepare()
        let result = ready ? await model.fetchGIFs(query: q) : []
        guard seq == searchSeq else { return }
        loading = false
        guard !Task.isCancelled else { return }
        var seen = Set<String>()
        items = result.filter { !$0.sendURL.isEmpty && seen.insert($0.id).inserted }
    }
}

struct GIFBubble: View {
    let url: String
    @State private var creator: String?

    var body: some View {
        let key = GIFProxy.displayURL(url)
        if GIFProxy.isUnavailableLegacyGIF(key) {
            unavailableLegacyGIF
        } else {
            AnimatedGIFView(url: key)
                .frame(width: 180, height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .bottomLeading) {
                    if let creator {
                        Text(creator)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.55), in: Capsule())
                            .padding(6)
                            .allowsHitTesting(false)
                    }
                }
                .task(id: key) {
                    creator = nil
                }
        }
    }

    private var unavailableLegacyGIF: some View {
        ZStack {
            Color.gray.opacity(0.15)
            VStack(spacing: 4) {
                Image(systemName: "photo")
                    .font(.system(size: 18, weight: .medium))
                Text("GIF kullanılamıyor")
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(.secondary)
            .padding(6)
        }
        .frame(width: 180, height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityLabel("GIF kullanılamıyor")
    }
}

struct GIFLayerRepresentable: UIViewRepresentable {
    let animation: GIFAnimation
    let fill: Bool
    let playing: Bool

    func makeUIView(context: Context) -> GIFLayerView {
        let view = GIFLayerView(frame: .zero)
        view.configure(animation, fill: fill, playing: playing)
        return view
    }

    func updateUIView(_ view: GIFLayerView, context: Context) {
        view.configure(animation, fill: fill, playing: playing)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: GIFLayerView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 120, height: 90))
    }
}

/// Animated GIF with loading and failure states.
struct AnimatedGIFView: View {
    let url: String
    var fallbackURL: String? = nil
    var fill: Bool = false
    var maxPixel: Int = 360
    var budget: Int = 6 * 1024 * 1024
    var placeholder: Color = Color.gray.opacity(0.15)
    var retryable: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animation: GIFAnimation?
    @State private var loadedURL: String?
    @State private var failed = false
    @State private var attempt = 0

    private var current: GIFAnimation? {
        if loadedURL == url, let animation { return animation }
        return GIFFrameCache.shared.get(url, maxPixel: maxPixel)
    }

    var body: some View {
        ZStack { content }
            .task(id: "\(attempt)|\(url)") { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if let current {
            let layer = GIFLayerRepresentable(animation: current, fill: fill, playing: !reduceMotion)
            if fill {
                layer
            } else {
                let fitted = fittedSize(current.size)
                layer.frame(width: fitted.width, height: fitted.height)
            }
        } else if failed {
            failure
        } else {
            ZStack {
                placeholder
                ProgressView()
            }
            .frame(width: fill ? nil : 120, height: fill ? nil : 90)
        }
    }

    private func fittedSize(_ size: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return CGSize(width: 120, height: 90) }
        let scale = min(180 / size.width, 180 / size.height)
        return CGSize(width: max(40, size.width * scale), height: max(40, size.height * scale))
    }

    @ViewBuilder
    private var failure: some View {
        let label = ZStack {
            placeholder
            VStack(spacing: 4) {
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.system(size: 18, weight: .medium))
                if retryable {
                    Text("GIF yüklenemedi")
                        .font(.caption2.weight(.semibold))
                    Text("Tekrar dene")
                        .font(.caption2)
                        .opacity(0.8)
                }
            }
            .foregroundStyle(.secondary)
            .padding(6)
        }
        if retryable {
            Button {
                if let ref = GIFProxy.pendingRef(in: url) { KlipyClient.shared.forget(ref.slug) }
                failed = false
                attempt += 1
            } label: {
                label
                    .frame(width: 140, height: 100)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            label
        }
    }

    @MainActor
    private func load() async {
        failed = false
        var result = await GIFLoader.shared.load(url, maxPixel: maxPixel, budget: budget)
        if result == nil, !Task.isCancelled, let fallbackURL, fallbackURL != url {
            result = await GIFLoader.shared.load(fallbackURL, maxPixel: maxPixel, budget: budget)
        }
        guard !Task.isCancelled else { return }
        if let result {
            animation = result
            loadedURL = url
        } else {
            failed = true
        }
    }
}

struct EmojiStickerDrawer: View {
    @Environment(\.kodeEmoji) private var emojiPrefs
    var onEmoji: (String) -> Void
    @State private var query = ""
    @State private var category = "Yüzler"
    @State private var recents: [String] = UserDefaults.standard.stringArray(forKey: "kode.emoji.recents") ?? []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Emoji ara", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if emojiPrefs.enabled {
                Text("KODE Hareketli Emojiler").font(.caption.weight(.semibold))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(KODEEmojiAnimation.emojis, id: \.self) { item in
                            Button { onEmoji(item) } label: {
                                KODEEmojiGlyph(emoji: item, size: 24)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    chip("Son Kullanılanlar")
                    ForEach(EmojiCatalog.categories, id: \.0) { item in
                        chip(item.0)
                    }
                }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                    ForEach(visibleEmojis, id: \.self) { item in
                        Button {
                            remember(item)
                            onEmoji(item)
                        } label: {
                            KODEEmojiGlyph(emoji: item, size: 22)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 230)
        }
        .padding(12)
    }

    private var visibleEmojis: [String] {
        if !query.isEmpty { return EmojiCatalog.search(query) }
        if category == "Son Kullanılanlar" { return recents }
        return EmojiCatalog.categories.first(where: { $0.0 == category })?.1 ?? []
    }

    private func chip(_ title: String) -> some View {
        Button(title) { category = title }
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(category == title ? Color(hex: "FF7A6B").opacity(0.25) : Color.clear)
            .clipShape(Capsule())
    }

    private func remember(_ emoji: String) {
        recents.removeAll { $0 == emoji }
        recents.insert(emoji, at: 0)
        recents = Array(recents.prefix(24))
        UserDefaults.standard.set(recents, forKey: "kode.emoji.recents")
    }
}

struct SparkStickerPickerDrawer: View {
    @EnvironmentObject var model: AppModel
    var onSparkSticker: (SparkSticker) -> Void
    var onMistikSticker: ((MistikSticker) -> Void)? = nil
    @State private var detailCharacter: SparkCharacterID?
    @State private var buying = false
    @State private var previewingRingtone: SparkCharacterID?

    private var ownedPacks: [SparkCharacterID] {
        SparkCharacterID.availableCases.filter { model.ownsSparkCharacter($0) }
    }

    private var lockedPacks: [SparkCharacterID] {
        SparkCharacterID.availableCases.filter { !model.ownsSparkCharacter($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if ownedPacks.isEmpty {
                    Text("Sahip olduğun Spark paketi yok. Aşağıdan bir pakete dokunup mağaza detayını açabilirsin.")
                        .font(KozFont.body(12, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                }
                ForEach(ownedPacks) { character in
                    packBlock(character, locked: false)
                }
                if !lockedPacks.isEmpty {
                    Text("Diğer paketler")
                        .font(KozFont.body(12, weight: .bold, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                    ForEach(lockedPacks) { character in
                        packBlock(character, locked: true)
                    }
                }
            }
            .padding(12)
        }
        .frame(maxHeight: 280)
        .sheet(item: $detailCharacter) { character in
            SparkPackDetailSheet(
                character: character,
                busy: buying,
                playingRingtone: previewingRingtone == character,
                onRingtone: {
                    if previewingRingtone == character {
                        previewingRingtone = nil
                        model.haptics.stopPlayback()
                    } else {
                        previewingRingtone = character
                        model.haptics.playSparkCharacterRingtonePreview(character)
                        let duration = model.haptics.lastToneDuration
                        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.4, duration)) {
                            if previewingRingtone == character { previewingRingtone = nil }
                        }
                    }
                },
                onBuy: {
                    buying = true
                    Task {
                        _ = await model.purchaseSparkItem(character.storeItemID)
                        buying = false
                        detailCharacter = nil
                    }
                },
                onStudio: {
                    detailCharacter = nil
                    model.showSpark = true
                }
            )
            .environmentObject(model)
        }
    }

    private func packBlock(_ character: SparkCharacterID, locked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SparkCharacterBadge(character: character, size: 28, animated: false)
                Text(character.displayName)
                    .font(KozFont.body(13, weight: .bold, relativeTo: .subheadline))
                    .foregroundStyle(Koz.paper)
                Spacer()
                if locked {
                    Text("Kilitli")
                        .font(KozFont.body(11, weight: .semibold, relativeTo: .caption2))
                        .foregroundStyle(Koz.spark)
                }
            }
            if locked {
                Button {
                    detailCharacter = character
                } label: {
                    HStack(spacing: 8) {
                        ForEach(Array(SparkSticker.all(for: character).prefix(4))) { sticker in
                            Image(sticker.assetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 44, height: 44)
                                .opacity(0.45)
                        }
                        Spacer()
                        Image(systemName: "lock.fill")
                            .foregroundStyle(Koz.muted)
                    }
                    .padding(10)
                    .background(Koz.layer)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("\(character.displayName) paket detayı")
            } else if character == .mistik, let onMistikSticker {
                MistikStickerPackGrid(onSelect: onMistikSticker)
            } else {
                SparkStickerPackGrid(character: character, onSelect: onSparkSticker)
            }
        }
    }
}

struct ContactDetailSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let contact: Contact
    var editNickname: () -> Void
    var standalone = false
    @State private var nicknameDraft = ""
    @State private var showNickname = false
    @State private var confirmRemove = false
    @State private var confirmClear = false
    @State private var confirmDelete = false
    @State private var confirmBlock = false
    @State private var confirmReport = false

    private var live: Contact {
        model.contacts.first(where: { $0.id == contact.id }) ?? contact
    }

    private var sharedAlanNames: String {
        model.alanlar
            .filter { alan in alan.members.contains { $0.id == live.id } }
            .map(\.name)
            .joined(separator: ", ")
    }

    private var isFriend: Bool {
        live.friendship == "friends" || live.friendship.isEmpty
    }

    private var slogan: String {
        guard !live.aboutHidden else { return "" }
        let bio = live.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        if !bio.isEmpty { return bio }
        return live.presenceNote.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    hero
                    quickActions
                    if !isFriend {
                        detailButton("Kişilere ekle", icon: "person.badge.plus") {
                            Task { await model.addFriend(username: live.username) }
                        }
                        .padding(.horizontal, 16)
                    }
                    KODEGroupedCard(title: "Kişi") {
                        if !sharedAlanNames.isEmpty {
                            HStack(spacing: 8) {
                                detailLabel("Ortak Alanlar", icon: "hexagon")
                                Text(sharedAlanNames)
                                    .font(KozFont.body(12, relativeTo: .caption))
                                    .foregroundStyle(Koz.muted)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            KODEHairline()
                        }
                        detailButton("Takma ad ver", icon: "pencil") {
                            if standalone {
                                nicknameDraft = live.localNickname
                                showNickname = true
                            } else {
                                dismiss()
                                editNickname()
                            }
                        }
                        KODEHairline()
                        detailButton(model.isChatMuted(live.id) ? "Sesi aç" : "Sessize al", icon: "bell.slash") {
                            model.muteChat(live.id, option: model.isChatMuted(live.id) ? "off" : "forever")
                        }
                        KODEHairline()
                        if let link = live.username.isEmpty || live.hideUsername ? nil : KodeLink.profileURL(username: live.username) {
                            ShareLink(item: link) {
                                detailLabel("Profil bağlantısı paylaş", icon: "square.and.arrow.up")
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 14)
                            }
                            .buttonStyle(KODEPressButtonStyle())
                            KODEHairline()
                        }
                        Toggle(isOn: Binding(
                            get: { live.hideUsername },
                            set: { model.setHideUsername(live, $0) }
                        )) {
                            detailLabel("Bu kişiden KODE ADI’nı gizle", icon: "eye.slash")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .tint(model.palette.accent)
                    }
                    KODEGroupedCard(title: "Sohbet") {
                        detailButton(live.archived ? "Arşivden çıkar" : "Arşivle", icon: "archivebox") {
                            model.setArchived(live, !live.archived)
                            dismiss()
                        }
                        KODEHairline()
                        Toggle(isOn: Binding(
                            get: { model.isNudgeMuted(live.id) },
                            set: { model.setNudgeMuted(live.id, muted: $0) }
                        )) {
                            detailLabel("Lightning'i sessize al", icon: "bell.slash")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .tint(model.palette.accent)
                        KODEHairline()
                        detailButton("Sohbeti temizle", icon: "eraser") { confirmClear = true }
                    }
                    dangerCard
                }
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(
                LinearGradient(
                    colors: [Koz.ink, Koz.surface, Koz.ink],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            )
            .navigationTitle("")
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton()
                }
            }
            .alert("Takma ad ver", isPresented: $showNickname) {
                TextField("Takma ad", text: $nicknameDraft)
                Button("Kaydet") { model.setNickname(live, nicknameDraft) }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Arkadaşlıktan çıkar", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Arkadaşlıktan çıkar", role: .destructive) {
                    model.removeContact(live)
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Sohbeti temizle", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Sohbeti temizle", role: .destructive) {
                    model.clearChat(live)
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Sohbeti sil", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sohbeti sil", role: .destructive) {
                    model.deleteChat(live)
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog(live.blocked ? "Engeli kaldır" : "Engelle", isPresented: $confirmBlock, titleVisibility: .visible) {
                Button(live.blocked ? "Engeli kaldır" : "Engelle", role: live.blocked ? nil : .destructive) {
                    model.setBlocked(live, !live.blocked)
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Bildir", isPresented: $confirmReport, titleVisibility: .visible) {
                Button("Bildir", role: .destructive) {
                    model.reportTargetID = live.id
                    model.reportTarget = live.shownName
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var hero: some View {
        VStack(spacing: 10) {
            if let sparkChar = live.effectiveSparkCharacter {
                let peerAnimated = live.avatarAnimated && !model.pausesAmbientMotion
                let peerFrame = SparkFrameStyle.resolved(live.avatarFrame, for: sparkChar)
                VStack(spacing: 0) {
                    if let cover = live.effectiveProfileCover {
                        SparkProfileCoverView(
                            style: cover,
                            height: 280,
                            animated: peerAnimated,
                            fadeToColor: model.palette.background
                        )
                        .overlay(alignment: .topLeading) {
                            KozCharacterTag(character: sparkChar).padding(14)
                        }
                    }
                    ProfileCardAvatarButton(personID: live.id, name: live.shownName, heroSize: 118) {
                        SparkHeroProfileAvatar(
                            character: sparkChar,
                            frameStyle: peerFrame,
                            size: 118,
                            animated: peerAnimated,
                            ozelPose: live.avatarPose ?? 0
                        )
                    }
                    .padding(.top, live.effectiveProfileCover != nil ? -90 : 0)
                }
            } else {
                ProfileCardAvatarButton(personID: live.id, name: live.shownName, plainSize: 110) {
                    ZStack {
                        Circle()
                            .fill(model.palette.elevated)
                            .frame(width: 118, height: 118)
                            .shadow(color: Koz.ember.opacity(0.22), radius: 18)
                        KAvatar(
                            name: live.shownName,
                            personID: live.id,
                            size: 96,
                            animated: model.usesSparkAvatar(contact: live) && !model.pausesAmbientMotion
                        )
                    }
                }
            }
            Text(live.shownName)
                .font(KODEType.title)
                .foregroundStyle(model.palette.text)
            if !live.username.isEmpty && !live.hideUsername {
                Text("@\(live.username)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.secondary)
            }
            PresenceLabel(status: live.displayedPresence)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(model.palette.elevated)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(live.displayedPresence.semanticColor.opacity(0.7), lineWidth: 1))
            if !slogan.isEmpty {
                Text(slogan)
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            NowPlayingLine(track: live.aboutHidden ? nil : live.nowPlaying)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var quickActions: some View {
        HStack(spacing: 16) {
            quickAction("Sohbet", icon: "bubble.left") {
                if standalone {
                    model.showFeedActivity = false
                    model.showWorldViewer = false
                    model.unhideChat(for: live.id)
                    model.pendingOpenChatID = live.id
                    model.selectedTab = 0
                    if model.activeCall != nil, !model.callMinimized { model.callMinimized = true }
                    KozNavigation.dismissAllSheets()
                }
                dismiss()
            }
            quickAction("Sesli", icon: "phone", disabled: live.blocked || live.displayedPresence == .offline) {
                dismiss()
                model.startCall(with: live)
            }
            quickAction("Görüntülü", icon: "video", disabled: live.blocked || live.displayedPresence == .offline) {
                dismiss()
                model.startCall(with: live)
                model.toggleCallCamera()
            }
            quickAction(
                "Lightning",
                icon: "bolt.fill",
                disabled: live.blocked,
                sparkVibration: model.activeSparkCharacter
            ) {
                dismiss()
                model.sendNudge(to: live)
            }
        }
        .padding(.horizontal, 16)
    }

    private var dangerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tehlikeli")
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.danger)
                .padding(.horizontal, 16)
            VStack(spacing: 0) {
                dangerButton(live.blocked ? "Engeli kaldır" : "Engelle") { confirmBlock = true }
                KODEHairline()
                dangerButton("Bildir") { confirmReport = true }
                KODEHairline()
                dangerButton("Sohbeti sil") { confirmDelete = true }
                if isFriend {
                    KODEHairline()
                    dangerButton("Arkadaşlıktan çıkar") { confirmRemove = true }
                }
            }
            .background(model.palette.danger.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(model.palette.danger.opacity(0.45), lineWidth: 1)
            )
            .padding(.horizontal, 16)
        }
    }

    private func quickAction(_ title: String, icon: String, disabled: Bool = false, sparkVibration: SparkCharacterID? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Group {
                    if let ch = sparkVibration, !disabled {
                        SparkVibrationIcon(character: ch, side: 32)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Koz.spark)
                                    .padding(2)
                                    .background(Circle().fill(Koz.ink))
                                    .offset(x: 5, y: 4)
                            }
                    } else {
                        Image(systemName: icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(disabled ? Koz.dim : (icon == "bolt.fill" ? Koz.spark : Koz.paper))
                    }
                }
                .frame(width: 54, height: 54)
                .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Koz.layer))
                .overlay(
                    RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(
                        (sparkVibration != nil && !disabled) ? (sparkVibration?.primaryColor.opacity(0.6) ?? Koz.line) : Koz.line,
                        lineWidth: 1
                    )
                )
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.text)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(KODEPressButtonStyle())
        .disabled(disabled)
        .accessibilityLabel(title)
    }

    private func detailButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            detailLabel(title, icon: icon)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func detailLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .foregroundStyle(model.palette.accent)
                .frame(width: 24)
            Text(title)
                .foregroundStyle(model.palette.text)
            Spacer()
        }
    }

    private func dangerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(model.palette.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct MessageActionBar: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    var onReact: (String) -> Void
    var onReply: () -> Void
    var onForward: (() -> Void)? = nil
    var onCopy: () -> Void
    var onDismiss: () -> Void
    var onEdit: (() -> Void)? = nil
    var onDeleteMe: (() -> Void)? = nil
    var onDeleteAll: (() -> Void)? = nil

    private let reactions = ["❤️", "😂", "👍", "🔥", "😮", "😢"]
    @State private var showReactionPicker = false

    init(
        message: ChatMessage,
        onReact: @escaping (String) -> Void,
        onReply: @escaping () -> Void,
        onForward: (() -> Void)? = nil,
        onCopy: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onEdit: (() -> Void)? = nil,
        onDeleteMe: (() -> Void)? = nil,
        onDeleteAll: (() -> Void)? = nil
    ) {
        self.message = message
        self.onReact = onReact
        self.onReply = onReply
        self.onForward = onForward
        self.onCopy = onCopy
        self.onDismiss = onDismiss
        self.onEdit = onEdit
        self.onDeleteMe = onDeleteMe
        self.onDeleteAll = onDeleteAll
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(reactions, id: \.self) { emoji in
                        Button { onReact(emoji) } label: {
                            KODEEmojiGlyph(emoji: emoji, size: 26)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        showReactionPicker = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Koz.paper)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Koz.raised))
                    }
                    .accessibilityLabel("Başka emoji")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(Koz.surface.opacity(0.96)))
                .overlay(Capsule().stroke(Koz.lineStrong, lineWidth: 1))

                highlightedMessage

                VStack(spacing: 0) {
                    menuRow("Yanıtla", icon: "arrowshape.turn.up.left", action: onReply)
                    menuRow(model.isMessagePinned(message) ? "Sabitlemeyi Kaldır" : "Sabitle", icon: "pin") {
                        model.togglePin(message: message)
                        onDismiss()
                    }
                    if message.kind == .text {
                        menuRow("Kopyala", icon: "doc.on.doc", action: onCopy)
                    }
                    if let onForward {
                        menuRow("İlet", icon: "arrowshape.turn.up.right", action: onForward)
                    }
                    if let onEdit {
                        menuRow("Düzenle", icon: "pencil", action: onEdit)
                    }
                    if let onDeleteMe {
                        menuRow("Benden sil", icon: "trash", destructive: true, action: onDeleteMe)
                    }
                    if let onDeleteAll {
                        menuRow("Herkesten sil", icon: "trash.fill", destructive: true, action: onDeleteAll)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Koz.surface.opacity(0.98)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Koz.lineStrong, lineWidth: 1))
                .frame(width: 248)
            }
            .padding(.horizontal, 18)
        }
        .foregroundStyle(model.palette.text)
        .sheet(isPresented: $showReactionPicker) {
            EmojiStickerDrawer { emoji in
                onReact(emoji)
                showReactionPicker = false
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var highlightedMessage: some View {
        Text(ChatPreview.label(for: message))
            .font(KozFont.body(15, weight: .medium))
            .foregroundStyle(message.outgoing ? Koz.bubbleMineText : Koz.paper)
            .lineLimit(4)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(message.outgoing ? Koz.ember.opacity(0.92) : Koz.raised)
            )
            .frame(maxWidth: 280, alignment: message.outgoing ? .trailing : .leading)
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }

    private func menuRow(_ title: String, icon: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 22)
                Text(title)
                    .font(KozFont.body(15, weight: .medium))
                Spacer()
            }
            .foregroundStyle(destructive ? Koz.danger : Koz.paper)
            .padding(.horizontal, 14)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct FeedQuoteCard: View {
    @EnvironmentObject var model: AppModel
    let quote: FeedQuoteWire

    var body: some View {
        HStack(spacing: 10) {
            if let b64 = quote.thumbB64, let data = Data(base64Encoded: b64), let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(model.palette.elevated)
                    .frame(width: 44, height: 44)
                    .overlay(Image(systemName: quote.story ? "circle.dashed" : "rectangle.stack").foregroundStyle(model.palette.secondary))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(cardTitle)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
                if quote.story, JumboEmoji.isJumbo(quote.body) {
                    KODEJumboEmoji(text: quote.body, size: 34, id: "q:" + quote.body)
                } else {
                    KODEEmojiText(cardSubtitle, size: 12, relativeTo: .caption)
                        .font(.caption)
                        .foregroundStyle(model.palette.text)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(model.palette.hairline, lineWidth: 1))
    }

    private var cardTitle: String {
        if quote.story, JumboEmoji.isJumbo(quote.body) { return "Hikâyene tepki verdi" }
        if quote.story { return "Hikâye" }
        return "Gönderi"
    }

    private var cardSubtitle: String {
        let body = quote.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if !body.isEmpty, body != quote.caption, body != cardTitle { return body }
        if !quote.caption.isEmpty, quote.caption != cardTitle { return quote.caption }
        return quote.story ? "Hikâye yanıtı" : "Gönderi"
    }
}

struct SparkNoticeBubble: View {
    @EnvironmentObject var model: AppModel
    let quote: FeedQuoteWire
    var outgoing: Bool = false
    @State private var shimmer = false

    var body: some View {
        HStack(spacing: 10) {
            SparkGlowMark(size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(outgoing ? "Spark gönderdin ✨" : "Spark gönderdi ✨")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                Text("Hikâye")
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer(minLength: 0)
            if let b64 = quote.thumbB64, let data = Data(base64Encoded: b64), let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(10)
        .background(
            LinearGradient(
                colors: [model.palette.elevated, model.palette.accent.opacity(shimmer ? 0.28 : 0.08)],
                startPoint: shimmer ? .leading : .trailing,
                endPoint: shimmer ? .trailing : .leading
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(model.palette.accent.opacity(0.45), lineWidth: 1))
        .shadow(color: model.palette.accent.opacity(0.25), radius: 8)
        .onAppear {
            guard !model.pausesAmbientMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { shimmer = true }
        }
    }
}
