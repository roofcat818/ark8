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
            if let url = URL(string: card.url) { model.openChatLink(url) }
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
                HStack(spacing: 12) {
                    KozAvatarLink(personID: contact.id, name: contact.shownName) {
                        ContactAvatarView(contact: contact, size: 36, isAnimated: false, showsOnlineDot: true)
                    }
                    Button {
                        model.forward(message, to: contact)
                        dismiss()
                    } label: {
                        Text(contact.shownName)
                            .foregroundStyle(model.palette.text)
                            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .listRowBackground(model.palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle("İlet")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
    }
}

struct PickedPhoto: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            PickedPhoto(data: data)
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
    var preparing: Bool
    var ghost: Bool = true
    var onSend: (Data?) -> Void

    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var dragStart: CGSize = .zero
    @State private var overlay = ""
    @State private var editingOverlay = false
    @State private var textOffset: CGSize = .zero
    @State private var textDragStart: CGSize = .zero
    @State private var textScale: CGFloat = 1
    @State private var textRotation: Angle = .zero
    @State private var colorIndex = 0
    @State private var viewport: CGSize = CGSize(width: 320, height: 420)
    @State private var sending = false

    private let colors: [Color] = [.white, Color(hex: "6EE7A8"), .black, Color(hex: "F9A8D4"), Color(hex: "67E8F9")]

    var body: some View {
        NavigationStack {
            VStack(spacing: KODESpace.md) {
                if ghost { ghostBadge }
                if preparing || items.isEmpty {
                    processing
                } else if let item = items.first, item.video {
                    previewVideo
                    sendButton(data: item.data)
                } else if let item = items.first, let image = UIImage(data: item.data) {
                    editor(image)
                    colorRow
                    sendButton(data: burned(item.data))
                }
            }
            .padding(.bottom, KODESpace.md)
            .background(model.palette.background)
            .navigationTitle(ghost ? "Tek seferlik fotoğraf" : "Fotoğraf")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
        }
    }

    private var ghostBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.slash.fill")
            Text("Tek seferlik fotoğraf")
                .font(KODEType.caption.weight(.semibold))
        }
        .foregroundStyle(model.palette.accent)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(model.palette.accent.opacity(0.14))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(model.palette.accent.opacity(0.4), lineWidth: 1))
        .padding(.top, 8)
    }

    private var processing: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .progressViewStyle(.circular)
                .tint(model.palette.accent)
                .scaleEffect(1.4)
            Text("Fotoğraf hazırlanıyor")
                .font(KODEType.headline)
                .foregroundStyle(model.palette.text)
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(model.palette.elevated)
                .frame(height: 180)
                .overlay(
                    LinearGradient(
                        colors: [model.palette.elevated, model.palette.accent.opacity(0.18), model.palette.elevated],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                )
                .padding(.horizontal, 28)
            Spacer()
        }
    }

    private var previewVideo: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(model.palette.elevated)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(Image(systemName: "video.fill").font(.largeTitle).foregroundStyle(model.palette.accent))
            .padding(.horizontal, KODESpace.md)
    }

    private func editor(_ image: UIImage) -> some View {
        GeometryReader { geo in
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(scale)
                    .offset(offset)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .gesture(photoDrag.simultaneously(with: photoMagnify))
                if editingOverlay || !overlay.isEmpty {
                    Group {
                        if editingOverlay {
                            TextField("Yazı", text: $overlay, axis: .vertical)
                        } else {
                            Text(overlay)
                        }
                    }
                    .font(.system(size: 28 * textScale, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(colors[colorIndex])
                    .shadow(color: .black.opacity(0.55), radius: 4)
                    .padding(.horizontal, 20)
                    .rotationEffect(textRotation)
                    .offset(textOffset)
                    .highPriorityGesture(textDrag.simultaneously(with: textMagnify).simultaneously(with: textRotate))
                    .onTapGesture { editingOverlay = true }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .onAppear { viewport = geo.size }
            .onChange(of: geo.size) { _, size in viewport = size }
        }
        .padding(.horizontal, KODESpace.md)
        .overlay(alignment: .topTrailing) {
            Button(overlay.isEmpty ? "Yazı ekle" : "Yazıyı düzenle") { editingOverlay = true }
                .buttonStyle(KODEPillButtonStyle(role: .primary))
                .padding(22)
        }
    }

    private var colorRow: some View {
        HStack(spacing: 12) {
            ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                Button { colorIndex = index } label: {
                    Circle().fill(color).frame(width: 22, height: 22)
                        .overlay(Circle().stroke(model.palette.accent.opacity(colorIndex == index ? 1 : 0.2), lineWidth: 2))
                }
            }
        }
    }

    private func sendButton(data: Data?) -> some View {
        Button(sending ? "Gönderiliyor" : "Gönder") {
            sending = true
            onSend(data)
            dismiss()
        }
        .buttonStyle(KODEPrimaryButtonStyle())
        .padding(.horizontal, KODESpace.md)
        .disabled(data == nil || sending)
    }

    private func burned(_ data: Data) -> Data? {
        MediaSanitizer.ghostJPEG(
            from: data,
            viewport: viewport,
            scale: scale,
            offset: offset,
            overlay: overlay,
            overlayColor: UIColor(colors[colorIndex]),
            overlayOffset: textOffset,
            overlayScale: textScale,
            overlayRotation: CGFloat(textRotation.radians)
        ) ?? data
    }

    private var photoDrag: some Gesture {
        DragGesture()
            .onChanged { offset = CGSize(width: dragStart.width + $0.translation.width, height: dragStart.height + $0.translation.height) }
            .onEnded { _ in dragStart = offset }
    }

    private var photoMagnify: some Gesture {
        MagnificationGesture().onChanged { scale = min(4, max(1, $0)) }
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
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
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
                    KCloseButton { dismiss() }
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
        guard let card = MediaCard.parse(message.text), !ChatRenderRules.isVoiceMedia(message.text),
              let data = await model.loadMedia(card) else { return }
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

struct InviteCard: View {
    @EnvironmentObject var model: AppModel
    let title: String
    let detail: String
    let initial: String
    var iconJPEG: Data? = nil
    var mistikAvatar: Bool = false
    var mistikFrameStyle: MistikFrameStyle = .prismatic
    var cardStyle: MistikInviteCardStyle = .classic
    var sparkAvatarCharacter: SparkCharacterID? = nil
    var sparkFrameStyle: SparkFrameStyle? = nil
    var sparkCardStyle: SparkInviteCardStyle? = nil

    private var effectiveAvatarCharacter: SparkCharacterID? {
        sparkAvatarCharacter ?? (mistikAvatar ? .mistik : nil)
    }

    private var effectiveCardStyle: SparkInviteCardStyle {
        sparkCardStyle ?? SparkInviteCardStyle.resolved(cardStyle.rawValue)
    }
    var statusText: String? = nil
    var statusIsError: Bool = false
    var showsActions: Bool = false
    var joinTitle: String = "Katıl"
    var onJoin: () -> Void = {}
    var onDecline: () -> Void = {}

    private var accentColors: [Color] {
        switch effectiveCardStyle {
        case .classic:
            return [model.palette.accent, model.palette.accent]
        case .mistikPrism:
            return [MistikPalette.turquoise, MistikPalette.hotPink, MistikPalette.gold]
        case .mistikAurora:
            return [Color(hex: "2DD4BF"), Color(hex: "6EE7A8"), Color(hex: "38BDF8")]
        case .mistikStardust:
            return [Color(hex: "F5B544"), Color(hex: "FDE68A"), Color(hex: "FB923C")]
        case .dumanEmber:
            return [DumanPalette.amber, DumanPalette.flame, DumanPalette.violet]
        case .dumanCabaret:
            return [DumanPalette.burgundy, DumanPalette.amber, DumanPalette.lime]
        case .dumanVelvet:
            return [DumanPalette.violet, DumanPalette.teal, DumanPalette.amber]
        case .peraRibbon:
            return [PeraPalette.pink, PeraPalette.crimson, PeraPalette.pastelPink]
        case .peraMirror:
            return [PeraPalette.sky, PeraPalette.amber, PeraPalette.pink]
        case .peraPorcelain:
            return [PeraPalette.porcelain, PeraPalette.pink, PeraPalette.teal]
        case .kaptanOrigami:
            return [KaptanPalette.paperGold, KaptanPalette.turquoise, KaptanPalette.tealVest]
        case .kaptanPiano:
            return [KaptanPalette.sunYellow, KaptanPalette.paperGold, KaptanPalette.crimsonTie]
        case .kaptanTide:
            return [KaptanPalette.turquoise, KaptanPalette.emeraldBrow, KaptanPalette.paperGold]
        case .yankiMirror:
            return [YankiPalette.cobalt, YankiPalette.waterGlow, YankiPalette.roseHair]
        case .yankiCat:
            return [YankiPalette.catGold, YankiPalette.cobalt, YankiPalette.roseHair]
        case .yankiPetals:
            return [YankiPalette.crimsonPetal, YankiPalette.roseHair, YankiPalette.cobalt]
        case .lopLagoon, .lopTongue, .lopZigzag, .minderCushion, .minderLips, .minderDusk, .sakalGrove, .sakalCoffee, .sakalPurple:
            return OzelPalette.cardColors(effectiveCardStyle)
        }
    }

    private var cardBackground: some View {
        Group {
            switch effectiveCardStyle {
            case .classic:
                model.palette.surface
            case .mistikPrism:
                LinearGradient(colors: [Color(hex: "141D30"), Color(hex: "1E1733"), Color(hex: "151A2C")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .mistikAurora:
                LinearGradient(colors: [Color(hex: "0E1F21"), Color(hex: "151A2C"), Color(hex: "122536")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .mistikStardust:
                LinearGradient(colors: [Color(hex: "221B12"), Color(hex: "171D2B"), Color(hex: "151A2C")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .dumanEmber:
                LinearGradient(colors: [Color(hex: "241418"), Color(hex: "191124"), Color(hex: "120F1C")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .dumanCabaret:
                LinearGradient(colors: [Color(hex: "25111B"), Color(hex: "1A161F"), Color(hex: "11181F")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .dumanVelvet:
                LinearGradient(colors: [Color(hex: "1B122A"), Color(hex: "131E29"), Color(hex: "111320")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .peraRibbon:
                LinearGradient(colors: [Color(hex: "26111F"), Color(hex: "1A1324"), Color(hex: "131726")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .peraMirror:
                LinearGradient(colors: [Color(hex: "111E2D"), Color(hex: "1E1528"), Color(hex: "231A14")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .peraPorcelain:
                LinearGradient(colors: [Color(hex: "241922"), Color(hex: "171C28"), Color(hex: "122026")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .kaptanOrigami:
                LinearGradient(colors: [Color(hex: "221B10"), Color(hex: "10232C"), Color(hex: "0D1724")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .kaptanPiano:
                LinearGradient(colors: [Color(hex: "241911"), Color(hex: "1B1422"), Color(hex: "111827")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .kaptanTide:
                LinearGradient(colors: [Color(hex: "0D252C"), Color(hex: "122030"), Color(hex: "1A1C26")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .yankiMirror:
                LinearGradient(colors: [Color(hex: "0E1F32"), Color(hex: "17192C"), Color(hex: "221424")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .yankiCat:
                LinearGradient(colors: [Color(hex: "15131E"), Color(hex: "111F2D"), Color(hex: "1C1524")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .yankiPetals:
                LinearGradient(colors: [Color(hex: "26121C"), Color(hex: "151B2C"), Color(hex: "0F2030")], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .lopLagoon, .lopTongue, .lopZigzag, .minderCushion, .minderLips, .minderDusk, .sakalGrove, .sakalCoffee, .sakalPurple:
                OzelInviteCardBackground(style: effectiveCardStyle)
            }
        }
    }

    private var borderStroke: AnyShapeStyle {
        if statusIsError {
            return AnyShapeStyle(Color(hex: "F87171").opacity(0.65))
        }
        if effectiveCardStyle.isPremium {
            return AnyShapeStyle(
                LinearGradient(
                    colors: accentColors.map { $0.opacity(0.85) },
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
        return AnyShapeStyle(model.palette.hairline)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if effectiveCardStyle.isPremium {
                HStack(spacing: 4) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accentColors.first ?? MistikPalette.gold)
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accentColors.last ?? MistikPalette.turquoise)
                }
                .padding(.top, 12)
                .padding(.trailing, 14)
                .opacity(0.85)
                .allowsHitTesting(false)
            }

            VStack(alignment: .leading, spacing: 12) {
                if effectiveCardStyle.isPremium {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkle")
                            .font(.system(size: 9, weight: .bold))
                        Text("\(effectiveCardStyle.badgeLabel) · \(effectiveCardStyle.title)")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(accentColors.first ?? MistikPalette.gold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: "0C0F1B").opacity(0.55))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule().stroke((accentColors.first ?? MistikPalette.gold).opacity(0.45), lineWidth: 0.8)
                    )
                }

                HStack(spacing: 12) {
                    Group {
                        if let ch = effectiveAvatarCharacter {
                            SparkAlanEmblemBadge(character: ch, size: 52, animated: !model.settings.reduceMotion)
                        } else if let iconJPEG, let image = UIImage(data: iconJPEG) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 52, height: 52)
                                .clipShape(Circle())
                                .overlay(
                                    Circle().stroke(
                                        cardStyle.isPremium
                                            ? AnyShapeStyle(LinearGradient(colors: accentColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                            : AnyShapeStyle(model.palette.accent.opacity(0.7)),
                                        lineWidth: cardStyle.isPremium ? 1.8 : 1.1
                                    )
                                )
                        } else {
                            Text(initial)
                                .font(.system(size: 22, weight: .black, design: .rounded))
                                .foregroundStyle(cardStyle.isPremium ? (accentColors.first ?? model.palette.accent) : model.palette.accent)
                                .frame(width: 52, height: 52)
                                .background(model.palette.elevated)
                                .clipShape(Circle())
                                .overlay(
                                    Circle().stroke(
                                        cardStyle.isPremium
                                            ? AnyShapeStyle(LinearGradient(colors: accentColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                            : AnyShapeStyle(model.palette.accent.opacity(0.7)),
                                        lineWidth: cardStyle.isPremium ? 1.8 : 1.1
                                    )
                                )
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(KODEType.headline)
                            .foregroundStyle(model.palette.text)
                            .lineLimit(1)
                        Text(detail)
                            .font(KODEType.caption)
                            .foregroundStyle(model.palette.secondary)
                            .lineLimit(2)
                    }
                }
                Divider().overlay(cardStyle.isPremium ? (accentColors.first ?? model.palette.hairline).opacity(0.28) : model.palette.hairline)
                if showsActions {
                    HStack(spacing: 10) {
                        Button(joinTitle, action: onJoin)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color(hex: "0C0F1B"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                cardStyle.isPremium
                                    ? AnyShapeStyle(LinearGradient(colors: accentColors, startPoint: .leading, endPoint: .trailing))
                                    : AnyShapeStyle(model.palette.accent)
                            )
                            .clipShape(Capsule())
                        Button("Reddet", action: onDecline)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(model.palette.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .overlay(Capsule().stroke(model.palette.hairline))
                    }
                } else if let statusText {
                    Text(statusText)
                        .font(KODEType.caption)
                        .foregroundStyle(statusIsError ? Color(hex: "F87171") : model.palette.secondary)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: 276, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: KODERadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: KODERadius.lg, style: .continuous)
                .stroke(borderStroke, lineWidth: cardStyle.isPremium ? 1.3 : 0.7)
        )
        .shadow(
            color: cardStyle.isPremium ? (accentColors.first ?? .clear).opacity(0.18) : .clear,
            radius: 10,
            y: 3
        )
    }
}

struct AlanLinkInviteCard: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    let code: String
    var persistStatus = true
    @State private var title = "Alan daveti"
    @State private var detail = "Alan daveti"
    @State private var initial = "A"
    @State private var iconJPEG: Data?
    @State private var mistikAvatar = false
    @State private var mistikFrameStyle: MistikFrameStyle = .prismatic
    @State private var cardStyle: MistikInviteCardStyle = .classic
    @State private var sparkAvatarCharacter: SparkCharacterID? = nil
    @State private var sparkFrameStyle: SparkFrameStyle? = nil
    @State private var sparkCardStyle: SparkInviteCardStyle = .classic
    @State private var alanID: String?
    @State private var localStatus: String?

    private var alreadyMember: Bool {
        if let alanID, model.alanlar.contains(where: { $0.id == alanID && $0.members.contains(where: { $0.id == model.kodeID }) }) {
            return true
        }
        return model.alanlar.contains(where: { AlanInvite.normalize($0.inviteCode) == AlanInvite.normalize(code) })
    }

    var body: some View {
        InviteCard(
            title: title,
            detail: detail,
            initial: initial,
            iconJPEG: iconJPEG,
            mistikAvatar: mistikAvatar,
            mistikFrameStyle: mistikFrameStyle,
            cardStyle: cardStyle,
            sparkAvatarCharacter: sparkAvatarCharacter,
            sparkFrameStyle: sparkFrameStyle,
            sparkCardStyle: sparkCardStyle,
            statusText: statusText,
            statusIsError: message.outgoing && message.status == .failed,
            showsActions: showsActions,
            onJoin: {
                model.joinAlan(code: code)
                if persistStatus { model.markLinkCard(message.id, status: "accepted") }
                localStatus = "accepted"
            },
            onDecline: {
                if persistStatus { model.markLinkCard(message.id, status: "declined") }
                localStatus = "declined"
            }
        )
        .task(id: code) { await load() }
    }

    private var resolvedStatus: String? {
        if let localStatus { return localStatus }
        guard persistStatus, let raw = message.payloadJSON, raw == "accepted" || raw == "declined" else {
            return nil
        }
        return raw
    }

    private var showsActions: Bool {
        !message.outgoing && !alreadyMember && resolvedStatus != "declined" && resolvedStatus != "accepted"
    }

    private var statusText: String? {
        InviteCardDisplay.linkCardStatusText(
            outgoing: message.outgoing,
            messageStatus: message.status.rawValue,
            resolvedStatus: resolvedStatus,
            alreadyMember: alreadyMember
        )
    }

    private func applyAlan(_ alan: KodeAlan) {
        title = alan.name
        initial = String(alan.name.prefix(1)).uppercased()
        iconJPEG = alan.iconJPEG
        mistikAvatar = alan.usesMistikAvatar
        mistikFrameStyle = MistikFrameStyle.resolved(alan.iconFrameStyle)
        cardStyle = MistikInviteCardStyle.resolved(alan.inviteCardStyle)
        sparkAvatarCharacter = alan.sparkAvatarCharacter
        sparkFrameStyle = alan.sparkAvatarCharacter.map { SparkFrameStyle.resolved(alan.iconFrameStyle, for: $0) }
        sparkCardStyle = SparkInviteCardStyle.resolvedForDisplay(
            cardStyle: alan.inviteCardStyle,
            alanCharacter: alan.sparkAvatarCharacter
        )
        alanID = alan.id
        detail = "\(alan.members.count)/\(KodeLimits.alanMembersMax) üye"
    }

    private func load() async {
        let normalized = AlanInvite.normalize(code)
        if let local = model.alanlar.first(where: { AlanInvite.normalize($0.inviteCode) == normalized }) {
            applyAlan(local)
        }
        guard let card = await model.previewAlanInvite(code: code) else { return }
        applyAlan(card.alan)
    }
}

struct ProfileLinkCard: View {
    @EnvironmentObject var model: AppModel
    let username: String
    @State private var displayName = ""

    private var existing: Contact? {
        model.contacts.first { $0.username.caseInsensitiveCompare(username) == .orderedSame }
    }

    var body: some View {
        HStack(spacing: 12) {
            KozAvatarLink(personID: existing?.id, name: displayName.isEmpty ? username : displayName) {
                KAvatar(name: displayName.isEmpty ? username : displayName, personID: existing?.id, size: 40)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(displayName.isEmpty ? "@\(username)" : displayName)
                    .font(KODEType.headline)
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                Text("@\(username)")
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
            if existing?.friendship == "friends" {
                Text("Arkadaşsın")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.secondary)
            } else {
                Button("Arkadaş ekle") {
                    Task { await model.addFriend(username: username) }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.accent)
            }
        }
        .padding(12)
        .background(model.palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous).stroke(model.palette.hairline, lineWidth: 0.6))
        .task(id: username) {
            if let json = await AccountClient.lookup(username: username) {
                displayName = (json["displayName"] as? String) ?? ""
            }
        }
    }
}

struct MentionText: View {
    let text: String
    let color: Color
    let accent: Color

    var body: some View {
        ChatLinkedText(text: text, outgoing: false, fontSize: 15.5, bold: false, baseColor: color, linkColor: accent, mentionAccent: accent)
    }
}

struct ChatLinkedText: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.kodeEmoji) private var emojiPrefs
    let text: String
    let outgoing: Bool
    let fontSize: Double
    let bold: Bool
    var baseColor: Color? = nil
    var linkColor: Color? = nil
    var mentionAccent: Color? = nil

    var body: some View {
        KODEEmojiRenderer.text(attributed, source: text, fontSize: CGFloat(fontSize), enabled: emojiPrefs.enabled)
            .font(.custom(bold ? "Onest-SemiBold" : "Onest-Regular", fixedSize: fontSize))
            .environment(\.openURL, OpenURLAction { url in
                model.openChatLink(url)
                return .handled
            })
    }

    private var attributed: AttributedString {
        var result = AttributedString(text)
        let ink = baseColor ?? (outgoing ? Koz.bubbleMineText : model.palette.text)
        let linkInk = linkColor ?? (outgoing ? Color(hex: "8A2E2A") : Koz.apricot)
        result.foregroundColor = ink
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            let full = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, options: [], range: full) {
                guard let url = match.url,
                      let range = Range(match.range, in: text),
                      let attributedRange = Range(range, in: result) else { continue }
                result[attributedRange].link = url
                result[attributedRange].foregroundColor = linkInk
                result[attributedRange].underlineStyle = .single
            }
        }
        if let mentionAccent,
           let regex = try? NSRegularExpression(pattern: #"@[^\s]+"#) {
            let ns = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                guard let range = Range(match.range, in: text),
                      let attributedRange = Range(range, in: result) else { continue }
                result[attributedRange].foregroundColor = mentionAccent
                result[attributedRange].font = .body.weight(.semibold)
            }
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
                        .buttonStyle(KODEPillButtonStyle(role: .destructive))
                    Spacer()
                    Button("Gönder") { onFinish(true) }
                        .buttonStyle(KODEPillButtonStyle(role: .primary))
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

enum TelsizRecordPhase {
    case idle
    case recording
    case ready
}

final class TelsizComposerSession: ObservableObject {
    @Published var phase: TelsizRecordPhase = .idle
    @Published var pulse = false
    var readyClip: (data: Data, duration: TimeInterval, samples: [Float])?
}

/// Compact Ses İzi button meant to sit inside a message composer, next to GIF.
struct TelsizInlineButton: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var session: TelsizComposerSession
    var contact: Contact? = nil

    var body: some View {
        Button(action: start) {
            Image(systemName: "waveform")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Koz.water)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Ses İzi")
    }

    private func start() {
        if let contact {
            model.destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
            model.sendActivity(.recordingAudio, to: contact)
        }
        KODEHaptics.soft()
        if model.settings.radioChirp { model.haptics.chirp() }
        do {
            _ = try model.haptics.startRecording()
            session.readyClip = nil
            session.phase = .recording
        } catch {
            model.toast = "Kayıt başlatılamadı"
        }
    }
}

/// Standalone Ses İzi row (1:1 and group chats). Owns its recording state.
struct TelsizComposerBar: View {
    var contact: Contact? = nil
    var threadID: String? = nil
    var replyTo: String? = nil
    var onSent: () -> Void = {}

    @StateObject private var session = TelsizComposerSession()

    var body: some View {
        TelsizComposerPanel(contact: contact, threadID: threadID, replyTo: replyTo, onSent: onSent, session: session)
    }
}

struct TelsizComposerPanel: View {
    @EnvironmentObject var model: AppModel
    var contact: Contact? = nil
    var threadID: String? = nil
    var replyTo: String? = nil
    var onSent: () -> Void = {}

    @ObservedObject var session: TelsizComposerSession
    /// Renders only the recording controls; the idle button lives elsewhere.
    var liveOnly = false
    private var phase: TelsizRecordPhase { session.phase }

    var body: some View {
        Group {
            if session.phase == .idle {
                if !liveOnly {
                    idleRow
                }
            } else {
                liveRow
            }
        }
        .onDisappear {
            if session.phase != .idle {
                model.haptics.cancelRecording()
                session.phase = .idle
                session.readyClip = nil
            }
        }
    }

    private var idleRow: some View {
        HStack(spacing: 8) {
            Button(action: start) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Koz.water)
                    Text("Ses İzi")
                        .font(KozFont.body(12.5, weight: .semibold, relativeTo: .footnote))
                        .foregroundStyle(Koz.paper)
                }
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Capsule().fill(Koz.water.opacity(0.14)))
                .overlay(Capsule().stroke(Koz.water.opacity(0.55), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Ses İzi")
            if let contact {
                NudgeComposerButton(contact: contact)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
    }

    private var liveRow: some View {
        TimelineView(.periodic(from: .now, by: 0.08)) { _ in
            let snap = model.haptics.recordingSnapshot()
            let duration = session.phase == .ready ? (session.readyClip?.duration ?? snap.duration) : snap.duration
            let bars = Array((session.phase == .ready ? (session.readyClip?.samples ?? []) : snap.samples).suffix(22))
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(model.palette.danger)
                        .frame(width: 8, height: 8)
                        .opacity(session.phase == .recording ? (session.pulse ? 1 : 0.35) : 0.4)
                        .scaleEffect(session.phase == .recording && session.pulse ? 1.25 : 1)
                    Text(session.phase == .recording ? "LIVE" : "Hazır")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(model.palette.danger)
                    HStack(alignment: .center, spacing: 2) {
                        ForEach(Array(bars.enumerated()), id: \.offset) { _, value in
                            Capsule()
                                .fill(model.palette.accent)
                                .frame(width: 3, height: 6 + CGFloat(value) * 18)
                        }
                    }
                    .frame(height: 26)
                    Spacer()
                    Text(VoiceNoteFormat.durationLabel(duration))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(model.palette.text)
                }
                HStack(spacing: 12) {
                    Button("İptal") { cancel() }
                        .buttonStyle(KODEPillButtonStyle(role: .destructive))
                    Spacer()
                    if session.phase == .recording {
                        Button("Durdur") { stop() }
                            .buttonStyle(KODEPillButtonStyle(role: .primary))
                    } else {
                        Button("Gönder") { send() }
                            .buttonStyle(KODEPillButtonStyle(role: .primary))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .onChange(of: duration) { _, value in
                if session.phase == .recording, TelsizLifecycle.shouldAutoStop(duration: value) {
                    stop()
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                session.pulse = true
            }
        }
    }

    private func start() {
        if let contact {
            model.destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
            model.sendActivity(.recordingAudio, to: contact)
        }
        KODEHaptics.soft()
        if model.settings.radioChirp { model.haptics.chirp() }
        do {
            _ = try model.haptics.startRecording()
            session.readyClip = nil
            session.phase = .recording
        } catch {
            model.toast = "Kayıt başlatılamadı"
        }
    }

    private func stop() {
        guard session.phase == .recording else { return }
        if let recorded = model.haptics.stopRecording(), recorded.duration >= 0.28, !recorded.data.isEmpty {
            session.readyClip = recorded
            session.phase = .ready
        } else {
            cancel()
        }
        KODEHaptics.soft()
    }

    private func cancel() {
        model.haptics.cancelRecording()
        if let contact { model.sendActivity(.idle, to: contact) }
        session.readyClip = nil
        session.phase = .idle
        KODEHaptics.soft()
    }

    private func send() {
        guard let clip = session.readyClip else { return }
        if let contact {
            model.sendVoice(clip.data, to: contact, duration: clip.duration, waveform: clip.samples, replyTo: replyTo)
        } else if let threadID {
            Task {
                await model.sendEncryptedMedia(data: clip.data, name: "voice.m4a", video: false, contact: nil, threadID: threadID)
            }
        }
        session.readyClip = nil
        session.phase = .idle
        onSent()
        KODEHaptics.soft()
    }
}

struct WalkieHoldButton: View {
    @EnvironmentObject var model: AppModel
    @Binding var holding: Bool
    @Binding var cancelArmed: Bool
    @Binding var startedAt: Date?
    var onStart: () -> Void
    var onFinish: (Bool) -> Void

    var body: some View {
        Button {
            if holding {
                holding = false
                onFinish(true)
            } else {
                holding = true
                cancelArmed = false
                startedAt = Date()
                onStart()
            }
        } label: {
            Image(systemName: holding ? "wave.3.right.circle.fill" : "wave.3.right.circle")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(holding ? model.palette.onAccent : model.palette.accent)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(holding ? model.palette.accent : model.palette.accent.opacity(0.18))
                )
        }
        .accessibilityLabel("Ses İzi")
    }
}

struct NudgeComposerButton: View {
    @EnvironmentObject var model: AppModel
    let contact: Contact

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let decision = model.nudgeDecision(for: contact.id, now: context.date)
            Button {
                model.sendNudge(to: contact)
            } label: {
                HStack(spacing: 6) {
                    if decision.allowed, let ch = model.activeSparkCharacter {
                        SparkVibrationIcon(character: ch, side: 18)
                    } else {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(decision.allowed ? Koz.spark : Koz.dim)
                    }
                    Text(decision.allowed ? "Lightning" : NudgePolicy.countdownLabel(decision.retryAfter))
                        .font(KozFont.body(12.5, weight: .semibold, relativeTo: .footnote))
                        .foregroundStyle(decision.allowed ? Koz.spark : Koz.muted)
                }
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Capsule().fill(decision.allowed ? Koz.spark.opacity(0.14) : Koz.layer))
                .overlay(Capsule().stroke(Koz.spark.opacity(decision.allowed ? 0.55 : 0.2), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(KODEPressButtonStyle())
            .disabled(!decision.allowed)
            .accessibilityLabel(model.t("chat.nudge"))
        }
    }
}

// MARK: - Profil kartı: avatara ikinci dokunuşta büyük profil fotoğrafı

/// Profil kartındaki avatara dokununca tam ekran gösterilecek içerik.
enum ProfilePhotoViewerContent {
    /// Kişinin yüklediği profil fotoğrafı.
    case photo(UIImage)
    /// Spark karakterinin profil kartında görünen görseli (karakter avatarı / sahnesi).
    case asset(String)
    /// Profil fotoğrafı yoksa KODE simgesi.
    case kodeLogo
}

extension AppModel {
    /// Profil kartında görünen avatarın büyük hali: önce yüklenen profil fotoğrafı,
    /// yoksa kullanılan Spark karakterinin görseli, o da yoksa KODE simgesi.
    func profilePhotoViewerContent(personID: String?, name: String = "") -> ProfilePhotoViewerContent {
        if personID == nil || personID == kodeID {
            if let file = profile.photoFile, let data = vault.readBlob(file), let image = UIImage(data: data) {
                return .photo(image)
            }
            if let character = activeSparkCharacter {
                let piano = character == .kaptan && profile.kaptanPianoScene
                return .asset(Self.sparkProfilePhotoAsset(character, kaptanPiano: piano, ozelPose: profile.ozelPose(for: character)))
            }
            return .kodeLogo
        }
        if let personID, let contact = contacts.first(where: { $0.id == personID }) {
            guard !contact.avatarHidden else { return .kodeLogo }
            if let file = contact.photoFile, let data = vault.readBlob(file), let image = UIImage(data: data) {
                return .photo(image)
            }
            if let character = contact.effectiveSparkCharacter {
                return .asset(Self.sparkProfilePhotoAsset(character, kaptanPiano: false, ozelPose: contact.avatarPose ?? 0))
            }
            return .kodeLogo
        }
        // Arkadaş olmayan Alan üyesi: önbellekteki avatar fotoğrafı veya karakteri.
        if let image = avatarImage(personID: personID, name: name) {
            return .photo(image)
        }
        if let character = SparkStoreCatalog.character(forPreset: avatarPreset(personID: personID, name: name)) {
            return .asset(Self.sparkProfilePhotoAsset(character, kaptanPiano: false, ozelPose: avatarPose(for: character, personID: personID, name: name)))
        }
        return .kodeLogo
    }

    /// Profil kartındaki büyük avatarla aynı görsel: nadir karakterlerde tam sahne, diğerlerinde karakter avatarı.
    static func sparkProfilePhotoAsset(_ character: SparkCharacterID, kaptanPiano: Bool, ozelPose: Int = 0) -> String {
        switch character {
        case .mistik: return "MistikAvatar_static"
        case .duman: return "DumanAvatar_static"
        case .pera: return "PeraAvatar_static"
        case .kaptan: return kaptanPiano ? "KaptanFull_piano" : "KaptanFull_boat"
        case .yanki: return "YankiAvatar_cat"
        case .lop, .minder, .sakal: return OzelSparkPose.resolved(ozelPose, for: character)?.fullAsset ?? ""
        }
    }
}

/// Profil kartındaki avatarı sarar; dokununca büyük görüntüleyiciyi açar.
struct ProfileCardAvatarButton<Content: View>: View {
    @EnvironmentObject var model: AppModel
    var personID: String?
    var name: String = ""
    @ViewBuilder var content: () -> Content
    @State private var showViewer = false

    var body: some View {
        Button {
            showViewer = true
        } label: {
            content()
                .contentShape(Rectangle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Profil fotoğrafını göster")
        .fullScreenCover(isPresented: $showViewer) {
            ProfilePhotoViewer(content: model.profilePhotoViewerContent(personID: personID, name: name))
        }
    }
}

/// Tam ekran profil fotoğrafı görüntüleyici. Dokununca veya aşağı kaydırınca kapanır.
struct ProfilePhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let content: ProfilePhotoViewerContent
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.opacity(backgroundOpacity).ignoresSafeArea()
            Group {
                switch content {
                case .photo(let image):
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 16)
                case .asset(let name):
                    Image(name)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(.horizontal, 24)
                case .kodeLogo:
                    KODELogo(size: 220)
                }
            }
            .offset(y: dragOffset)
            VStack {
                HStack {
                    Spacer()
                    KCloseButton { dismiss() }
                        .accessibilityLabel("Kapat")
                }
                .padding()
                Spacer()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }
        .gesture(
            DragGesture()
                .onChanged { value in
                    dragOffset = max(0, value.translation.height)
                }
                .onEnded { value in
                    if value.translation.height > 80 {
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dragOffset = 0 }
                    }
                }
        )
        .accessibilityAction(.escape) { dismiss() }
    }

    private var backgroundOpacity: Double {
        max(0.4, 1.0 - Double(dragOffset) / 400.0)
    }
}
