import SwiftUI
import UIKit
import KODECore

// MARK: - Profil yüzü

extension AppModel {
    /// Röle kimliği ya da farklı harf büyüklüğündeki kimlikleri yerel kişi kimliğine çevirir.
    func canonicalPersonID(_ id: String) -> String {
        if id == kodeID || id.isEmpty { return id }
        if contacts.contains(where: { $0.id == id }) || memberAvatarPreset[id] != nil { return id }
        let lower = id.lowercased()
        if lower == kodeID.lowercased() { return kodeID }
        if let contact = contacts.first(where: { $0.id.lowercased() == lower }) { return contact.id }
        guard lower.count == 64 else { return id }
        if lower == ownRelayIdentity { return kodeID }
        if let contact = contacts.first(where: { relayIdentity(for: $0.signingPub) == lower }) { return contact.id }
        for alan in alanlar {
            if let member = alan.members.first(where: { relayIdentity(for: $0.signingPub) == lower }) { return member.id }
        }
        for group in groups {
            if let member = group.members.first(where: { relayIdentity(for: $0.signingPub) == lower }) { return member.id }
        }
        return id
    }

    func profileFace(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> ProfileFace {
        let preset = avatarPreset(personID: personID, name: name, callIdentity: callIdentity)
        guard let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) else {
            return ProfileFace.resolved(preset: preset, choice: nil)
        }
        let choice: String?
        if resolved == kodeID {
            choice = profile.frontFace
        } else if let contact = contacts.first(where: { $0.id == resolved }) {
            choice = contact.frontFace ?? memberAvatarFace[resolved]
        } else {
            choice = memberAvatarFace[resolved]
        }
        return ProfileFace.resolved(preset: preset, choice: choice)
    }

    func canFlipProfileFace(personID: String?, name: String = "") -> Bool {
        ProfileFace.canFlip(preset: avatarPreset(personID: personID, name: name))
    }

    var ownProfileFace: ProfileFace { profileFace(personID: kodeID) }

    func setOwnProfileFace(_ face: ProfileFace) {
        guard canFlipProfileFace(personID: kodeID), face != ownProfileFace else { return }
        KODEHaptics.selection()
        updateProfile { $0.frontFace = face.rawValue }
    }

    func profilePhotoSeed(personID: String?, name: String = "", callIdentity: String? = nil) -> String {
        resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) ?? personID ?? callIdentity ?? name
    }

    func memberPresence(_ memberID: String) -> PresenceStatus? {
        if memberID == kodeID { return profile.presence }
        guard let contact = contacts.first(where: { $0.id == memberID }), !contact.aboutHidden else { return nil }
        return contact.displayedPresence
    }
}

/// Profil fotoğrafı yüzü: özel fotoğraf ya da kişiye özel varsayılan.
struct ProfilePhotoFace: View {
    @EnvironmentObject var model: AppModel
    let personID: String?
    var name: String = ""
    var size: CGFloat

    var body: some View {
        Group {
            if let image = model.avatarImage(personID: personID, name: name) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                KODEDefaultProfilePhoto(seed: model.profilePhotoSeed(personID: personID, name: name))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Koz.emberGradient, lineWidth: max(2, size * 0.03)))
    }
}

/// Tek dokunuşla öne çıkan yüzü seçer.
struct ProfileFaceToggle: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if model.canFlipProfileFace(personID: model.kodeID) {
            let face = model.ownProfileFace
            HStack(spacing: 4) {
                Text("Öne çıkan")
                    .font(KozFont.body(11.5, weight: .semibold, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
                    .padding(.horizontal, 8)
                option(.avatar, title: "Avatar", icon: "sparkles", selected: face == .avatar)
                option(.photo, title: "Fotoğraf", icon: "photo", selected: face == .photo)
            }
            .padding(3)
            .background(Capsule().fill(Koz.layer))
            .overlay(Capsule().stroke(Koz.line, lineWidth: 1))
        }
    }

