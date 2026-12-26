import SwiftUI
import WebKit
import AVKit
import KODECore

struct KodeVideoPlayerView: View {
    @EnvironmentObject var model: AppModel
    let card: FeedVideoCard
    var fillsScreen = false
    var onFailure: (() -> Void)? = nil

    var body: some View {
        Group {
            if let stream = directStreamURL {
                NativeStreamPlayer(url: stream, onFailure: onFailure)
            } else {
                HardenedYouTubePlayer(
                    playerURL: Self.playerURL(for: card, relayBase: AppModel.liveRelayURL),
                    onFailure: onFailure
                )
            }
        }
        .background(Color.black)
        .ignoresSafeArea(edges: fillsScreen ? .all : [])
    }

    static func playerURL(for card: FeedVideoCard, relayBase: String) -> String {
        if !card.playerUrl.isEmpty { return card.playerUrl }
        let base = relayBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if card.source == "youtube" || card.videoId.count == 11 {
            return "\(base)/v1/feeds/player?v=\(card.videoId)"
        }
        return card.embedUrl
    }

    private var directStreamURL: URL? {
        let raw = card.videoUrl
        guard raw.contains(".mp4") || raw.contains(".m3u8") else { return nil }
        return URL(string: raw)
    }
}

private struct NativeStreamPlayer: View {
    let url: URL
    var onFailure: (() -> Void)?
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear {
                let next = AVPlayer(url: url)
                player = next
                next.play()
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                    if next.currentItem?.status == .failed {
                        onFailure?()
                    }
                }
            }
            .onDisappear {
                player?.pause()
                player = nil
            }
    }
}

private struct HardenedYouTubePlayer: UIViewRepresentable {
    let playerURL: String
    var onFailure: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(onFailure: onFailure) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.isScrollEnabled = false
        if let url = URL(string: playerURL) {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            request.setValue("strict-origin-when-cross-origin", forHTTPHeaderField: "Referrer-Policy")
            view.load(request)
        } else {
            onFailure?()
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.onFailure = onFailure
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var onFailure: (() -> Void)?
        init(onFailure: (() -> Void)?) { self.onFailure = onFailure }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            onFailure?()
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            onFailure?()
        }
    }
}
