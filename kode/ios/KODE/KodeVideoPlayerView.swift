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
                HardenedYouTubePlayer(embedURL: card.embedUrl.isEmpty ? "https://www.youtube-nocookie.com/embed/\(card.videoId)?playsinline=1&rel=0&modestbranding=1&controls=1" : card.embedUrl)
            }
        }
        .background(Color.black)
        .ignoresSafeArea(edges: fillsScreen ? .all : [])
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
    let embedURL: String

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.isScrollEnabled = false
        if let url = URL(string: embedURL) {
            view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
