import SwiftUI
import UIKit
import PhotosUI
import KODECore

struct AlanlarView: View {
    var body: some View {
        AlanCanliSahneView()
    }
}

struct AlanFriendInviteSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alan: KodeAlan
    @State private var selected: Set<String> = []

    private var candidates: [Contact] {
        let members = Set(alan.members.map(\.id))
        return model.contacts.filter {
            ($0.friendship == "friends" || $0.friendship.isEmpty) && !$0.blocked && !members.contains($0.id)
        }
    }

    private var remaining: Int {
        max(0, KodeLimits.alanMembersMax - alan.members.count)
    }

    var body: some View {
        FriendInvitePicker(
            title: "Arkadaşlarını Davet Et",
            remaining: remaining,
            candidates: candidates,
            selected: $selected,
            shareLink: model.alanShareLink(alan),
            onSend: {
                let chosen = candidates.filter { selected.contains($0.id) }
                model.inviteFriendsToAlan(chosen, alan: alan)
                dismiss()
            }
        )
    }

}

struct FriendInvitePicker: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let title: String
    let remaining: Int
    let candidates: [Contact]
    @Binding var selected: Set<String>
    var shareLink: String? = nil
    var onSend: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if candidates.isEmpty {
                        KODEEmptyState(
                            icon: "person.2",
                            title: model.contacts.contains(where: { ($0.friendship == "friends" || $0.friendship.isEmpty) && !$0.blocked })
                                ? "Tüm arkadaşların zaten bu Alanda"
                                : "Davet edilecek arkadaş yok",
                            detail: model.contacts.contains(where: { ($0.friendship == "friends" || $0.friendship.isEmpty) && !$0.blocked })
                                ? "Bu Alanda olmayan arkadaşın kalmadı."
                                : "Önce bir arkadaş ekleyin. Zaten üye olanlar listede görünmez."
                        )
                    } else {
                        Text("En fazla \(remaining) kişi daha eklenebilir.")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                        KODEGroupedCard(title: "Arkadaşlar") {
                            ForEach(candidates) { contact in
                                Button {
                                    toggle(contact.id)
                                } label: {
                                    HStack(spacing: 12) {
                                        KAvatar(name: contact.shownName, personID: contact.id, size: 36)
                                        Text(contact.shownName).foregroundStyle(model.palette.text)
                                        Spacer()
                                        Image(systemName: selected.contains(contact.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selected.contains(contact.id) ? model.palette.accent : model.palette.secondary)
                                    }
                                    .padding(14)
                                }
                                .buttonStyle(KODEPressButtonStyle())
                                .disabled(!selected.contains(contact.id) && selected.count >= remaining)
                                KODEHairline()
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let shareLink {
                    ShareLink(
                        item: "Alan daveti · KODE\n\(shareLink)",
                        subject: Text("Alan daveti · KODE"),
                        message: Text(shareLink)
                    ) {
                        Text("Link ile davet et")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(AlanSahneTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(model.palette.background)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    KCloseButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Gönder", action: onSend)
                        .font(.subheadline.weight(.bold))
                        .disabled(selected.isEmpty)
                }
            }
        }
    }

    private func toggle(_ id: String) {
        if selected.contains(id) {
            selected.remove(id)
        } else if selected.count < remaining {
            selected.insert(id)
        }
    }
}

struct AlanMemberColumn: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                KODEGroupedCard(title: "Yönetici") {
                    ForEach(alan.members.filter { $0.role == .admin }) { member in
                        memberLine(member)
                    }
                }
                let onlineMembers = alan.members.filter { $0.role != .admin }
                if !onlineMembers.isEmpty {
                    KODEGroupedCard(title: "Çevrimiçi") {
                        ForEach(onlineMembers) { member in
                            memberLine(member)
                        }
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .background(model.palette.background)
    }

    private func memberLine(_ member: GroupMember) -> some View {
        HStack(spacing: 8) {
            KAvatar(name: member.displayName, personID: member.id, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(member.role == .admin ? model.palette.accent : model.palette.text)
                Text(model.memberActivity(for: member))
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct AlanRoomChatScreen: View {
    @EnvironmentObject var model: AppModel
    let alanID: String
    let roomID: String
    var showsMemberToggle = false
    var showMembers: Binding<Bool>? = nil
    var embedded = false
    var selectedRoomID: Binding<String?>? = nil
    var onAddRoom: (() -> Void)? = nil
    @State private var showPollComposer = false
    @State private var voiceRoom: KodeAlanRoom?
    @State private var voiceCount = 0
    @State private var showInfo = false
    @State private var draft = ""
    @State private var replyTo: ChatMessage?
    @State private var actionMessage: ChatMessage?
    @FocusState private var composerFocused: Bool
    @State private var alanKeyboardTick = 0
    @State private var showAttach = false
    @State private var showDrawer = false
    @State private var showGIF = false
    @State private var showCamera = false
    @State private var showGallery = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var pendingMedia: [PendingMedia] = []
    @State private var showMediaPreview = false
    @State private var preparingMedia = false
    @State private var holding = false
    @State private var cancelArmed = false
    @State private var recordStartedAt: Date?
    @State private var chatEmojiFX: EmojiEffect?
    @State private var chatEmojiFXTick = 0
    @StateObject private var telsizSession = TelsizComposerSession()

    var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }
    var room: KodeAlanRoom? { alan?.rooms.first(where: { $0.id == roomID }) }
    var threadID: String { CallChrome.alanRoomContactID(alanID: alanID, roomID: roomID) }

    var body: some View {
        if let alan, let room {
            VStack(spacing: 0) {
                if !embedded {
                    header(alan: alan, room: room)
                }
                pinnedStrip
                if !embedded, let voiceRoom, voiceCount > 0 {
                    voiceBanner(alan: alan, room: voiceRoom, count: voiceCount)
                }
                messageList(alan: alan)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if let line = model.typingPreview(for: threadID) {
                        HStack(spacing: 8) {
                            KAvatar(name: model.typingPreview(for: threadID) ?? "D", size: 18)
                            Text(line)
                                .font(KODEType.caption)
                                .foregroundStyle(model.palette.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                    }
                    if showDrawer {
                        EmojiStickerDrawer(onEmoji: { emoji in
                            draft += emoji
                            showDrawer = false
                        }, onMistikSticker: { sticker in
                            model.sendAlanMistikSticker(sticker, alan: alan, room: room, replyTo: replyTo?.id)
                            replyTo = nil
                            showDrawer = false
                        }, onSparkSticker: { sticker in
                            model.sendAlanSparkSticker(sticker, alan: alan, room: room, replyTo: replyTo?.id)
                            replyTo = nil
                            showDrawer = false
                        })
                    }
                    if showGIF {
                        GIFDrawer { gif in
                            let url = gif.previewUrl.isEmpty ? gif.mp4Url : gif.previewUrl
                            model.sendAlanRoomText(url, alan: alan, room: room, replyTo: replyTo?.id, gif: true)
                            replyTo = nil
                            showGIF = false
                        }
                    }
                    if embedded {
                        roomStrip(alan: alan)
                    }
                    composer(room: room, alan: alan)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background((embedded ? AlanSahneTheme.background : model.palette.background).ignoresSafeArea())
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(embedded ? .visible : .hidden, for: .tabBar)
            .onAppear {
                if !embedded { model.enterConversationChrome("alan:\(threadID)") }
                model.viewingAlanID = alanID
                model.viewingAlanDetail = false
                model.activeChatID = threadID
                model.markChatRead(threadID)
                if draft.isEmpty { draft = model.chatDrafts[threadID] ?? "" }
                model.requestHistoryIfNeeded(
                    threadID: threadID,
                    mailbox: model.alanRoomMailbox(alan: alan, roomID: room.id),
                    key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                )
            }
            .onChange(of: roomID) { _, _ in
                composerFocused = false
                KODEKeyboard.dismiss()
                model.activeChatID = threadID
                model.markChatRead(threadID)
                draft = model.chatDrafts[threadID] ?? ""
                model.requestHistoryIfNeeded(
                    threadID: threadID,
                    mailbox: model.alanRoomMailbox(alan: alan, roomID: room.id),
                    key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                )
            }
            .task {
                while !Task.isCancelled {
                    var found: (KodeAlanRoom, Int)?
                    for candidate in alan.rooms {
                        if let summary = await model.refreshRoomSummary(alanID: alan.id, roomID: candidate.id), summary.count > 0 {
                            found = (candidate, summary.count)
                            break
                        }
                    }
                    voiceRoom = found?.0
                    voiceCount = found?.1 ?? 0
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                }
            }
            .onDisappear {
                composerFocused = false
                KODEKeyboard.dismiss()
                if !embedded { model.leaveConversationChrome("alan:\(threadID)") }
                if model.activeChatID == threadID { model.activeChatID = nil }
                model.markChatRead(threadID)
            }
            .sheet(isPresented: $showPollComposer) {
                PollComposerSheet(threadID: threadID)
            }
            .onChange(of: showPollComposer) { _, open in
                if open {
                    composerFocused = false
                    KODEKeyboard.dismiss()
                }
            }
            .onChange(of: composerFocused) { _, focused in
                if focused { alanKeyboardTick += 1 }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                alanKeyboardTick += 1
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
            .sheet(isPresented: $showInfo) {
                ThreadSettingsSheet(threadID: threadID, members: alan.members, retention: room.retention, shareHistory: room.shareHistory)
            }
            .sheet(isPresented: $showAttach) {
                AlanAttachSheet(
                    onGallery: {
                        showAttach = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showGallery = true }
                    },
                    onCamera: {
                        showAttach = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showCamera = true }
                    },
                    onGIF: {
                        showAttach = false
                        showGIF = true
                        showDrawer = false
                    }
                )
                .presentationDetents([.height(280)])
                .presentationDragIndicator(.visible)
                .presentationBackground(model.palette.background)
            }
            .photosPicker(isPresented: $showGallery, selection: $pickerItems, maxSelectionCount: 1, matching: .images)
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                preparingMedia = true
                showMediaPreview = true
                Task { await loadPicked(items) }
            }
            .sheet(isPresented: $showMediaPreview) {
                MediaSendPreview(items: $pendingMedia, preparing: preparingMedia, ghost: false) { prepared in
                    Task {
                        guard let data = prepared ?? pendingMedia.first?.data else { return }
                        await model.sendEncryptedMedia(data: data, name: "photo.jpg", video: false, contact: nil, threadID: threadID)
                        pendingMedia = []
                    }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker(allowsEditing: false) { data in
                    pendingMedia = [PendingMedia(data: data, name: "photo.jpg", video: false)]
                    preparingMedia = false
                    showMediaPreview = true
                }
                .ignoresSafeArea()
            }
        } else {
            KODEEmptyState(icon: "number", title: "Oda bulunamadı", detail: "Bu oda artık bu cihazda yok.")
        }
    }

    private func header(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 10) {
            if !showsMemberToggle {
                Button { model.pendingOpenRoomID = nil } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                        Text(alan.name)
                            .font(.body)
                            .lineLimit(1)
                    }
                    .foregroundStyle(model.palette.text)
                    .frame(minHeight: 44)
                }
                .accessibilityLabel(alan.name)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(alanRoomDisplayName(room.name))
                    .font(.headline)
                    .foregroundStyle(model.palette.text)
                Text("\(alan.name) › \(alanRoomDisplayName(room.name))")
                    .font(.caption2)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
            if showsMemberToggle {
                Button {
                    showMembers?.wrappedValue.toggle()
                } label: {
                    Image(systemName: "person.2")
                        .foregroundStyle(model.palette.text)
                }
                .accessibilityLabel("Üye listesi")
            }
            Button { showInfo = true } label: {
                Image(systemName: "info.circle")
                    .foregroundStyle(model.palette.text)
            }
            .accessibilityLabel("Oda bilgisi")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(AlanSahneTheme.surface)
        .contentShape(Rectangle())
        .zIndex(2)
    }

    private func roomStrip(alan: KodeAlan) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(alan.rooms.filter { !$0.isVoice || $0.id == roomID }) { item in
                    Button {
                        selectedRoomID?.wrappedValue = item.id
                    } label: {
                        Text(alanRoomDisplayName(item.name))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(item.id == roomID ? Color.black : AlanSahneTheme.text)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(item.id == roomID ? AlanSahneTheme.accent : AlanSahneTheme.elevated)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(AlanSahneTheme.hairline, lineWidth: item.id == roomID ? 0 : 1))
                    }
                    .buttonStyle(.plain)
                }
                if let onAddRoom {
                    Button(action: onAddRoom) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AlanSahneTheme.accent)
                            .frame(width: 34, height: 34)
                            .background(AlanSahneTheme.elevated)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(AlanSahneTheme.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Oda ekle")
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    private var pinnedStrip: some View {
        let pins = model.pinnedThreadMessages[threadID] ?? []
        let pinned = pins.compactMap { id in model.messages(for: threadID).first(where: { $0.id == id }) }
        return Group {
            if let first = pinned.first {
                HStack(spacing: 8) {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(model.palette.accent)
                    Text(first.text)
                        .font(.caption)
                        .foregroundStyle(model.palette.text)
                        .lineLimit(1)
                    Spacer()
                    if pinned.count > 1 {
                        Text("\(pinned.count)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(model.palette.surface)
            }
        }
    }

    private func voiceBanner(alan: KodeAlan, room: KodeAlanRoom, count: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.wave.2.fill")
                .foregroundStyle(model.palette.accent)
            Text("\(room.name) · \(count) kişi")
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.text)
            Spacer()
            Button(model.activeCall?.contactID == CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id) ? "Bağlı" : "Katıl") {
                model.startAlanRoomCall(alan: alan, room: room)
            }
            .buttonStyle(KODEPillButtonStyle(role: .primary))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(model.palette.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func messageList(alan: KodeAlan) -> some View {
        let thread = (model.messages(for: threadID) + model.callTimelineMessages(for: threadID)).sorted { $0.createdAt < $1.createdAt }
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(thread.enumerated()), id: \.element.id) { index, message in
                        if let call = model.callRecord(forTimelineMessage: message) {
                            CallSystemLine(call: call)
                                .id(message.id)
                        } else {
                            roomBubble(message, alan: alan, collapsed: isCollapsed(thread, at: index))
                                .id(message.id)
                        }
                    }
                    ChatBottomAnchor()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        composerFocused = false
                        KODEKeyboard.dismiss()
                    }
            )
            .onAppear { ChatScroll.scrollToBottom(proxy) }
            .onChange(of: alanKeyboardTick) { _, _ in
                ChatScroll.scrollToBottom(proxy)
            }
            .overlay {
                ChatEmojiFXLayer(effect: chatEmojiFX, trigger: chatEmojiFXTick)
            }
            .onChange(of: chatEmojiFXTick) { _, tick in
                guard tick > 0 else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                    if chatEmojiFXTick == tick { chatEmojiFX = nil }
                }
            }
        }
    }

    private func isCollapsed(_ thread: [ChatMessage], at index: Int) -> Bool {
        guard index > 0 else { return false }
        let current = senderID(thread[index])
        let previous = senderID(thread[index - 1])
        return current == previous && thread[index].createdAt.timeIntervalSince(thread[index - 1].createdAt) < 300
    }

    private func senderID(_ message: ChatMessage) -> String {
        if message.outgoing { return model.kodeID }
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        return meta?.senderID ?? message.id
    }

    private func roomBubble(_ message: ChatMessage, alan: KodeAlan, collapsed: Bool) -> some View {
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        let sender = message.outgoing ? (model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName) : (meta?.senderName ?? "Üye")
        let member = alan.members.first(where: { $0.id == (meta?.senderID ?? (message.outgoing ? model.kodeID : "")) })
        let admin = member?.role == .admin
        return VStack(alignment: .leading, spacing: 4) {
        HStack(alignment: .top, spacing: 10) {
            if collapsed {
                Color.clear.frame(width: 36, height: 1)
            } else {
                Button {
                    let pid = message.outgoing ? model.kodeID : senderID(message)
                    if message.outgoing {
                        model.showProfileCard = true
                    } else if let contact = model.contacts.first(where: { $0.id == pid }) {
                        model.personCardContact = contact
                    }
                } label: {
                    KAvatar(name: sender, personID: message.outgoing ? model.kodeID : senderID(message), size: 36)
                }
                .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 4) {
                if !collapsed {
                    HStack(spacing: 6) {
                        Text(sender)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(admin ? model.palette.accent : model.palette.text)
                        if admin {
                            Image(systemName: "crown.fill")
                                .font(.caption2)
                                .foregroundStyle(model.palette.accent)
                        }
                        Text(Self.time(message.createdAt))
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                roomBody(message)
            }
            Spacer(minLength: 12)
        }
        .padding(.vertical, collapsed ? 2 : 8)
        .modifier(ChatEmojiFXHost(message: message, effect: $chatEmojiFX, trigger: $chatEmojiFXTick))
        .contentShape(Rectangle())
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                KODEHaptics.soft()
                actionMessage = message
            }
        )
        .contextMenu {
            Button("Yanıtla") { replyTo = message }
            Button("Sabitle") { model.togglePinnedThreadMessage(message.id, threadID: threadID) }
            Button("Kopyala") { UIPasteboard.general.string = message.text }
            Button("Tepki") { actionMessage = message }
            Button("Sil", role: .destructive) { model.deleteMessageLocal(message) }
        }
        if let reaction = message.reaction, !reaction.isEmpty {
            Text(reaction)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(model.palette.elevated)
                .clipShape(Capsule())
                .padding(.leading, 46)
        }
        }
    }

    @ViewBuilder
    private func roomBody(_ message: ChatMessage) -> some View {
        if let pollState = model.pollState(for: message.id) {
            PollBubbleCard(state: pollState)
        } else if message.kind == .destructedVoice {
            Text(TelsizLifecycle.destroyedCopy)
                .italic()
                .foregroundStyle(model.palette.secondary)
        } else if message.outgoing && message.text == TelsizLifecycle.listenedCopy {
            Text(TelsizLifecycle.listenedCopy)
                .italic()
                .foregroundStyle(model.palette.secondary)
        } else if message.kind == .voice || ChatRenderRules.isVoiceMedia(message.text) {
            VoiceNoteBubble(message: message)
        } else if let sticker = KODEStickerWire.parseAny(message.text) {
            SparkStickerBubble(sticker: sticker, outgoing: message.outgoing)
        } else if MediaCard.parse(message.text) != nil {
            MediaBubble(message: message)
        } else if ChatKodeLink.isRemoteMediaMessage(message.text) {
            GIFBubble(url: GIFProxy.displayURL(message.text))
        } else if message.payloadJSON?.contains("\"deleted\":true") == true {
            Text("Bu mesaj silindi")
                .italic()
                .foregroundStyle(model.palette.secondary)
        } else if message.kind == .text, let code = ChatKodeLink.alanCode(in: message.text) {
            let extra = ChatKodeLink.textWithoutAlanLink(in: message.text)
            VStack(alignment: .leading, spacing: 6) {
                if !extra.isEmpty {
                    Text(extra)
                        .font(.system(size: model.settings.fontSize))
                        .foregroundStyle(model.palette.text)
                }
                AlanLinkInviteCard(message: message, code: code, persistStatus: false)
            }
        } else if JumboEmoji.isJumbo(message.text) {
            Text(message.text).font(.system(size: 42))
        } else if ChatRenderRules.showsAsPlainText(kind: message.kind.rawValue, text: message.text) {
            Text(CommunityCardWire.visibleCaption(message.text))
                .font(.system(size: model.settings.fontSize))
                .foregroundStyle(model.palette.text)
        } else {
            Text("Medya")
                .font(.caption)
                .foregroundStyle(model.palette.secondary)
        }
    }

    private func composer(room: KodeAlanRoom, alan: KodeAlan) -> some View {
        VStack(spacing: 8) {
            if let replyTo {
                HStack {
                    Text(ChatPreview.label(for: replyTo)).font(.caption).lineLimit(1)
                    Spacer()
                    Button("Kapat") { self.replyTo = nil }
                }
                .padding(.horizontal, 4)
            }
            KODEKeyboardDismissButton(visible: composerFocused) {
                composerFocused = false
                KODEKeyboard.dismiss()
            }
            HStack(spacing: 8) {
                if telsizSession.phase == .idle {
                    TelsizInlineButton(session: telsizSession, tint: embedded ? AlanSahneTheme.accent : nil)
                        .accessibilityLabel("Ses İzi")
                }
                TextField("Mesaj yaz", text: $draft, axis: .vertical)
                    .focused($composerFocused)
                Button { showGIF.toggle(); showDrawer = false } label: {
                    Text("GIF")
                        .font(KODEType.micro.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Capsule().stroke(embedded ? AlanSahneTheme.hairline : model.palette.hairline))
                }
                Button { showPollComposer = true } label: {
                    Text("Anket")
                        .font(KODEType.micro.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Capsule().stroke(embedded ? AlanSahneTheme.hairline : model.palette.hairline))
                }
                .accessibilityLabel("Anket")
                if model.usesSparkAvatar() {
                    Button {
                        if let target = alan.members.first(where: { $0.id != model.kodeID }),
                           let contact = model.contacts.first(where: { $0.id == target.id }) {
                            model.sendNudge(to: contact)
                        }
                    } label: {
                        KODEIcon(kind: .lightning, size: 18, stroke: 1.9, style: .chrome)
                            .foregroundStyle(Color(hex: "2DD4BF"))
                            .frame(width: 32, height: 32)
                    }
                    .accessibilityLabel("Lightning")
                }
                Button {
                    model.sendAlanRoomText(draft, alan: alan, room: room, replyTo: replyTo?.id)
                    draft = ""
                    replyTo = nil
                } label: {
                    Text("Gönder")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(embedded ? AlanSahneTheme.accent : model.palette.accent)
                        .clipShape(Capsule())
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .foregroundStyle(embedded ? AlanSahneTheme.text : model.palette.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(embedded ? AlanSahneTheme.surface : model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(embedded ? AlanSahneTheme.hairline : model.palette.hairline, lineWidth: 1)
            )
            .padding(.horizontal, 16)
            if telsizSession.phase != .idle {
                TelsizComposerPanel(threadID: threadID, replyTo: replyTo?.id, onSent: {
                    replyTo = nil
                }, session: telsizSession, liveOnly: true)
            }
        }
        .padding(.vertical, 10)
        .gesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                if value.translation.height > 36 {
                    composerFocused = false
                    KODEKeyboard.dismiss()
                }
            }
        )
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

    private static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

struct AlanAttachSheet: View {
    @EnvironmentObject var model: AppModel
    var onGallery: () -> Void
    var onCamera: () -> Void
    var onGIF: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ekle")
                .font(KODEType.headline)
                .foregroundStyle(model.palette.text)
            attachRow("Fotoğraf / Galeri", "photo.on.rectangle", onGallery)
            attachRow("Kamera", "camera", onCamera)
            attachRow("GIF", "gift", onGIF)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(model.palette.background)
    }

    private func attachRow(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(model.palette.accent)
                    .frame(width: 28)
                Text(title)
                    .foregroundStyle(model.palette.text)
                Spacer()
            }
            .padding(14)
            .background(model.palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct RoomVoiceBubble: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage

    var body: some View {
        let playing = model.playingVoiceID == message.id && model.voicePlaybackPlaying
        Button {
            model.playRoomVoice(message)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .foregroundStyle(model.palette.onAccent)
                    .frame(width: 32, height: 32)
                    .background(model.palette.accent)
                    .clipShape(Circle())
                Text("Sesli mesaj")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.text)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(model.palette.elevated)
            .clipShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct AlanIconView: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    var size: CGFloat = 52

    var body: some View {
        Group {
            if let ch = alan.sparkAvatarCharacter {
                SparkAlanEmblemBadge(
                    character: ch,
                    size: size,
                    animated: !model.settings.reduceMotion
                )
            } else if let data = alan.iconJPEG, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(String(alan.name.prefix(1)).uppercased())
                    .font(.system(size: max(12, size * 0.42), weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AlanSahneTheme.accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct AlanSettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alanID: String
    @State private var nameDraft = ""
    @State private var detailDraft = ""
    @State private var iconJPEG: Data?
    @State private var iconStyle: String?
    @State private var pickerItem: PhotosPickerItem?
    @State private var roomName = ""
    @State private var roomKind = "text"
    @State private var showAddRoom = false
    @State private var renameRoom: KodeAlanRoom?
    @State private var renameDraft = ""
    @State private var deleteRoom: KodeAlanRoom?
    @State private var selectedMember: GroupMember?
    @State private var pendingKick: GroupMember?
    @State private var confirmLeave = false
    @State private var confirmDelete = false
    @State private var profileSaved = false

    private var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }
    private var isAdmin: Bool { alan?.members.first(where: { $0.id == model.kodeID })?.role == .admin }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let alan {
                    VStack(alignment: .leading, spacing: 0) {
                        headerCard(alan)
                        genelCard(alan)
                        alanPhotoCard(alan)
                        roomsCard(alan)
                        membersCard(alan)
                        inviteCard(alan)
                        notifyCard(alan)
                        dangerCard(alan)
                        alanAIHelperPlaceholder
                    }
                    .padding(.vertical, 12)
                } else {
                    KODEEmptyState(icon: "square.grid.2x2", title: "Alan bulunamadı", detail: "Bu alan artık bu cihazda yok.")
                }
            }
            .background(model.palette.background.ignoresSafeArea())
            .navigationTitle("Alan ayarları")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { KCloseButton() }
                if isAdmin {
                    ToolbarItem(placement: .confirmationAction) {
                        KODESaveButton(saved: profileSaved) {
                            model.updateAlanProfile(alanID: alanID, name: nameDraft, detail: detailDraft, iconJPEG: iconJPEG, iconStyle: iconStyle)
                            profileSaved = true
                        }
                    }
                }
            }
            .onAppear { load() }
            .onChange(of: nameDraft) { _, _ in profileSaved = false }
            .onChange(of: detailDraft) { _, _ in profileSaved = false }
            .onChange(of: iconJPEG) { _, _ in profileSaved = false }
            .onChange(of: iconStyle) { _, _ in profileSaved = false }
            .onChange(of: pickerItem) { _, item in
                Task { await loadIcon(item) }
            }
            .alert("Oda ekle", isPresented: $showAddRoom) {
                TextField("Oda adı", text: $roomName)
                Button("Ekle") {
                    model.addAlanRoom(alanID: alanID, name: roomName, kind: roomKind)
                    roomName = ""
                }
                Button("Vazgeç", role: .cancel) { roomName = "" }
            }
            .alert("Odayı yeniden adlandır", isPresented: Binding(get: { renameRoom != nil }, set: { if !$0 { renameRoom = nil } })) {
                TextField("Oda adı", text: $renameDraft)
                Button("Kaydet") {
                    if let renameRoom { model.renameAlanRoom(alanID: alanID, roomID: renameRoom.id, name: renameDraft) }
                    renameRoom = nil
                }
                Button("Vazgeç", role: .cancel) { renameRoom = nil }
            }
            .confirmationDialog("Odayı sil", isPresented: Binding(get: { deleteRoom != nil }, set: { if !$0 { deleteRoom = nil } }), titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    if let deleteRoom { model.deleteAlanRoom(alanID: alanID, roomID: deleteRoom.id) }
                    deleteRoom = nil
                }
                Button("Vazgeç", role: .cancel) { deleteRoom = nil }
            }
            .sheet(item: $selectedMember) { member in
                memberSheet(member)
            }
            .confirmationDialog("Üyeyi çıkar", isPresented: Binding(get: { pendingKick != nil }, set: { if !$0 { pendingKick = nil } }), titleVisibility: .visible) {
                Button("Çıkar", role: .destructive) {
                    if let member = pendingKick, let alan { model.kickAlanMember(member.id, alan: alan) }
                    pendingKick = nil
                    selectedMember = nil
                }
                Button("Vazgeç", role: .cancel) { pendingKick = nil }
            }
            .confirmationDialog("Alan'dan ayrıl", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Ayrıl", role: .destructive) {
                    if let alan { model.leaveAlan(alan) }
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Alan'ı sil", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    if let alan { model.destroyAlan(alan) }
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
        }
    }

    private var alanAIHelperPlaceholder: some View {
        EmptyView()
    }

    private func headerCard(_ alan: KodeAlan) -> some View {
        HStack(spacing: 14) {
            AlanIconView(alan: previewAlan(alan), size: 72)
            VStack(alignment: .leading, spacing: 4) {
                Text(nameDraft.isEmpty ? alan.name : nameDraft)
                    .font(KODEType.title)
                    .foregroundStyle(model.palette.text)
                Text(detailDraft.isEmpty ? "Açıklama yok" : detailDraft)
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
                    .lineLimit(2)
                Text("\(alan.members.count)/\(KodeLimits.alanMembersMax) üye · \(alan.chatRooms.count)/\(KodeLimits.roomsPerAlanMax) oda")
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
            }
            Spacer()
        }
        .padding(16)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(model.palette.hairline, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func genelCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Genel") {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Ad", text: $nameDraft)
                    .disabled(!isAdmin)
                KODEHairline()
                TextField("Açıklama", text: $detailDraft, axis: .vertical)
                    .disabled(!isAdmin)
            }
            .padding(14)
            .foregroundStyle(model.palette.text)
        }
    }

    private var ownsMistik: Bool {
        model.ownedSparkItems.contains(SparkStoreCatalog.mistikAvatarItemID)
    }

    /// Alan photo + animated Alan avatar. Visible to every member; only admins can change it.
    private func alanPhotoCard(_ alan: KodeAlan) -> some View {
        let preview = previewAlan(alan)
        let selectedSparkChar = SparkCharacterID.from(presetRaw: iconStyle)
        return KODEGroupedCard(title: "Alan Fotoğrafı") {
            VStack(spacing: 14) {
                AlanIconView(alan: preview, size: 96)
                Text(selectedSparkChar != nil ? "Hareketli \(selectedSparkChar!.displayName) avatarı kullanılıyor" : (iconJPEG != nil ? "Alan fotoğrafı kullanılıyor" : "Alan fotoğrafı yok"))
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
                if isAdmin {
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label(
                                iconJPEG != nil ? "Fotoğrafı değiştir" : "Alan fotoğrafı ekle",
                                systemImage: "photo.badge.plus"
                            )
                            .font(KODEType.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: "07120C"))
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .padding(.horizontal, 14)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: "34D399"), model.palette.accent],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color(hex: "6EE7A8").opacity(0.45), lineWidth: 1))
                        }
                    }
                    if iconJPEG != nil {
                        Button(role: .destructive) {
                            iconJPEG = nil
                        } label: {
                            Label("Alan fotoğrafını sil", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .destructive))
                    }
                    KODEHairline()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            alanAvatarChoice(
                                title: "Fotoğraf / harf",
                                selected: selectedSparkChar == nil,
                                locked: false
                            ) {
                                iconStyle = nil
                            } icon: {
                                Group {
                                    if let data = iconJPEG, let image = UIImage(data: data) {
                                        Image(uiImage: image).resizable().scaledToFill()
                                    } else {
                                        Text(String((nameDraft.isEmpty ? alan.name : nameDraft).prefix(1)).uppercased())
                                            .font(.title3.weight(.bold))
                                            .foregroundStyle(model.palette.onAccent)
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                            .background(model.palette.accent)
                                    }
                                }
                                .frame(width: 54, height: 54)
                                .clipShape(Circle())
                            }
                            .frame(width: 104)

                            ForEach(SparkCharacterID.allCases) { ch in
                                let ownsChar = model.ownsSparkCharacter(ch)
                                alanAvatarChoice(
                                    title: ch.displayName,
                                    selected: selectedSparkChar == ch,
                                    locked: !ownsChar
                                ) {
                                    if ownsChar {
                                        iconStyle = ch.alanIconStyle
                                        iconJPEG = nil
                                    } else {
                                        model.openKODEWorld(tab: "magaza")
                                    }
                                } icon: {
                                    SparkAlanEmblemBadge(
                                        character: ch,
                                        size: 54,
                                        animated: !model.settings.reduceMotion
                                    )
                                }
                                .frame(width: 112)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    Text(model.ownsAnySparkCharacter
                         ? "Her Spark karakter paketi kendi ek özel hareketli Alan avatarıyla gelir. Seçimini kaydetmek için Kaydet'e dokun."
                         : "Ek özel hareketli Alan avatarları Spark Mağazası'ndaki karakter paketleriyle açılır.")
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
        }
    }

    private func alanAvatarChoice<Icon: View>(
        title: String,
        selected: Bool,
        locked: Bool,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    icon()
                    if locked {
                        Circle().fill(Color.black.opacity(0.45)).frame(width: 54, height: 54)
                        Image(systemName: "lock.fill")
                            .foregroundStyle(Color(hex: "F5B544"))
                            .shadow(color: Color(hex: "F5B544").opacity(0.8), radius: 6)
                    }
                }
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                if locked {
                    Text("Mağaza")
                        .font(.caption2)
                        .foregroundStyle(model.palette.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(8)
            .background(selected ? model.palette.accent.opacity(0.22) : model.palette.elevated)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }

    private func roomsCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Odalar") {
            VStack(spacing: 0) {
                List {
                    ForEach(alan.chatRooms) { room in
                        HStack {
                            Image(systemName: "bubble.left")
                                .foregroundStyle(AlanSahneTheme.accent)
                                .frame(width: 22)
                            Text(alanRoomDisplayName(room.name)).foregroundStyle(model.palette.text)
                            Spacer()
                        }
                        .listRowBackground(model.palette.surface)
                        .listRowInsets(EdgeInsets(top: KODESpace.listRow, leading: 14, bottom: KODESpace.listRow, trailing: 14))
                        .contextMenu {
                            if isAdmin {
                                Button("Yeniden adlandır") {
                                    renameDraft = room.name
                                    renameRoom = room
                                }
                                Button("Sil", role: .destructive) { deleteRoom = room }
                            }
                        }
                    }
                    .onMove { source, destination in
                        guard isAdmin else { return }
                        var next = alan.chatRooms
                        next.move(fromOffsets: source, toOffset: destination)
                        model.reorderAlanChatRooms(alanID: alanID, chatRooms: next)
                    }
                }
                .listStyle(.plain)
                .scrollDisabled(true)
                .frame(height: CGFloat(max(alan.chatRooms.count, 1)) * KODESpace.listMinRow)
                .environment(\.editMode, .constant(isAdmin ? .active : .inactive))
                if isAdmin, alan.rooms.count < KodeLimits.roomsPerAlanMax {
                    Button("Metin odası ekle") { roomKind = "text"; showAddRoom = true }
                        .font(KODEType.caption.weight(.semibold))
                        .foregroundStyle(AlanSahneTheme.accent)
                        .padding(14)
                }
                if isAdmin {
                    Text("Sıralamak için odayı basılı tutup sürükleyin.")
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)
                }
            }
        }
    }

    private func membersCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Üyeler") {
            VStack(spacing: 0) {
                ForEach(alan.members) { member in
                    Button { selectedMember = member } label: {
                        HStack(spacing: 10) {
                            KAvatar(name: member.displayName, personID: member.id, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.displayName).foregroundStyle(model.palette.text)
                                Text(member.role == .admin ? "Yönetici" : "Üye")
                                    .font(.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, KODESpace.listRow)
                        .frame(minHeight: KODESpace.listMinRow)
                    }
                    .buttonStyle(KODEPressButtonStyle())
                    KODEHairline()
                }
            }
        }
    }

    private func inviteCard(_ alan: KodeAlan) -> some View {
        let link = model.alanShareLink(alan)
        return KODEGroupedCard(title: "Davet") {
            VStack(spacing: 12) {
                if let image = QRRenderer.branded(from: link) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 168, height: 168)
                }
                Text(link)
                    .font(.caption.monospaced())
                    .foregroundStyle(model.palette.secondary)
                    .multilineTextAlignment(.center)
                HStack {
                    ShareLink(item: link) { Text("Paylaş") }
                    Button("Kopyala") {
                        UIPasteboard.general.string = link
                        model.toast = "Kopyalandı"
                    }
                    if isAdmin {
                        Button("Yenile") { model.rotateAlanInvite(alan) }
                    }
                }
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.accent)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
        }
    }

    private func notifyCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Bildirimler") {
            Toggle("Alanı sessize al", isOn: Binding(
                get: { model.isAlanMuted(alan) },
                set: { model.muteAlan(alan, muted: $0) }
            ))
            .padding(14)
            .tint(model.palette.accent)
        }
    }

    private func dangerCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Tehlikeli bölge") {
            VStack(spacing: 0) {
                Button("Alan'dan ayrıl", role: .destructive) { confirmLeave = true }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                if isAdmin {
                    KODEHairline()
                    Button("Alan'ı sil", role: .destructive) { confirmDelete = true }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            }
            .foregroundStyle(model.palette.danger)
        }
    }

    private func memberSheet(_ member: GroupMember) -> some View {
        NavigationStack {
            VStack(spacing: 14) {
                KAvatar(name: member.displayName, personID: member.id, size: 72)
                Text(member.displayName).font(.title3.weight(.semibold))
                Text(member.role == .admin ? "Yönetici" : "Üye")
                    .foregroundStyle(model.palette.secondary)
                if let contact = model.contacts.first(where: { $0.id == member.id }) {
                    Button("Mesaj") {
                        model.pendingOpenChatID = contact.id
                        model.selectedTab = 0
                        selectedMember = nil
                        dismiss()
                    }
                    .buttonStyle(KODEPrimaryButtonStyle())
                }
                if isAdmin, member.id != model.kodeID {
                    Button(member.role == .admin ? "Üye yap" : "Yönetici yap") {
                        model.setAlanMemberRole(member.id, alanID: alanID, role: member.role == .admin ? .member : .admin)
                        selectedMember = nil
                    }
                    Button("Üyeyi çıkar", role: .destructive) { pendingKick = member }
                }
                Spacer()
            }
            .padding(24)
            .navigationTitle("Üye")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { selectedMember = nil } } }
        }
        .presentationDetents([.medium])
    }

    private func previewAlan(_ alan: KodeAlan) -> KodeAlan {
        var copy = alan
        copy.name = nameDraft.isEmpty ? alan.name : nameDraft
        copy.detail = detailDraft
        copy.iconJPEG = iconJPEG
        copy.iconStyle = iconStyle
        return copy
    }

    private func load() {
        guard let alan else { return }
        nameDraft = alan.name
        detailDraft = alan.detail
        iconJPEG = alan.iconJPEG
        iconStyle = alan.iconStyle
        profileSaved = true
    }

    private func loadIcon(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let jpeg = MediaSanitizer.alanIconJPEG(from: data) else { return }
        await MainActor.run {
            iconJPEG = jpeg
            // Choosing a photo switches the Alan back from the animated avatar.
            iconStyle = nil
        }
    }
}
