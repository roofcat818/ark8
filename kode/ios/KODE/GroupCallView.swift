import SwiftUI
import WebRTC
import KODECore

struct GroupCallView: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord

    private var cameras: [RTCVideoTrack] {
        var tracks = model.groupRemoteVideoTracks
        if model.callCameraOn || model.callScreenOn, let local = model.activeLocalVideoTrack {
            tracks.insert(local, at: 0)
        }
        return Array(tracks.prefix(KodeLimits.simultaneousCamerasMax))
    }

    private var voiceOnly: [SFURosterParticipant] {
        let cameraIDs = Set((model.sfuRoster?.participants ?? []).filter { $0.cameraOn || $0.screenShare }.map(\.identity))
        return (model.sfuRoster?.participants ?? []).filter { !cameraIDs.contains($0.identity) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            cameraGrid
            voiceRow
            Spacer(minLength: 12)
        }
        .background(model.palette.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            controls
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                Text("Uçtan uca şifreli")
            }
            .font(KODEType.caption)
            .foregroundStyle(model.palette.secondary)
            Text(call.contactName)
                .font(KODEType.title)
                .foregroundStyle(model.palette.text)
                .multilineTextAlignment(.center)
            if let started = model.callConnectedAt {
                TimelineView(.periodic(from: started, by: 1)) { context in
                    Text(clock(context.date.timeIntervalSince(started)))
                        .font(.title3.monospacedDigit())
                        .foregroundStyle(model.palette.secondary)
                }
            }
        }
        .padding(.top, 18)
        .padding(.horizontal, 20)
    }

    private var cameraGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: CallChrome.cameraColumns(count: cameras.count))
        return Group {
            if cameras.isEmpty {
                Color.clear.frame(height: 8)
            } else if cameras.count == 1, let track = cameras.first {
                WebRTCVideoView(track: track)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
            } else {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(Array(cameras.enumerated()), id: \.offset) { _, track in
                        WebRTCVideoView(track: track)
                            .frame(minHeight: 150)
                            .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
            }
        }
    }

    private var voiceRow: some View {
        HStack(spacing: 12) {
            ForEach(voiceOnly.prefix(KodeLimits.voiceParticipantsMax), id: \.identity) { person in
                VStack(spacing: 6) {
                    Circle()
                        .fill(model.palette.elevated)
                        .frame(width: 48, height: 48)
                        .overlay(Text(String(person.identity.prefix(1)).uppercased()).font(.headline))
                        .overlay(
                            Circle()
                                .stroke(model.speakingIDs.contains(person.identity) ? model.palette.accent : model.palette.hairline, lineWidth: model.speakingIDs.contains(person.identity) ? 4 : 2)
                                .shadow(color: model.speakingIDs.contains(person.identity) ? model.palette.accent.opacity(0.85) : .clear, radius: model.speakingIDs.contains(person.identity) ? 10 : 0)
                                .scaleEffect(model.speakingIDs.contains(person.identity) ? 1.08 : 1)
                                .animation(.easeInOut(duration: 0.28).repeatForever(autoreverses: true), value: model.speakingIDs.contains(person.identity))
                        )
                        .overlay(alignment: .bottomTrailing) {
                            if model.callMuted && person.identity == model.localCallIdentity {
                                Image(systemName: "mic.slash.fill")
                                    .font(.caption2)
                                    .padding(4)
                                    .background(model.palette.elevated)
                                    .clipShape(Circle())
                            }
                        }
                    Text("Ses")
                        .font(KODEType.micro)
                        .foregroundStyle(model.palette.secondary)
                }
            }
        }
        .padding(.top, 18)
        .padding(.horizontal, 16)
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if let hint = CallChrome.cameraHint(camerasOn: model.sfuRoster?.cameras ?? 0, localCameraOn: model.callCameraOn) {
                Text(hint)
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            HStack(spacing: 10) {
                control("Sessiz", model.callMuted, "mic.slash") { model.setCallMuted(!model.callMuted) }
                control("Kamera", model.callCameraOn, model.callCameraOn ? "video.fill" : "video.slash") {
                    model.toggleCallCamera()
                }
                .disabled(!CallChrome.cameraEnabled(camerasOn: model.sfuRoster?.cameras ?? 0, localCameraOn: model.callCameraOn))
                .opacity(CallChrome.cameraEnabled(camerasOn: model.sfuRoster?.cameras ?? 0, localCameraOn: model.callCameraOn) ? 1 : 0.45)
                control("Ekran", model.callScreenOn, "rectangle.on.rectangle") { model.toggleCallScreenShare() }
                Menu {
                    Button("Hoparlör") { model.selectCallOutput(.speaker) }
                    if UIDevice.current.userInterfaceIdiom != .pad {
                        Button("iPhone") { model.selectCallOutput(.receiver) }
                    }
                    Button("Kulaklık") { model.selectCallOutput(.headset) }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: model.callAudioOutput == .speaker ? "speaker.wave.2.fill" : (model.callAudioOutput == .headset ? "headphones" : "iphone"))
                            .frame(width: 44, height: 44)
                            .background(model.palette.elevated)
                            .clipShape(Circle())
                        Text(CallAudioRouteLogic.label(for: model.callAudioOutput, pad: UIDevice.current.userInterfaceIdiom == .pad)).font(KODEType.micro)
                    }
                }
                CallChatButton()
            }
            Button("Kapat") { model.endCall() }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.red)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 28)
                .accessibilityIdentifier("call.hangup")
        }
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(model.palette.background)
    }

    private func control(_ title: String, _ on: Bool, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .frame(width: 44, height: 44)
                    .background(on ? model.palette.accent.opacity(0.28) : model.palette.elevated)
                    .clipShape(Circle())
                Text(title).font(KODEType.micro)
            }
        }
        .foregroundStyle(model.palette.text)
    }

    private func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
