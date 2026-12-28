import SwiftUI
import KODECore

enum CallCardTier {
    case custom(SparkCharacterID)
    case classic(Int)
    case standard
}

struct IncomingCallView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let call: CallRecord

    var body: some View {
        FloatingCallCard(
            call: call,
            mode: .incoming,
            quiet: reduceMotion || model.settings.reduceMotion || model.powerModeEnabled
        )
        .accessibilityIdentifier("call.incoming")
    }
}

struct FloatingCallCard: View {
    enum Mode { case incoming, active }

    @EnvironmentObject var model: AppModel
    let call: CallRecord
    var mode: Mode
    var quiet: Bool

    private var contact: Contact? {
        model.contacts.first(where: { $0.id == call.contactID })
    }

    private var peerTheme: SparkCallWallpaperStyle? {
        model.resolvedPeerCallTheme(contactID: call.contactID)
    }

    private var tier: CallCardTier {
        if let character = peerTheme?.character {
            return .custom(character)
        }
        if model.usesSparkAvatar(personID: call.contactID) {
            let level = model.contacts.first(where: { $0.id == call.contactID }).map { _ in model.questState.level } ?? 1
            return .classic(max(1, level))
        }
        return .standard
    }

    private var border: Color {
        switch tier {
        case .custom: return Color(hex: "38BDF8")
        case .classic(let level): return level >= 5 ? Color(hex: "F5B544") : Color(hex: "2DD4BF")
        case .standard: return Color(hex: "242938")
        }
    }

