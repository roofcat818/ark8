import AVFoundation
import SwiftUI
import UIKit

/// Caps simultaneous Spark pose/cover players so long lists stay on stills.
/// A profile card needs the cover and the round avatar pose at the same time,
/// and the studio preview can add more. Keep enough slots that a pose and a
/// cover both keep playing when the selection changes.
enum SparkVideoBudget {
    static let maxPlayers = 12
    private static var holders: [ObjectIdentifier] = []

    static func acquire(_ id: ObjectIdentifier) -> Bool {
        if holders.contains(id) { return true }
        guard holders.count < maxPlayers else { return false }
        holders.append(id)
        return true
    }

    static func release(_ id: ObjectIdentifier) {
        holders.removeAll { $0 == id }
    }
}

/// Shared cover geometry. H.264 profile covers are exported at 1200×676.
enum SparkCoverMetrics {
    static let pixelWidth: CGFloat = 1200
    static let pixelHeight: CGFloat = 676
    static var aspectRatio: CGFloat { pixelWidth / pixelHeight }
}

/// Muted looping Spark art. Never touches the audio session, so calls and music keep their route.
/// Playback follows the in-app motion setting (`animated`). System Reduce Motion does not override that switch.
struct SparkLoopingVideoView: View {
    var videoName: String
    var stillAsset: String
    var circular: Bool
    var animated: Bool = true
    var fill: Bool = false

    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = true
    @State private var holdsSlot = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var token = SparkVideoToken()

    private var motionAllowed: Bool {
        animated && !lowPower && scenePhase == .active
    }

    private var shouldPlay: Bool {
        motionAllowed && visible && holdsSlot
    }

    var body: some View {
        ZStack {
            still
            if shouldPlay, SparkVideoLocator.url(for: videoName) != nil {
                SparkPlayerLayerView(videoName: videoName, playing: shouldPlay, circular: circular)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(SparkVideoClip(circular: circular))
        .allowsHitTesting(false)
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: SparkVideoVisibleKey.self, value: Self.isVisible(geo))
            }
        )
        .onPreferenceChange(SparkVideoVisibleKey.self) { visible = $0 }
        .onAppear {
            visible = true
            refreshSlot()
        }
        .onDisappear {
            visible = false
            releaseSlot()
        }
        .onChange(of: motionAllowed) { _, _ in refreshSlot() }
        .onChange(of: visible) { _, _ in refreshSlot() }
        .onChange(of: videoName) { _, _ in
            // Drop the previous clip immediately so a pose or cover switch cannot leave a stale frame.
            releaseSlot()
            refreshSlot()
        }
        .id(videoName)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    private var still: some View {
        Image(stillAsset)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: (circular || fill) ? .fill : .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func refreshSlot() {
        if motionAllowed && visible {
            holdsSlot = SparkVideoBudget.acquire(token.id)
        } else {
            releaseSlot()
        }
    }

    private func releaseSlot() {
        if holdsSlot {
            SparkVideoBudget.release(token.id)
            holdsSlot = false
        }
    }

    private static func isVisible(_ geo: GeometryProxy) -> Bool {
        let frame = geo.frame(in: .global)
        guard frame.width > 1, frame.height > 1 else { return false }
        let screen = UIScreen.main.bounds
        return frame.intersects(screen.insetBy(dx: -8, dy: -8))
    }
}

private final class SparkVideoToken {
    var id: ObjectIdentifier { ObjectIdentifier(self) }
}

private struct SparkVideoClip: ViewModifier {
    var circular: Bool
    func body(content: Content) -> some View {
        if circular {
            content.clipShape(Circle())
        } else {
            content.clipped()
        }
    }
}

private struct SparkVideoVisibleKey: PreferenceKey {
    static var defaultValue = true
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = nextValue()
    }
}

enum SparkVideoLocator {
    static func url(for name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "mp4", subdirectory: "SparkVideo")
            ?? Bundle.main.url(forResource: name, withExtension: "mp4")
    }
}

private struct SparkPlayerLayerView: UIViewRepresentable {
    var videoName: String
    var playing: Bool
    var circular: Bool

    func makeUIView(context: Context) -> SparkPlayerUIView {
        let view = SparkPlayerUIView()
        view.isUserInteractionEnabled = false
        view.playerLayer.videoGravity = circular ? .resizeAspectFill : .resizeAspect
        view.backgroundColor = .clear
        context.coordinator.attach(videoName: videoName, to: view)
        context.coordinator.setPlaying(playing)
        return view
    }

    func updateUIView(_ uiView: SparkPlayerUIView, context: Context) {
        uiView.playerLayer.videoGravity = circular ? .resizeAspectFill : .resizeAspect
        context.coordinator.attach(videoName: videoName, to: uiView)
        context.coordinator.setPlaying(playing)
    }

    static func dismantleUIView(_ uiView: SparkPlayerUIView, coordinator: Coordinator) {
        coordinator.stop()
        uiView.playerLayer.player = nil
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var videoName: String?
        private var player: AVQueuePlayer?
        private var looper: AVPlayerLooper?

        func attach(videoName: String, to view: SparkPlayerUIView) {
            guard self.videoName != videoName else { return }
            stop()
            self.videoName = videoName
            guard let url = SparkVideoLocator.url(for: videoName) else { return }
            let item = AVPlayerItem(url: url)
            let queue = AVQueuePlayer()
            queue.isMuted = true
            queue.volume = 0
            queue.preventsDisplaySleepDuringVideoPlayback = false
            queue.automaticallyWaitsToMinimizeStalling = false
            looper = AVPlayerLooper(player: queue, templateItem: item)
            player = queue
            view.playerLayer.player = queue
        }

        func setPlaying(_ playing: Bool) {
            guard let player else { return }
            player.isMuted = true
            player.volume = 0
            if playing {
                player.playImmediately(atRate: 1)
            } else {
                player.pause()
            }
        }

        func stop() {
            player?.pause()
            player?.removeAllItems()
            looper = nil
            player = nil
            videoName = nil
        }
    }
}

private final class SparkPlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }
}
