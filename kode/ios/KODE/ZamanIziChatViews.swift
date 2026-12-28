import SwiftUI
import PhotosUI
import KODECore

struct ZamanIziDirectChatView: View {
    @EnvironmentObject var model: AppModel
    let contact: Contact
    var onLeave: (() -> Void)? = nil

    var body: some View {
        ZamanIziChatScaffold(
            threadID: contact.id,
            title: contact.shownName,
            subtitle: "Zaman İzi",
            personID: contact.id,
            contact: contact,
            onLeave: onLeave,
            onSend: { text, reply in
                model.sendText(text, to: contact, replyTo: reply)
            }
        )
    }
}

struct ZamanIziGroupChatView: View {
    @EnvironmentObject var model: AppModel
    let groupID: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let group = model.groups.first(where: { $0.id == groupID }) {
            ZamanIziChatScaffold(
                threadID: "g:\(group.id)",
                title: group.name,
                subtitle: "\(group.members.count) üye",
                personID: nil,
                contact: nil,
                onLeave: {
                    if model.pendingOpenGroupID == group.id { model.pendingOpenGroupID = nil }
                    dismiss()
                },
                onSend: { text, reply in
                    model.sendGroupText(text, group: group, replyTo: reply)
                }
            )
        }
    }
}

struct ZamanIziAlanChatView: View {
    @EnvironmentObject var model: AppModel
    let alanID: String
    let roomID: String
    var embedded = false

    var body: some View {
        if let alan = model.alanlar.first(where: { $0.id == alanID }),
           let room = alan.rooms.first(where: { $0.id == roomID }) {
            ZamanIziChatScaffold(
                threadID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id),
                title: embedded ? room.name : "\(alan.name) · \(room.name)",
                subtitle: "Masa İçi Sohbet",
                personID: nil,
                contact: nil,
                hidesChrome: embedded,
                onLeave: nil,
                onSend: { text, reply in
                    model.sendAlanRoomText(text, alan: alan, room: room, replyTo: reply)
                }
            )
            .onAppear {
                model.requestHistoryIfNeeded(
                    threadID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id),
                    mailbox: model.alanRoomMailbox(alan: alan, roomID: room.id),
                    key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                )
            }
        }
    }
}

private struct ZamanIziChatScaffold: View {
    @EnvironmentObject var model: AppModel
    let threadID: String
    let title: String
    let subtitle: String
    var personID: String?
    var contact: Contact?
    var hidesChrome = false
    var onLeave: (() -> Void)?
    var onSend: (String, String?) -> Void

    @State private var draft = ""
    @State private var replyTo: ChatMessage?
    @State private var actionMessage: ChatMessage?
    @State private var pickerItems: [PhotosPickerItem] = []
    @FocusState private var composerFocused: Bool
    @State private var keyboardTick = 0