    var body: some View {
        ZStack {
            Color(hex: "07080C").opacity(0.56)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                card
                Text("Arka plandaki uygulama görünür · Görüşme sırasında küçültülebilir")
                    .font(.caption2)
                    .foregroundStyle(Color(hex: "94A3B8"))
            }
            .padding(.horizontal, 20)
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            headCover
            VStack(spacing: 8) {
                avatar
                    .offset(y: -36)
                    .padding(.bottom, -28)
                Text(contact?.shownName ?? call.contactName)
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                Text("\((contact?.username).flatMap { $0.isEmpty ? nil : "@\($0)" } ?? "KODE") · KODE uçtan uca şifreli")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "94A3B8"))
                ringtonePill
                if mode == .active, model.callPhase == "active", let started = model.callConnectedAt {
                    TimelineView(.periodic(from: started, by: 1)) { context in
                        Text(Self.clock(context.date.timeIntervalSince(started)))
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color(hex: "F3F4F6"))
                    }
                }
                if mode == .incoming {
                    incomingControls
                } else {
                    activeControls
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(border, lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(0.72), radius: 24, y: 12)
    }

    private var headCover: some View {
        ZStack(alignment: .top) {
            coverBackground
                .frame(height: coverHeight)
            HStack {
                Text("● \(mode == .incoming ? "Çalıyor…" : CallChrome.callStatusLabel(phase: model.callPhase, outgoing: call.outgoing))")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(hex: "07080C").opacity(0.68))
                    .clipShape(Capsule())
                Spacer()
                Text(tierLabel)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: "F3F4F6"))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(hex: "07080C").opacity(0.68))
                    .clipShape(Capsule())
            }
            .padding(10)
        }
    }

    private var coverHeight: CGFloat {
        switch tier {
        case .custom: return 116
        case .classic: return 96
        case .standard: return 66
        }
    }

    @ViewBuilder
    private var coverBackground: some View {
        switch tier {
        case .custom(let character):
            SparkCallBackdrop(character: character, wallpaperStyle: peerTheme, quiet: quiet, settled: mode == .active)
        case .classic(let level):
            LinearGradient(
                colors: level >= 5
                    ? [Color(hex: "102028"), Color(hex: "1F1B12")]
                    : (level >= 3 ? [Color(hex: "0D1B22"), Color(hex: "12262E")] : [Color(hex: "0E1820"), Color(hex: "13222B")]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .standard:
            LinearGradient(colors: [Color(hex: "131722"), Color(hex: "101218")], startPoint: .top, endPoint: .bottom)
        }
    }

    private var tierLabel: String {
        switch tier {
        case .custom(let character): return character.displayName
        case .classic(let level): return "Klasik Spark · Sv \(level)"
        case .standard: return "Şifreli Kart"
        }
    }

    @ViewBuilder
    private var avatar: some View {
        switch tier {
        case .custom(let character):
            SparkCallStageView(character: character, size: 92, quiet: quiet, ringing: mode == .incoming, settled: mode == .active, speaking: false)
        case .classic:
            KAvatar(name: contact?.shownName ?? call.contactName, personID: call.contactID, size: 84, animated: !quiet)
                .overlay(Circle().stroke(border, lineWidth: 3))
        case .standard:
            KAvatar(name: contact?.shownName ?? call.contactName, personID: call.contactID, size: 84, animated: false)
                .overlay(Circle().stroke(Color(hex: "242938"), lineWidth: 2))
        }
    }

    private var ringtonePill: some View {
        Text(ringtoneLabel)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color(hex: "94A3B8"))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color(hex: "181C26"))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color(hex: "242938"), lineWidth: 1))
    }

    private var ringtoneLabel: String {
        switch tier {
        case .custom(let character): return "♪ \(character.displayName) zili"
        case .classic(let level): return level >= 3 ? "♪ Kıvılcım Tonu" : "♪ KODE Standart Zil"
        case .standard: return "♪ KODE Şifreli Zil"
        }
    }

    private var incomingControls: some View {
        HStack(spacing: 8) {
            Button("Reddet") { model.declineIncomingCall() }
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Color(hex: "F87171"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(hex: "F87171").opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: "F87171"), lineWidth: 1))
            Button("Kabul Et") { model.answerIncomingCall() }
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Color(hex: "042F2E"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(hex: "2DD4BF"))
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .padding(.top, 8)
    }

    private var activeControls: some View {
        VStack(spacing: 8) {
            Button("Küçült") { model.callMinimized = true }
                .font(.caption.weight(.bold))
                .foregroundStyle(Color(hex: "94A3B8"))
            HStack(spacing: 6) {
                compactControl("Mikrofon", icon: model.callMuted ? .micOff : .mic, on: !model.callMuted) {
                    model.setCallMuted(!model.callMuted)
                }
                compactControl("Hoparlör", icon: model.callSpeaker ? .speaker : .speakerOff, on: model.callSpeaker) {
                    model.setCallSpeaker(!model.callSpeaker)
                }
                compactControl("Kamera", icon: model.callCameraOn ? .camera : .cameraOff, on: model.callCameraOn) {
                    model.toggleCallCamera()
                }
                Button {
                    model.endCall()
                } label: {
                    VStack(spacing: 4) {
                        KODEIcon(kind: .leave, size: 16)
                        Text("Bitir").font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(Color(hex: "F87171"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color(hex: "F87171").opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .accessibilityIdentifier("call.hangup")
            }
        }
        .padding(.top, 8)
    }

    private static func clock(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func compactControl(_ title: String, icon: KODEIconKind, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                KODEIcon(kind: icon, size: 16)
                Text(title).font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(on ? Color(hex: "2DD4BF") : Color(hex: "94A3B8"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(on ? Color(hex: "2DD4BF").opacity(0.14) : Color(hex: "181C26"))
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(on ? Color(hex: "2DD4BF") : Color(hex: "242938"), lineWidth: 1)
            )
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct ScreenShareStopPill: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Button {
            model.toggleCallScreenShare()
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color.white)
                    .frame(width: 8, height: 8)
                Text("Durdur")
                    .font(.caption.weight(.bold))
                if let started = model.screenShareStartedAt {
                    TimelineView(.periodic(from: started, by: 1)) { context in
                        Text(Self.elapsed(from: started, now: context.date))
                            .font(.caption.monospacedDigit().weight(.semibold))
                    }
                }
            }
        }
        .buttonStyle(KODEPillButtonStyle(role: .destructiveFilled))
        .shadow(color: Color(hex: "F87171").opacity(0.32), radius: 10, y: 4)
        .accessibilityLabel("Ekran paylaşımını durdur")
        .accessibilityIdentifier("screenshare.stop")
    }

    private static func elapsed(from started: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(started)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