    private func option(_ face: ProfileFace, title: String, icon: String, selected: Bool) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                model.setOwnProfileFace(face)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
                Text(title).font(KozFont.body(12, weight: .bold, relativeTo: .caption))
            }
            .foregroundStyle(selected ? Koz.onEmber : Koz.paper)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background {
                if selected { Capsule().fill(Koz.emberGradient) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Öne çıkan: \(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Durum

/// Durum simgesi ve yazısı.
struct PresenceLabel: View {
    let status: PresenceStatus
    var text: String? = nil
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 5) {
            PresenceDot(status: status, size: max(10, size))
            Text(text ?? status.pillLabel)
                .font(KozFont.body(size, weight: .medium, relativeTo: .caption))
                .foregroundStyle(status.semanticColor)
                .lineLimit(1)
        }
    }
}

struct MemberPresenceBadge: View {
    @EnvironmentObject var model: AppModel
    let memberID: String
    var size: CGFloat = 12

    var body: some View {
        let tick = model.presenceClock
        Group {
            if let status = model.memberPresence(memberID) {
                PresenceDot(status: status, size: size)
                    .padding(2)
                    .background(Circle().fill(Koz.ink))
            }
        }
        .id(tick)
    }
}

// MARK: - Oda simgesi

/// Köz tarzı oda simgesi: kat izli kapı ve içinde küçük köz.
struct KozRoomGlyph: View {
    var size: CGFloat = 13
    var active = false

    var body: some View {
        Canvas { ctx, canvas in
            let s = min(canvas.width, canvas.height)
            let lw = max(1.2, s * 0.13)
            let rect = CGRect(x: s * 0.14, y: s * 0.1, width: s * 0.72, height: s * 0.8)
            let door = UnevenRoundedRectangle(
                topLeadingRadius: s * 0.36,
                bottomLeadingRadius: s * 0.06,
                bottomTrailingRadius: s * 0.22,
                topTrailingRadius: s * 0.36,
                style: .continuous
            ).path(in: rect)
            let shading: GraphicsContext.Shading = active
                ? .linearGradient(Gradient(colors: [Koz.apricot, Koz.ember]), startPoint: .zero, endPoint: CGPoint(x: s, y: s))
                : .color(Koz.dim)
            ctx.stroke(door, with: shading, lineWidth: lw)
            let r = s * 0.12
            ctx.fill(Path(ellipseIn: CGRect(x: s * 0.5 - r, y: s * 0.56 - r, width: r * 2, height: r * 2)), with: shading)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Klavye

struct KozChatKeyboardDismiss: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.interactively)
            .background(ChatKeyboardDismissTap())
    }
}

/// Tapping empty chat space dismisses the keyboard. Buttons, links, and message
/// gestures keep their own touches because the recognizer does not cancel them.
private struct ChatKeyboardDismissTap: UIViewRepresentable {
    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.attach()
    }

    final class ProbeView: UIView, UIGestureRecognizerDelegate {
        private weak var scrollView: UIScrollView?
        private var tap: UITapGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }

        func attach() {
            guard window != nil, let found = findScrollView() else { return }
            if found !== scrollView {
                if let tap, let scrollView {
                    scrollView.removeGestureRecognizer(tap)
                }
                let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
                recognizer.cancelsTouchesInView = false
                recognizer.delegate = self
                found.addGestureRecognizer(recognizer)
                tap = recognizer
                scrollView = found
            }
        }

        @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let scrollView else { return }
            let point = recognizer.location(in: scrollView)
            var node = scrollView.hitTest(point, with: nil)
            while let current = node {
                if current is UIControl || current is UITextView || current is UITextField { return }
                node = current.superview
            }
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        private func findScrollView() -> UIScrollView? {
            var node: UIView? = self
            while let current = node {
                if let scroll = current as? UIScrollView, scroll.bounds.height > 40 { return scroll }
                node = current.superview
            }
            return nil
        }
    }
}

extension View {
    /// Sohbet listesine dokununca ya da sürükleyince klavyeyi kapatır.
    func kozChatKeyboardDismiss() -> some View {
        modifier(KozChatKeyboardDismiss())
    }
}

// MARK: - Ortak yüzey

/// Başlık, sabit mesaj ve yazma alanının paylaştığı tek yüzey.
struct KozChromeSurface: View {
    var edge: VerticalEdge

    var body: some View {
        Koz.surface.opacity(KozLayout.chromeOpacity)
            .background(.ultraThinMaterial)
            .overlay(alignment: edge == .top ? .bottom : .top) {
                LinearGradient(
                    colors: [Koz.line.opacity(0.2), Koz.ember.opacity(0.28), Koz.line.opacity(0.2)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 1)
            }
            .ignoresSafeArea(edges: edge == .top ? .top : .bottom)
            .allowsHitTesting(false)
    }
}

extension View {
    func kozChrome(_ edge: VerticalEdge) -> some View {
        background(KozChromeSurface(edge: edge))
    }
}

/// Gönderilemeyen mesaj uyarısı.
struct KozRetryButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "arrow.clockwise").font(.system(size: 9, weight: .bold))
                Text("Tekrar dene").font(KozFont.body(11, weight: .semibold, relativeTo: .caption2))
            }
            .foregroundStyle(Koz.danger)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Koz.danger.opacity(0.14)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}

// MARK: - Canlı Masa yuvası

/// Klavye açıkken geniş masa kartını kompakt çubuğa indirir.
struct KozMasaDock<Expanded: View, Compact: View>: View {
    let expanded: Bool
    @ViewBuilder var full: () -> Expanded
    @ViewBuilder var compact: () -> Compact
    @ObservedObject private var keyboard = KODEKeyboardGate.shared
    @Environment(\.alanKodiCommandListOpen) private var commandListOpen

    init(expanded: Bool, @ViewBuilder full: @escaping () -> Expanded, @ViewBuilder compact: @escaping () -> Compact) {
        self.expanded = expanded
        self.full = full
        self.compact = compact
    }

    var body: some View {
        Group {
            if expanded && !keyboard.isOpen && !commandListOpen { full() } else { compact() }
        }
        .frame(maxHeight: expanded && !keyboard.isOpen && !commandListOpen ? 320 : nil)
        .clipped()
    }
}

// MARK: - Spark sekmesi

struct KozSparkGlyph: View {
    var size: CGFloat = 22
    var active = true

    var body: some View {
        SparkEmblemView(size: size, animated: false, showHalo: false)
            .opacity(active ? 1 : 0.72)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct KozSparkTabIcon: View {
    let active: Bool
    let balance: Int

    var body: some View {
        HStack(spacing: 3) {
            KozSparkGlyph(size: 21, active: active)
            Text(balance > 999 ? "999+" : "\(balance)")
                .font(KozFont.mono(10, weight: .semibold))
                .foregroundStyle(Koz.spark)
                .lineLimit(1)
                .padding(.horizontal, 4)
                .frame(minWidth: 18, minHeight: 16)
                .background(Capsule().fill(Koz.spark.opacity(0.14)))
                .fixedSize()
        }
        .accessibilityLabel("Spark bakiyesi \(balance)")
    }
}

struct KozSparkCounterHeader: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            KozSparkGlyph(size: 26)
                .frame(width: 38, height: 38)
                .background(Koz.fold(12, sharp: 4).fill(Koz.spark.opacity(0.16)))
            VStack(alignment: .leading, spacing: 0) {
                Text("Spark bakiyen")
                    .font(KozFont.body(11, weight: .semibold, relativeTo: .caption2))
                    .foregroundStyle(Koz.muted)
                Text(SparkPoints.displayText(fifths: model.sparkBalanceFifths))
                    .font(KozFont.display(24))
                    .foregroundStyle(Koz.spark)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.3), value: model.sparkBalanceFifths)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            HStack(spacing: 4) {
                Image(systemName: "bag.fill").font(.system(size: 10, weight: .bold))
                Text("Mağaza").font(KozFont.body(12, weight: .bold, relativeTo: .caption))
            }
            .foregroundStyle(Koz.onEmber)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(Koz.emberGradient))
        }
        .contentShape(Rectangle())
    }
}

