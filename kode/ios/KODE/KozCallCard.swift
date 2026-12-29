import SwiftUI
import UIKit
import KODECore

/// Tam ekran olmayan Arama Kartı kabuğu.
struct KozCallCardShell<Content: View>: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord
    var settled: Bool
    @ViewBuilder var content: () -> Content

    private var theme: SparkCallWallpaperStyle? { model.resolvedPeerCallTheme(contactID: call.contactID) }
    private var contact: Contact? { model.contacts.first(where: { $0.id == call.contactID }) }

    var body: some View {
        let shape = Koz.fold(34, sharp: 12)
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Koz.ink.opacity(0.55))
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}
            content()
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .frame(maxWidth: 420)
                .background { backdrop }
                .clipShape(shape)
                .overlay(shape.stroke((theme?.character.primaryColor ?? Koz.lineStrong).opacity(0.6), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                .padding(.horizontal, 14)
                .padding(.vertical, 24)
        }
    }

    @ViewBuilder
    private var backdrop: some View {
        ZStack {
            Koz.surface
            if let theme {
                GeometryReader { geo in
                    SparkCallBackdrop(character: theme.character, wallpaperStyle: theme, quiet: model.settings.reduceMotion, settled: settled)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
            } else if let cover = contact?.effectiveProfileCover {
                GeometryReader { geo in
                    Image(cover.assetName)
                        .resizable()
                        .scaledToFill()
                        .sakalLife(cover.assetName)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
            } else {
                KozBackdrop()
                RadialGradient(colors: [Koz.ember.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 260)
            }
            LinearGradient(
                stops: [
                    .init(color: Koz.ink.opacity(0.15), location: 0),
                    .init(color: Koz.ink.opacity(0.35), location: 0.45),
                    .init(color: Koz.ink.opacity(0.92), location: 0.75),
                    .init(color: Koz.ink, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }
}

struct KozCallSecurePill: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "lock").font(.system(size: 10, weight: .bold))
            Text("Şifreli").font(KozFont.body(11.5, weight: .semibold, relativeTo: .caption))
        }
        .foregroundStyle(Koz.paper)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(Capsule().fill(Koz.ink.opacity(0.65)))
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
    }
}

struct KozCallStage: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord
    var ringing: Bool
    var speaking: Bool
    var height: CGFloat

    var body: some View {
        let quiet = model.settings.reduceMotion
        let theme = model.resolvedPeerCallTheme(contactID: call.contactID)
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        Group {
            if let theme {
                SparkCallStageView(
                    character: theme.character,
                    size: height * 0.78,
                    quiet: quiet,
                    ringing: ringing,
                    settled: !ringing,
                    speaking: speaking,
                    ozelPose: contact?.avatarPose ?? 0,
                    ozelFrame: SparkFrameStyle.resolved(contact?.avatarFrame, for: theme.character)
                )
            } else {
                KAvatar(
                    name: contact?.shownName ?? call.contactName,
                    personID: call.contactID,
                    size: min(140, height * 0.62),
                    speaking: speaking,
                    animated: !quiet
                )
                .shadow(color: Koz.ember.opacity(0.45), radius: 20)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }
}

struct KozCallIdentity: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord
    let status: String

    var body: some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let name = contact?.shownName ?? call.contactName
        let theme = model.resolvedPeerCallTheme(contactID: call.contactID)
        HStack(spacing: 10) {
            if theme != nil {
                KAvatar(name: name, personID: call.contactID, size: 38, staticRender: true)
            }
            VStack(alignment: theme != nil ? .leading : .center, spacing: 3) {
                Text(name)
                    .font(KozFont.display(22))
                    .foregroundStyle(Koz.paper)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(theme.map { "\(status) · \($0.character.displayName)" } ?? status)
                    .font(KozFont.mono(12))
                    .foregroundStyle(Koz.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}

struct KozCallWave: View {
    var active: Bool
    var quiet: Bool
    var tint: Color = Koz.water

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: quiet || !active)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<21, id: \.self) { i in
                    Capsule()
                        .fill(i % 4 == 0 ? Koz.ember : tint)
                        .frame(width: 3, height: barHeight(i, t))
                }
            }
            .frame(height: 26)
            .opacity(active ? 1 : 0.45)
        }
        .accessibilityHidden(true)
    }

    private func barHeight(_ i: Int, _ t: Double) -> CGFloat {
        let base = 0.5 + 0.5 * sin(Double(i) * 0.9 + (active && !quiet ? t * 7 : 0))
        return 5 + CGFloat(base) * (active ? 20 : 8)
    }
}

struct KozCallAction: View {
    let title: String
    let icon: String
    var fill: Color = Koz.danger
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(fill))
                    .shadow(color: fill.opacity(0.35), radius: 10, y: 4)
                Text(title)
                    .font(KODEType.micro)
                    .foregroundStyle(Koz.paper)
                    .lineLimit(1)
            }
            .frame(minWidth: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(title)
    }
}

