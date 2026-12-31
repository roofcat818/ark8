import SwiftUI
import UIKit
import PhotosUI
import KODECore

enum MemberChrome {
    static let palette = ["FF7A6B", "FFB36B", "56B8EE", "6EE7A8", "C4A1FF", "F9A8D4", "7DD3FC", "F5B544"]

    static func color(for memberID: String) -> Color {
        let hash = memberID.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        return Color(hex: palette[abs(hash) % palette.count])
    }
}

struct ThreadChatScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let threadID: String
    let title: String
    let subtitle: String
    let members: [GroupMember]
    let mailbox: String
    let key: Data
    var headerAccessory: AnyView? = nil
    var hidesChrome: Bool = false
    var searchTick: Int = 0
    var composerPlaceholder: String? = nil
    var keepsTabBar = false
    var onSend: (String, String?, Bool) -> Void

    @State private var draftBridge = ChatDraftBridge()
    @State private var composerEmpty = true
    @FocusState private var composerFocused: Bool
    @State private var mentionDraft = ""
    @State private var draftSaveTask: Task<Void, Never>?
    @State private var replyTo: ChatMessage?
    @State private var showDrawer = false
    @State private var showStickerDrawer = false
    @State private var showGIF = false
    @State private var actionMessage: ChatMessage?
    @State private var editingMessage: ChatMessage?
    @State private var scroll = ChatScrollState()
    @State private var scrollPositionID: String?
    @State private var search = ""
    @State private var showSearch = false
    @State private var recordingVoice = false
    @State private var holding = false
    @State private var cancelArmed = false
    @State private var recordStartedAt: Date?
    @State private var keyboardScrollTick = 0
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var pendingMedia: [PendingMedia] = []
    @State private var showMediaPreview = false
    @StateObject private var telsizSession = TelsizComposerSession()
    @State private var preparingMedia = false
    @State private var revealID: String?
    @State private var showPollComposer = false
    @State private var jumpID: String?

    private var visibleMessages: [ChatMessage] {
        let thread = (model.messages(for: threadID) + model.callTimelineMessages(for: threadID)).sorted { $0.createdAt < $1.createdAt }
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard showSearch, !q.isEmpty else { return thread }
        return thread.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            let pinned = model.pinnedMessage(for: threadID)
            if !hidesChrome || headerAccessory != nil || pinned != nil {
                VStack(spacing: 0) {
                    if !hidesChrome { threadHeader }
                    if let headerAccessory { headerAccessory }
                    if let pinned {
                        PinnedMessageBanner(
                            message: pinned,
                            onTap: { jumpID = pinned.id },
                            onUnpin: { model.unpinMessage(in: threadID) }
                        )
                    }
                }
                .kozChrome(.top)
                .zIndex(2)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: KODESpace.sm) {
                        if model.chatHistoryHasOlder(threadID) {
                            Button("Daha eski mesajlar") {
                                model.loadOlderChatHistory(threadID: threadID)
                            }
                            .font(KODEType.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                        }
                        if visibleMessages.isEmpty {
                            KODEEmptyState(
                                icon: "bubble.left.and.bubble.right",
                                title: "Henüz mesaj yok",
                                detail: "İlk mesajı yazarak sohbeti başlatın."
                            )
                            .frame(maxWidth: .infinity)
                            .padding(.top, 48)
                        }
                        ForEach(visibleMessages) { message in
                            bubble(message)
                                .id(message.id)
                                .kodeSwipeToReply {
                                    replyTo = message
                                }
                        }
                        ChatBottomAnchor()
                    }
                    .scrollTargetLayout()
                    .padding(KODESpace.md)
                }
                .kozChatKeyboardDismiss()
                .chatBottomPin(
                    lastID: visibleMessages.last?.id,
                    lastCount: visibleMessages.count,
                    lastOutgoing: visibleMessages.last?.outgoing == true,
                    keyboardTick: keyboardScrollTick,
                    proxy: proxy,
                    follow: $scroll.follow,
                    pendingNew: $scroll.pendingNew,
                    positionID: $scrollPositionID
                )
                .kodeScrollChrome(unread: scroll.pendingNew, chat: true, awayFromLatest: !scroll.follow)
                .clipped()
                .onChange(of: jumpID) { _, id in
                    guard let id else { return }
                    ChatScroll.scrollTo(proxy, id: id)
                    jumpID = nil
                }
            }
            VStack(spacing: 0) {
                RelayConnectionBanner()
                if let line = model.typingPreview(for: threadID) {
                    Text(line)
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, KODESpace.md)
                }
                if showDrawer {
                    EmojiStickerDrawer(onEmoji: { emoji in
                        draftBridge.append(emoji)
                    }, onClose: { showDrawer = false })
                }
                if showStickerDrawer {
                    SparkStickerPickerDrawer(onSparkSticker: { sticker in
                        guard KODEStickerWire.canSend(pack: sticker.packID, ownedItems: model.ownedSparkItems) else {
                            model.toast = "Bu çıkartmalar \(sticker.character.displayName) paketiyle açılır"
                            model.showSpark = true
                            return
                        }
                        model.haptics.playSparkCharacterEffectSound(sticker.character)
                        onSend(KODEStickerWire.encode(sticker), replyTo?.id, false)
                        replyTo = nil
                        showStickerDrawer = false
                    }, onMistikSticker: { sticker in
                        guard KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: model.ownedSparkItems) else {
                            model.toast = "Bu çıkartmalar Sparkle Mıstık paketiyle açılır"
                            model.showSpark = true
                            return
                        }
                        model.haptics.playMistikEffectSound()
                        onSend(KODEStickerWire.encode(sticker), replyTo?.id, false)
                        replyTo = nil
                        showStickerDrawer = false
                    }, onClose: { showStickerDrawer = false })
                }
                if showGIF {
                    ChatPickerChrome(title: "GIF", onClose: { showGIF = false }) {
                        GIFDrawer { gif in
                            let url = gif.sendURL
                            onSend(url, replyTo?.id, true)
                            replyTo = nil
                            showGIF = false
                        }
                    }
                }
                composer
            }
            .kozChrome(.bottom)
            .chatPickerKeyboardSwap(
                showEmoji: $showDrawer,
                showStickers: $showStickerDrawer,
                showGIF: $showGIF,
                composerFocused: $composerFocused
            )
        }
        .background(KozBackdrop().ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .background(KODESwipeBack())
        .kodeInteractiveSwipeBack { dismiss() }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            if scroll.follow { keyboardScrollTick += 1 }
        }
        .onAppear {
            if !keepsTabBar { model.enterConversationChrome("thread:\(threadID)") }
            model.activeChatID = threadID
            if model.incomingBanner?.contactID == threadID || threadID.hasPrefix("g:") || threadID.hasPrefix("a:") {
                model.incomingBanner = nil
            }
            model.markChatRead(threadID)
            if draftBridge.text.isEmpty, let saved = model.chatDrafts[threadID] {
                draftBridge.replace(saved)
                composerEmpty = saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                mentionDraft = saved
            }
            model.requestHistoryIfNeeded(threadID: threadID, mailbox: mailbox, key: key)
        }
        .onDisappear {
            model.leaveConversationChrome("thread:\(threadID)")
            model.saveDraft(draftBridge.text, threadID: threadID, immediate: true)
            if model.activeChatID == threadID { model.activeChatID = nil }
        }
        .toolbar(.hidden, for: .tabBar)
        .onChange(of: searchTick) { _, _ in
            showSearch.toggle()
        }
        .safeAreaInset(edge: .top) {
            if showSearch {
                TextField("Sohbette ara", text: $search)
                    .padding(8)
                    .background(model.palette.elevated)
            }
        }
        .overlay {
            if let actionMessage {
                MessageActionBar(
                    message: actionMessage,
                    onReact: { emoji in
                        model.reactThread(actionMessage, emoji: emoji)
                        self.actionMessage = nil
                    },
                    onReply: {
                        replyTo = actionMessage
                        self.actionMessage = nil
                    },
                    onCopy: {
                        UIPasteboard.general.string = actionMessage.text
                        self.actionMessage = nil
                    },
                    onDismiss: { self.actionMessage = nil },
                    onEdit: actionMessage.outgoing ? {
                        editingMessage = actionMessage
                        draftBridge.replace(actionMessage.text)
                        composerEmpty = false
                        mentionDraft = actionMessage.text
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
    }

    private func bubble(_ message: ChatMessage) -> some View {
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        let sender = message.outgoing ? "Siz" : (meta?.senderName.isEmpty == false ? meta!.senderName : "Üye")
        let color = MemberChrome.color(for: meta?.senderID.isEmpty == false ? meta!.senderID : sender)
        return HStack(alignment: .top, spacing: 8) {
            if message.outgoing { Spacer(minLength: 36) }
            if !message.outgoing {
                KozAvatarLink(personID: meta?.senderID, name: sender) {
                    KAvatar(name: sender, personID: meta?.senderID, size: 32)
                }
            }
            VStack(alignment: message.outgoing ? .trailing : .leading, spacing: 4) {
                if !message.outgoing {
                    HStack(spacing: 6) {
                        Text(sender)
                            .font(KozFont.body(12, weight: .bold, relativeTo: .caption))
                            .foregroundStyle(color)
                        Text(message.createdAt, style: .time)
                            .font(KozFont.mono(9.5))
                            .foregroundStyle(Koz.dim)
                    }
                }
                if let quote = model.quotedPreview(for: message) {
                    KODEEmojiText(quote, size: 12, relativeTo: .caption)
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .padding(8)
                        .background(model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                if let call = model.callRecord(forTimelineMessage: message) {
                    CallSystemLine(call: call)
                } else if let pollState = model.pollState(for: message.id) {
                    PollBubbleCard(state: pollState)
                } else if message.kind == .destructedVoice {
                    Text(TelsizLifecycle.destroyedCopy)
                        .italic()
                        .foregroundStyle(model.palette.secondary)
                        .padding(10)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else if message.outgoing && message.text == TelsizLifecycle.listenedCopy {
                    Text(TelsizLifecycle.listenedCopy)
                        .italic()
                        .foregroundStyle(model.palette.secondary)
                        .padding(10)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else if message.kind == .voice || ChatRenderRules.isVoiceMedia(message.text) {
                    VoiceNoteBubble(message: message)
                } else if message.kind == .viewOncePhoto {
                    ViewOnceCard(message: message, revealed: revealID == message.id) {
                        revealID = message.id
                        model.openViewOnce(message)
                    } onFinished: {
                        if revealID == message.id { revealID = nil }
                        model.consumeViewOnce(message)
                    }
                } else if ChatKodeLink.isRemoteMediaMessage(message.text) {
                    GIFBubble(url: GIFProxy.displayURL(message.text))
                } else if ChatRenderRules.isLegacyNudge(kind: message.kind.rawValue, text: message.text) {
                    NudgeSystemLine(
                        message: message,
                        personID: message.outgoing ? model.kodeID : meta?.senderID,
                        name: sender
                    )
                } else if let username = ChatRenderRules.contactCardUsername(kind: message.kind.rawValue, payloadJSON: message.payloadJSON) {
                    ProfileLinkCard(username: username)
                } else if let sticker = KODEStickerWire.parseAny(message.text) {
                    SparkStickerBubble(sticker: sticker, outgoing: message.outgoing)
                        .fixedSize()
                } else if let card = MediaCard.parse(message.text) {
                    MediaBubble(message: message)
                        .accessibilityLabel(card.name)
                } else if message.payloadJSON?.contains("\"deleted\":true") == true {
                    Text("Bu mesaj silindi")
                        .italic()
                        .foregroundStyle(model.palette.secondary)
                        .padding(10)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else if message.kind == .text, let code = ChatKodeLink.alanCode(in: message.text) {
                    let extra = ChatKodeLink.textWithoutAlanLink(in: message.text)
                    VStack(alignment: message.outgoing ? .trailing : .leading, spacing: 6) {
                        if !extra.isEmpty {
                            MentionText(
                                text: extra,
                                color: message.outgoing ? Koz.bubbleMineText : model.palette.text,
                                accent: message.outgoing ? Color(hex: "8A2E2A") : Koz.apricot
                            )
                            .modifier(KozBubble(outgoing: message.outgoing, compact: model.settings.bubbleDensity == "compact"))
                        }
                        AlanLinkInviteCard(message: message, code: code, persistStatus: false)
                    }
                } else if message.kind == .text, JumboEmoji.isJumbo(message.text) {
                    KODEJumboEmoji(text: message.text, size: ChatPickerMetrics.jumbo, id: message.id)
                        .fixedSize()
                } else if ChatRenderRules.showsAsPlainText(kind: message.kind.rawValue, text: message.text) {
                    MentionText(
                        text: message.text,
                        color: message.outgoing ? Koz.bubbleMineText : model.palette.text,
                        accent: message.outgoing ? Color(hex: "8A2E2A") : Koz.apricot
                    )
                        .modifier(KozBubble(outgoing: message.outgoing, compact: model.settings.bubbleDensity == "compact"))
                } else {
                    Text("Medya")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .padding(10)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                if model.messageShowsEdited(message) || message.payloadJSON?.contains("\"edited\":true") == true {
                    Text("düzenlendi").font(.caption2).foregroundStyle(model.palette.secondary)
                }
                if message.outgoing {
                    if message.status == .failed {
                        KozRetryButton { model.retryFailed(message) }
                    } else {
                        HStack(spacing: 5) {
                            Text(Self.threadTime(message.createdAt))
                                .font(KozFont.mono(10))
                                .foregroundStyle(model.palette.secondary)
                            KODEStatusGlyph(
                                kind: (message.status == .read && !model.settings.readReceipts) ? .delivered : message.status.kodeGlyph,
                                size: 12,
                                lit: message.status == .read && model.settings.readReceipts
                            )
                        }
                    }
                }
                if let reaction = message.reaction, !ChatRenderRules.isLegacyNudge(kind: message.kind.rawValue, text: message.text) {
                    KODEEmojiReaction(reaction: reaction, id: message.id)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(model.palette.elevated)
                        .clipShape(Capsule())
                }
            }
            .onTapGesture(count: 2) {
                model.reactThread(message, emoji: "❤️")
                KODEHaptics.soft()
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
                Button("Kopyala") {
                    UIPasteboard.general.string = message.text
                    model.toast = "Kopyalandı"
                }
                Button("Tepki") { actionMessage = message }
                Button("Sil", role: .destructive) { model.deleteMessageLocal(message) }
            }
            if !message.outgoing { Spacer(minLength: 36) }
        }
    }

    private var threadHeader: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sohbetler")
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).foregroundStyle(model.palette.text)
                Text(subtitle).font(.caption2).foregroundStyle(model.palette.secondary)
            }
            Spacer(minLength: 0)
            Button { showSearch.toggle() } label: {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Koz.paper)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Sohbette ara")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let replyTo {
                KozReplyPreview(
                    message: replyTo,
                    sender: replyTo.outgoing ? "Sen" : "Yanıt",
                    onJump: {},
                    onClose: { self.replyTo = nil }
                )
                .padding(.horizontal, 12)
            }
            if let query = MentionParse.query(in: mentionDraft) {
                let names = MentionParse.suggestions(query: query, names: members.map(\.displayName))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(names, id: \.self) { name in
                            Button("@\(name)") {
                                if let at = mentionDraft.lastIndex(of: "@") {
                                    let next = String(mentionDraft[..<at]) + "@\(name) "
                                    draftBridge.replace(next)
                                    mentionDraft = next
                                }
                            }
                            .font(.caption)
                        }
                    }
                    .padding(.horizontal)
                }
            }
            HStack(spacing: 8) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 1, matching: .images) {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 36, height: 36)
                }
                Button { showDrawer.toggle(); showStickerDrawer = false; showGIF = false } label: {
                    Image(systemName: "face.smiling")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 36, height: 40)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Emoji")
                Button { showStickerDrawer.toggle(); showDrawer = false; showGIF = false } label: {
                    Image(systemName: "seal")
                        .foregroundStyle(showStickerDrawer ? Koz.apricot : Koz.muted)
                        .frame(width: 36, height: 40)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Çıkartma")
                Button { showPollComposer = true } label: {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 17, weight: .semibold))
                }
                .accessibilityLabel("Anket oluştur")
                IsolatedChatTextField(
                    placeholder: composerPlaceholder ?? "Mesaj yaz...",
                    seed: model.chatDrafts[threadID] ?? "",
                    bridge: draftBridge,
                    focused: $composerFocused,
                    onChange: { value in
                        let empty = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        if empty != composerEmpty { composerEmpty = empty }
                        if MentionParse.query(in: value) != MentionParse.query(in: mentionDraft) {
                            mentionDraft = value
                        }
                        model.sendThreadActivity(empty ? .idle : .typing, threadID: threadID, mailbox: mailbox, key: key)
                        draftSaveTask?.cancel()
                        draftSaveTask = ChatDraftIO.scheduleSave {
                            model.saveDraft(value, threadID: threadID)
                        }
                    }
                )
                .font(KozFont.body(14.5))
                Button { showGIF.toggle(); showDrawer = false; showStickerDrawer = false } label: {
                    Text("GIF")
                        .font(KozFont.mono(10, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Koz.lineStrong, lineWidth: 1))
                }
                if telsizSession.phase == .idle {
                    TelsizInlineButton(session: telsizSession)
                }
                Button {
                    if let editingMessage {
                        model.editMessage(editingMessage, text: draftBridge.text)
                        self.editingMessage = nil
                    } else {
                        onSend(draftBridge.text, replyTo?.id, false)
                    }
                    draftBridge.replace("")
                    composerEmpty = true
                    mentionDraft = ""
                    model.saveDraft("", threadID: threadID)
                    replyTo = nil
                    scroll.follow = true
                    scroll.pendingNew = 0
                } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(model.palette.accent)
                }
                .disabled(composerEmpty)
            }
            .foregroundStyle(model.palette.text)
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .background(Koz.fold(18, sharp: 6).fill(Koz.surface))
            .overlay(Koz.fold(18, sharp: 6).stroke(Koz.lineStrong, lineWidth: 1))
            .contentShape(Rectangle())
            .onTapGesture { composerFocused = true }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 8)
            if telsizSession.phase != .idle {
                TelsizComposerPanel(threadID: threadID, replyTo: replyTo?.id, onSent: {
                    replyTo = nil
                }, session: telsizSession, liveOnly: true)
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            preparingMedia = true
            showMediaPreview = true
            Task { await loadPicked(items) }
        }
        .sheet(isPresented: $showPollComposer) {
            PollComposerSheet(threadID: threadID)
                .environmentObject(model)
        }
        .sheet(isPresented: $showMediaPreview) {
            MediaSendPreview(items: $pendingMedia, preparing: preparingMedia, allowsViewOnce: true, startsViewOnce: model.settings.viewOnceDefault, onSend: { _ in }, onSendChoice: { prepared, viewOnce in
                Task { await sendPendingPhoto(prepared, viewOnce: viewOnce) }
            })
        }
    }

    private func loadPicked(_ items: [PhotosPickerItem]) async {
        var loaded: [PendingMedia] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty {
                loaded.append(PendingMedia(data: data, name: "photo.jpg", video: false))
            }
        }
        pendingMedia = loaded
        preparingMedia = false
        showMediaPreview = !loaded.isEmpty
        pickerItems = []
    }

    private func sendPendingPhoto(_ prepared: Data?, viewOnce: Bool) async {
        guard let data = prepared ?? pendingMedia.first?.data else { return }
        if viewOnce {
            await model.sendThreadViewOnce(imageData: data, threadID: threadID)
        } else {
            await model.sendEncryptedMedia(data: data, name: "photo.jpg", video: false, contact: nil, threadID: threadID)
        }
        pendingMedia = []
        preparingMedia = false
    }

    private static func threadTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