/// Hikâye halkası içindeki KODE World simgesi.
struct KODEWorldStoryRing: View {
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                Circle()
                    .trim(from: CGFloat(i) * 0.25 + 0.03, to: CGFloat(i + 1) * 0.25 - 0.03)
                    .stroke(Koz.emberGradient, style: StrokeStyle(lineWidth: max(1.3, size * 0.1), lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .padding(size * 0.05)
            KODEWorldIcon(size: size * 0.72)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Hikâye davet kartı düğmesi

struct StoryInviteHotspotButton: View {
    let hotspot: StoryInviteHotspot
    let imageSize: CGSize
    let fill: Bool
    var action: () -> Void

    var body: some View {
        GeometryReader { geo in
            let sx = geo.size.width / max(1, imageSize.width)
            let sy = geo.size.height / max(1, imageSize.height)
            let scale = fill ? max(sx, sy) : min(sx, sy)
            let w = imageSize.width * scale
            let h = imageSize.height * scale
            let unit = w / 360
            Button {
                KODEHaptics.tap()
                action()
            } label: {
                Color.clear
                    .frame(width: 270 * unit, height: max(44, 52 * unit))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .position(
                x: (geo.size.width - w) / 2 + w * CGFloat(hotspot.x),
                y: (geo.size.height - h) / 2 + h * CGFloat(hotspot.y)
            )
            .accessibilityLabel("Alan'a zıpla")
        }
    }
}

// MARK: - Spark paket detayı

struct SparkPackDetailSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let character: SparkCharacterID
    let busy: Bool
    let playingRingtone: Bool
    var onRingtone: () -> Void
    var onBuy: () -> Void
    var onStudio: () -> Void
    @State private var burst: NudgeBurstState?

    private var motion: Bool { !model.pausesAmbientMotion }
    private var tint: Color { character.primaryColor }

    var body: some View {
        let frames = SparkFrameStyle.styles(for: character)
        let cards = SparkInviteCardStyle.styles(for: character)
        let stickers = SparkSticker.all(for: character)
        let poses = OzelSparkPose.all(for: character)
        let cover = character.defaultProfileCoverStyle
        let wallpaper = character.defaultCallWallpaperStyle
        ZStack {
            KozBackdrop()
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header(cover)
                        section("Paket içeriği", icon: "shippingbox.fill") {
                            Text(character.bundleDetail)
                                .font(KozFont.body(13.5))
                                .foregroundStyle(Koz.paper)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !poses.isEmpty {
                            section("\(poses.count)× profil pozu", icon: "person.crop.square") {
                                HStack(spacing: 8) {
                                    ForEach(poses) { pose in
                                        VStack(spacing: 6) {
                                            Image(pose.fullAsset)
                                                .resizable()
                                                .scaledToFit()
                                                .sakalLife(pose.fullAsset)
                                                .frame(height: 96)
                                            Text(pose.title)
                                                .font(KozFont.body(11, weight: .semibold, relativeTo: .caption2))
                                                .foregroundStyle(Koz.paper)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.7)
                                        }
                                        .padding(8)
                                        .frame(maxWidth: .infinity)
                                        .background(Koz.fold(14, sharp: 5).fill(Koz.layer))
                                    }
                                }
                                if let hint = character.ozelTapEffectLabel {
                                    Text(hint).font(KozFont.body(12, relativeTo: .caption)).foregroundStyle(Koz.muted)
                                }
                            }
                        }
                        section("Profil kapağı · \(cover.title)", icon: "photo.fill") {
                            SparkProfileCoverView(style: cover, height: coverPreviewHeight(cover), animated: motion, fadeToColor: Koz.surface, fit: true)
                                .clipShape(Koz.fold(14, sharp: 5))
                            Text(cover.subtitle).font(KozFont.body(12, relativeTo: .caption)).foregroundStyle(Koz.muted)
                        }
                        section("\(frames.count)× çerçeve", icon: "circle.dashed") {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 10) {
                                ForEach(frames) { frame in
                                    VStack(spacing: 6) {
                                        SparkCharacterBadge(character: character, size: 60, animated: false, interactive: false, frameStyle: frame, ozelPose: frames.firstIndex(of: frame))
                                        Text(frame.title)
                                            .font(KozFont.body(11, weight: .semibold, relativeTo: .caption2))
                                            .foregroundStyle(Koz.paper)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                    }
                                    .padding(.vertical, 8)
                                    .frame(maxWidth: .infinity)
                                    .background(Koz.fold(14, sharp: 5).fill(Koz.layer))
                                }
                            }
                        }
                        section("\(stickers.count)× çıkartma", icon: "face.smiling.inverse") {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                                ForEach(stickers) { sticker in
                                    VStack(spacing: 3) {
                                        Image(sticker.assetName)
                                            .resizable()
                                            .scaledToFit()
                                            .sakalLife(sticker.assetName)
                                            .frame(height: 48)
                                        Text(sticker.caption)
                                            .font(KozFont.body(9, weight: .medium, relativeTo: .caption2))
                                            .foregroundStyle(Koz.muted)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                    }
                                    .padding(4)
                                    .frame(maxWidth: .infinity)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Koz.layer))
                                }
                            }
                        }
                        section("\(cards.count)× davet kartı çerçevesi", icon: "rectangle.stack.fill") {
                            ForEach(cards) { style in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(style.title)
                                        .font(KozFont.body(12, weight: .semibold, relativeTo: .caption))
                                        .foregroundStyle(Koz.muted)
                                    InviteCard(
                                        title: "KODE Alanı",
                                        detail: "12/\(KodeLimits.alanMembersMax) üye",
                                        initial: "K",
                                        mistikAvatar: character == .mistik,
                                        mistikFrameStyle: MistikFrameStyle.resolved(character.defaultFrameStyle.rawValue),
                                        cardStyle: MistikInviteCardStyle.resolved(style.rawValue),
                                        sparkAvatarCharacter: character,
                                        sparkFrameStyle: character.defaultFrameStyle,
                                        sparkCardStyle: style,
                                        statusText: "Yanıt bekleniyor",
                                        showsActions: false
                                    )
                                }
                            }
                        }
                        section("Alan arması", icon: "shield.lefthalf.filled") {
                            HStack(spacing: 12) {
                                SparkAlanEmblemBadge(character: character, size: 64, animated: motion)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(character.alanEmblemTitle)
                                        .font(KozFont.body(14, weight: .bold))
                                        .foregroundStyle(Koz.paper)
                                    Text("Alanların için hareketli arma.")
                                        .font(KozFont.body(12, relativeTo: .caption))
                                        .foregroundStyle(Koz.muted)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                        section("Arama sahnesi ve duvar kâğıdı", icon: "phone.fill") {
                            Image(wallpaper.assetName)
                                .resizable()
                                .scaledToFit()
                                .sakalLife(wallpaper.assetName)
                                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                                .frame(maxHeight: 360)
                                .frame(maxWidth: .infinity)
                                .background(Koz.ink)
                                .clipShape(Koz.fold(14, sharp: 5))
                            Text(wallpaper.title).font(KozFont.body(12, relativeTo: .caption)).foregroundStyle(Koz.muted)
                        }
                        section("Zil sesi", icon: "music.note") {
                            KozButton(title: playingRingtone ? "Durdur" : "Zil sesini dinle", icon: playingRingtone ? "stop.fill" : "play.fill", ghost: true, expand: true, action: onRingtone)
                        }
                        section("Lightning şovu ⚡", icon: "bolt.fill") {
                            HStack(spacing: 12) {
                                SparkVibrationIcon(character: character, side: 44)
                                KozButton(title: "Lightning'i önizle", icon: "bolt.fill", ghost: true, expand: true) {
                                    model.haptics.sparkCharacterNudgeBurst(character)
                                    model.haptics.playSparkCharacterNudgeSound(character)
                                    model.haptics.playThunder(underlay: true)
                                    model.haptics.thunderStrikes()
                                    let next = NudgeBurstState(contactID: model.kodeID, name: model.ownFeedAuthorName(), trigger: (burst?.trigger ?? 0) + 1, spark: true, mistik: character == .mistik, sparkCharacter: character, received: false)
                                    burst = next
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.55) {
                                        if burst?.trigger == next.trigger { burst = nil }
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                footer
            }
            if let burst {
                ZStack {
                    NudgeBurstOverlay(burst: burst)
                    LightningStormOverlay(burst: burst, calmParticles: model.pausesAmbientMotion)
                }
                .id(burst.trigger)
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            KCloseButton { dismiss() }.padding(14)
        }
        .presentationDragIndicator(.visible)
    }

    private func coverPreviewHeight(_ cover: SparkProfileCoverStyle) -> CGFloat {
        cover == .yankiMirror ? 190 * (1080.0 / 1179.0) : 190
    }

    private func header(_ cover: SparkProfileCoverStyle) -> some View {
        VStack(spacing: 8) {
            SparkHeroProfileAvatar(character: character, frameStyle: character.defaultFrameStyle, size: 120, animated: motion, interactive: true)
            HStack(spacing: 8) {
                Text(character.displayName)
                    .font(KozFont.display(24))
                    .foregroundStyle(Koz.paper)
                if let rarity = character.rarityLabel {
                    Text(rarity)
                        .font(KozFont.mono(10, weight: .semibold))
                        .foregroundStyle(Koz.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(character.isOzel ? Koz.teal : Koz.spark))
                }
            }
            Text(character.tagline)
                .font(KozFont.body(13, weight: .medium))
                .foregroundStyle(tint)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func section<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(tint)
                Text(title).font(KozFont.heading(15)).foregroundStyle(Koz.paper).lineLimit(1).minimumScaleFactor(0.8)
            }
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Koz.fold(20, sharp: 6).fill(Koz.surface))
        .overlay(Koz.fold(20, sharp: 6).stroke(tint.opacity(0.3), lineWidth: 1))
    }

    private var footer: some View {
        let itemID = character.storeItemID
        let owned = model.ownsSparkCharacter(character)
        let price = model.sparkCatalog.first(where: { $0.id == itemID })?.price ?? character.price
        let canAfford = model.sparkCount >= price
        return VStack(spacing: 8) {
            if owned {
                KozButton(title: "Stüdyoda Özelleştir", icon: "slider.horizontal.3", expand: true, action: onStudio)
            } else {
                KozButton(title: canAfford ? "\(price) Spark ile Al" : "\(price) Spark Gerekli", icon: "sparkles", expand: true, action: onBuy)
                    .disabled(busy || !canAfford)
                    .opacity(canAfford ? 1 : 0.6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .kozChrome(.bottom)
    }
}

// MARK: - Seviye amblemi

struct KozLevelBadge: View {
    let level: Int
    var size: CGFloat = 40
    /// Spark avatar açıkken amblem o karakterin paletini ve motifini alır. Yoksa mevcut amblem kalır.
    var character: SparkCharacterID? = nil
    var animated: Bool = true
    /// Home-screen badges keep fixed colors. Theme tokens must not recolor them.
    var themeIndependent: Bool = false

    private var tier: LevelBadgeTier { LevelBadgeTier.tier(for: level) }

    private var colors: [Color] {
        if let character {
            let accents = character.accentColors
            switch tier {
            case .ember, .spark:
                return [accents[0], accents[min(1, accents.count - 1)]]
            case .bronze, .silver:
                return accents
            case .gold, .legend:
                return accents + [Color(hex: "FFE7A8")]
            }
        }
        switch tier {
        case .ember: return [Color(hex: "C9B8A6"), Color(hex: "8C7A6B")]
        case .spark: return themeIndependent ? [Color(hex: "FFB36B"), Color(hex: "FF7A6B")] : [Koz.apricot, Koz.ember]
        case .bronze: return [Color(hex: "F0B27A"), Color(hex: "A8622E")]
        case .silver: return themeIndependent ? [Color(hex: "E8F4FF"), Color(hex: "56B8EE")] : [Color(hex: "E8F4FF"), Koz.water]
        case .gold: return themeIndependent ? [Color(hex: "FFE7A8"), Color(hex: "F5B544"), Color(hex: "D98A1F")] : [Color(hex: "FFE7A8"), Koz.spark, Color(hex: "D98A1F")]
        case .legend: return themeIndependent ? [Color(hex: "FFE7A8"), Color(hex: "FF7A6B"), Color(hex: "9B8CFF"), Color(hex: "2DD4BF")] : [Color(hex: "FFE7A8"), Koz.ember, Color(hex: "9B8CFF"), Koz.teal]
        }
    }

    var body: some View {
        let rank = tier.rawValue
        let metal = LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        let shape = CharacterLevelBadgeShape(character: character)
        let compact = size <= 20
        let motion = animated && character != nil && rank >= 1 && !compact
        TimelineView(.animation(minimumInterval: motion ? 1.0 / 24.0 : 10, paused: !motion)) { timeline in
            let t = motion ? timeline.date.timeIntervalSinceReferenceDate : 0
            let pulse = motion ? (0.5 + 0.5 * sin(t * (rank >= 4 ? 2.4 : 1.6))) : 0.35
            ZStack {
                if rank >= 3 && !compact {
                    ForEach([-1.0, 1.0], id: \.self) { side in
                        Group {
                            if let character {
                                SparkLevelMotif(character: character, rank: rank, phase: t)
                                    .frame(width: size * 0.36, height: size * 0.36)
                            } else {
                                SparkEmblemShape()
                                    .fill(metal)
                                    .frame(width: size * 0.34, height: size * 0.34)
                            }
                        }
                        .offset(x: CGFloat(side) * size * 0.66)
                        .opacity(0.75 + 0.25 * pulse)
                    }
                }
                shape
                    .fill(themeIndependent ? Color(hex: "12141C") : Koz.ink)
                    .overlay(shape.fill(colors[0].opacity(0.10 + Double(rank) * 0.03 + (character == nil ? 0 : 0.06 * pulse))))
                    .overlay(shape.stroke(metal, lineWidth: 2 + CGFloat(rank) * 0.35))
                    .overlay {
                        if rank >= 2 {
                            shape.inset(by: 3.5).stroke(colors[0].opacity(0.45), lineWidth: 0.8)
                        }
                    }
                    .overlay {
                        if let character, rank >= 4 {
                            shape.inset(by: 1.2)
                                .stroke(colors[min(1, colors.count - 1)].opacity(0.35 + 0.35 * pulse), lineWidth: 1.1)
                        }
                    }
                    .frame(width: size * (character == nil ? 1.18 : 1.28), height: size * (character == nil ? 0.86 : 0.96))
                    .overlay {
                        if let character, !compact {
                            SparkLevelMotif(character: character, rank: max(rank, 1), phase: t)
                                .frame(width: size * 0.42, height: size * 0.42)
                                .offset(x: size * 0.62, y: -size * 0.28)
                        }
                    }
                Text("\(level)")
                    .font(.system(size: compact ? max(11, size * 0.78) : size * 0.52, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.black.opacity(0.55), radius: 0.6, y: 0.4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: size * (character == nil || compact ? 1.05 : 1.12))
                if rank >= 4 && !compact {
                    Image(systemName: rank >= 5 ? "crown.fill" : "star.fill")
                        .font(.system(size: size * 0.28, weight: .bold))
                        .foregroundStyle(metal)
                        .offset(y: -size * 0.5)
                        .shadow(color: colors[0].opacity(character == nil ? 0 : 0.55 * pulse), radius: character == nil ? 0 : 4)
                }
                if let character, rank >= 5, !compact {
                    SparkLevelMotif(character: character, rank: rank, phase: t + 0.8)
                        .frame(width: size * 0.22, height: size * 0.22)
                        .offset(x: size * 0.52, y: -size * 0.42)
                        .opacity(0.9)
                }
            }
            .frame(width: size * 1.7, height: size * 1.1)
            .shadow(
                color: colors[colors.count - 1].opacity(rank == 0 ? 0 : 0.25 + Double(rank) * 0.1 + (character == nil ? 0 : 0.18 * pulse)),
                radius: CGFloat(rank) * 2.2 + (character == nil ? 0 : CGFloat(pulse) * 2)
            )
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let base = "Seviye \(level), \(ProfileLevelCalculator.title(for: level))"
        if let character { return "\(base), \(character.displayName)" }
        return base
    }
}

/// Her karakterin seviye rozeti ayrı bir siluet kullanır.
private struct CharacterLevelBadgeShape: InsettableShape {
    var character: SparkCharacterID?
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        switch character {
        case .kaptan:
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.28))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.minY + rect.height * 0.28))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - rect.height * 0.18))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - rect.height * 0.18))
            path.closeSubpath()
            return path
        case .yanki:
            return Path(ellipseIn: rect)
        case .lop:
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.midY), control1: CGPoint(x: rect.maxX, y: rect.minY), control2: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.2))
            path.addCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control1: CGPoint(x: rect.maxX, y: rect.maxY), control2: CGPoint(x: rect.midX + rect.width * 0.2, y: rect.maxY))
            path.addCurve(to: CGPoint(x: rect.minX, y: rect.midY), control1: CGPoint(x: rect.minX, y: rect.maxY), control2: CGPoint(x: rect.minX, y: rect.maxY))
            path.addCurve(to: CGPoint(x: rect.midX, y: rect.minY), control1: CGPoint(x: rect.minX, y: rect.minY), control2: CGPoint(x: rect.midX - rect.width * 0.15, y: rect.minY))
            return path
        case .minder:
            return Path(roundedRect: rect, cornerRadius: rect.height * 0.42)
        case .sakal:
            var path = Path(ellipseIn: rect.insetBy(dx: rect.width * 0.04, dy: rect.height * 0.12))
            path.addEllipse(in: CGRect(x: rect.midX - rect.width * 0.12, y: rect.minY, width: rect.width * 0.24, height: rect.height * 0.22))
            return path
        case .mistik:
            var path = Path()
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let outer = min(rect.width, rect.height) * 0.5
            let inner = outer * 0.46
            for index in 0..<8 {
                let angle = Double(index) * .pi / 4 - .pi / 2
                let radius = index.isMultiple(of: 2) ? outer : inner
                let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            return path
        case .duman:
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY + rect.height * 0.08), control: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.18))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.08), control: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.18))
            return path
        case .pera:
            var path = Path()
            path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) * 0.48, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
            path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) * 0.48, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            path.closeSubpath()
            return path
        case nil:
            return Koz.fold(rect.height * 0.34, sharp: rect.height * 0.1).path(in: rect)
        }
    }

    func inset(by amount: CGFloat) -> CharacterLevelBadgeShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Paket motifleri. Hepsi SwiftUI çizimi; yeni görsel yok.