/// Temel sesli arama için kompakt kart; görüntülü ve grup aramaları tam ekran kalır.
struct KozCallHost: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord
    @State private var expanded = false

    private var basic: Bool {
        let shared = call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:")
        let video = model.callCameraOn || model.remoteWebRTCVideo || model.remoteCallJPEG != nil || !model.groupRemoteVideoTracks.isEmpty
        let screen = KODEFeatureFlags.screenSharingEnabled && (model.callScreenOn || model.remoteScreenShare)
        return !shared && !video && !screen && !expanded
    }

    var body: some View {
        Group {
            if basic {
                KozActiveCallCard(call: call) { expanded = true }
            } else {
                VoiceCallView(call: call)
            }
        }
        .presentationBackground(.clear)
    }
}

struct KozActiveCallCard: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord
    var onExpand: () -> Void

    private var ringing: Bool { model.callPhase == "ringing" }
    private var remoteSpeaking: Bool { model.speakingIDs.contains(call.contactID) || model.speakingIDs.contains("remote") }
    private var localSpeaking: Bool { model.speakingIDs.contains(model.localCallIdentity) || model.speakingIDs.contains(model.kodeID) }
    private var muted: Bool { model.callMuted || model.callEngine.muted }

    var body: some View {
        KozCallCardShell(call: call, settled: !ringing) {
            VStack(spacing: 12) {
                topRow
                KozCallStage(call: call, ringing: ringing, speaking: remoteSpeaking, height: min(250, UIScreen.main.bounds.height * 0.3))
                identity
                KozCallWave(active: remoteSpeaking || localSpeaking || ringing, quiet: model.settings.reduceMotion)
                if call.relayed || model.callPathStatus == "Relay üzerinden" {
                    Text("Relay üzerinden")
                        .font(KozFont.body(11, relativeTo: .caption2))
                        .foregroundStyle(Koz.muted)
                }
                controls
            }
        }
        .alert("Kamera izni gerekli", isPresented: $model.cameraDenied) {
            Button("Tamam", role: .cancel) {}
        }
    }

    private var topRow: some View {
        HStack(spacing: 8) {
            KozCallSecurePill()
            Spacer()
            Menu {
                Button("Sohbete git", systemImage: "bubble.left") { model.minimizeCallToChat() }
                Button("Tam ekran", systemImage: "arrow.up.left.and.arrow.down.right") { onExpand() }
            } label: {
                roundIcon("ellipsis")
                    .overlay(alignment: .topTrailing) {
                        if model.activeCallUnreadCount > 0 {
                            KozCount(count: model.activeCallUnreadCount).offset(x: 4, y: -4)
                        }
                    }
            }
            .accessibilityLabel("Diğer arama seçenekleri")
            Button { model.callMinimized = true } label: {
                roundIcon("arrow.down.right.and.arrow.up.left")
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Aramayı küçült")
        }
    }

    private func roundIcon(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Koz.paper)
            .frame(width: 34, height: 34)
            .background(Circle().fill(Koz.ink.opacity(0.65)))
            .contentShape(Circle())
    }

    @ViewBuilder
    private var identity: some View {
        if model.callPhase == "active", let started = model.callConnectedAt {
            TimelineView(.periodic(from: started, by: 1)) { context in
                KozCallIdentity(call: call, status: Self.clock(context.date.timeIntervalSince(started)))
            }
        } else {
            KozCallIdentity(call: call, status: ringing ? model.t("call.ringing") : model.t("call.encrypted"))
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            KODECallControlButton(title: "Mikrofon", icon: muted ? "mic.slash.fill" : "mic", active: muted) {
                model.setCallMuted(!model.callMuted)
            }
            .frame(maxWidth: .infinity)
            Menu {
                Button("Hoparlör") { model.selectCallOutput(.speaker) }
                if UIDevice.current.userInterfaceIdiom != .pad {
                    Button("iPhone") { model.selectCallOutput(.receiver) }
                }
                Button("Kulaklık") { model.selectCallOutput(.headset) }
            } label: {
                KODECallControlVisual(
                    title: CallAudioRouteLogic.label(for: model.callAudioOutput, pad: UIDevice.current.userInterfaceIdiom == .pad),
                    icon: model.callAudioOutput == .speaker ? "speaker.wave.2.fill" : (model.callAudioOutput == .headset ? "headphones" : "iphone"),
                    active: model.callAudioOutput == .speaker
                )
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Ses çıkışı")
            .frame(maxWidth: .infinity)
            KODECallControlButton(title: "Kamera", icon: "video") { model.toggleCallCamera() }
                .frame(maxWidth: .infinity)
            KozCallAction(title: "Bitir", icon: "phone.down.fill") { model.endCall() }
                .accessibilityIdentifier("call.hangup")
                .frame(maxWidth: .infinity)
        }
        .padding(.top, 4)
    }

    private static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