    var body: some View {
        VStack(spacing: 0) {
            if !hidesChrome { header }
            messageList
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "07080C"))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            composer
                .gesture(
                    DragGesture(minimumDistance: 24).onEnded { value in
                        if value.translation.height > 36 {
                            composerFocused = false
                            KODEKeyboard.dismiss()
                        }
                    }
                )
        }
        .overlay {
            if let actionMessage {
                MessageActionBar(
                    message: actionMessage,
                    onReact: { emoji in
                        if contact != nil {
                            model.react(actionMessage, emoji: emoji)
                        } else {
                            model.reactOrEditThread(actionMessage, text: emoji, kind: "reaction")
                        }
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
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .background(KODESwipeBack())
        .onAppear {
            // Embedded Alan chat stays mounted on every tab. Hiding chrome here
            // removed the shell top bar and tab bar from the Kişiler launch screen.
            if !hidesChrome {
                model.enterConversationChrome("chat:\(threadID)")
            }
            if let contact {
                model.unhideChat(for: contact.id)
                model.activeChatID = contact.id
            }
            if !hidesChrome || model.selectedTab == 2 {
                model.markChatRead(threadID)
            }
        }
        .onDisappear {
            if !hidesChrome {
                model.leaveConversationChrome("chat:\(threadID)")
            }
            if model.activeChatID == threadID { model.activeChatID = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardTick += 1
        }
        .onChange(of: pickerItems) { _, items in
            Task { await sendPicked(items) }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                onLeave?()
            } label: {
                Text("Geri")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
            }
            .buttonStyle(.plain)
            if let contact {
                Button { model.personCardContact = contact } label: {
                    ContactAvatarView(contact: contact, size: 34, isAnimated: false, showsOnlineDot: true)
                }
                .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                    .lineLimit(1)
                Text(model.typingPreview(for: threadID) ?? subtitle)
                    .font(.caption2)
                    .foregroundStyle(Color(hex: "A1A7B5"))
                    .lineLimit(1)
            }
            Spacer()
            if let contact {
                Button("Ara") { model.startCall(with: contact) }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(contact.displayedPresence == .offline ? Color(hex: "6E7585") : Color(hex: "2DD4BF"))
                    .disabled(contact.displayedPresence == .offline || contact.blocked)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(hex: "101218"))
    }

    private var messageList: some View {
        let thread = model.messages(for: threadID)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(thread) { message in
                        ChatZamanIziRow(
                            message: message,
                            senderName: senderName(message),
                            senderPersonID: message.outgoing ? nil : (personID ?? senderID(message)),
                            onLongPress: { actionMessage = message }
                        ) {
                            ZamanIziMessageBody(message: message, personID: personID)
                        }
                        .id(message.id)
                        if let reaction = message.reaction, !reaction.isEmpty {
                            Text(reaction)
                                .font(.caption)
                                .padding(.leading, 28)
                        }
                    }
                    Color.clear.frame(height: 1).id("zaman-bottom")
                }
                .padding(12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear { proxy.scrollTo("zaman-bottom", anchor: .bottom) }
            .onChange(of: thread.count) { _, _ in
                proxy.scrollTo("zaman-bottom", anchor: .bottom)
            }
            .onChange(of: keyboardTick) { _, _ in
                proxy.scrollTo("zaman-bottom", anchor: .bottom)
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let replyTo {
                HStack {
                    Text(ChatPreview.label(for: replyTo))
                        .font(.caption)
                        .foregroundStyle(Color(hex: "A1A7B5"))
                        .lineLimit(1)
                    Spacer()
                    Button("Vazgeç") { self.replyTo = nil }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                }
                .padding(.horizontal, 14)
            }
            HStack(spacing: 8) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 4, matching: .any(of: [.images, .videos])) {
                    KODEIcon(kind: .plus, size: 16, stroke: 1.8, style: .chrome)
                        .frame(width: 34, height: 34)
                }
                TextField("Zaman İzi yaz...", text: $draft, axis: .vertical)
                    .focused($composerFocused)
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Button("Gönder") { send() }
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(hex: "101218"))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(hex: "242938"), lineWidth: 1)
            )
            .padding(.horizontal, 12)
            HStack(spacing: 10) {
                if let contact, model.usesSparkAvatar() {
                    Button {
                        model.sendNudge(to: contact)
                    } label: {
                        HStack(spacing: 6) {
                            KODEIcon(kind: .lightning, size: 16, stroke: 1.8, style: .chrome)
                            Text("Lightning")
                                .font(.caption.weight(.bold))
                                .kodeFitLabel()
                        }
                        .foregroundStyle(Color(hex: "F3F4F6"))
                    }
                    .buttonStyle(KODEPressButtonStyle())
                }
                if let contact {
                    TelsizComposerBar(contact: contact, replyTo: replyTo?.id) {
                        replyTo = nil
                    }
                } else {
                    TelsizComposerBar(threadID: threadID, replyTo: replyTo?.id) {
                        replyTo = nil
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
        .background(Color(hex: "07080C"))
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        onSend(text, replyTo?.id)
        draft = ""
        replyTo = nil
    }

    private func senderName(_ message: ChatMessage) -> String {
        if message.outgoing { return model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName }
        if let contact { return contact.shownName }
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        return meta?.senderName.isEmpty == false ? meta!.senderName : "Üye"
    }

    private func senderID(_ message: ChatMessage) -> String? {
        message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }?.senderID
    }

    private func sendPicked(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            await model.sendEncryptedMedia(data: data, name: "photo.jpg", video: false, contact: contact, threadID: contact == nil ? threadID : nil)
        }
        pickerItems = []
    }
}

private struct ZamanIziMessageBody: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    var personID: String?

    var body: some View {
        Group {
            if message.kind == .voice || ChatRenderRules.isVoiceMedia(message.text) {
                VoiceNoteBubble(message: message)
            } else if message.kind == .videoNote {
                VideoNoteBubble(message: message)
            } else if message.kind == .text, let sticker = KODEStickerWire.parseAny(message.text) {
                SparkStickerBubble(sticker: sticker, outgoing: message.outgoing)
            } else if ChatRenderRules.isLegacyNudge(kind: message.kind.rawValue, text: message.text) || message.kind == .nudge {
                NudgeSystemLine(
                    message: message,
                    personID: message.outgoing ? model.kodeID : (personID ?? model.kodeID),
                    name: message.outgoing ? "Sen" : "Lightning"
                )
            } else if message.kind == .system || message.kind == .notice {
                Text(message.text)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: "A1A7B5"))
            } else if MediaCard.parse(message.text) != nil {
                MediaBubble(message: message)
            } else {
                Text(CommunityCardWire.visibleCaption(message.text))
                    .font(.system(size: model.settings.fontSize))
                    .foregroundStyle(Color(hex: "F3F4F6"))
            }
        }
    }
}