private struct SparkLevelMotif: View {
    let character: SparkCharacterID
    let rank: Int
    let phase: Double

    var body: some View {
        Canvas { context, canvas in
            let rect = CGRect(origin: .zero, size: canvas)
            let colors = character.accentColors
            let primary = colors[0]
            let secondary = colors[min(1, colors.count - 1)]
            switch character {
            case .kaptan:
                drawKaptan(context: &context, rect: rect, primary: primary, secondary: secondary)
            case .yanki:
                drawYanki(context: &context, rect: rect, primary: primary, secondary: secondary)
            case .lop:
                drawLop(context: &context, rect: rect, primary: primary, secondary: secondary)
            case .minder:
                drawMinder(context: &context, rect: rect, primary: primary, secondary: secondary)
            case .sakal:
                drawSakal(context: &context, rect: rect, primary: primary, secondary: secondary)
            case .mistik:
                drawMistik(context: &context, rect: rect, primary: primary, secondary: secondary)
            case .duman:
                drawDuman(context: &context, rect: rect, primary: primary, secondary: secondary)
            case .pera:
                drawPera(context: &context, rect: rect, primary: primary, secondary: secondary)
            }
        }
        .accessibilityHidden(true)
    }

    private func drawKaptan(context: inout GraphicsContext, rect: CGRect, primary: Color, secondary: Color) {
        let w = rect.width
        let h = rect.height
        var boat = Path()
        boat.move(to: CGPoint(x: w * 0.12, y: h * 0.62))
        boat.addLine(to: CGPoint(x: w * 0.88, y: h * 0.62))
        boat.addLine(to: CGPoint(x: w * 0.72, y: h * 0.86))
        boat.addLine(to: CGPoint(x: w * 0.28, y: h * 0.86))
        boat.closeSubpath()
        context.fill(boat, with: .color(primary))
        var sail = Path()
        sail.move(to: CGPoint(x: w * 0.50, y: h * 0.16))
        sail.addLine(to: CGPoint(x: w * 0.50, y: h * 0.60))
        sail.addLine(to: CGPoint(x: w * 0.78, y: h * 0.60))
        sail.closeSubpath()
        context.fill(sail, with: .color(secondary.opacity(0.95)))
        if rank >= 2 {
            let keyW = w * 0.10
            for i in 0..<3 {
                let key = CGRect(x: w * 0.16 + CGFloat(i) * keyW * 1.15, y: h * 0.40, width: keyW, height: h * 0.16)
                context.fill(Path(roundedRect: key, cornerRadius: 1), with: .color(i == 1 ? secondary : Color.white.opacity(0.9)))
            }
        }
    }

