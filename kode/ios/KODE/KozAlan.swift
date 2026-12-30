import SwiftUI
import UIKit
import KODECore

struct KozAlanTile: View {
    let alan: KodeAlan
    var size: CGFloat = 44

    var body: some View {
        let shape = Koz.fold(size * 0.32, sharp: size * 0.12)
        Group {
            if let data = alan.iconJPEG, let image = KODEImageCache.image(key: "alan-icon-\(alan.id)-\(data.count)", data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    .overlay(shape.stroke(Koz.lineStrong, lineWidth: 1))
            } else {
                Text(String(alan.name.prefix(1)).uppercased())
                    .font(KozFont.display(size * 0.44))
                    .foregroundStyle(Koz.onEmber)
                    .frame(width: size, height: size)
                    .background(shape.fill(Koz.emberGradient))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct KozMasaFaces: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let identities: [String]
    var side: CGFloat = 28

    var body: some View {
        HStack(spacing: -side * 0.28) {
            ForEach(Array(identities.prefix(3)), id: \.self) { identity in
                let name = Self.name(identity, alan: alan, model: model)
                let id = Self.memberID(identity, alan: alan, model: model)
                KozAvatarLink(personID: id, name: name, callIdentity: identity) {
                    KAvatar(name: name, personID: id, callIdentity: identity, size: side, speaking: model.speakingIDs.contains(identity), staticRender: true)
                        .overlay(alignment: .bottomTrailing) {
                            if model.isParticipantMuted(identity) {
                                Image(systemName: "mic.slash.fill")
                                    .font(.system(size: max(7, side * 0.28), weight: .bold))
                                    .foregroundStyle(Color.red)
                            }
                        }
                }
            }
        }
    }

    @MainActor static func memberID(_ identity: String, alan: KodeAlan, model: AppModel) -> String? {
        if identity == model.localCallIdentity || identity == model.kodeID { return model.kodeID }
        return alan.members.first(where: { $0.id == identity || model.relayIdentity(for: $0.signingPub) == identity })?.id
    }

    @MainActor static func name(_ identity: String, alan: KodeAlan, model: AppModel) -> String {
        if identity == model.localCallIdentity || identity == model.kodeID {
            return model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName
        }
        if let member = alan.members.first(where: { $0.id == identity || model.relayIdentity(for: $0.signingPub) == identity }) {
            return member.displayName
        }
        return model.callDisplayName(for: identity)
    }
}

/// Alan'a özel tek davet ekranı.
struct KozAlanInviteView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alan: KodeAlan
    @State private var selected: Set<String> = []
    @State private var query = ""
    @State private var showStory = false
    @State private var showLinkTools = false
    @State private var confirmRotate = false

    private var live: KodeAlan { model.alanlar.first(where: { $0.id == alan.id }) ?? alan }

    private var candidates: [Contact] {
        let members = Set(live.members.map(\.id))
        return model.contacts
            .filter { $0.friendship == "friends" && !$0.blocked && !members.contains($0.id) }
            .sorted { lhs, rhs in
                let l = lhs.displayedPresence != .offline
                let r = rhs.displayedPresence != .offline
                if l != r { return l }
                return lhs.shownName.localizedCaseInsensitiveCompare(rhs.shownName) == .orderedAscending
            }
    }

    private var remaining: Int { max(0, KodeLimits.alanMembersMax - live.members.count) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    alanKodiInviteRow
                    banner
                    friendsSection
                    otherWays
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(KozBackdrop())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Koz.ink)
        .fullScreenCover(isPresented: $showStory) {
            KodeTermsGate {
                KozAlanStoryInviteView(alan: live) {
                    showStory = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { dismiss() }
                }
            }
            .environmentObject(model)
        }
        .confirmationDialog("Davet bağlantısı yenilensin mi?", isPresented: $confirmRotate, titleVisibility: .visible) {
            Button("Yenile", role: .destructive) { model.rotateAlanInvite(live) }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Eski bağlantı artık çalışmaz.")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            KozIconButton(icon: "chevron.left", label: "Geri") { dismiss() }
            VStack(alignment: .leading, spacing: 2) {
                Text("Alana Davet Et")
                    .font(KozFont.display(22))
                    .foregroundStyle(Koz.paper)
                Text("\(live.name) · \(live.members.count) üye")
                    .font(KozFont.body(12.5, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    private var banner: some View {
        HStack(spacing: 12) {
            KozAlanTile(alan: live, size: 40)
            (Text("Davet ettiğin kişiler ") + Text(live.name).bold() + Text(" Alanına katılır."))
                .font(KozFont.body(13.5))
                .foregroundStyle(Koz.paper)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .kozCard(radius: 18, folded: true, stroke: Koz.water.opacity(0.4))
    }

    @ViewBuilder
    private var alanKodiInviteRow: some View {
        if model.canInviteAlanKodi(live) {
            let joined = model.alanKodiEnabled(live.id)
            Button {
                guard !joined else { return }
                KODEHaptics.selection()
                model.inviteAlanKodi(live)
            } label: {
                HStack(spacing: 12) {
                    KodeBotAvatar(size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(AlanKodi.botName)
                                .font(KozFont.body(14.5, weight: .semibold))
                                .foregroundStyle(Koz.paper)
                            Text(AlanKodi.botLabel)
                                .font(KozFont.mono(8.5, weight: .semibold))
                                .foregroundStyle(Koz.apricot)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Koz.ember.opacity(0.16)))
                        }
                        Text(joined ? "Bu Alan'da ekli" : "Davet edilince hemen katılır")
                            .font(KozFont.body(12, relativeTo: .caption))
                            .foregroundStyle(Koz.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(joined ? "Eklendi" : "Davet et")
                        .font(KozFont.body(12, weight: .bold, relativeTo: .caption))
                        .foregroundStyle(joined ? Koz.muted : Koz.onEmber)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(
                            Capsule().fill(joined ? Koz.surface : Koz.ember)
                        )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(joined)
            .opacity(joined ? 0.7 : 1)
            .kozCard(radius: 20)
            .accessibilityLabel(joined ? "Alan Kodi, bot. Bu Alan'da ekli" : "Alan Kodi, bot. Davet et")
            .accessibilityHint(joined ? "Alan Kodi zaten katıldı" : "Alan Kodi hemen katılır")
            .accessibilityAddTraits(joined ? [] : .isButton)
        }
    }

    @ViewBuilder
    private var friendsSection: some View {
        let all = candidates
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = q.isEmpty ? all : all.filter {
            $0.shownName.localizedCaseInsensitiveContains(q) || (!$0.hideUsername && $0.username.localizedCaseInsensitiveContains(q))
        }
        KozLabel(text: "Arkadaşlarını davet et")
        if all.isEmpty {
            Text("Davet edilecek arkadaş yok. Zaten üye olanlar listede görünmez.")
                .font(KozFont.body(13))
                .foregroundStyle(Koz.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .kozCard(radius: 18)
        } else {
            KozSearchField(placeholder: "Arkadaş ara", text: $query)
            LazyVStack(spacing: 0) {
                ForEach(shown) { contact in
                    friendRow(contact)
                }
                if shown.isEmpty {
                    Text("Sonuç yok")
                        .font(KozFont.body(13))
                        .foregroundStyle(Koz.muted)
                        .padding(14)
                }
            }
            .kozCard(radius: 20)
            KozButton(
                title: selected.isEmpty ? "Arkadaş seç" : "\(selected.count) arkadaşı Alana davet et",
                icon: "paperplane",
                expand: true
            ) {
                let chosen = all.filter { selected.contains($0.id) }
                model.inviteFriendsToAlan(chosen, alan: live)
                dismiss()
            }
            .disabled(selected.isEmpty)
            .opacity(selected.isEmpty ? 0.45 : 1)
        }
    }

    private func friendRow(_ contact: Contact) -> some View {
        let on = selected.contains(contact.id)
        let full = !on && selected.count >= remaining
        return HStack(spacing: 12) {
            KozAvatarLink(personID: contact.id, name: contact.shownName) {
                ContactAvatarView(contact: contact, size: 40, showsOnlineDot: true)
            }
            Button {
                KODEHaptics.selection()
                if on { selected.remove(contact.id) } else if !full { selected.insert(contact.id) }
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(contact.shownName)
                            .font(KozFont.body(14.5, weight: .semibold))
                            .foregroundStyle(Koz.paper)
                            .lineLimit(1)
                        Text(!contact.username.isEmpty && !contact.hideUsername ? "@\(contact.username)" : contact.displayedPresence.pillLabel)
                            .font(KozFont.body(12, relativeTo: .caption))
                            .foregroundStyle(Koz.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    let box = RoundedRectangle(cornerRadius: 8, style: .continuous)
                    ZStack {
                        if on {
                            box.fill(Koz.emberGradient)
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(Koz.onEmber)
                        } else {
                            box.stroke(Koz.lineStrong, lineWidth: 1.5)
                        }
                    }
                    .frame(width: 26, height: 26)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(full)
            .opacity(full ? 0.45 : 1)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var otherWays: some View {
        let link = model.alanShareLink(live)
        return VStack(alignment: .leading, spacing: 10) {
            KozLabel(text: "Diğer yollar")
            Button { showStory = true } label: {
                wayRow(icon: "plus.circle", tint: Color(hex: "B794F6"), title: "Hikayede davet kartı paylaş", detail: "KODE World veya Arkadaşlar")
            }
            .buttonStyle(KODEPressButtonStyle())
            HStack(spacing: 8) {
                ShareLink(item: link) {
                    wayRow(icon: "link", tint: Koz.water, title: "Bağlantı paylaş", detail: "Alan davet bağlantısı")
                }
                .buttonStyle(KODEPressButtonStyle())
                KozIconButton(icon: showLinkTools ? "chevron.up" : "qrcode", label: "Bağlantı seçenekleri", side: 44) {
                    withAnimation(.easeInOut(duration: 0.2)) { showLinkTools.toggle() }
                }
            }
            if showLinkTools {
                linkTools(link)
            }
        }
        .padding(.top, 4)
    }

    private func wayRow(icon: String, tint: Color, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KozFont.body(14.5, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(detail)
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Koz.dim)
        }
        .padding(12)
        .kozCard(radius: 18)
        .contentShape(Rectangle())
    }

    private func linkTools(_ link: String) -> some View {
        VStack(spacing: 12) {
            if let image = QRRenderer.branded(from: link) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 150, height: 150)
            }
            Text(link)
                .font(KozFont.mono(11))
                .foregroundStyle(Koz.muted)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                KozButton(title: "Kopyala", icon: "doc.on.doc", ghost: true, compact: true) {
                    UIPasteboard.general.string = link
                    model.toast = "Davet bağlantısı kopyalandı"
                }
                KozButton(title: "Yenile", icon: "arrow.clockwise", ghost: true, compact: true) {
                    confirmRotate = true
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .kozCard(radius: 18)
    }
}

/// Hikâyede Alan davet kartı paylaşma ekranı.
struct KozAlanStoryInviteView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alan: KodeAlan
    var onShared: () -> Void
    @State private var world = false
    @State private var offset: CGSize = .zero
    @State private var dragStart: CGSize = .zero
    @State private var publishing = false
    @State private var publishError: String?
    @State private var showRules = false
    @State private var stageSize: CGSize = CGSize(width: 360, height: 480)
    @State private var note = ""

    private var card: KozStoryInviteCard {
        let styled = model.styledAlanForOutgoing(alan)
        return KozStoryInviteCard(
            name: alan.name,
            members: alan.members.count,
            rooms: alan.chatRooms.isEmpty ? alan.rooms.count : alan.chatRooms.count,
            icon: styled.iconJPEG.flatMap { UIImage(data: $0) },
            coverImage: styled.coverJPEG.flatMap { UIImage(data: $0) },
            coverJPEG: model.displayedAlanCover(styled) ?? styled.coverJPEG,
            iconJPEG: styled.iconJPEG,
            character: nil,
            cardStyle: .classic,
            frameStyle: nil,
            note: note,
            tileAsset: nil
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Hikâyede Alan daveti")
                    .font(KozFont.heading(17))
                    .foregroundStyle(Koz.paper)
                HStack {
                    KozIconButton(icon: "xmark", label: "Kapat") { dismiss() }
                    Spacer()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            stage
            footer
        }
        .background(KozStoryInviteBackdrop(character: card.character).ignoresSafeArea())
        .onAppear { world = model.worldRulesAccepted }
        .sheet(isPresented: $showRules) {
            WorldRulesSheet {
                showRules = false
                world = true
            }
            .environmentObject(model)
            .presentationDetents([.medium])
        }
    }

    private var stage: some View {
        GeometryReader { geo in
            let scale = min(1, max(0.5, (geo.size.height - 40) / 470))
            VStack(spacing: 14) {
                card
                    .rotationEffect(.degrees(-3))
                    .scaleEffect(scale)
                    .frame(width: 300 * scale, height: KozStoryInviteCard.height * scale)
                    .offset(offset)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let ratio = max(0.1, 360 / max(1, geo.size.width))
                                let maxX = 30 / ratio
                                let maxY = 90 / ratio
                                offset = CGSize(
                                    width: min(maxX, max(-maxX, dragStart.width + value.translation.width)),
                                    height: min(maxY, max(-maxY, dragStart.height + value.translation.height))
                                )
                            }
                            .onEnded { _ in dragStart = offset }
                    )
                Text("Konumu ayarlamak için sürükle")
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                    .opacity(offset == .zero ? 1 : 0)
                    .allowsHitTesting(false)
                TextField("Davetine bir not yaz…", text: $note)
                    .font(KozFont.body(14))
                    .foregroundStyle(Koz.paper)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Koz.fold(14, sharp: 5).fill(Koz.layer))
                    .overlay(Koz.fold(14, sharp: 5).stroke(Koz.line, lineWidth: 1))
                    .padding(.horizontal, 24)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .onAppear { stageSize = geo.size }
            .onChange(of: geo.size) { _, size in stageSize = size }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            KozLabel(text: "Kiminle paylaşacaksın?")
            HStack(spacing: 10) {
                audience(title: "KODE World", detail: "Açık hikâye alanı · 12 saat", icon: "globe.europe.africa", on: world) {
                    if model.worldRulesAccepted { world = true } else { showRules = true }
                }
                audience(title: "Arkadaşlar", detail: "Sadece arkadaşların", icon: "person.2", on: !world) {
                    world = false
                }
            }
            if let publishError {
                Text(publishError)
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.danger)
            }
            KozButton(title: publishing ? "Paylaşılıyor…" : "Paylaş", icon: "square.and.arrow.up", expand: true, action: share)
                .disabled(publishing)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func audience(title: String, detail: String, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            KODEHaptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if title == "KODE World" {
                        KODEWorldStoryRing(size: 18)
                    } else {
                        Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(on ? Koz.apricot : Koz.muted)
                    }
                    Text(title)
                        .font(KozFont.body(14, weight: .bold))
                        .foregroundStyle(Koz.paper)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if on {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Koz.apricot)
                    }
                }
                Text(detail)
                    .font(KozFont.body(11, relativeTo: .caption2))
                    .foregroundStyle(Koz.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? Koz.ember.opacity(0.16) : Koz.layer))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? Koz.ember : Koz.line, lineWidth: 1.2))
            .contentShape(Rectangle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @MainActor
    private func render() -> Data? {
        let canvas = CGSize(width: 360, height: 640)
        let ratio = canvas.width / max(1, stageSize.width)
        let shift = clampedShift(ratio: ratio, canvas: canvas)
        return KozStoryInviteRenderer.jpeg(
            card: card,
            model: model,
            canvas: canvas,
            shift: shift
        )
    }

    private func clampedShift(ratio: CGFloat, canvas: CGSize) -> CGSize {
        let maxX = max(0, (canvas.width - 300) / 2)
        let maxY: CGFloat = 90
        return CGSize(
            width: min(maxX, max(-maxX, offset.width * ratio)),
            height: min(maxY, max(-maxY, offset.height * ratio))
        )
    }

    @MainActor
    private func inviteHotspot() -> StoryInviteHotspot {
        let canvas = CGSize(width: 360, height: 640)
        let shift = clampedShift(ratio: canvas.width / max(1, stageSize.width), canvas: canvas)
        let height = KozStoryInviteCard.height
        // Düğme merkezi kartın alt kenarından 38 pt yukarıda.
        let dy = height / 2 - 38
        let angle = -3 * CGFloat.pi / 180
        let x = canvas.width / 2 + shift.width - dy * sin(angle)
        let y = canvas.height / 2 + shift.height + dy * cos(angle)
        return StoryInviteHotspot(x: Double(x / canvas.width), y: Double(y / canvas.height))
    }

    private func share() {
        guard !publishing else { return }
        publishing = true
        publishError = nil
        let toWorld = world
        Task { @MainActor in
            await model.refreshAlanCover(alan)
            guard let jpeg = render() else {
                publishing = false
                publishError = "Davet kartı hazırlanamadı."
                return
            }
            let ok: Bool
            let hotspot = inviteHotspot()
            if toWorld {
                ok = await model.publishWorldStory(caption: "", imageJPEG: jpeg, alanInvite: alan, inviteHotspot: hotspot)
            } else {
                ok = await model.publishFeed(caption: "", imageJPEG: jpeg, story: true, alanInvite: alan, inviteHotspot: hotspot)
            }
            publishing = false
            if ok {
                model.toast = "Alan daveti hikâyede paylaşıldı"
                onShared()
            } else {
                publishError = model.toast ?? "Hikâye yüklenemedi. Yeniden deneyin."
            }
        }
    }
}

struct KozStoryInviteBackdrop: View {
    let character: SparkCharacterID?

    var body: some View {
        ZStack {
            Koz.ink
            if let character {
                GeometryReader { geo in
                    Image(SparkProfileCoverStyle.style(for: character).assetName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: 28)
                        .opacity(0.45)
                }
            }
            RadialGradient(colors: [Koz.ember.opacity(0.28), .clear], center: UnitPoint(x: 0.7, y: 0.1), startRadius: 0, endRadius: 360)
            LinearGradient(colors: [Koz.ink.opacity(0.2), Koz.ink.opacity(0.95)], startPoint: .center, endPoint: .bottom)
        }
    }
}

enum KozStoryInviteRenderer {
    @MainActor
    static func jpeg(
        card: KozStoryInviteCard,
        model: AppModel,
        canvas: CGSize = CGSize(width: 360, height: 640),
        shift: CGSize = .zero
    ) -> Data? {
        let content = ZStack {
            KozStoryInviteBackdrop(character: card.character)
            card
                .rotationEffect(.degrees(-3))
                .offset(x: shift.width, y: shift.height)
        }
        .frame(width: canvas.width, height: canvas.height)
        .clipped()
        .environment(\.sakalReduceMotion, true)
        .environmentObject(model)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage?.jpegData(compressionQuality: 0.85)
    }
}

struct KozStoryInviteCard: View {
    let name: String
    let members: Int
    let rooms: Int
    let icon: UIImage?
    var coverImage: UIImage? = nil
    var coverJPEG: Data? = nil
    var iconJPEG: Data? = nil
    let character: SparkCharacterID?
    var cardStyle: SparkInviteCardStyle = .classic
    var frameStyle: SparkFrameStyle? = nil
    var note: String = ""
    let tileAsset: String?

    static let height: CGFloat = 450

    var body: some View {
        InviteCard(
            title: name,
            detail: note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "\(members)/\(KodeLimits.alanMembersMax) üye · \(rooms) oda"
                : note,
            initial: String(name.prefix(1)).uppercased(),
            iconJPEG: iconJPEG ?? icon?.jpegData(compressionQuality: 0.85),
            coverJPEG: coverJPEG ?? coverImage?.jpegData(compressionQuality: 0.85),
            coverObjectID: nil,
            sparkAvatarCharacter: character,
            sparkFrameStyle: frameStyle,
            sparkCardStyle: cardStyle,
            statusText: "Zıpla",
            showsActions: false
        )
        .frame(width: 300)
        .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
    }

    private var cover: some View {
        ZStack(alignment: .topLeading) {
            if let coverImage {
                Image(uiImage: coverImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 300, height: 200, alignment: .top)
                    .clipped()
            } else if let character {
                Image(SparkProfileCoverStyle.style(for: character).assetName)
                    .resizable()
                    .scaledToFill()
                    .sakalLife(SparkProfileCoverStyle.style(for: character).assetName)
                    .frame(width: 300, height: 200, alignment: .top)
                    .clipped()
            } else {
                LinearGradient(colors: [Color(hex: "3A2438"), Koz.raised, Koz.surface], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(width: 300, height: 200)
            }
            LinearGradient(colors: [.clear, Koz.surface], startPoint: .center, endPoint: .bottom)
        }
        .frame(width: 300, height: 200)
    }

    private var tile: some View {
        let shape = Koz.fold(22, sharp: 8)
        return Group {
            if let icon {
                Image(uiImage: icon).resizable().scaledToFill()
            } else if coverImage != nil, let tileAsset {
                Image(tileAsset)
                    .resizable()
                    .scaledToFill()
                    .sakalLife(tileAsset)
            } else if let tileAsset {
                Image(tileAsset)
                    .resizable()
                    .scaledToFill()
                    .sakalLife(tileAsset)
            } else {
                Text(String(name.prefix(1)).uppercased())
                    .font(KozFont.display(30))
                    .foregroundStyle(Koz.onEmber)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Koz.emberGradient)
            }
        }
        .frame(width: 68, height: 68)
        .clipShape(shape)
        .overlay(shape.stroke(Koz.paper.opacity(0.8), lineWidth: 2))
    }
}
