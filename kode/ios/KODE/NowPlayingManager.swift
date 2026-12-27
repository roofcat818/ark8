import Foundation
import MediaPlayer
import UIKit
import KODECore

@MainActor
final class NowPlayingManager: NSObject {
    weak var model: AppModel?
    private var timer: Timer?

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        Task { await refresh() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() async {
        guard let model else { return }
        let source = model.settings.nowPlayingSource
        var track: NowPlayingTrack?
        switch source {
        case "appleMusic":
            track = appleMusicTrack() ?? systemNowPlayingTrack()
        case "spotify":
            track = systemNowPlayingTrack()
        case "manual":
            track = model.profile.nowPlaying
        default:
            track = nil
        }
        if source != "manual" {
            model.applyLocalNowPlaying(track)
        } else {
            model.broadcastProfile()
        }
    }

    func shareManual(title: String, artist: String, url: String) {
        let track = NowPlayingTrack(title: title, artist: artist, source: "manual", url: url)
        model?.applyLocalNowPlaying(track)
    }

    func shareLink(_ raw: String) async {
        guard let model else { return }
        if let resolved = await model.resolveSongLink(raw) {
            model.applyLocalNowPlaying(resolved)
        }
    }

    private func appleMusicTrack() -> NowPlayingTrack? {
        MPMediaLibrary.requestAuthorization { _ in }
        let player = MPMusicPlayerController.systemMusicPlayer
        guard player.playbackState == .playing, let item = player.nowPlayingItem else { return nil }
        let title = item.title ?? ""
        guard !title.isEmpty else { return nil }
        let artist = item.artist ?? ""
        let url = item.assetURL?.absoluteString ?? ""
        return NowPlayingTrack(title: title, artist: artist, source: "appleMusic", url: url)
    }

    private func systemNowPlayingTrack() -> NowPlayingTrack? {
        let info = MPNowPlayingInfoCenter.default().nowPlayingInfo
        let rate = (info?[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.doubleValue ?? 0
        guard rate > 0 else { return appleMusicTrack() }
        let title = (info?[MPMediaItemPropertyTitle] as? String) ?? ""
        guard !title.isEmpty else { return appleMusicTrack() }
        let artist = (info?[MPMediaItemPropertyArtist] as? String) ?? ""
        return NowPlayingTrack(title: title, artist: artist, source: "spotify", url: "")
    }
}