    private func drawYanki(context: inout GraphicsContext, rect: CGRect, primary: Color, secondary: Color) {
        let rings = rank >= 4 ? 3 : (rank >= 2 ? 2 : 1)
        let drift = CGFloat(sin(phase * 1.8)) * rect.width * 0.03
        for i in 0..<rings {
            let inset = rect.width * (0.12 + CGFloat(i) * 0.16)
            let ring = rect.insetBy(dx: inset, dy: inset).offsetBy(dx: drift, dy: 0)
            context.stroke(Path(ellipseIn: ring), with: .color((i == 1 ? secondary : primary).opacity(0.95 - Double(i) * 0.18)), lineWidth: max(1, rect.width * 0.07))
        }
    }

    private func drawLop(context: inout GraphicsContext, rect: CGRect, primary: Color, secondary: Color) {
        var curl = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        curl.move(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.midY))
        curl.addCurve(
            to: CGPoint(x: rect.maxX - rect.width * 0.16, y: rect.midY + rect.height * 0.08),
            control1: CGPoint(x: rect.minX, y: rect.minY),
            control2: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        context.stroke(curl, with: .color(primary), style: StrokeStyle(lineWidth: max(1.4, rect.width * 0.12), lineCap: .round))
        if rank >= 2 {
            context.fill(Path(ellipseIn: CGRect(x: c.x - rect.width * 0.08, y: c.y - rect.height * 0.08, width: rect.width * 0.16, height: rect.height * 0.16)), with: .color(secondary))
        }
        if rank >= 4 {
            var branch = Path()
            branch.move(to: CGPoint(x: rect.midX, y: rect.midY))
            branch.addQuadCurve(to: CGPoint(x: rect.maxX - 2, y: rect.minY + 3), control: CGPoint(x: rect.maxX, y: rect.midY))
            context.stroke(branch, with: .color(secondary.opacity(0.9)), style: StrokeStyle(lineWidth: max(1, rect.width * 0.07), lineCap: .round))
        }
    }

