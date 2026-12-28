import SwiftUI
import KODECore

struct IncomingCallView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let call: CallRecord
    @State private var pulse = false

    private var contact: Contact? {
        model.contacts.first(where: { $0.id == call.contactID })
    }

    private var peerCallTheme: SparkCallWallpaperStyle? {
        model.resolvedPeerCallTheme(contactID: call.contactID)
    }

    private var sparkCallChar: SparkCharacterID? {
        peerCallTheme?.character
    }

    private var sparkCaller: Bool {
        sparkCallChar == nil && model.usesSparkAvatar(personID: call.contactID)
    }

    private var quiet: Bool { reduceMotion || model.settings.reduceMotion }

    var body: some View {
        VStack(spacing: 18) {
            Text(model.t("call.incoming"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color(hex: "0B111C").opacity(0.62))
                .clipShape(Capsule())
                .padding(.top, 16)
            Spacer(minLength: 8)
            avatarStage
            Text(contact?.shownName ?? call.contactName)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .shadow(color: .black.opacity(0.6), radius: 8, y: 2)
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(hex: "6EE7A8"))
                Text("KODE şifreli arama")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color(hex: "0B111C").opacity(0.62))
            .clipShape(Capsule())
            Spacer(minLength: 8)
            HStack(spacing: 44) {
                callButton(
                    title: "Reddet",
                    colors: [Color(hex: "F87171"), Color(hex: "DC4C4C")],
                    icon: "phone.down.fill"
                ) {
                    model.declineIncomingCall()
                }
                callButton(
                    title: "Kabul",
                    colors: [Color(hex: "34D399"), Color(hex: "22C55E")],
                    icon: "phone.fill"
                ) {
                    model.answerIncomingCall()
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(Color(hex: "0B111C").opacity(0.55))
                    )
            }
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            background.ignoresSafeArea()
        }
        .onAppear {
            guard !quiet else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
        .accessibilityIdentifier("call.incoming")
    }

    @ViewBuilder
    private var background: some View {
        if let peerCallTheme {
            SparkCallBackdrop(character: peerCallTheme.character, wallpaperStyle: peerCallTheme, quiet: quiet, settled: false)
        } else if sparkCaller {
            TimelineView(.animation(minimumInterval: quiet ? 10 : 1.0 / 24.0, paused: quiet)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                LinearGradient(
                    colors: [
                        Color(hex: "1A1208"),
                        Color(hex: "3B2410"),
                        Color(hex: "F5B544").opacity(0.55),
                        Color(hex: "F472B6").opacity(0.35),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .hueRotation(.degrees(quiet ? 0 : t * 18))
            }
        } else {
            LinearGradient(
                colors: [Color(hex: "0B111C"), Color(hex: "132033"), Color(hex: "0B111C")],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var avatarStage: some View {
        Group {
            if let sparkCallChar {
                SparkCallStageView(character: sparkCallChar, size: 186, quiet: quiet, ringing: true, settled: false, speaking: false)
            } else {
                standardAvatarStage
            }
        }
    }

    private var standardAvatarStage: some View {
        ZStack {
            if !quiet {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .stroke((sparkCaller ? Color(hex: "F5B544") : model.palette.accent).opacity(pulse ? 0 : 0.7), lineWidth: 3)
                        .frame(width: pulse ? 168 + CGFloat(index) * 42 : 118, height: pulse ? 168 + CGFloat(index) * 42 : 118)
                        .animation(
                            .easeOut(duration: 1.4).repeatForever(autoreverses: false).delay(Double(index) * 0.28),
                            value: pulse
                        )
                }
            }
            if sparkCaller {
                ForEach(0..<8, id: \.self) { index in
                    Image(systemName: "sparkle")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(hex: "FFF4C2"))
                        .offset(sparkOffset(index))
                        .opacity(quiet ? 0.8 : (pulse ? 0.25 : 1))
                }
            }
            KAvatar(
                name: contact?.shownName ?? call.contactName,
                personID: call.contactID,
                size: 132,
                animated: !quiet
            )
            .shadow(color: (sparkCaller ? Color(hex: "F5B544") : model.palette.accent).opacity(0.7), radius: 22)
        }
        .frame(width: 260, height: 260)
    }

    private func sparkOffset(_ index: Int) -> CGSize {
        let angle = Double(index) / 8 * .pi * 2 - .pi / 2
        let radius: CGFloat = pulse && !quiet ? 118 : 92
        return CGSize(width: CGFloat(cos(angle)) * radius, height: CGFloat(sin(angle)) * radius)
    }

    private func callButton(title: String, colors: [Color], icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 74, height: 74)
                    .background(
                        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
                    .shadow(color: (colors.first ?? .clear).opacity(0.35), radius: 14, y: 6)
                Text(title)
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(title)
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
