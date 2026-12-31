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

/// Story canvas and viewer chrome, measured from KodeFeedView / KozStoryInviteRenderer.
enum KozStoryInviteMetrics {
    /// Invite renderer draws 360×640 pt at scale 3, matching the 1080×1920 story export.
    static let canvas = CGSize(width: 360, height: 640)
    static let exportPixels = CGSize(width: 1080, height: 1920)
    /// Feed viewer tap zones reserve 80 pt above and 90 pt below.
    /// Reply row is 46 pt + 18 pt. The viewer Katıl button sits above that row.
    static let safeTop: CGFloat = 84
    static let replyRowHeight: CGFloat = 46
    static let replyRowBottom: CGFloat = 18
    static let joinButtonHeight: CGFloat = 46
    static let joinButtonGap: CGFloat = 10
    /// Canvas points kept clear under the card copy so the viewer Katıl button and reply row do not cover it.
    static let safeBottom: CGFloat = 168
    static var viewerJoinCenterY: CGFloat { canvas.height - safeBottom + joinButtonHeight / 2 }
    static let side: CGFloat = 24
    /// AlanCoverFill is 2:1 across the story width.
    static let coverHeight: CGFloat = 180
    /// Profile uses AlanFramedAvatar 84 with offset -28; story uses 76 with the same overlap.
    static let avatarSize: CGFloat = 76
    static let avatarOverlap: CGFloat = 28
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
        let coverData = model.displayedAlanCover(styled) ?? styled.coverJPEG
        return KozStoryInviteCard(
            name: alan.name,
            members: alan.members.count,
            rooms: alan.chatRooms.isEmpty ? alan.rooms.count : alan.chatRooms.count,
            icon: styled.iconJPEG.flatMap { UIImage(data: $0) },
            coverImage: coverData.flatMap { UIImage(data: $0) },
            coverJPEG: coverData,
            iconJPEG: styled.iconJPEG,
            character: nil,
            cardStyle: .classic,
            frameStyle: nil,
            note: note,
            tileAsset: nil,
            inviteCode: alan.inviteCode,
            inviteLink: model.alanShareLink(alan),
            memberNames: alan.members.map(\.displayName)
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
            let scale = min(
                (geo.size.width - 32) / KozStoryInviteMetrics.canvas.width,
                max(0.35, (geo.size.height - 64) / KozStoryInviteMetrics.canvas.height)
            )
            VStack(spacing: 14) {
                card
                    .frame(width: KozStoryInviteMetrics.canvas.width, height: KozStoryInviteMetrics.canvas.height)
                    .scaleEffect(scale)
                    .frame(
                        width: KozStoryInviteMetrics.canvas.width * scale,
                        height: KozStoryInviteMetrics.canvas.height * scale
                    )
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
        KozStoryInviteRenderer.jpeg(
            card: card,
            model: model,
            canvas: KozStoryInviteMetrics.canvas
        )
    }

    @MainActor
    private func inviteHotspot() -> StoryInviteHotspot {
        let canvas = KozStoryInviteMetrics.canvas
        return StoryInviteHotspot(
            x: 0.5,
            y: Double(KozStoryInviteMetrics.viewerJoinCenterY / canvas.height)
        )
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
        let content = card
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
    var inviteCode: String = ""
    var inviteLink: String = ""
    var memberNames: [String] = []

    static let height: CGFloat = 640

    private var coverUIImage: UIImage? {
        if let coverImage { return coverImage }
        if let coverJPEG { return UIImage(data: coverJPEG) }
        return nil
    }

    private var iconUIImage: UIImage? {
        if let icon { return icon }
        if let iconJPEG { return UIImage(data: iconJPEG) }
        return nil
    }

    private var trimmedNote: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        let canvas = KozStoryInviteMetrics.canvas
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [Color(hex: "FF8A6E"), Color(hex: "FFB36B")],
                startPoint: .top,
                endPoint: .bottom
            )
            alanTexture
            VStack(spacing: 0) {
                Color.clear.frame(height: KozStoryInviteMetrics.safeTop)
                header
                    .padding(.horizontal, KozStoryInviteMetrics.side)
                    .padding(.bottom, 10)
                coverBand
                identityBlock
                    .padding(.horizontal, KozStoryInviteMetrics.side)
                Spacer(minLength: 8)
                Color.clear.frame(height: KozStoryInviteMetrics.safeBottom)
            }
        }
        .frame(width: canvas.width, height: canvas.height)
        .clipped()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name) Alan daveti")
    }

    private var alanTexture: some View {
        ZStack {
            Text("ALAN")
                .font(KozFont.display(92))
                .foregroundStyle(Color(hex: "1E1420").opacity(0.16))
                .offset(x: -78, y: 118)
            Text("ALAN")
                .font(KozFont.display(92))
                .foregroundStyle(Color(hex: "1E1420").opacity(0.10))
                .offset(x: 86, y: 430)
        }
        .allowsHitTesting(false)
    }

    private var header: some View {
        HStack {
            Text("KODE")
                .font(KozFont.display(16))
                .tracking(1.2)
                .foregroundStyle(Color(hex: "1E1420"))
            Spacer()
            Text("ALAN DAVETİ")
                .font(KozFont.mono(11, weight: .semibold))
                .tracking(2.2)
                .foregroundStyle(Color(hex: "1E1420"))
        }
    }

    private var coverBand: some View {
        ZStack(alignment: .bottom) {
            AlanCoverFill(image: coverUIImage) {
                LinearGradient(
                    colors: [Color(hex: "FF8A6E"), Color(hex: "FFB36B")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .frame(width: KozStoryInviteMetrics.canvas.width, height: KozStoryInviteMetrics.coverHeight)
            .clipped()
            avatar
                .offset(y: KozStoryInviteMetrics.avatarOverlap)
        }
        .padding(.bottom, KozStoryInviteMetrics.avatarOverlap)
    }

    private var avatar: some View {
        Group {
            if let iconUIImage {
                Image(uiImage: iconUIImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(String(name.prefix(1)).uppercased())
                    .font(KozFont.display(max(12, KozStoryInviteMetrics.avatarSize * 0.42)))
                    .foregroundStyle(Koz.onEmber)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Koz.emberGradient)
            }
        }
        .frame(width: KozStoryInviteMetrics.avatarSize, height: KozStoryInviteMetrics.avatarSize)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color(hex: "FFB36B"), lineWidth: 3))
        .overlay(Circle().stroke(Color(hex: "1E1420").opacity(0.18), lineWidth: 1))
    }

    private var identityBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                memberDots
                Text("\(members) üye  ·  \(rooms) oda")
                    .font(KozFont.body(14, weight: .semibold))
                    .foregroundStyle(Color(hex: "1E1420"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(trimmedNote.isEmpty ? "Seni aramıza bekliyoruz" : trimmedNote)
                .font(KozFont.body(16, weight: .medium))
                .foregroundStyle(Color(hex: "4A2230"))
                .lineLimit(2)
            Text(name)
                .font(KozFont.display(34))
                .foregroundStyle(Color(hex: "1E1420"))
                .lineLimit(2)
                .minimumScaleFactor(0.55)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    private var memberDots: some View {
        let names = Array(memberNames.prefix(4))
        let colors = [Color(hex: "0C0F1B"), Color(hex: "FFF4E6"), Color(hex: "56B8EE"), Color(hex: "F5B544")]
        return HStack(spacing: -10) {
            ForEach(Array(names.enumerated()), id: \.offset) { index, member in
                Text(String(member.prefix(1)).uppercased())
                    .font(KozFont.body(11, weight: .bold))
                    .foregroundStyle(index == 1 ? Color(hex: "1E1420") : Color.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(colors[index % colors.count]))
                    .overlay(Circle().stroke(Color(hex: "FF9A72"), lineWidth: 2))
            }
        }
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

/// Full-screen story viewer preview used for simulator screenshots.
struct KozStoryInvitePreviewScreen: View {
    @EnvironmentObject var model: AppModel
    let withCover: Bool

    var body: some View {
        let alan = previewAlan
        let cover = withCover ? (model.displayedAlanCover(alan) ?? alan.coverJPEG) : nil
        ZStack {
            Color.black.ignoresSafeArea()
            KozStoryInviteCard(
                name: alan.name,
                members: alan.members.count,
                rooms: alan.chatRooms.isEmpty ? alan.rooms.count : alan.chatRooms.count,
                icon: alan.iconJPEG.flatMap { UIImage(data: $0) },
                coverImage: cover.flatMap { UIImage(data: $0) },
                coverJPEG: cover,
                iconJPEG: alan.iconJPEG,
                character: nil,
                tileAsset: nil,
                inviteCode: alan.inviteCode,
                inviteLink: model.alanShareLink(alan),
                memberNames: alan.members.map(\.displayName)
            )
            .aspectRatio(9.0 / 16.0, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 10) {
                HStack(spacing: 4) {
                    Capsule().fill(Color.white).frame(height: 3)
                }
                .padding(.horizontal, 12)
                HStack(spacing: 10) {
                    Circle().fill(Color(hex: "FFB36B")).frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Kaan")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("şimdi")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                Spacer()
                Button {} label: {
                        Text("Katıl")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: KozStoryInviteMetrics.joinButtonHeight)
                            .background(Color(hex: "C81E32"))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.85), lineWidth: 1.5))
                }
                .padding(.horizontal, 16)
                .accessibilityLabel("Alan'a katıl")
                HStack(spacing: 12) {
                    Text("Yanıtla")
                        .font(KozFont.body(14))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: KozStoryInviteMetrics.replyRowHeight)
                        .background(Capsule().fill(Koz.ink.opacity(0.55)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, KozStoryInviteMetrics.replyRowBottom)
            }
            .padding(.top, 10)
        }
    }

    private var previewAlan: KodeAlan {
        if let live = model.alanlar.first(where: { $0.name == "Kod Ekibi" }) ?? model.alanlar.first {
            return live
        }
        return KodeAlan(
            id: "preview-alan",
            name: "Kod Ekibi",
            detail: "",
            key: Data(),
            inviteCode: "kod123",
            members: [GroupMember(id: "preview", role: .admin, displayName: "Kaan")],
            rooms: [KodeAlanRoom(id: "room", name: "genel", kind: "text")],
            createdAt: Date()
        )
    }
}

/// Close-up of one sleeved Kaptan profile badge.
struct KaptanSleeveCloseupScreen: View {
    var body: some View {
        ZStack {
            Koz.ink.ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Kılıflı Tuş")
                    .font(KozFont.display(22))
                    .foregroundStyle(Koz.paper)
                SparkCharacterBadge(
                    character: .kaptan,
                    size: 168,
                    animated: false,
                    frameStyle: .kaptanPaperGoldYeni,
                    showsSavedScene: true,
                    level: 13
                )
                Text(SparkFrameStyle.kaptanPaperGoldYeni.title)
                    .font(KozFont.body(15, weight: .semibold))
                    .foregroundStyle(Koz.paper)
            }
        }
    }
}

/// Kaptan Tuş frame gallery used for simulator screenshots.
struct KaptanFrameScreenshotScreen: View {
    var body: some View {
        let frames = SparkFrameStyle.styles(for: .kaptan)
        ZStack {
            Koz.ink.ignoresSafeArea()
            VStack(spacing: 16) {
                Text("Kaptan Tuş çerçeveleri")
                    .font(KozFont.display(22))
                    .foregroundStyle(Koz.paper)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                    ForEach(frames) { frame in
                        VStack(spacing: 8) {
                            SparkCharacterBadge(
                                character: .kaptan,
                                size: 96,
                                animated: true,
                                frameStyle: frame,
                                showsSavedScene: true,
                                ozelPose: frame.poseTheme,
                                level: 13
                            )
                            Text(frame.title)
                                .font(KozFont.body(12, weight: .semibold))
                                .foregroundStyle(Koz.paper)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

/// Frame gallery used for simulator screenshots.
struct SparkFrameScreenshotScreen: View {
    private let samples: [(SparkCharacterID, SparkFrameStyle, Int)] = [
        (.duman, .dumanNightClaw, 1),
        (.mistik, .mistikHammock, 1),
        (.pera, .peraSwing, 1),
        (.kaptan, .kaptanHarborWave, 0),
        (.sakal, .sakalLantern, 1),
        (.lop, .lopNight, 1),
        (.minder, .minderWave, 1),
        (.duman, .dumanEmber, 0),
    ]

    var body: some View {
        ZStack {
            Koz.ink.ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Çerçeveler")
                    .font(KozFont.display(22))
                    .foregroundStyle(Koz.paper)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 18) {
                    ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                        VStack(spacing: 8) {
                            SparkCharacterBadge(
                                character: sample.0,
                                size: 108,
                                animated: true,
                                frameStyle: sample.1,
                                ozelPose: sample.2,
                                level: 13
                            )
                            Text(sample.1.title)
                                .font(KozFont.body(12, weight: .semibold))
                                .foregroundStyle(Koz.paper)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

/// Live avatar × cover pairs. Each card plays the pose and the cover together.
struct SparkCoverComboScreenshotScreen: View {
    @EnvironmentObject var model: AppModel

    private let pairs: [(SparkCharacterID, SparkProfileCoverStyle, Int)] = [
        (.duman, .peraSalincak, 1),
        (.pera, .dumanCanavar, 1),
        (.mistik, .kaptanHarbor, 1),
        (.kaptan, .mistikCosmos, 1),
        (.lop, .sakalGrove, 1),
        (.sakal, .lopLagoon, 0),
    ]

    var body: some View {
        ZStack {
            Koz.ink.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    Text("Avatar × kapak")
                        .font(KozFont.display(22))
                        .foregroundStyle(Koz.paper)
                    Text("Poz ve kapak birlikte oynar")
                        .font(KozFont.body(13, weight: .semibold))
                        .foregroundStyle(Koz.paper.opacity(0.7))
                    ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                        ZStack(alignment: .bottom) {
                            SparkProfileCoverView(style: pair.1, height: 132, animated: true, fadeToColor: Koz.ink)
                                .id(pair.1.rawValue)
                            SparkCharacterBadge(
                                character: pair.0,
                                size: 92,
                                animated: true,
                                frameStyle: model.profile.frameStyle(for: pair.0),
                                ozelPose: pair.2,
                                level: 13
                            )
                            .id("\(pair.0.rawValue)-\(pair.2)")
                            .offset(y: 28)
                        }
                        .frame(height: 168)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        Text("\(pair.0.displayName) · \(pair.1.title)")
                            .font(KozFont.body(12, weight: .semibold))
                            .foregroundStyle(Koz.paper)
                    }
                }
                .padding(16)
            }
        }
    }
}