    private func drawMinder(context: inout GraphicsContext, rect: CGRect, primary: Color, secondary: Color) {
        let sole = CGRect(x: rect.midX - rect.width * 0.18, y: rect.midY - rect.height * 0.06, width: rect.width * 0.36, height: rect.height * 0.46)
        context.fill(Path(ellipseIn: sole), with: .color(primary))
        let toes = rank >= 3 ? 4 : 3
        for i in 0..<toes {
            let x = rect.minX + rect.width * (0.22 + CGFloat(i) * 0.16)
            let toe = CGRect(x: x, y: rect.minY + rect.height * 0.16, width: rect.width * 0.13, height: rect.height * 0.16)
            context.fill(Path(ellipseIn: toe), with: .color(i == 1 ? secondary : primary.opacity(0.9)))
        }
    }

    private func drawSakal(context: inout GraphicsContext, rect: CGRect, primary: Color, secondary: Color) {
        let fruit = CGRect(x: rect.midX - rect.width * 0.28, y: rect.midY - rect.height * 0.08, width: rect.width * 0.56, height: rect.height * 0.50)
        context.fill(Path(ellipseIn: fruit), with: .color(primary))
        context.fill(Path(ellipseIn: CGRect(x: rect.midX - rect.width * 0.06, y: fruit.minY - rect.height * 0.08, width: rect.width * 0.16, height: rect.height * 0.12)), with: .color(secondary))
        if rank >= 2 {
            var steam = Path()
            let sway = CGFloat(sin(phase * 2.1)) * rect.width * 0.04
            steam.move(to: CGPoint(x: rect.midX + sway, y: fruit.minY - 1))
            steam.addCurve(
                to: CGPoint(x: rect.midX - sway, y: rect.minY + 1),
                control1: CGPoint(x: rect.midX + rect.width * 0.16, y: rect.midY - rect.height * 0.18),
                control2: CGPoint(x: rect.midX - rect.width * 0.14, y: rect.minY + rect.height * 0.16)
            )
            context.stroke(steam, with: .color(Color.white.opacity(0.85)), style: StrokeStyle(lineWidth: max(1, rect.width * 0.06), lineCap: .round))
        }
    }

