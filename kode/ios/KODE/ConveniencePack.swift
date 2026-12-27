import SwiftUI
import PhotosUI
import LinkPresentation
import UIKit
import KODECore

enum LinkPreviewFetcher {
    static func fetch(urlString: String) async -> LinkPreviewWire.Card? {
        guard let url = URL(string: urlString) else { return nil }
        let provider = LPMetadataProvider()
        provider.timeout = 8
        guard let metadata = try? await provider.startFetchingMetadata(for: url) else {
            return LinkPreviewWire.Card(url: urlString, title: url.host ?? urlString)
        }
        var image: Data?
        if let item = metadata.imageProvider {
            image = await jpeg(from: item)
        }
        let title = metadata.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        return LinkPreviewWire.Card(
            url: urlString,
            title: (title?.isEmpty == false ? title! : (url.host ?? urlString)),
            imageJPEG: image
        )
    }

    private static func jpeg(from provider: NSItemProvider) async -> Data? {
        await withCheckedContinuation { continuation in
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                let image = object as? UIImage
                let data = image.flatMap { MediaSanitizer.feedJPEG(from: $0.jpegData(compressionQuality: 0.7) ?? Data(), maxSide: 480, maxBytes: 80_000) }
                continuation.resume(returning: data)
            }
        }
    }
}

struct LinkPreviewCard: View {
    @EnvironmentObject var model: AppModel
    let card: LinkPreviewWire.Card

    var body: some View {
        Button {
            if let url = URL(string: card.url) { UIApplication.shared.open(url) }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let data = card.imageJPEG, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 120)
                        .clipped()
                }
                Text(card.title)
                    .font(KODEType.headline)
                    .foregroundStyle(model.palette.text)
                    .lineLimit(2)
                Text(card.url)
                    .font(KODEType.micro)
                    .foregroundStyle(model.palette.secondary)
                    .lineLimit(1)
            }
            .padding(10)
            .background(model.palette.elevated)
            .clipShape(RoundedRectangle(cornerRadius: KODERadius.sm, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct ForwardPicker: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let message: ChatMessage

    var body: some View {
        NavigationStack {
            List(model.contacts.filter { !$0.blocked }) { contact in
                Button {
                    model.forward(message, to: contact)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        ContactAvatarView(contact: contact, size: 36, isAnimated: false, showsOnlineDot: true)
                        Text(contact.shownName).foregroundStyle(model.palette.text)
                    }
                }
                .listRowBackground(model.palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle("İlet")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
        }
    }
}

struct PendingMedia: Identifiable {
    let id = UUID()
    var data: Data
    var name: String
    var video: Bool
}

struct MediaSendPreview: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Binding var items: [PendingMedia]
    @State private var caption = ""
    var onSend: (String) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: KODESpace.md) {
                TextField("Açıklama", text: $caption)
                    .padding(12)
                    .background(model.palette.elevated)
                    .clipShape(RoundedRectangle(cornerRadius: KODERadius.sm, style: .continuous))
                    .padding(.horizontal, KODESpace.md)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(items) { item in
                            ZStack(alignment: .topTrailing) {
                                preview(item)
                                Button {
                                    items.removeAll { $0.id == item.id }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.white)
                                        .padding(6)
                                }
                                .accessibilityLabel("Kaldır")
                            }
                        }
                    }
                    .padding(.horizontal, KODESpace.md)
                }
                Spacer()
                Button("Gönder") {
                    onSend(caption)
                    dismiss()
                }
                .buttonStyle(KODEPrimaryButtonStyle())
                .padding(KODESpace.md)
                .disabled(items.isEmpty)
            }
            .background(model.palette.background)
            .navigationTitle("Önizleme")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
        }
    }

    @ViewBuilder
    private func preview(_ item: PendingMedia) -> some View {
        if !item.video, let image = UIImage(data: item.data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 120, height: 120)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(model.palette.elevated)
                .frame(width: 120, height: 120)
                .overlay(Image(systemName: "video.fill").foregroundStyle(model.palette.accent))
        }
    }
}

