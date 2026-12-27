import SwiftUI
import WebRTC

/// iPhone-only full-screen stage for 1:1 screen share. Not used as the call background.
struct ScreenShareViewer: View {
    @EnvironmentObject var model: AppModel
    let peerName: String
    @State private var zoom: CGFloat = 1
    @State private var fill = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            screenStage
                .scaleEffect(zoom)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            zoom = min(4, max(1, value))
                        }
                )
            VStack {
                HStack {
                    Text(label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Capsule())
                    Spacer()
                    Button(fill ? "Sığdır" : "Doldur") { fill.toggle() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                Spacer()
                HStack(alignment: .bottom) {
                    if model.callScreenOn {
                        Button("Paylaşımı durdur") {
                            model.toggleCallScreenShare()
                        }
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.red)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    Spacer()
                    selfPiP
                }
                .padding(16)
            }
        }
        .accessibilityIdentifier("screenshare.viewer")
    }

    private var label: String {
        if model.callScreenOn { return "Ekranını paylaşıyorsun" }
        return "\(peerName) ekranını paylaşıyor"
    }

    @ViewBuilder
    private var screenStage: some View {
        if model.remoteScreenShare, let track = model.activeRemoteVideoTrack {
            ScreenShareVideoView(track: track, fill: fill)
                .ignoresSafeArea()
        } else if model.callScreenOn {
            Text("Sistem ekranı paylaşılıyor")
                .font(.headline)
                .foregroundStyle(.white)
        } else {
            Color.black
        }
    }

    @ViewBuilder
    private var selfPiP: some View {
        Group {
            if let track = model.activeLocalVideoTrack, model.callCameraOn {
                WebRTCVideoView(track: track)
            } else {
                Text("Sen")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.12))
            }
        }
        .frame(width: 88, height: 124)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.25), lineWidth: 1))
    }
}

private struct ScreenShareVideoView: UIViewRepresentable {
    let track: RTCVideoTrack
    var fill: Bool

    func makeUIView(context: Context) -> WebRTCVideoRenderer {
        let view = WebRTCVideoRenderer()
        view.attach(track)
        view.setFill(fill)
        return view
    }

    func updateUIView(_ uiView: WebRTCVideoRenderer, context: Context) {
        uiView.attach(track)
        uiView.setFill(fill)
    }
}