struct MemberAvatarStack: View {
    let members: [GroupMember]
    var body: some View {
        HStack(spacing: -6) {
            ForEach(members.prefix(4)) { member in
                KAvatar(name: member.displayName, personID: member.id, size: 22)
            }
        }
    }
}

struct ThreadSettingsSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let threadID: String
    let members: [GroupMember]
    let retention: ConversationRetention
    let shareHistory: Bool
    @State private var selected: ConversationRetention
    @State private var share: Bool

    init(threadID: String, members: [GroupMember], retention: ConversationRetention, shareHistory: Bool) {
        self.threadID = threadID
        self.members = members
        self.retention = retention
        self.shareHistory = shareHistory
        _selected = State(initialValue: retention)
        _share = State(initialValue: shareHistory)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Mesajlar telefonlarda ne kadar kalsın?") {
                    ForEach(ConversationRetention.allCases, id: \.self) { item in
                        Button {
                            selected = item
                        } label: {
                            HStack {
                                Text(item == .forever ? "Silinmesin (varsayılan)" : item.turkishLabel)
                                Spacer()
                                if selected == item { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
                Toggle("Yeni üyeler eski mesajları görebilsin", isOn: $share)
                Text("Mesajlar şifreli olarak sunucuda kalır ve üyelerin cihazlarına eşitlenir.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Section("Üyeler") {
                    ForEach(members) { member in
                        HStack {
                            Text(member.displayName)
                            Spacer()
                            Text(member.role.turkishLabel).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(KozBackdrop())
            .navigationTitle("Oda ayarları")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { KCloseButton() }
                ToolbarItem(placement: .confirmationAction) {
                    KODESaveButton(saved: selected == retention && share == shareHistory) {
                        model.updateThreadRetention(threadID: threadID, retention: selected, shareHistory: share)
                        dismiss()
                    }
                }
            }
        }
    }
}