struct ChatMediaGallery: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let threadID: String
    @State private var tab = 0
    @State private var photo: UIImage?

    var messages: [ChatMessage] { model.messages(for: threadID) }

    var body: some View {
        NavigationStack {
            VStack {
                Picker("Galeri", selection: $tab) {
                    Text("Medya").tag(0)
                    Text("Linkler").tag(1)
                    Text("Dosyalar").tag(2)
                }
                .pickerStyle(.segmented)
                .padding()
                List {
                    ForEach(rows) { message in
                        Button {
                            Task { await open(message) }
                        } label: {
                            Text(label(message))
                                .foregroundStyle(model.palette.text)
                                .lineLimit(2)
                        }
                        .listRowBackground(model.palette.surface)
                    }
                }
                .scrollContentBackground(.hidden)
                .kodeScrollChrome()
            }
            .background(model.palette.background)
            .navigationTitle("Sohbet medyası")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
            .fullScreenCover(isPresented: Binding(get: { photo != nil }, set: { if !$0 { photo = nil } })) {
                if let photo { PhotoViewer(image: photo) }
            }
        }
    }

    private var rows: [ChatMessage] {
        messages.filter { message in
            switch tab {
            case 1:
                return LinkPreviewDraft.firstURL(in: message.text) != nil || message.payloadJSON?.contains("\"preview\"") == true
            case 2:
                return MediaCard.parse(message.text) != nil && !(MediaCard.parse(message.text)?.name.hasSuffix(".jpg") ?? false)
            default:
                if let card = MediaCard.parse(message.text) {
                    return card.name.hasSuffix(".jpg") || card.name.hasSuffix(".mp4") || card.name.hasSuffix(".mov")
                }
                return message.kind == .viewOncePhoto || message.kind == .videoNote
            }
        }
    }

    private func label(_ message: ChatMessage) -> String {
        if let card = MediaCard.parse(message.text) { return card.name }
        return message.text
    }

    private func open(_ message: ChatMessage) async {
        guard let card = MediaCard.parse(message.text),
              let data = await model.loadMedia(card) else { return }
        if let image = UIImage(data: data) { photo = image }
    }
}

struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    @State private var scale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .gesture(MagnificationGesture().onChanged { scale = max(1, $0) }.onEnded { _ in
                    if scale < 1.05 { scale = 1 }
                })
            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.5))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Kapat")
                    Spacer()
                    Button("Kaydet") {
                        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                    }
                    .foregroundStyle(.white)
                }
                .padding()
                Spacer()
            }
        }
        .gesture(
            DragGesture().onEnded { value in
                if value.translation.height > 80 { dismiss() }
            }
        )
    }
}

struct MediaBubble: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    @State private var image: UIImage?
    @State private var showViewer = false

    var body: some View {
        Button {
            if image != nil {
                showViewer = true
            } else {
                Task { await load() }
            }
        } label: {
            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 220, height: 220)
                        .clipped()
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(model.palette.elevated)
                        .frame(width: 220, height: 140)
                        .overlay(ProgressView())
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
        .contextMenu {
            Button("Paylaş") {
                if let image { UIPasteboard.general.image = image; model.toast = "Kopyalandı" }
            }
            Button("Kopyala") {
                if let image { UIPasteboard.general.image = image; model.toast = "Kopyalandı" }
            }
        }
        .task {
            if model.settings.mediaAutoDownload { await load() }
        }
        .fullScreenCover(isPresented: $showViewer) {
            if let image { PhotoViewer(image: image) }
        }
    }

    private func load() async {
        guard let card = MediaCard.parse(message.text), let data = await model.loadMedia(card) else { return }
        image = UIImage(data: data)
    }
}

struct KODESkeletonRows: View {
    @EnvironmentObject var model: AppModel
    var count = 4

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(model.palette.elevated).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 4).fill(model.palette.elevated).frame(height: 12)
                        RoundedRectangle(cornerRadius: 4).fill(model.palette.surface).frame(width: 140, height: 10)
                    }
                }
            }
        }
        .padding(KODESpace.md)
        .redacted(reason: .placeholder)
    }
}

