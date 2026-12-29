import SwiftUI
import UIKit
import KODECore

struct IncomingCallView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let call: CallRecord
    var body: some View {
        KozCallCardShell(call: call, settled: false) {
            VStack(spacing: 14) {
                HStack {
                    KozCallSecurePill()
                    Spacer()
                    Text(model.t("call.incoming"))
                        .font(KozFont.body(12, weight: .semibold, relativeTo: .caption))
                        .foregroundStyle(Koz.paper)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(Koz.ink.opacity(0.65)))
                }
                KozCallStage(call: call, ringing: true, speaking: false, height: min(250, UIScreen.main.bounds.height * 0.3))
                KozCallIdentity(call: call, status: "KODE şifreli arama")
                KozCallWave(active: true, quiet: reduceMotion || model.settings.reduceMotion)
                HStack(spacing: 56) {
                    KozCallAction(title: "Reddet", icon: "phone.down.fill") {
                        model.declineIncomingCall()
                    }
                    KozCallAction(title: "Kabul", icon: "phone.fill", fill: Color(hex: "2FBF71")) {
                        model.answerIncomingCall()
                    }
                }
                .padding(.top, 6)
            }
        }
        .accessibilityIdentifier("call.incoming")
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
