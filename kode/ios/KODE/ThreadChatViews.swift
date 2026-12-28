import SwiftUI
import UIKit
import PhotosUI
import KODECore

enum MemberChrome {
    static let palette = ["C81E32", "E5A03B", "3D8BFF", "2F9E6B", "9B72F2", "D46A8A", "4C6A7A", "C47A3A"]

    static func color(for memberID: String) -> Color {
        let hash = memberID.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        return Color(hex: palette[abs(hash) % palette.count])
    }
}

struct ThreadChatScreen: View {
    @EnvironmentObject var model: AppModel
    let threadID: String
    let title: String
    let subtitle: String
    let members: [GroupMember]
    let mailbox: String
    let key: Data
    var headerAccessory: AnyView? = nil
    var hidesChrome: Bool = false
    var searchTick: Int = 0
    var onSend: (String, String?, Bool) -> Void

    @State private var draft = ""
    @State private var replyTo: ChatMessage?
    @State private var showDrawer = false
    @State private var showGIF = false
    @State private var actionMessage: ChatMessage?
    @State private var scroll = ChatScrollState()
    @State private var search = ""
    @State private var showSearch = false
    @State private var recordingVoice = false
    @State private var holding = false
    @State private var cancelArmed = false
    @State private var recordStartedAt: Date?
    @State private var keyboardScrollTick = 0
    @State private var chatEmojiFX: EmojiEffect?
    @State private var chatEmojiFXTick = 0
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
            if let headerAccessory { headerAccessory }
            if let pinned = model.pinnedMessage(for: threadID) {
                PinnedMessageBanner(
                    message: pinned,
                    onTap: { jumpID = pinned.id },
                    onUnpin: { model.unpinMessage(in: threadID) }
                )
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: KODESpace.sm) {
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
                                .gesture(DragGesture(minimumDistance: 24).onEnded { value in
                                    if value.translation.width > 48 {
                                        KODEHaptics.soft()
                                        replyTo = message
                                    }
                                })
                        }
                        ChatBottomAnchor()
                    }
                    .padding(KODESpace.md)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.messages.count) { old, new in
                    guard new > old else { return }
                    let last = model.messages(for: threadID).last
                    if last?.outgoing == true || scroll.follow {
                        ChatScroll.scrollToBottom(proxy)
                        scroll.pendingNew = 0
                    } else {
                        scroll.pendingNew += 1
                    }
                }
                .onAppear {
                    if let unread = model.firstUnreadID(in: threadID) {
                        ChatScroll.scrollTo(proxy, id: unread)
                    } else {
                        ChatScroll.scrollToBottom(proxy)
                    }
                }
                .kodeScrollChrome(unread: scroll.pendingNew, chat: true, awayFromLatest: scroll.pendingNew > 0)
                .overlay {
                    ChatEmojiFXLayer(effect: chatEmojiFX, trigger: chatEmojiFXTick)
                }
                .clipped()
                .onChange(of: chatEmojiFXTick) { _, tick in
                    guard tick > 0 else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                        if chatEmojiFXTick == tick { chatEmojiFX = nil }
                    }
                }
                .onChange(of: keyboardScrollTick) { _, _ in
                    ChatScroll.scrollToBottom(proxy)
                }
                .onChange(of: jumpID) { _, id in
                    guard let id else { return }
                    ChatScroll.scrollTo(proxy, id: id)
                    jumpID = nil
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let line = model.typingPreview(for: threadID) {
                    Text(line)
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, KODESpace.md)
                }
                if showDrawer {
                    EmojiStickerDrawer(onEmoji: { emoji in
                        draft += emoji
                        showDrawer = false
                    }, onMistikSticker: { sticker in
                        guard KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: model.ownedSparkItems) else {
                            model.toast = "Bu çıkartmalar Sparkle Mıstık paketiyle açılır"
                            model.showSpark = true
                            return
                        }
                        model.haptics.playMistikEffectSound()
                        onSend(KODEStickerWire.encode(sticker), replyTo?.id, false)
                        replyTo = nil
                        showDrawer = false
                    }, onSparkSticker: { sticker in
                        guard KODEStickerWire.canSend(pack: sticker.packID, ownedItems: model.ownedSparkItems) else {
                            model.toast = "Bu çıkartmalar \(sticker.character.displayName) paketiyle açılır"
                            model.showSpark = true
                            return
                        }
                        model.haptics.playSparkCharacterEffectSound(sticker.character)
                        onSend(KODEStickerWire.encode(sticker), replyTo?.id, false)
                        replyTo = nil
                        showDrawer = false
                    })
                }
                if showGIF {
                    GIFDrawer { gif in
                        let url = gif.previewUrl.isEmpty ? gif.mp4Url : gif.previewUrl
                        onSend(url, replyTo?.id, true)
                        replyTo = nil
                        showGIF = false
                    }
                }
                composer
            }
        }
        .background(model.palette.background)
        .navigationTitle(hidesChrome ? "" : title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(hidesChrome ? .hidden : .automatic, for: .navigationBar)
        .toolbar {
            if !hidesChrome {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(title).font(.headline).foregroundStyle(model.palette.text)
                        Text(subtitle).font(.caption2).foregroundStyle(model.palette.secondary)
                    }
                }
            }
        }
        .background(KODESwipeBack())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            scroll.follow = true
            keyboardScrollTick += 1
        }
        .onAppear {
            model.enterConversationChrome("thread:\(threadID)")
            model.activeChatID = threadID
            if model.incomingBanner?.contactID == threadID || threadID.hasPrefix("g:") || threadID.hasPrefix("a:") {
                model.incomingBanner = nil
            }
            model.markChatRead(threadID)
            if draft.isEmpty { draft = model.chatDrafts[threadID] ?? "" }
            model.requestHistoryIfNeeded(threadID: threadID, mailbox: mailbox, key: key)
        }
        .onDisappear {
            model.leaveConversationChrome("thread:\(threadID)")
            model.saveDraft(draft, threadID: threadID)
            if model.activeChatID == threadID { model.activeChatID = nil }
        }
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if !hidesChrome {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSearch.toggle() } label: { Image(systemName: "magnifyingglass") }
                }
            }
        }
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
                        draft = actionMessage.text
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
        return HStack(alignment: .bottom, spacing: 8) {
            if message.outgoing { Spacer(minLength: 36) }
            if !message.outgoing {
                KAvatar(name: sender, personID: meta?.senderID, size: 28)
            }
            VStack(alignment: message.outgoing ? .trailing : .leading, spacing: 4) {
                if !message.outgoing {
                    Text(sender)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(color)
                }
                if let quote = model.quotedPreview(for: message) {
                    Text(quote)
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
                                color: message.outgoing ? model.palette.onAccent : model.palette.text,
                                accent: message.outgoing ? model.palette.onAccent : model.palette.accent
                            )
                            .padding(12)
                            .background(message.outgoing ? model.palette.bubbleMine : model.palette.bubbleTheirs)
                            .foregroundStyle(message.outgoing ? model.palette.onAccent : model.palette.text)
                            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                        }
                        AlanLinkInviteCard(message: message, code: code, persistStatus: false)
                    }
                } else if ChatRenderRules.showsAsPlainText(kind: message.kind.rawValue, text: message.text) {
                    MentionText(
                        text: message.text,
                        color: message.outgoing ? model.palette.onAccent : model.palette.text,
                        accent: message.outgoing ? model.palette.onAccent : model.palette.accent
                    )
                        .padding(12)
                        .background(message.outgoing ? model.palette.bubbleMine : model.palette.bubbleTheirs)
                        .foregroundStyle(message.outgoing ? model.palette.onAccent : model.palette.text)
                        .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                } else {
                    Text("Medya")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .padding(10)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                if message.payloadJSON?.contains("\"edited\":true") == true {
                    Text("düzenlendi").font(.caption2).foregroundStyle(model.palette.secondary)
                }
                if message.outgoing {
                    if message.status == .failed {
                        Button("Tekrar dene") { model.retryFailed(message) }
                            .font(.caption2)
                    } else {
                        Text(message.status == .read ? "✓✓" : (message.status == .delivered || message.status == .sent ? "✓" : "…"))
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                if let reaction = message.reaction {
                    Text(reaction)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(model.palette.elevated)
                        .clipShape(Capsule())
                }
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
            .gesture(DragGesture(minimumDistance: 28).onEnded { value in
                if value.translation.width > 56 {
                    replyTo = message
                    KODEHaptics.soft()
                }
            })
            if !message.outgoing { Spacer(minLength: 36) }
        }
        .modifier(ChatEmojiFXHost(message: message, effect: $chatEmojiFX, trigger: $chatEmojiFXTick))
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let replyTo {
                HStack {
                    Text(ChatPreview.label(for: replyTo)).font(.caption).lineLimit(1)
                    Spacer()
                    Button("Kapat") { self.replyTo = nil }
                }
                .padding(.horizontal)
            }
            if let query = MentionParse.query(in: draft) {
                let names = MentionParse.suggestions(query: query, names: members.map(\.displayName))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(names, id: \.self) { name in
                            Button("@\(name)") {
                                if let at = draft.lastIndex(of: "@") {
                                    draft = String(draft[..<at]) + "@\(name) "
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
                Button { showDrawer.toggle(); showGIF = false } label: {
                    Image(systemName: "face.smiling")
                        .font(.system(size: 18, weight: .semibold))
                }
                Button { showPollComposer = true } label: {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 17, weight: .semibold))
                }
                .accessibilityLabel("Anket oluştur")
                TextField("Mesaj yaz...", text: $draft, axis: .vertical)
                    .onChange(of: draft) { _, value in
                        model.saveDraft(value, threadID: threadID)
                        model.sendThreadActivity(value.isEmpty ? .idle : .typing, threadID: threadID, mailbox: mailbox, key: key)
                    }
                Button { showGIF.toggle(); showDrawer = false } label: {
                    Text("GIF")
                        .font(KODEType.micro.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Capsule().stroke(model.palette.hairline))
                }
                if telsizSession.phase == .idle {
                    TelsizInlineButton(session: telsizSession)
                }
                Button {
                    onSend(draft, replyTo?.id, false)
                    draft = ""
                    model.saveDraft("", threadID: threadID)
                    replyTo = nil
                } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(model.palette.accent)
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .foregroundStyle(model.palette.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(model.palette.hairline, lineWidth: 1)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            if telsizSession.phase != .idle {
                TelsizComposerPanel(threadID: threadID, replyTo: replyTo?.id, onSent: {
                    replyTo = nil
                }, session: telsizSession, liveOnly: true)
            }
        }
        .background(model.palette.surface)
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
            MediaSendPreview(items: $pendingMedia, preparing: preparingMedia) { prepared in
                Task { await sendPendingPhoto(prepared) }
            }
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

    private func sendPendingPhoto(_ prepared: Data?) async {
        guard let data = prepared ?? pendingMedia.first?.data else { return }
        await model.sendThreadViewOnce(imageData: data, threadID: threadID)
        pendingMedia = []
        preparingMedia = false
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
                                Text(item == .hours24 ? "24 saat (varsayılan)" : item.turkishLabel)
                                Spacer()
                                if selected == item { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
                Toggle("Yeni üyeler eski mesajları görebilsin", isOn: $share)
                Text("Sunucu mesajları en fazla 24 saat taşır, geçmiş yalnızca telefonlarda durur.")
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
            .background(model.palette.background)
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
