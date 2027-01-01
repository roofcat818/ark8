import SwiftUI
import UIKit
import PhotosUI
import KODECore

/// Kapak genişliği yerleşimi belirler. Görüntü 2:1 kutuyu doldurur ve kırpılır.
struct AlanCoverFill<Placeholder: View>: View {
    var image: UIImage?
    @ViewBuilder var placeholder: () -> Placeholder

    var body: some View {
        Color.clear
            .aspectRatio(2, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholder()
                }
            }
            .clipped()
    }
}

extension AlanCoverFill where Placeholder == LinearGradient {
    init(image: UIImage?) {
        self.image = image
        self.placeholder = {
            LinearGradient(colors: [Koz.raised, Koz.surface, Koz.ink], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct AlanlarView: View {
    var body: some View {
        AlanCanliSahneView()
    }
}

struct FriendInvitePicker: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let title: String
    let remaining: Int
    let candidates: [Contact]
    @Binding var selected: Set<String>
    var onSend: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if candidates.isEmpty {
                        KODEEmptyState(
                            icon: "person.2",
                            title: "Davet edilecek arkadaş yok",
                            detail: "Önce bir arkadaş ekleyin. Zaten üye olanlar listede görünmez."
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
            .background(KozBackdrop())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button("Gönder", action: onSend)
                            .disabled(selected.isEmpty)
                        KCloseButton()
                    }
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

struct AlanRoomChatScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alanID: String
    let roomID: String
    var showsMemberToggle = false
    var showMembers: Binding<Bool>? = nil
    var embedded = false
    var selectedRoomID: Binding<String?>? = nil
    var onAddRoom: (() -> Void)? = nil
    var aboveComposer: AnyView? = nil
    @State private var voiceRoom: KodeAlanRoom?
    @State private var voiceCount = 0
    @State private var showInfo = false
    @State private var draftBridge = ChatDraftBridge()
    @State private var composerEmpty = true
    @State private var alanComposerDraft = ""
    @State private var alanChatColumnHeight: CGFloat = 0
    @State private var alanTableHeight: CGFloat = 0
    @ObservedObject private var alanKeyboard = KODEKeyboardGate.shared
    @State private var draftSaveTask: Task<Void, Never>?
    @State private var replyTo: ChatMessage?
    @State private var alanEditingMessage: ChatMessage?
    @FocusState private var composerFocused: Bool
    @State private var alanKeyboardTick = 0
    @State private var scroll = ChatScrollState()
    @State private var scrollPositionID: String?
    @State private var showAttach = false
    @State private var showDrawer = false
    @State private var showStickerDrawer = false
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
    @StateObject private var telsizSession = TelsizComposerSession()

    var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }
    var room: KodeAlanRoom? { alan?.rooms.first(where: { $0.id == roomID }) }
    var threadID: String { CallChrome.alanRoomContactID(alanID: alanID, roomID: roomID) }

    private var alanCommandListOpen: Bool {
        alanKeyboard.isOpen && AlanKodi.looksLikeSlash(alanComposerDraft)
    }

    private var alanCommandListHeight: CGFloat {
        let table = alanTableHeight > 0 ? alanTableHeight : (aboveComposer == nil ? 0 : AlanKodiCommandListLayout.compactTableReserve)
        let available = alanChatColumnHeight > 0 ? alanChatColumnHeight : 280
        return AlanKodiCommandListLayout.listHeight(available: available, table: table)
    }

    var body: some View {
        if let alan, let room {
            VStack(spacing: 0) {
                if !embedded {
                    header(alan: alan, room: room)
                }
                VStack(spacing: 0) {
                    pinnedStrip
                    alanPlayBanners(alan: alan, room: room)
                    if let voiceRoom, voiceCount > 0, !embedded || voiceRoom.id != model.masaRoom(for: alan)?.id {
                        voiceBanner(alan: alan, room: voiceRoom, count: voiceCount)
                    }
                }
                .frame(maxWidth: .infinity)
                .background(Koz.ink)
                messageList(alan: alan)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                VStack(spacing: 0) {
                    RelayConnectionBanner()
                    if let aboveComposer {
                        aboveComposer
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                            .background {
                                GeometryReader { geo in
                                    Color.clear.preference(key: AlanChatTableHeightKey.self, value: geo.size.height)
                                }
                            }
                    }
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
                            draftBridge.append(emoji)
                        }, onClose: { showDrawer = false })
                    }
                    if showStickerDrawer {
                        SparkStickerPickerDrawer(onSparkSticker: { sticker in
                            model.sendAlanSparkSticker(sticker, alan: alan, room: room, replyTo: replyTo?.id)
                            replyTo = nil
                            showStickerDrawer = false
                        }, onMistikSticker: { sticker in
                            model.sendAlanMistikSticker(sticker, alan: alan, room: room, replyTo: replyTo?.id)
                            replyTo = nil
                            showStickerDrawer = false
                        }, onClose: { showStickerDrawer = false })
                    }
                    if showGIF {
                        ChatPickerChrome(title: "GIF", onClose: { showGIF = false }) {
                            GIFDrawer { gif in
                                let url = gif.sendURL
                                model.sendAlanRoomText(url, alan: alan, room: room, replyTo: replyTo?.id, gif: true)
                                replyTo = nil
                                showGIF = false
                            }
                        }
                    }
                    AlanKodiComposerAccessory(alan: alan, draft: alanComposerDraft, maxHeight: alanCommandListHeight) { command in
                        draftBridge.replace(command)
                        alanComposerDraft = command
                        composerEmpty = command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    }
                    composer(room: room, alan: alan)
                }
                .background(Koz.ink)
                .layoutPriority(1)
                .kozChrome(.bottom)
                .chatPickerKeyboardSwap(
                    showEmoji: $showDrawer,
                    showStickers: $showStickerDrawer,
                    showGIF: $showGIF,
                    composerFocused: $composerFocused
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
            .background {
                if embedded { Color.clear } else { KozBackdrop() }
            }
            .background {
                GeometryReader { geo in
                    Color.clear.preference(key: AlanChatColumnHeightKey.self, value: geo.size.height)
                }
            }
            .onPreferenceChange(AlanChatColumnHeightKey.self) { alanChatColumnHeight = $0 }
            .onPreferenceChange(AlanChatTableHeightKey.self) { alanTableHeight = $0 }
            .environment(\.alanKodiCommandListOpen, alanCommandListOpen)
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.visible, for: .tabBar)
            .onAppear {
                if !embedded { model.enterConversationChrome("alan:\(threadID)") }
                model.viewingAlanID = alanID
                model.viewingAlanDetail = false
                model.activeChatID = threadID
                model.markChatRead(threadID)
                if draftBridge.text.isEmpty, let saved = model.chatDrafts[threadID] {
                    draftBridge.replace(saved)
                    composerEmpty = saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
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
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                }
            }
            .onDisappear {
                if !embedded { model.leaveConversationChrome("alan:\(threadID)") }
                if model.activeChatID == threadID { model.activeChatID = nil }
                model.saveDraft(draftBridge.text, threadID: threadID, immediate: true)
                model.markChatRead(threadID)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                if scroll.follow { alanKeyboardTick += 1 }
            }
            .onChange(of: model.showsMiniMasaBar) { _, _ in
                if scroll.follow { alanKeyboardTick += 1 }
            }
            .onChange(of: model.alanMasaPresentation) { _, _ in
                if scroll.follow { alanKeyboardTick += 1 }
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
            KODEEmptyState(icon: "door.left.hand.open", title: "Oda bulunamadı", detail: "Bu oda artık bu cihazda yok.")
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
                HStack(spacing: 6) {
                    KozRoomGlyph(size: 15, active: true)
                    Text(alanRoomDisplayName(room.name))
                        .font(.headline)
                        .foregroundStyle(model.palette.text)
                }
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
        .kozChrome(.top)
        .contentShape(Rectangle())
        .zIndex(2)
    }

    private var pinnedStrip: some View {
        let pinned = model.pinnedMessage(for: threadID).map { [$0] } ?? []
        return Group {
            if let first = pinned.first {
                HStack(spacing: 8) {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(model.palette.accent)
                    KODEEmojiText(first.text, size: 12, relativeTo: .caption)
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
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Koz.fold(14, sharp: 5).fill(Koz.ember.opacity(0.10)))
                .overlay(Koz.fold(14, sharp: 5).stroke(Koz.ember.opacity(0.28), lineWidth: 1))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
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
                .scrollTargetLayout()
                .padding(.horizontal, 12)
                .padding(.top, 12)
                // Last lines must clear the jump button. The Masa dock sits below this list.
                .padding(.bottom, 72)
            }
            .background(Koz.ink)
            .overlay {
                if thread.isEmpty {
                    let duyuru = room?.name.localizedCaseInsensitiveContains("duyuru") == true
                    VStack(spacing: 8) {
                        Image(systemName: duyuru ? "megaphone" : "text.bubble")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(Koz.ember)
                            .frame(width: 56, height: 56)
                            .background(Koz.ember.opacity(0.12))
                            .clipShape(Circle())
                        Text(duyuru ? "Henüz duyuru yok" : "Bu odada henüz mesaj yok")
                            .font(KODEType.headline)
                            .foregroundStyle(Koz.paper)
                        Text(duyuru ? "Yöneticiler duyuruları bu odaya yazar." : "İlk mesajı yazarak sohbeti başlat.")
                            .font(KODEType.caption)
                            .foregroundStyle(Koz.muted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 24)
                    .allowsHitTesting(false)
                }
            }
            .clipped()
            .layoutPriority(0)
            .kozChatKeyboardDismiss()
            .chatBottomPin(
                lastID: thread.last?.id,
                lastCount: thread.count,
                lastOutgoing: thread.last?.outgoing == true,
                keyboardTick: alanKeyboardTick,
                proxy: proxy,
                follow: $scroll.follow,
                pendingNew: $scroll.pendingNew,
                positionID: $scrollPositionID
            )
            .kodeScrollChrome(unread: scroll.pendingNew, chat: true, awayFromLatest: !scroll.follow)
            .clipped()
        }
    }

    @ViewBuilder
    private func alanPlayBanners(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        let state = model.alanKodiPlay[alan.id]
        if state?.rulesOn == true, state?.rulesAccepted == false {
            VStack(alignment: .leading, spacing: 8) {
                Text("Alan kuralları")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Koz.paper)
                Text(state?.rulesText ?? "")
                    .font(.caption)
                    .foregroundStyle(Koz.muted)
                Button("Kuralları kabul ediyorum") { model.acceptAlanRules(alan) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Koz.ember)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Koz.surface)
        }
        if room.id == (alan.chatRooms.first ?? alan.rooms.first)?.id, state?.giveawayOpen == true {
            HStack {
                Text(state?.giveawayPrize.isEmpty == false ? "Çekiliş: \(state?.giveawayPrize ?? "")" : "Çekiliş açık")
                    .font(.caption)
                    .foregroundStyle(Koz.paper)
                Spacer()
                Button("Katıl") { model.joinAlanGiveaway(alan) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Koz.ember)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Koz.surface)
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

    @ViewBuilder
    private func roomBubble(_ message: ChatMessage, alan: KodeAlan, collapsed: Bool) -> some View {
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        let kodi = model.showsAlanKodiCard(message, alan: alan)
        if let pollState = model.pollState(for: message.id) {
            VStack(alignment: .leading, spacing: 6) {
                PollBubbleCard(state: pollState)
            }
            .padding(.vertical, 4)
        } else if kodi {
            AlanKodiRoomCardHost(message: message, time: Self.time(message.createdAt))
        } else if meta?.alanLightning == true {
            Text(message.text)
                .font(KozFont.body(12.5, relativeTo: .caption))
                .foregroundStyle(Koz.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        } else {
        let sender = message.outgoing ? (model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName) : (meta?.senderName ?? "Üye")
        let member = alan.members.first(where: { $0.id == (meta?.senderID ?? (message.outgoing ? model.kodeID : "")) })
        let admin = member?.role == .admin
        HStack(alignment: .top, spacing: 10) {
            if collapsed {
                Color.clear.frame(width: 36, height: 1)
            } else {
                KozAvatarLink(personID: message.outgoing ? model.kodeID : senderID(message), name: sender) {
                    KAvatar(name: sender, personID: message.outgoing ? model.kodeID : senderID(message), size: 36)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                if !collapsed {
                    HStack(spacing: 6) {
                        Text(sender)
                            .font(KozFont.body(12.5, weight: .bold, relativeTo: .caption))
                            .foregroundStyle(admin ? Koz.apricot : Koz.paper)
                            .lineLimit(1)
                        AlanRoleBadge(role: member?.role ?? .member)
                        Text(Self.time(message.createdAt))
                            .font(KozFont.mono(10))
                            .foregroundStyle(Koz.dim)
                        if message.outgoing, message.status != .failed {
                            KODEStatusGlyph(
                                kind: (message.status == .read && !model.settings.readReceipts) ? .delivered : message.status.kodeGlyph,
                                size: 11,
                                lit: message.status == .read && model.settings.readReceipts
                            )
                        }
                    }
                }
                roomBody(message)
                if collapsed, message.outgoing, message.status != .failed {
                    HStack(spacing: 5) {
                        Text(Self.time(message.createdAt))
                            .font(KozFont.mono(10))
                            .foregroundStyle(Koz.dim)
                        KODEStatusGlyph(
                            kind: (message.status == .read && !model.settings.readReceipts) ? .delivered : message.status.kodeGlyph,
                            size: 11,
                            lit: message.status == .read && model.settings.readReceipts
                        )
                    }
                }
                if message.outgoing && message.status == .failed {
                    KozRetryButton { model.retryFailed(message) }
                }
                if model.messageShowsEdited(message) {
                    Text("düzenlendi").font(.caption2).foregroundStyle(model.palette.secondary)
                }
                if let reaction = message.reaction, !ChatTimeline.isLightning(message) {
                    KODEEmojiReaction(reaction: reaction, id: message.id)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Koz.raised)
                        .clipShape(Capsule())
                }
            }
            Spacer(minLength: 12)
        }
        .padding(.vertical, collapsed ? 2 : 8)
        .onTapGesture(count: 2) {
            model.reactThread(message, emoji: "❤️")
            KODEHaptics.soft()
        }
        .contextMenu {
            Button("Yanıtla") { replyTo = message }
            if message.outgoing {
                Button("Düzenle") {
                    alanEditingMessage = message
                    draftBridge.replace(message.text)
                    alanComposerDraft = message.text
                    composerEmpty = message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
            }
            if model.canPinThread(threadID) {
                Button(model.isMessagePinned(message) ? "Sabitlemeyi Kaldır" : "Sabitle") { model.togglePin(message: message) }
            }
            Button("Kopyala") { UIPasteboard.general.string = message.text }
            if !message.outgoing, model.canModerateThread(threadID) {
                Button("Herkesten sil", role: .destructive) { model.deleteMessageForEveryone(message) }
            }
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
                .fixedSize()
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
                    KODEEmojiText(extra, size: CGFloat(model.settings.fontSize), relativeTo: nil)
                        .font(.system(size: model.settings.fontSize))
                        .foregroundStyle(model.palette.text)
                }
                AlanLinkInviteCard(message: message, code: code, persistStatus: false)
            }
        } else if JumboEmoji.isJumbo(message.text) {
            KODEJumboEmoji(text: message.text, size: ChatPickerMetrics.jumbo, id: message.id)
                .fixedSize()
        } else if ChatRenderRules.showsAsPlainText(kind: message.kind.rawValue, text: message.text) {
            KODEEmojiText(message.text, size: CGFloat(model.settings.fontSize))
                .font(KozFont.body(CGFloat(model.settings.fontSize)))
                .foregroundStyle(message.outgoing ? Koz.bubbleMineText : Koz.paper)
                .modifier(KozBubble(outgoing: message.outgoing, compact: true))
        } else {
            Text("Medya")
                .font(.caption)
                .foregroundStyle(model.palette.secondary)
        }
    }

    private func alanRoomStrip(alan: KodeAlan, room: KodeAlanRoom) -> some View {
        HStack(spacing: 6) {
            ForEach(alan.chatRooms) { item in
                Button {
                    selectedRoomID?.wrappedValue = item.id
                } label: {
                    Text(alanRoomDisplayName(item.name))
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .foregroundStyle(item.id == room.id ? model.palette.text : model.palette.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(item.id == room.id ? model.palette.elevated : model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(item.id == room.id ? Koz.ember.opacity(0.7) : Koz.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func composer(room: KodeAlanRoom, alan: KodeAlan) -> some View {
        VStack(spacing: 8) {
            if let replyTo {
                KozReplyPreview(
                    message: replyTo,
                    sender: replyTo.outgoing ? "Sen" : "Yanıt",
                    onJump: {},
                    onClose: { self.replyTo = nil }
                )
            }
            HStack(spacing: 8) {
                Button { showAttach = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Ekle")
                Button { showDrawer.toggle(); showStickerDrawer = false; showGIF = false } label: {
                    Image(systemName: "face.smiling")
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
                IsolatedChatTextField(
                    placeholder: "\(alanRoomDisplayName(room.name)) odasına yaz…",
                    seed: model.chatDrafts[threadID] ?? "",
                    bridge: draftBridge,
                    focused: $composerFocused,
                    onChange: { value in
                        let empty = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        if empty != composerEmpty { composerEmpty = empty }
                        if alanComposerDraft != value { alanComposerDraft = value }
                        if model.alanKodiComposerHint != nil { model.alanKodiComposerHint = nil }
                        draftSaveTask?.cancel()
                        draftSaveTask = ChatDraftIO.scheduleSave {
                            model.saveDraft(value, threadID: threadID)
                        }
                    }
                )
                .font(KozFont.body(14.5))
                Button { showGIF.toggle(); showDrawer = false; showStickerDrawer = false } label: {
                    Text("GIF")
                        .font(KODEType.micro.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Capsule().stroke(model.palette.hairline))
                }
                AlanLightningComposerButton(alan: alan, room: room)
                if telsizSession.phase == .idle {
                    TelsizInlineButton(session: telsizSession)
                }
                Button {
                    let draft = draftBridge.text
                    let reply = replyTo?.id
                    Task { @MainActor in
                        if let alanEditingMessage {
                            model.editMessage(alanEditingMessage, text: draft)
                            self.alanEditingMessage = nil
                        } else {
                            let consumed = await model.submitAlanRoomComposer(draft, alan: alan, room: room, replyTo: reply)
                            guard consumed else { return }
                        }
                        draftBridge.replace("")
                        alanComposerDraft = ""
                        composerEmpty = true
                        model.saveDraft("", threadID: threadID)
                        replyTo = nil
                        scroll.follow = true
                        scroll.pendingNew = 0
                    }
                } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(model.palette.accent)
                }
                .disabled(composerEmpty)
            }
            .foregroundStyle(model.palette.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .kozCard(radius: 20, folded: true, stroke: Koz.lineStrong)
            .contentShape(Rectangle())
            .onTapGesture { composerFocused = true }
            .padding(.horizontal, 12)
            if telsizSession.phase != .idle {
                TelsizComposerPanel(threadID: threadID, replyTo: replyTo?.id, onSent: {
                    replyTo = nil
                }, session: telsizSession, liveOnly: true)
            }
        }
        .padding(.vertical, 10)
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

private struct AlanLightningComposerButton: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let room: KodeAlanRoom

    var body: some View {
        let seated = model.isSeatedAtMasa(alanID: alan.id)
        let targets = model.alanLightningTargets(alan)
        let empty = targets.isEmpty
        if seated {
            Button {
                model.sendAlanTableLightning(alan: alan, room: room)
            } label: {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(empty ? Koz.dim : Koz.spark)
                    .frame(width: 32, height: 32)
            }
            .disabled(empty)
            .accessibilityLabel(empty ? "Masada kimse yok" : "Lightning")
        }
    }
}

private struct AlanChatColumnHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct AlanChatTableHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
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
        .background(KozBackdrop())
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

/// Alan avatar stays a plain photo or initial. Spark packs no longer frame it.
struct AlanFramedAvatar: View {
    let alan: KodeAlan
    var size: CGFloat = 72

    var body: some View {
        AlanIconView(alan: alan, size: size)
    }
}

struct AlanIconView: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    var size: CGFloat = 52

    var body: some View {
        Group {
            if let data = alan.iconJPEG, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(String(alan.name.prefix(1)).uppercased())
                    .font(KozFont.display(max(12, size * 0.42)))
                    .foregroundStyle(Koz.onEmber)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Koz.emberGradient)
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
    @State private var coverJPEG: Data?
    @State private var coverSourceJPEG: Data?
    @State private var coverEdit: AlanCoverEdit = .unchanged
    @State private var coverCropItem: AlanCoverCropItem?
    @State private var iconStyle: String?
    @State private var frameStyleRaw: String?
    @State private var inviteCardStyleRaw: String?
    @State private var pickerItem: PhotosPickerItem?
    @State private var coverPickerItem: PhotosPickerItem?
    @State private var showIconPicker = false
    @State private var showCoverPicker = false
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
    @State private var showAlanKodi = false
    @State private var showCoverEditor = false
    @State private var localPhotoEditorOpen = false
    @State private var membersExpanded = false
    var embedded = false
    var onClose: (() -> Void)? = nil
    @Binding var photoEditorOpen: Bool
    private let usesExternalPhotoEditor: Bool

    init(alanID: String, embedded: Bool = false, photoEditorOpen: Binding<Bool>? = nil, onClose: (() -> Void)? = nil) {
        self.alanID = alanID
        self.embedded = embedded
        self.onClose = onClose
        self.usesExternalPhotoEditor = photoEditorOpen != nil
        _photoEditorOpen = photoEditorOpen ?? .constant(false)
    }

    private func closeSettings() {
        if isAdmin, !profileSaved { saveProfile() }
        if let onClose { onClose() } else { dismiss() }
    }

    private var photoEditorPresented: Binding<Bool> {
        usesExternalPhotoEditor ? $photoEditorOpen : $localPhotoEditorOpen
    }

    private var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }
    private var isAdmin: Bool { alan?.canAdminister(model.kodeID) == true }
    private var canModerate: Bool { alan?.canModerate(model.kodeID) == true }

    var body: some View {
        if embedded {
            settingsBody
        } else {
            NavigationStack { settingsBody }
        }
    }

    private var alanPhotoEditor: some View {
        NavigationStack {
            ScrollView {
                if let alan { alanPhotoCard(alan) }
            }
            .background(KozBackdrop())
            .navigationTitle("Avatar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    KODESaveButton(saved: profileSaved) { saveProfile() }
                }
                ToolbarItem(placement: .cancellationAction) {
                    KCloseButton { photoEditorPresented.wrappedValue = false }
                }
            }
        }
    }

    private var settingsScroll: some View {
        ScrollView {
            if let alan {
                VStack(alignment: .leading, spacing: 0) {
                    if !embedded {
                        identityPreview(alan)
                        genelCard(alan)
                    }
                    identityEditor(alan)
                    if !embedded { roomsCard(alan) }
                    if !embedded { membersCard(alan) }
                    DisclosureGroup("Bildirimler") { notifyCard(alan) }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Kagit.ink)
                        .padding(.horizontal, KagitSpace.gutter)
                        .padding(.top, 8)
                    DisclosureGroup("Alan Kodi") { alanKodiCard(alan) }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Kagit.ink)
                        .padding(.horizontal, KagitSpace.gutter)
                    DisclosureGroup("Alan işlemleri") { dangerCard(alan) }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Kagit.ink)
                        .padding(.horizontal, KagitSpace.gutter)
                        .padding(.bottom, 12)
                }
                .padding(.vertical, embedded ? 0 : 8)
                .padding(.bottom, embedded ? 0 : KODEChromeMetrics.tabBarClearance)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                KODEEmptyState(icon: "square.grid.2x2", title: "Alan bulunamadı", detail: "Bu alan artık bu cihazda yok.")
            }
        }
    }

    private var settingsBody: some View {
        settingsAlerts(settingsBase)
    }

    private var settingsBase: some View {
        settingsDraftWatch(settingsChrome)
    }

    private var settingsHeader: some View {
        HStack(spacing: 10) {
            Button(action: closeSettings) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Kagit.ink)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Kagit.sheet))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Geri")
            Text("Alan ayarları")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(Kagit.ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var settingsChrome: some View {
        VStack(spacing: 0) {
            if !embedded { settingsHeader }
            settingsScroll
        }
            .background {
                if embedded { Color.clear } else { Kagit.paper.ignoresSafeArea() }
            }
            .toolbar(embedded ? .automatic : .hidden, for: .navigationBar)
            .onAppear {
                load()
                model.syncAlanKodi()
            }
            .onDisappear { if embedded, isAdmin, !profileSaved { saveProfile() } }
            .photosPicker(isPresented: $showIconPicker, selection: $pickerItem, matching: .images)
            .photosPicker(isPresented: $showCoverPicker, selection: $coverPickerItem, matching: .images)
            .sheet(isPresented: photoEditorPresented) {
                alanPhotoEditor
            }
            .sheet(isPresented: $showCoverEditor) {
                NavigationStack {
                    ScrollView {
                        if let alan { alanCoverCard(alan) }
                    }
                    .background(KozBackdrop())
                    .navigationTitle("Kapak")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { KCloseButton { showCoverEditor = false } } }
                }
                // Crop must present from the cover sheet. A fullScreenCover on the
                // settings sheet underneath never appears while this sheet is up.
                .fullScreenCover(item: $coverCropItem) { item in
                    AlanCoverCropSheet(source: item.data) { cropped in
                        coverSourceJPEG = cropped
                        coverJPEG = MediaSanitizer.alanCoverPreviewJPEG(from: cropped) ?? cropped
                        coverEdit = .replace(cropped)
                        coverCropItem = nil
                        persistCoverChange()
                    } onCancel: {
                        coverCropItem = nil
                    }
                }
            }
    }

    private func settingsDraftWatch<V: View>(_ content: V) -> some View {
        content
            .onChange(of: nameDraft) { _, _ in profileSaved = false }
            .onChange(of: detailDraft) { _, _ in profileSaved = false }
            .onChange(of: iconJPEG) { _, _ in profileSaved = false }
            .onChange(of: iconStyle) { _, _ in
                profileSaved = false
            }
            .onChange(of: coverJPEG) { _, _ in profileSaved = false }
            .onChange(of: frameStyleRaw) { _, _ in profileSaved = false }
            .onChange(of: inviteCardStyleRaw) { _, _ in profileSaved = false }
            .onChange(of: pickerItem) { _, item in
                Task { await loadIcon(item) }
            }
            .onChange(of: coverPickerItem) { _, item in
                Task { await loadCover(item) }
            }
    }

    private func settingsAlerts<V: View>(_ content: V) -> some View {
        content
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
            .sheet(isPresented: $showAlanKodi) {
                AlanKodiChatView(alanID: alanID)
            }
            .modifier(AlanSettingsDialogs(
                pendingKick: $pendingKick,
                confirmLeave: $confirmLeave,
                confirmDelete: $confirmDelete,
                selectedMember: $selectedMember,
                alan: alan,
                onKick: { member in model.kickAlanMember(member.id, alan: memberAlan(member)) },
                onLeave: { if let alan { model.leaveAlan(alan) }; closeSettings() },
                onDelete: { if let alan { model.destroyAlan(alan) }; closeSettings() }
            ))
    }

    private func memberAlan(_ member: GroupMember) -> KodeAlan {
        alan ?? KodeAlan(id: alanID, name: "", key: Data(), inviteCode: "", members: [member], rooms: [], createdAt: Date())
    }
}

private struct AlanSettingsDialogs: ViewModifier {
    @Binding var pendingKick: GroupMember?
    @Binding var confirmLeave: Bool
    @Binding var confirmDelete: Bool
    @Binding var selectedMember: GroupMember?
    var alan: KodeAlan?
    var onKick: (GroupMember) -> Void
    var onLeave: () -> Void
    var onDelete: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Üyeyi çıkar", isPresented: Binding(get: { pendingKick != nil }, set: { if !$0 { pendingKick = nil } }), titleVisibility: .visible) {
                Button("Çıkar", role: .destructive) {
                    if let member = pendingKick { onKick(member) }
                    pendingKick = nil
                    selectedMember = nil
                }
                Button("Vazgeç", role: .cancel) { pendingKick = nil }
            }
            .confirmationDialog("Alan'dan ayrıl", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Ayrıl", role: .destructive) { onLeave() }
                Button("Vazgeç", role: .cancel) {}
            }
            .confirmationDialog("Alan'ı sil", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) { onDelete() }
                Button("Vazgeç", role: .cancel) {}
            }
    }
}

extension AlanSettingsView {
    @ViewBuilder
    func alanKodiCard(_ alan: KodeAlan) -> some View {
        if isAdmin || (canModerate && model.alanKodiEnabled(alan.id)) {
            KODEGroupedCard(title: "Alan Kodi") {
                VStack(alignment: .leading, spacing: 10) {
                    if isAdmin, !model.alanKodiEnabled(alan.id) {
                        Text("Alan Kodi, Davet et listesinden eklenir. Eklenince üye listesinde BOT olarak görünür.")
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                    } else if model.alanKodiEnabled(alan.id) {
                        Text("Alan Kodi bu Alan'da ekli.")
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                    }
                    if isAdmin, AlanKodi.removalEnabled, model.alanKodiEnabled(alan.id) {
                        Button("Alan Kodi'yi kaldır") { model.setAlanKodiEnabled(alan, on: false) }
                            .font(.subheadline.weight(.semibold))
                    }
                    if model.canUseAlanKodi(alan) {
                        Button("Alan Kodi panelini aç") { showAlanKodi = true }
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(14)
                .foregroundStyle(model.palette.text)
            }
        }
    }

    private func pendingCoverPreview(_ alan: KodeAlan) -> Data? {
        coverEdit.previewData(
            pending: coverJPEG,
            storedHQ: alan.coverObjectID.flatMap { model.alanCoverHQ[$0] },
            storedPreview: model.displayedAlanCover(alan) ?? alan.coverJPEG
        )
    }

    /// ui-23: kapak ve Alan fotoğrafı üstte büyük durur. Dokununca değişir.
    private func identityPreview(_ alan: KodeAlan) -> some View {
        let preview = previewAlan(alan)
        let coverImage = pendingCoverPreview(alan).flatMap { UIImage(data: $0) }
        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                Button {
                    if isAdmin { showCoverPicker = true }
                } label: {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 196)
                        .overlay {
                            if let coverImage {
                                Image(uiImage: coverImage)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                LinearGradient(colors: [Kagit.pine, Kagit.alanDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
                            }
                        }
                        .overlay {
                            LinearGradient(
                                colors: [.clear, Kagit.ink.opacity(0.62)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                        }
                        .clipped()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("alan.settings.cover")
                .accessibilityLabel(isAdmin ? "Alan kapağı, değiştirmek için dokun" : "Alan kapağı")
                HStack(alignment: .bottom, spacing: 12) {
                    Button {
                        if isAdmin { showIconPicker = true }
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Kagit.sheet)
                            if let data = preview.iconJPEG, let image = UIImage(data: data) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Text(String(preview.name.prefix(1)).uppercased())
                                    .font(.system(size: 32, weight: .heavy))
                                    .foregroundStyle(Kagit.pine)
                            }
                        }
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Kagit.paper, lineWidth: 3))
                    }
                    .buttonStyle(.plain)
                    .disabled(!isAdmin)
                    .accessibilityIdentifier("alan.settings.photo")
                    .accessibilityLabel(isAdmin ? "Alan fotoğrafı, değiştirmek için dokun" : "Alan fotoğrafı")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nameDraft.isEmpty ? alan.name : nameDraft)
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundStyle(Kagit.sheet)
                        Text("\(alan.members.count) üye · davet açık")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(hex: "F0E2D4"))
                    }
                    .padding(.bottom, 8)
                    Spacer()
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 196)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            if isAdmin {
                Text("Kapağa veya fotoğrafa dokun, değişir.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Kagit.muted)
                    .padding(.horizontal, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func genelCard(_ alan: KodeAlan) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text("Ad")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Spacer()
                TextField("Ad", text: $nameDraft)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Kagit.muted)
                    .disabled(!isAdmin)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Kagit.sheet)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            HStack {
                Text("Davet kodu")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                Spacer()
                Text("açık")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Kagit.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Kagit.sheet)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture {
                UIPasteboard.general.string = alan.inviteCode
                model.toast = "Kopyalandı"
            }

            if isAdmin || !detailDraft.isEmpty {
                TextField("Açıklama", text: $detailDraft, axis: .vertical)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Kagit.ink)
                    .disabled(!isAdmin)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .background(Kagit.sheet)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(.horizontal, KagitSpace.gutter)
        .padding(.bottom, 8)
    }

    private var ownsMistik: Bool {
        model.ownedSparkItems.contains(SparkStoreCatalog.mistikAvatarItemID)
    }

    private func identityEditor(_ alan: KodeAlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if embedded {
                identityPreview(alan)
            }
        }
    }

    private func saveProfile() {
        guard let alan else { return }
        let name = embedded ? alan.name : nameDraft
        let detail = embedded ? alan.detail : detailDraft
        model.updateAlanProfile(alanID: alanID, name: name, detail: detail, iconJPEG: iconJPEG, iconStyle: iconStyle, coverJPEG: coverJPEG, iconFrameStyle: frameStyleRaw, inviteCardStyle: inviteCardStyleRaw, coverEdit: coverEdit)
        coverEdit = .unchanged
        profileSaved = true
    }

    /// Full settings save the cover immediately without publishing other drafts.
    /// Embedded mode keeps the previous saveProfile() path.
    private func persistCoverChange() {
        if embedded {
            saveProfile()
            return
        }
        guard let alan else { return }
        let othersDirty = nameDraft != alan.name
            || detailDraft != alan.detail
            || iconJPEG != alan.iconJPEG
            || iconStyle != alan.iconStyle
            || frameStyleRaw != alan.iconFrameStyle
            || inviteCardStyleRaw != alan.inviteCardStyle
        model.updateAlanProfile(
            alanID: alanID,
            name: alan.name,
            detail: alan.detail,
            iconJPEG: alan.iconJPEG,
            iconStyle: alan.iconStyle,
            coverJPEG: coverJPEG,
            iconFrameStyle: alan.iconFrameStyle,
            inviteCardStyle: alan.inviteCardStyle,
            coverEdit: coverEdit
        )
        coverEdit = .unchanged
        profileSaved = !othersDirty
    }

    private func persistIconChange() {
        guard let alan else { return }
        if embedded {
            saveProfile()
            return
        }
        let othersDirty = nameDraft != alan.name
            || detailDraft != alan.detail
            || coverJPEG != alan.coverJPEG
            || coverEdit != .unchanged
        model.updateAlanProfile(
            alanID: alanID,
            name: alan.name,
            detail: alan.detail,
            iconJPEG: iconJPEG,
            coverEdit: .unchanged
        )
        profileSaved = !othersDirty
    }

    /// Alan photo + animated Alan avatar. Visible to every member; only admins can change it.
    private func alanPhotoCard(_ alan: KodeAlan) -> some View {
        let preview = previewAlan(alan)
        return KODEGroupedCard(title: "Alan fotoğrafı") {
            VStack(spacing: 14) {
                AlanIconView(alan: preview, size: 96)
                Text(iconJPEG != nil ? "Alan fotoğrafı kullanılıyor" : "Alan fotoğrafı yok")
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
                            .foregroundStyle(Koz.onEmber)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .padding(.horizontal, 14)
                            .background(
                                LinearGradient(
                                    colors: [Koz.apricot, model.palette.accent],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Koz.apricot.opacity(0.45), lineWidth: 1))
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
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
        }
    }

    private func alanCoverCard(_ alan: KodeAlan) -> some View {
        KODEGroupedCard(title: "Kapak fotoğrafı") {
            VStack(spacing: 12) {
                AlanCoverFill(image: (pendingCoverPreview(alan) ?? model.displayedAlanCover(alan)).flatMap { UIImage(data: $0) }) {
                    ZStack {
                        Koz.raised
                        Text("Kapak yok")
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                if isAdmin {
                    PhotosPicker(selection: $coverPickerItem, matching: .images) {
                        Label((pendingCoverPreview(alan) ?? model.displayedAlanCover(alan)) == nil ? "Kapak fotoğrafı ekle" : "Kapağı değiştir", systemImage: "photo.on.rectangle")
                            .font(KODEType.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 38)
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .primary))
                    if coverJPEG != nil {
                        Button(role: .destructive) {
                            coverJPEG = nil
                            coverSourceJPEG = nil
                            coverEdit = .remove
                            persistCoverChange()
                        } label: {
                            Label("Kapağı sil", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .destructive))
                    }
                }
            }
            .padding(14)
        }
    }

    private func roomsCard(_ alan: KodeAlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ODALAR")
                .font(.system(size: 12, weight: .bold))
                .tracking(0.96)
                .foregroundStyle(Kagit.muted)
                .padding(.horizontal, 2)
                .padding(.top, 8)
            ForEach(Array(alan.rooms.enumerated()), id: \.element.id) { index, room in
                HStack(spacing: 10) {
                    Text(room.isVoice ? room.name : "# \(room.name)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Kagit.ink)
                    Spacer()
                    Text(room.isVoice ? "ses" : "metin")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Kagit.muted)
                    if canModerate {
                        Button {
                            model.shiftAlanRoom(alanID: alanID, roomID: room.id, delta: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Kagit.muted)
                                .frame(width: 28, height: 28)
                        }
                        .disabled(index == 0)
                        .opacity(index == 0 ? 0.35 : 1)
                        .accessibilityLabel("Yukarı taşı")
                        Button {
                            model.shiftAlanRoom(alanID: alanID, roomID: room.id, delta: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Kagit.muted)
                                .frame(width: 28, height: 28)
                        }
                        .disabled(index == alan.rooms.count - 1)
                        .opacity(index == alan.rooms.count - 1 ? 0.35 : 1)
                        .accessibilityLabel("Aşağı taşı")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(Kagit.sheet)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
            if canModerate, alan.rooms.count < KodeLimits.roomsPerAlanMax {
                HStack {
                    Button("Metin odası ekle") { roomKind = "text"; showAddRoom = true }
                    Spacer()
                    Button("Ses odası ekle") { roomKind = "voice"; showAddRoom = true }
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Kagit.pine)
                .padding(.horizontal, 4)
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, KagitSpace.gutter)
    }

    private func membersCard(_ alan: KodeAlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ÜYELER")
                .font(.system(size: 12, weight: .bold))
                .tracking(0.96)
                .foregroundStyle(Kagit.muted)
                .padding(.horizontal, 2)
                .padding(.top, 8)
            Button { membersExpanded.toggle() } label: {
                HStack {
                    Text("\(alan.members.count) üye")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Kagit.ink)
                    Spacer()
                    Text("yönet")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Kagit.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(Kagit.sheet)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("alan.settings.members")
            .accessibilityLabel("\(alan.members.count) üye, yönet")
            if membersExpanded {
                ForEach(alan.members) { member in
                    Button { selectedMember = member } label: {
                        HStack {
                            Text(member.displayName)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Kagit.ink)
                            Spacer()
                            Text(member.role.turkishLabel)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Kagit.muted)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .background(Kagit.sheet)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, KagitSpace.gutter)
        .padding(.bottom, 8)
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
                KozProfileHero(personID: member.id, name: member.displayName)
                    .padding(.horizontal, -24)
                    .padding(.top, -24)
                Text(member.displayName).font(.title3.weight(.semibold))
                Text(member.role.turkishLabel)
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
                    if member.role != .moderator {
                        Button("Moderatör yap") {
                            model.setAlanMemberRole(member.id, alanID: alanID, role: .moderator)
                            selectedMember = nil
                        }
                    }
                    if member.role == .moderator {
                        Button("Moderatörlüğü kaldır") {
                            model.setAlanMemberRole(member.id, alanID: alanID, role: .member)
                            selectedMember = nil
                        }
                    }
                    Button(member.role == .admin ? "Üye yap" : "Yönetici yap") {
                        model.setAlanMemberRole(member.id, alanID: alanID, role: member.role == .admin ? .member : .admin)
                        selectedMember = nil
                    }
                }
                if canModerate, member.id != model.kodeID, member.role == .member || (isAdmin && member.role != .admin) {
                    Button("Üyeyi çıkar", role: .destructive) { pendingKick = member }
                }
                Spacer()
            }
            .padding(24)
            .navigationTitle("Üye")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { selectedMember = nil } } }
            .background(KozBackdrop())
        }
        .presentationDetents([.large])
    }

    private func previewAlan(_ alan: KodeAlan) -> KodeAlan {
        var copy = alan
        copy.name = nameDraft.isEmpty ? alan.name : nameDraft
        copy.detail = detailDraft
        copy.iconJPEG = iconJPEG
        copy.coverJPEG = coverJPEG
        copy.iconStyle = iconStyle
        copy.iconFrameStyle = frameStyleRaw
        copy.inviteCardStyle = inviteCardStyleRaw
        return copy
    }

    private func load() {
        guard let alan else { return }
        nameDraft = alan.name
        detailDraft = alan.detail
        iconJPEG = alan.iconJPEG
        coverJPEG = alan.coverJPEG
        coverSourceJPEG = alan.coverObjectID.flatMap { model.alanCoverHQ[$0] } ?? alan.coverJPEG
        coverEdit = .unchanged
        Task { await model.refreshAlanCover(alan) }
        iconStyle = alan.iconStyle
        frameStyleRaw = alan.iconFrameStyle
        inviteCardStyleRaw = alan.inviteCardStyle
        profileSaved = true
    }

    private func loadIcon(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let jpeg = MediaSanitizer.alanIconJPEG(from: data) else { return }
        await MainActor.run {
            iconJPEG = jpeg
            // Choosing a photo switches the Alan back from the animated avatar.
            iconStyle = nil
            persistIconChange()
        }
    }

    private func loadCover(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
        await MainActor.run { coverCropItem = AlanCoverCropItem(data: data) }
    }
}

struct AlanCoverCropItem: Identifiable {
    let id = UUID()
    let data: Data
}

struct AlanCoverCropSheet: View {
    let source: Data
    var onCrop: (Data) -> Void
    var onCancel: () -> Void
    @State private var offset: CGSize = .zero
    @State private var dragStart: CGSize = .zero

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Kapağı 2:1 oranında kırp")
                    .font(.headline)
                GeometryReader { geo in
                    let width = geo.size.width
                    let height = width / 2
                    ZStack {
                        if let image = UIImage(data: source) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: width, height: height)
                                .offset(offset)
                                .gesture(
                                    DragGesture()
                                        .onChanged { value in
                                            offset = CGSize(
                                                width: dragStart.width + value.translation.width,
                                                height: dragStart.height + value.translation.height
                                            )
                                        }
                                        .onEnded { _ in dragStart = offset }
                                )
                        }
                    }
                    .frame(width: width, height: height)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .frame(height: 180)
                Text("Fotoğrafı sürükleyerek kadrajı seç. Kayıtta kapak yaklaşık 1600×800 olarak sıkıştırılır.")
                    .font(.caption)
                    .foregroundStyle(Koz.muted)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(KozBackdrop())
            .navigationTitle("Kapak kırp")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Koz.surface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kullan") {
                        if let cropped = croppedJPEG() { onCrop(cropped) }
                    }
                }
            }
        }
    }

    private func croppedJPEG() -> Data? {
        guard let image = UIImage(data: source) else { return nil }
        let target = CGSize(width: 1600, height: 800)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            let scale = max(target.width / max(image.size.width, 1), target.height / max(image.size.height, 1))
            let draw = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let origin = CGPoint(
                x: (target.width - draw.width) / 2 + offset.width * (target.width / 320),
                y: (target.height - draw.height) / 2 + offset.height * (target.height / 160)
            )
            image.draw(in: CGRect(origin: origin, size: draw))
        }
        return rendered.jpegData(compressionQuality: 0.9)
    }
}

struct AlanRoleBadge: View {
    let role: GroupRole
    var compact: Bool = false

    var body: some View {
        if role == .admin {
            Image(systemName: "crown.fill")
                .font(.system(size: compact ? 8 : 9, weight: .bold))
                .foregroundStyle(compact ? Koz.onEmber : Koz.spark)
                .frame(width: compact ? 16 : nil, height: compact ? 16 : nil)
                .background {
                    if compact { Circle().fill(Koz.spark) }
                }
                .offset(x: compact ? 3 : 0, y: compact ? -3 : 0)
                .accessibilityLabel("Yönetici")
        } else if role == .moderator {
            Image(systemName: "shield.fill")
                .font(.system(size: compact ? 8 : 9, weight: .bold))
                .foregroundStyle(compact ? Koz.onEmber : Koz.water)
                .frame(width: compact ? 16 : nil, height: compact ? 16 : nil)
                .background {
                    if compact { Circle().fill(Koz.water) }
                }
                .offset(x: compact ? 3 : 0, y: compact ? -3 : 0)
                .accessibilityLabel("Moderatör")
        }
    }
}
