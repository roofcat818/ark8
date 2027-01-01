import SwiftUI
import KODECore

struct IncomingCallView: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord

    var body: some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let character = contact?.effectiveSparkCharacter ?? .mistik
        let frame = SparkFrameStyle.resolved(contact?.avatarFrame, for: character)
        let cover = contact?.effectiveProfileCover ?? character.defaultProfileCoverStyle
        ZStack {
            Kagit.night.ignoresSafeArea()
            VStack(spacing: 0) {
                Text("KODE şifreli arama")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: "D7CFC4"))
                    .padding(.top, 18)
                Text("Gelen arama")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Kagit.sheet)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(Capsule().fill(Kagit.callControl))
                    .padding(.top, 10)
                ZStack {
                    SparkProfileCoverView(
                        style: cover,
                        height: 292,
                        animated: !model.pausesAmbientMotion,
                        fadeToColor: Kagit.callStage
                    )
                    SparkHeroProfileAvatar(
                        character: character,
                        frameStyle: frame,
                        size: 156 * SparkFrameMetrics.holeRatio,
                        animated: !model.pausesAmbientMotion,
                        ozelPose: contact?.avatarPose ?? 0,
                        level: model.avatarLevel(personID: call.contactID, name: call.contactName)
                    )
                }
                .frame(height: 292)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .padding(.horizontal, 28)
                .padding(.top, 16)
                Text(contact?.shownName ?? call.contactName)
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(Kagit.sheet)
                    .padding(.top, 16)
                Text("\(character.displayName) · arıyor")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Kagit.callMuted)
                    .padding(.top, 4)
                Spacer()
                HStack {
                    callButton(title: "Reddet", fill: Kagit.clay, icon: "xmark") {
                        model.declineIncomingCall()
                    }
                    Spacer()
                    callButton(title: "Kabul", fill: Kagit.pine, icon: "checkmark") {
                        model.answerIncomingCall()
                    }
                }
                .padding(.horizontal, 48)
                .padding(.bottom, 36)
            }
        }
        .accessibilityIdentifier("call.incoming")
    }

    private func callButton(title: String, fill: Color, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Kagit.sheet)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(fill))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Kagit.callMuted)
            }
        }
        .buttonStyle(.plain)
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
        .accessibilityLabel("Ekran paylaşımını durdur")
        .accessibilityIdentifier("screenshare.stop")
    }

    private static func elapsed(from started: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(started)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