    private func drawMistik(context: inout GraphicsContext, rect: CGRect, primary: Color, secondary: Color) {
        var star = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let outer = rect.width * 0.42
        let inner = rect.width * 0.16
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4 - .pi / 2
            let radius = i.isMultiple(of: 2) ? outer : inner
            let point = CGPoint(x: c.x + CGFloat(cos(angle)) * radius, y: c.y + CGFloat(sin(angle)) * radius)
            if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
        }
        star.closeSubpath()
        context.fill(star, with: .color(primary))
        if rank >= 3 {
            context.fill(Path(ellipseIn: CGRect(x: c.x - inner * 0.45, y: c.y - inner * 0.45, width: inner * 0.9, height: inner * 0.9)), with: .color(secondary))
        }
    }

    private func drawDuman(context: inout GraphicsContext, rect: CGRect, primary: Color, secondary: Color) {
        var stick = Path()
        stick.move(to: CGPoint(x: rect.midX, y: rect.maxY - 1))
        stick.addLine(to: CGPoint(x: rect.midX, y: rect.midY))
        context.stroke(stick, with: .color(Color(hex: "F3E8D8")), style: StrokeStyle(lineWidth: max(1.2, rect.width * 0.08), lineCap: .round))
        var flame = Path()
        flame.move(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.08))
        flame.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.midY + 1), control: CGPoint(x: rect.maxX - 1, y: rect.midY - rect.height * 0.05))
        flame.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.08), control: CGPoint(x: rect.minX + 1, y: rect.midY - rect.height * 0.05))
        context.fill(flame, with: .color(primary))
        if rank >= 2 {
            var smoke = Path()
            smoke.move(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.2))
            smoke.addCurve(
                to: CGPoint(x: rect.maxX - 2, y: rect.minY + 1),
                control1: CGPoint(x: rect.midX + rect.width * 0.2, y: rect.minY),
                control2: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.22)
            )
            context.stroke(smoke, with: .color(secondary.opacity(0.9)), style: StrokeStyle(lineWidth: max(1, rect.width * 0.06), lineCap: .round))
        }
    }

    private func drawPera(context: inout GraphicsContext, rect: CGRect, primary: Color, secondary: Color) {
        var left = Path()
        left.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width * 0.34, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
        left.closeSubpath()
        context.fill(left, with: .color(primary))
        var right = Path()
        right.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width * 0.34, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        right.closeSubpath()
        context.fill(right, with: .color(secondary.opacity(0.95)))
        if rank >= 3 {
            context.stroke(Path(ellipseIn: rect.insetBy(dx: rect.width * 0.16, dy: rect.height * 0.16)), with: .color(Color.white.opacity(0.7)), lineWidth: 1)
        }
    }
}

