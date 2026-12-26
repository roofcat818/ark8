import SwiftUI
import PhotosUI
import UIKit
import KODECore

struct ChatScreen: View {
    @EnvironmentObject var model: AppModel
    let contact: Contact
    @State private var draft = ""
    @State private var replyTo: ChatMessage?
    @State private var showDrawer = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var holding = false
    @State private var cancelArmed = false
    @State private var lockedRecord = false
    @State private var wave: CGFloat = 0.2
    @State private var revealID: String?
    @State private var confirmClear = false
    @State private var confirmDelete = false
    @State private var editingNickname = false
    @State private var nicknameDraft = ""
    @State private var showContactDetail = false
    @State private var showSafety = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(model.messages(for: contact.id)) { message in
                            bubble(message)
                                .id(message.id)
                                .snappyAppear()
                        }
                    }
                    .padding(12)
                }
                .onChange(of: model.messages.count) { _, _ in
                    if let last = model.messages(for: contact.id).last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            if model.typingContactID == contact.id, model.settings.typingIndicator {
                Text(model.t("chat.typing"))
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            }
            if showDrawer { EmojiStickerDrawer { emoji in
                draft += emoji
                showDrawer = false
            } sticker: { sticker in
                model.sendText(sticker, to: contact, replyTo: replyTo?.id)
                showDrawer = false
            } }
            composer
        }
        .background(model.palette.background)
        .navigationBarTitleDisplayMode(.inline)
        .animation(KODEMotion.snap, value: model.composerMode)
        .animation(KODEMotion.fade, value: model.typingContactID)
        .animation(KODEMotion.snap, value: showDrawer)
        .onAppear {
            model.activeChatID = contact.id
            model.composerMode = model.settings.defaultComposer
        }
        .onDisappear { model.activeChatID = nil }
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
            ContactDetailSheet(contact: liveContact, showSafety: $showSafety) {
                nicknameDraft = liveContact.localNickname
                editingNickname = true
            }
        }
        .sheet(isPresented: $showSafety) {
            SafetyView(contact: liveContact)
        }
        .onChange(of: pickerItem) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self) {
                    model.sendViewOnce(imageData: data, to: contact)
                }
            }
        }
        .overlay {
            if holding { waveformOverlay }
        }
    }

    private var liveContact: Contact {
        model.contacts.first(where: { $0.id == contact.id }) ?? contact
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                showContactDetail = true
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(model.palette.elevated)
                        .frame(width: 36, height: 36)
                        .overlay(
                            Text(String(model.displayName(for: contact).prefix(1)))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(model.palette.accent)
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.displayName(for: contact)).font(.headline).foregroundStyle(model.palette.text)
                        Text(liveContact.statusText.isEmpty ? (liveContact.verified ? "Parmak izi doğrulandı" : "Doğrulanmadı") : liveContact.statusText)
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                model.sendNudge(to: contact)
            } label: {
                Label(model.t("chat.nudge"), systemImage: "bell.and.waves.left.and.right.fill")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(model.palette.accent.opacity(0.22))
                    .clipShape(Capsule())
            }
            .accessibilityLabel(model.t("chat.nudge"))
            Button {
                model.startCall(with: contact)
            } label: {
                Image(systemName: "phone.fill")
                    .padding(8)
                    .background(model.palette.elevated)
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(model.palette.surface)
    }

    @ViewBuilder
    private func bubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.outgoing { Spacer(minLength: 48) }
            VStack(alignment: message.outgoing ? .trailing : .leading, spacing: 4) {
                if message.kind == .destructedVoice {
                    Text(model.t("chat.listened"))
                        .italic()
                        .foregroundStyle(model.palette.secondary)
                        .padding(10)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                } else if message.kind == .voice {
                    Button {
                        model.playVoice(message)
                    } label: {
                        Label(model.t("chat.voice"), systemImage: "play.fill")
                            .padding(12)
                            .foregroundStyle(message.outgoing ? model.palette.onAccent : model.palette.text)
                            .background(message.outgoing ? model.palette.bubbleMine : model.palette.bubbleTheirs)
                            .clipShape(RoundedRectangle(cornerRadius: model.settings.bubbleStyle == .rounded ? 18 : 8))
                    }
                } else if message.kind == .viewOncePhoto {
                    viewOnceTile(message)
                } else if message.kind == .nudge {
                    Text(model.t("chat.nudge"))
                        .padding(10)
                        .background(model.palette.accent.opacity(0.2))
                        .clipShape(Capsule())
                } else {
                    Text(message.text)
                        .font(.system(size: model.settings.fontSize))
                        .foregroundStyle(message.outgoing ? model.palette.onAccent : model.palette.text)
                        .padding(12)
                        .background(message.outgoing ? model.palette.bubbleMine : model.palette.bubbleTheirs)
                        .clipShape(RoundedRectangle(cornerRadius: model.settings.bubbleStyle == .rounded ? 18 : 8))
                }
                HStack(spacing: 6) {
                    Text(AutoDestructEngineLabel.short(message.expiresAt))
                    if message.outgoing {
                        Text(statusTicks(message.status))
                    }
                    if let reaction = message.reaction { Text(reaction) }
                }
                .font(.caption2)
                .foregroundStyle(model.palette.secondary)
            }
            .contextMenu {
                Button(model.t("chat.reply")) { replyTo = message }
                Button(model.t("chat.react")) { model.react(message, emoji: "✦") }
                Button(model.t("chat.delete"), role: .destructive) { model.deleteMessage(message) }
            }
            .animation(KODEMotion.fade, value: message.collapsed)
            if !message.outgoing { Spacer(minLength: 48) }
        }
    }

    private func viewOnceTile(_ message: ChatMessage) -> some View {
        let revealed = revealID == message.id
        return ZStack {
            if revealed, let file = message.mediaFile, let data = model.vault.readBlob(file), let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                model.palette.elevated
                VStack(spacing: 8) {
                    Image(systemName: "lock.circle")
                        .font(.title2)
                        .foregroundStyle(model.palette.accent)
                    Text(message.kind == .viewOnceVideo ? "Tek kullanımlık video · Açmak için dokun" : "Tek kullanımlık fotoğraf · Açmak için dokun")
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(model.palette.text)
                        .padding(.horizontal, 8)
                }
            }
        }
        .frame(width: 180, height: 180)
        .clipped()
        .blur(radius: revealed ? 0 : 16)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture {
            revealID = message.id
        }
        .onLongPressGesture(minimumDuration: 0.15, pressing: { pressing in
            revealID = pressing ? message.id : revealID
        }, perform: {})
        .onChange(of: revealID) { _, value in
            if value != message.id, revealID == nil, let file = message.mediaFile {
                model.vault.deleteBlob(file)
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let replyTo {
                HStack {
                    Text("Yanıt: \(replyTo.text)").font(.caption).foregroundStyle(model.palette.secondary)
                    Spacer()
                    Button("Kapat") { self.replyTo = nil }
                }
                .padding(.horizontal)
            }
            HStack(spacing: 8) {
                Button(model.composerMode == .keyboard ? model.t("chat.radio") : model.t("chat.keyboard")) {
                    withAnimation(KODEMotion.snap) {
                        model.composerMode = model.composerMode == .keyboard ? .radio : .keyboard
                    }
                    if model.composerMode == .radio {
                        model.destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
                    }
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(model.palette.elevated)
                .clipShape(Capsule())

                if model.composerMode == .keyboard {
                    TextField(model.t("chat.placeholder"), text: $draft, axis: .vertical)
                        .textInputAutocapitalization(model.settings.disablePredictiveKeyboard ? .never : .sentences)
                        .autocorrectionDisabled(model.settings.disablePredictiveKeyboard)
                        .padding(10)
                        .background(model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .onChange(of: draft) { _, value in
                            if !value.isEmpty {
                                model.destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
                            }
                            if model.settings.enterToSend, value.contains("\n") {
                                sendDraft()
                            }
                        }
                    Button { showDrawer.toggle() } label: { Image(systemName: "face.smiling") }
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Image(systemName: "camera.viewfinder")
                    }
                    Button(model.t("chat.send")) { sendDraft() }
                        .font(.subheadline.weight(.semibold))
                } else {
                    Text(lockedRecord ? model.t("chat.hold") : model.t("chat.hold"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(holding ? model.palette.accent.opacity(0.35) : model.palette.elevated)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .gesture(radioGesture)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .background(model.palette.surface)
        .foregroundStyle(model.palette.text)
    }

    private var radioGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !holding {
                    holding = true
                    cancelArmed = false
                    model.destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
                    if model.settings.radioClickHaptic { model.haptics.radioClick() }
                    if model.settings.radioChirp { model.haptics.chirp() }
                    try? model.haptics.startRecording()
                }
                cancelArmed = value.translation.height < -70
                if value.translation.width > 80 { lockedRecord = true }
                wave = CGFloat(min(1, max(0.15, (model.haptics.currentPower() + 60) / 60)))
            }
            .onEnded { _ in
                holding = false
                if cancelArmed && !lockedRecord {
                    model.haptics.cancelRecording()
                } else if let data = model.haptics.stopRecording() {
                    model.sendVoice(data, to: contact)
                    if model.settings.radioClickHaptic { model.haptics.radioClick() }
                }
                lockedRecord = false
                cancelArmed = false
            }
    }

    private var waveformOverlay: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(model.palette.accent.opacity(0.25), lineWidth: 10)
                        .frame(width: 160, height: 160)
                    Circle()
                        .trim(from: 0, to: wave)
                        .stroke(cancelArmed ? model.palette.danger : model.palette.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 160, height: 160)
                    Text(cancelArmed ? "İptal" : "Konuş")
                        .foregroundStyle(.white)
                }
                Text("Yukarı kaydır: iptal · sağa kaydır: kilitle")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
    }

    private func sendDraft() {
        model.sendText(draft, to: contact, replyTo: replyTo?.id)
        draft = ""
        replyTo = nil
    }

    private func statusTicks(_ status: DeliveryStatus) -> String {
        switch status {
        case .sending: return "◷"
        case .sent: return "✓"
        case .delivered: return "✓✓"
        case .read: return "✓✓"
        case .failed: return "!"
        }
    }
}

struct EmojiStickerDrawer: View {
    var onEmoji: (String) -> Void
    var sticker: (String) -> Void
    @State private var query = ""
    @State private var category = "Yüzler"
    @State private var recents: [String] = UserDefaults.standard.stringArray(forKey: "kode.emoji.recents") ?? []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Emoji ara", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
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
                        Button(item) {
                            remember(item)
                            onEmoji(item)
                        }
                        .font(.title3)
                    }
                }
            }
            .frame(maxHeight: 180)
            Text("KODE sticker").font(.caption)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(KODEStickers.all, id: \.0) { item in
                        Button {
                            sticker("[\(item.0)]")
                        } label: {
                            VStack {
                                Image(systemName: item.1)
                                Text(item.0).font(.caption2)
                            }
                            .padding(8)
                            .background(.thinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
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
            .background(category == title ? Color.accentColor.opacity(0.25) : Color.clear)
            .clipShape(Capsule())
    }

    private func remember(_ emoji: String) {
        recents.removeAll { $0 == emoji }
        recents.insert(emoji, at: 0)
        recents = Array(recents.prefix(24))
        UserDefaults.standard.set(recents, forKey: "kode.emoji.recents")
    }
}

struct ContactDetailSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let contact: Contact
    @Binding var showSafety: Bool
    var editNickname: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(model.palette.elevated)
                            .frame(width: 52, height: 52)
                            .overlay(Text(String(contact.shownName.prefix(1))).foregroundStyle(model.palette.accent))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(contact.shownName).font(.headline)
                            Text(contact.statusText.isEmpty ? contact.id : contact.statusText)
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                }
                Section {
                    Button(contact.localNickname.isEmpty ? "Kişilere ekle / Takma ad düzenle" : "Takma ad düzenle") {
                        dismiss()
                        editNickname()
                    }
                    Button("Sohbeti temizle") {
                        model.clearChat(contact)
                        dismiss()
                    }
                    Button("Sohbeti sil", role: .destructive) {
                        model.deleteChat(contact)
                        dismiss()
                    }
                    Button(contact.archived ? "Arşivden çıkar" : "Arşivle") {
                        model.setArchived(contact, !contact.archived)
                        dismiss()
                    }
                    Button(contact.blocked ? "Engeli kaldır" : "Engelle", role: contact.blocked ? nil : .destructive) {
                        model.setBlocked(contact, !contact.blocked)
                        dismiss()
                    }
                    Button("Güvenlik numarası doğrulama") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            showSafety = true
                        }
                    }
                }
            }
            .navigationTitle("Kişi Detayı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct SafetyView: View {
    @EnvironmentObject var model: AppModel
    let contact: Contact

    var body: some View {
        let hex = model.safetyNumber(for: contact)
        VStack(spacing: 16) {
            Text("Güvenlik parmak izi")
                .font(.headline)
            if let image = QRRenderer.image(from: hex) {
                Image(uiImage: image).interpolation(.none).resizable().scaledToFit().frame(width: 180, height: 180)
            }
            Text(hex)
                .font(.system(.footnote, design: .monospaced))
                .multilineTextAlignment(.center)
            Text("Karşı taraftaki kodla karşılaştırın.")
                .font(.footnote)
                .foregroundStyle(model.palette.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(model.palette.background)
        .foregroundStyle(model.palette.text)
    }
}