struct MentionText: View {
    let text: String
    let color: Color
    let accent: Color

    var body: some View {
        Text(attributed)
    }

    private var attributed: AttributedString {
        var result = AttributedString(text)
        result.foregroundColor = color
        let pattern = #"@[^\s]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return result }
        let ns = text as NSString
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let range = Range(match.range, in: text),
                  let attributedRange = Range(range, in: result) else { continue }
            result[attributedRange].foregroundColor = accent
            result[attributedRange].font = .body.weight(.semibold)
        }
        return result
    }
}

struct RadioComposer: View {
    @EnvironmentObject var model: AppModel
    @Binding var holding: Bool
    @Binding var cancelArmed: Bool
    @Binding var locked: Bool
    @Binding var startedAt: Date?
    var peerName: String
    var onStart: () -> Void
    var onFinish: (Bool) -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text(status)
                .font(KODEType.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
            if holding || locked {
                meter
            }
            HStack(spacing: 16) {
                if locked {
                    Button("İptal") { onFinish(false) }
                        .foregroundStyle(model.palette.danger)
                    Spacer()
                    Button("Gönder") { onFinish(true) }
                        .font(.headline)
                        .foregroundStyle(model.palette.onAccent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(model.palette.accent)
                        .clipShape(Capsule())
                } else {
                    talkButton
                }
            }
            .padding(.horizontal, 16)
            if !locked {
                Text(cancelArmed ? "Bırakınca iptal" : "Sola kaydır: iptal · yukarı kaydır: kilitle")
                    .font(KODEType.micro)
                    .foregroundStyle(model.palette.secondary)
            }
        }
        .padding(.vertical, 8)
    }

    private var status: String {
        let connecting = model.messages.contains { $0.outgoing && $0.kind == .voice && $0.status == .sending }
        let base = RadioChrome.state(
            recording: holding || locked,
            listening: model.playingVoiceID != nil && model.voicePlaybackPlaying,
            connecting: connecting
        )
        if base == "Konuşuyor" { return "Konuşuyor · \(peerName)" }
        if base == "Dinliyor" { return "Dinliyor · \(peerName)" }
        return base
    }

    private var meter: some View {
        TimelineView(.periodic(from: .now, by: 0.08)) { _ in
            let snap = model.haptics.recordingSnapshot()
            let bars = snap.samples.suffix(28)
            VStack(spacing: 6) {
                HStack(alignment: .center, spacing: 2) {
                    ForEach(Array(bars.enumerated()), id: \.offset) { _, value in
                        Capsule()
                            .fill(cancelArmed ? model.palette.danger : model.palette.accent)
                            .frame(width: 3, height: 8 + CGFloat(value) * 22)
                    }
                }
                .frame(height: 32)
                Text(VoiceNoteFormat.durationLabel(snap.duration))
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundStyle(model.palette.text)
            }
        }
    }

    private var talkButton: some View {
        Text(holding ? (cancelArmed ? "İptal" : "Konuş") : "Basılı tut ve konuş")
            .font(.headline)
            .foregroundStyle(holding ? model.palette.onAccent : model.palette.text)
            .frame(maxWidth: .infinity)
            .frame(height: 72)
            .background(holding ? model.palette.accent : model.palette.elevated)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !holding {
                            holding = true
                            cancelArmed = false
                            startedAt = Date()
                            onStart()
                        }
                        let nextCancel = value.translation.width < -70
                        if nextCancel != cancelArmed { cancelArmed = nextCancel }
                        if value.translation.height < -70 {
                            locked = true
                            holding = false
                        }
                    }
                    .onEnded { _ in
                        guard !locked else { return }
                        let cancelled = cancelArmed
                        holding = false
                        cancelArmed = false
                        onFinish(!cancelled)
                    }
            )
            .accessibilityLabel("Basılı tut ve konuş")
    }
}
