import SwiftUI
import UIKit
import KODECore

struct IncomingCallView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let call: CallRecord

    var body: some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let character = contact.flatMap { AvatarPreset(rawValue: $0.avatarPreset)?.sparkCharacter } ?? .mistik
        ZStack {
            Kagit.paper.ignoresSafeArea()
            VStack(spacing: 16) {
                Text("KODE şifreli arama")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Kagit.muted)
                    .padding(.top, 28)
                Text("Gelen arama")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Kagit.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(Kagit.sheet))
                    .overlay(Capsule().stroke(Kagit.line, lineWidth: 1))
                KagitPersonFace(
                    personID: call.contactID,
                    name: contact?.shownName ?? call.contactName,
                    character: character,
                    avatarSize: 148
                )
                .padding(.top, 12)
                Text(contact?.shownName ?? call.contactName)
                    .font(.system(size: 32, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                Text("Arıyor")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Kagit.muted)
                Spacer()
                HStack {
                    callButton(title: "Reddet", fill: Kagit.clay, icon: "xmark") {
                        model.declineIncomingCall()
                    }
                    Spacer()
                    callButton(title: "Kabul", fill: Kagit.online, icon: "checkmark") {
                        model.answerIncomingCall()
                    }
                }
                .padding(.horizontal, 48)
                .padding(.bottom, 36)
            }
        }
        .accessibilityIdentifier("call.incoming")
        .accessibilityElement(children: .contain)
        .onAppear { _ = reduceMotion }
    }

    private func callButton(title: String, fill: Color, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Kagit.sheet)
                    .frame(width: 68, height: 68)
                    .background(Circle().fill(fill))
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Kagit.ink)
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
        .shadow(color: Koz.alert.opacity(0.32), radius: 10, y: 4)
        .accessibilityLabel("Ekran paylaşımını durdur")
        .accessibilityIdentifier("screenshare.stop")
    }

    private static func elapsed(from started: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(started)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
