import SwiftUI
import UIKit
import WebRTC

enum ScreenShareOrientation {
    static var viewerOpen = false

    static var mask: UIInterfaceOrientationMask {
        viewerOpen ? .allButUpsideDown : [.portrait, .landscapeLeft, .landscapeRight]
    }

    static func setViewerOpen(_ open: Bool, landscape: Bool = false) {
        viewerOpen = open
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let orientations: UIInterfaceOrientationMask
        if open {
            orientations = landscape ? .landscape : .allButUpsideDown
        } else {
            orientations = .portrait
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations)) { _ in }
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }
}

/// Full-screen pinch-to-zoom viewer for a shared screen so text stays crisp and readable.
struct ScreenShareViewer: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let peerName: String
    var embedded = false
    var onClose: (() -> Void)? = nil
    var onExpand: (() -> Void)? = nil
    private var managesOrientation: Bool { !embedded }
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var fill = false
    @State private var landscape = false
    @State private var waitStarted = Date()
    @State private var waitExpired = false

    var body: some View {
        ZStack {
            Color(hex: "05080F").ignoresSafeArea()
            screenStage
                .scaleEffect(scale)
                .offset(offset)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            scale = min(5, max(1, lastScale * value))
                        }
                        .onEnded { _ in
                            if scale < 1.05 {
                                resetZoom()
                            } else {
                                lastScale = scale
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            guard scale > 1.02 else { return }
                            offset = CGSize(
                                width: lastOffset.width + value.translation.width,
                                height: lastOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in
                            if scale <= 1.02 {
                                offset = .zero
                                lastOffset = .zero
                            } else {
                                lastOffset = offset
                            }
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                        if scale > 1.1 {
                            resetZoom()
                        } else {
                            scale = 2.4
                            lastScale = 2.4
                        }
                    }
                }

            VStack {
                HStack(spacing: 10) {
                    Button {
                        if let onClose { onClose() } else { dismiss() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .bold))
                            Text(embedded ? "Sohbet" : "Küçült")
                        }
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .secondary))
                    .accessibilityLabel(embedded ? "Sohbete dön" : "Ekran paylaşımını küçült")

                    Spacer(minLength: 6)

                    if scale > 1.05 {
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                                resetZoom()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.system(size: 11, weight: .semibold))
                                Text("\(Int((scale * 100).rounded()))%")
                                    .monospacedDigit()
                            }
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .accentTint))
                        .accessibilityLabel("Yakınlaştırmayı sıfırla")
                    }

                    if managesOrientation {
                        Button {
                            landscape.toggle()
                            ScreenShareOrientation.setViewerOpen(true, landscape: landscape)
                        } label: {
                            Text(landscape ? "Dikey" : "Yatay")
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .secondary))
                        .accessibilityLabel(landscape ? "Dikey görünüme geç" : "Yatay görünüme geç")
                    }

                    if embedded, let onExpand {
                        Button("Tam ekran", action: onExpand)
                            .buttonStyle(KODEPillButtonStyle(role: .accentTint))
                            .accessibilityLabel("Paylaşılan ekranı tam ekran aç")
                    }

                    Button {
                        fill.toggle()
                        resetZoom()
                    } label: {
                        Text(fill ? "Sığdır" : "Doldur")
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .secondary))
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                HStack(spacing: 6) {
                    Circle()
                        .fill(model.palette.accent)
                        .frame(width: 7, height: 7)
                    Text(label)
                        .font(KODEType.micro.weight(.semibold))
                        .foregroundStyle(model.palette.text)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(model.palette.surface.opacity(0.86))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(model.palette.hairline, lineWidth: 1))
                .padding(.top, 6)

                Spacer()

                HStack(alignment: .bottom) {
                    Text("Yakınlaştırmak için çift dokun veya sıkıştır")
                        .font(KODEType.micro)
                        .foregroundStyle(model.palette.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(model.palette.surface.opacity(0.75))
                        .clipShape(Capsule())
                        .opacity(scale > 1.05 ? 0 : 0.9)
                    Spacer()
                    selfPiP
                }
                .padding(16)
            }
        }
        .accessibilityIdentifier("screenshare.viewer")
        .onAppear {
            if managesOrientation {
                ScreenShareOrientation.setViewerOpen(true, landscape: landscape)
            }
        }
        .onDisappear {
            if managesOrientation {
                ScreenShareOrientation.setViewerOpen(false)
            }
        }
        .statusBarHidden(!embedded)
    }

    private func resetZoom() {
        scale = 1
        lastScale = 1
        offset = .zero
        lastOffset = .zero
    }

    private var label: String {
        "\(peerName) ekranını paylaşıyor"
    }

    @ViewBuilder
    private var screenStage: some View {
        if let track = model.remoteScreenTrack ?? model.activeRemoteVideoTrack {
            ScreenShareVideoView(track: track, fill: fill)
                .ignoresSafeArea()
        } else {
            VStack(spacing: 10) {
                if waitExpired || !model.remoteScreenShare {
                    Text(model.remoteScreenShare ? "Paylaşılan ekran alınamadı" : "Ekran paylaşımı sona erdi")
                        .font(KODEType.micro.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                } else {
                    ProgressView()
                        .tint(.white)
                    Text("Paylaşılan ekran bağlanıyor")
                        .font(KODEType.micro.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .task {
                waitStarted = Date()
                waitExpired = false
                try? await Task.sleep(nanoseconds: 12_000_000_000)
                if model.remoteScreenTrack == nil {
                    waitExpired = true
                }
            }
        }
    }

    @ViewBuilder
    private var selfPiP: some View {
        Group {
            if let track = model.activeLocalVideoTrack, model.callCameraOn {
                WebRTCVideoView(track: track)
                    .frame(width: 88, height: 124)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(model.palette.hairline, lineWidth: 1)
                    )
            }
        }
    }
}

private struct ScreenShareVideoView: UIViewRepresentable {
    let track: RTCVideoTrack
    var fill: Bool

    func makeUIView(context: Context) -> WebRTCVideoRenderer {
        let view = WebRTCVideoRenderer()
        view.logsScreenShareDraw = true
        view.attach(track)
        view.setFill(fill)
        return view
    }

    func updateUIView(_ uiView: WebRTCVideoRenderer, context: Context) {
        uiView.logsScreenShareDraw = true
        uiView.attach(track)
        uiView.setFill(fill)
    }
}