// MARK: - Bot avatarı

/// Kodi: kat izli köz gövdeli, antenli küçük yardımcı.
struct KodeBotAvatar: View {
    var size: CGFloat = 44

    var body: some View {
        let tile = Koz.fold(size * 0.32, sharp: size * 0.1)
        Canvas { ctx, canvas in
            let s = min(canvas.width, canvas.height)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            let full = CGRect(origin: .zero, size: canvas)
            ctx.fill(Path(full), with: .linearGradient(Gradient(colors: [Color(hex: "3A2438"), Koz.surface]), startPoint: .zero, endPoint: p(1, 1)))
            let ember = GraphicsContext.Shading.linearGradient(Gradient(colors: [Koz.apricot, Koz.ember]), startPoint: p(0.2, 0.25), endPoint: p(0.8, 0.85))
            var antenna = Path()
            antenna.move(to: p(0.5, 0.3))
            antenna.addLine(to: p(0.5, 0.17))
            ctx.stroke(antenna, with: .color(Koz.apricot), style: StrokeStyle(lineWidth: s * 0.05, lineCap: .round))
            ctx.fill(SparkEmblemShape().path(in: CGRect(x: s * 0.41, y: s * 0.07, width: s * 0.18, height: s * 0.18)), with: .color(Koz.spark))
            for x in [CGFloat(0.12), CGFloat(0.8)] {
                ctx.fill(Path(roundedRect: CGRect(x: x * s, y: s * 0.46, width: s * 0.08, height: s * 0.18), cornerRadius: s * 0.04), with: .color(Koz.water))
            }
            let head = UnevenRoundedRectangle(topLeadingRadius: s * 0.2, bottomLeadingRadius: s * 0.05, bottomTrailingRadius: s * 0.2, topTrailingRadius: s * 0.2, style: .continuous)
                .path(in: CGRect(x: s * 0.18, y: s * 0.29, width: s * 0.64, height: s * 0.52))
            ctx.fill(head, with: ember)
            let visor = UnevenRoundedRectangle(topLeadingRadius: s * 0.12, bottomLeadingRadius: s * 0.03, bottomTrailingRadius: s * 0.12, topTrailingRadius: s * 0.12, style: .continuous)
                .path(in: CGRect(x: s * 0.26, y: s * 0.38, width: s * 0.48, height: s * 0.32))
            ctx.fill(visor, with: .color(Koz.ink))
            for x in [CGFloat(0.4), CGFloat(0.6)] {
                ctx.fill(Path(ellipseIn: CGRect(x: (x - 0.045) * s, y: s * 0.45, width: s * 0.09, height: s * 0.11)), with: .color(Koz.paper))
            }
            var smile = Path()
            smile.move(to: p(0.44, 0.61))
            smile.addQuadCurve(to: p(0.56, 0.61), control: p(0.5, 0.67))
            ctx.stroke(smile, with: .color(Koz.apricot), style: StrokeStyle(lineWidth: max(0.8, s * 0.03), lineCap: .round))
        }
        .frame(width: size, height: size)
        .clipShape(tile)
        .overlay(tile.stroke(Koz.emberGradient, lineWidth: max(1.2, size * 0.04)))
        .accessibilityHidden(true)
    }
}

// MARK: - Temizle simgesi

/// Süpürge biçimli temizleme simgesi.
struct KozSweepGlyph: View {
    var size: CGFloat = 16

    var body: some View {
        Canvas { ctx, canvas in
            let s = min(canvas.width, canvas.height)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            var handle = Path()
            handle.move(to: p(0.86, 0.1))
            handle.addLine(to: p(0.56, 0.44))
            ctx.stroke(handle, with: .foreground, style: StrokeStyle(lineWidth: s * 0.13, lineCap: .round))
            var head = Path()
            head.move(to: p(0.44, 0.36))
            head.addLine(to: p(0.7, 0.58))
            head.addQuadCurve(to: p(0.5, 0.94), control: p(0.66, 0.8))
            head.addLine(to: p(0.08, 0.66))
            head.addQuadCurve(to: p(0.44, 0.36), control: p(0.3, 0.56))
            head.closeSubpath()
            ctx.fill(head, with: .foreground)
            var lines = Path()
            lines.move(to: p(0.08, 0.9))
            lines.addLine(to: p(0.24, 0.9))
            ctx.stroke(lines, with: .foreground, style: StrokeStyle(lineWidth: s * 0.09, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
