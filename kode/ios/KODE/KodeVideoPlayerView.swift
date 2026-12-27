import SwiftUI
import WebKit
import AVKit
import KODECore

struct KodeVideoPlayerView: View {
    @EnvironmentObject var model: AppModel
    let card: FeedVideoCard
    var fillsScreen = false
    var isActive = true
    var onFailure: (() -> Void)? = nil

    var body: some View {
        Group {
            if let stream = directStreamURL {
                NativeStreamPlayer(url: stream, isActive: isActive, onFailure: onFailure)
            } else {
                HardenedYouTubePlayer(
                    playerURL: Self.playerURL(for: card, relayBase: AppModel.liveRelayURL),
                    isActive: isActive,
                    onFailure: onFailure
                )
            }
        }
        .background(Color.black)
        .ignoresSafeArea(edges: fillsScreen ? .all : [])
        .onDisappear {
            FeedPlayback.stopAll()
        }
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

enum FeedPlayback {
    static func stopAll() {
        NotificationCenter.default.post(name: .kodeStopFeedPlayback, object: nil)
    }
}

extension Notification.Name {
    static let kodeStopFeedPlayback = Notification.Name("kodeStopFeedPlayback")
}

private struct NativeStreamPlayer: View {
    let url: URL
    var isActive: Bool
    var onFailure: (() -> Void)?
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear {
                let next = AVPlayer(url: url)
                player = next
                if isActive { next.play() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                    if next.currentItem?.status == .failed {
                        onFailure?()
                    }
                }
            }
            .onChange(of: isActive) { _, active in
                if active {
                    player?.isMuted = false
                    player?.play()
                } else {
                    player?.pause()
                    player?.isMuted = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .kodeStopFeedPlayback)) { _ in
                player?.pause()
                player?.isMuted = true
            }
            .onDisappear {
                player?.pause()
                player?.isMuted = true
                player = nil
            }
    }
}

private struct HardenedYouTubePlayer: UIViewRepresentable {
    let playerURL: String
    var isActive: Bool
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
        context.coordinator.webView = view
        context.coordinator.observeStop()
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
        context.coordinator.setActive(isActive, on: uiView)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.pause(uiView)
        uiView.stopLoading()
        uiView.loadHTMLString("", baseURL: nil)
        coordinator.stopObserving()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var onFailure: (() -> Void)?
        weak var webView: WKWebView?
        private var observer: NSObjectProtocol?
        init(onFailure: (() -> Void)?) { self.onFailure = onFailure }

        func observeStop() {
            observer = NotificationCenter.default.addObserver(
                forName: .kodeStopFeedPlayback,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let view = self?.webView else { return }
                self?.pause(view)
            }
        }

        func stopObserving() {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
        }

        func setActive(_ active: Bool, on webView: WKWebView) {
            if active {
                webView.evaluateJavaScript("document.querySelectorAll('video,audio').forEach(m=>{m.muted=false;m.play&&m.play()})", completionHandler: nil)
            } else {
                pause(webView)
            }
        }

        func pause(_ webView: WKWebView) {
            webView.evaluateJavaScript(
                "document.querySelectorAll('video,audio').forEach(m=>{m.pause();m.muted=true});",
                completionHandler: nil
            )
            webView.evaluateJavaScript(
                "document.querySelectorAll('iframe').forEach(f=>{try{f.contentWindow.postMessage('{\"event\":\"command\",\"func\":\"pauseVideo\",\"args\":\"\"}','*')}catch(e){}});",
                completionHandler: nil
            )
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            onFailure?()
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            onFailure?()
        }
    }
}
