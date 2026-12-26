import SwiftUI
import WebKit
import AVKit
import KODECore

struct KodeVideoPlayerView: View {
    @EnvironmentObject var model: AppModel
    let card: FeedVideoCard
    var fillsScreen = false

    var body: some View {
        Group {
            if let stream = directStreamURL {
                NativeStreamPlayer(url: stream)
            } else {
                HardenedYouTubePlayer(playerURL: Self.playerURL(for: card, relayBase: AppModel.liveRelayURL))
            }
        }
        .background(Color.black)
        .ignoresSafeArea(edges: fillsScreen ? .all : [])
    }

    static func playerURL(for card: FeedVideoCard, relayBase: String) -> String {
        if !card.playerUrl.isEmpty { return card.playerUrl }
        let base = relayBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(base)/v1/feeds/player?v=\(card.videoId)"
    }

    private var directStreamURL: URL? {
        let raw = card.videoUrl
        guard raw.contains(".mp4") || raw.contains(".m3u8") else { return nil }
        return URL(string: raw)
    }
}

private struct NativeStreamPlayer: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear {
                let next = AVPlayer(url: url)
                player = next
                next.play()
            }
            .onDisappear {
                player?.pause()
                player = nil
            }
    }
}

private struct HardenedYouTubePlayer: UIViewRepresentable {
    let playerURL: String

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.isScrollEnabled = false
        if let url = URL(string: playerURL) {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            request.setValue("strict-origin-when-cross-origin", forHTTPHeaderField: "Referrer-Policy")
            view.load(request)
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
