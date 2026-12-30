import Foundation
import MediaPlayer
import UIKit
import KODECore

@MainActor
final class NowPlayingManager: NSObject {
    weak var model: AppModel?
    private var timer: Timer?
    private var spotifyBackoffUntil = Date.distantPast
    private var idleSpotifyPolls = 0
    private var appleMusicMisses = 0
    private var lastAppleMusicTrack: NowPlayingTrack?

    func start() {
        bindSpotifyAccount()
        schedule(after: 1)
        Task { await refresh() }
    }

    func prepareAppleMusicAfterRestore() {
        requestAppleMusicAccessIfNeeded()
    }

    private func bindSpotifyAccount() {
        guard let model else { return }
        SpotifyAuth.shared.bind(accountID: model.kodeID)
        SpotifyAuth.shared.onTokensChanged = { [weak model] in
            model?.scheduleBackupSync(immediate: true)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() async {
        guard let model else { return }
        bindSpotifyAccount()
        let source = model.settings.nowPlayingSource
        var track: NowPlayingTrack?
        switch source {
        case "appleMusic":
            requestAppleMusicAccessIfNeeded()
            track = stableAppleMusicTrack()
        case "spotify":
            track = await spotifyTrack()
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
        await refreshFriendSpotify()
        schedule(after: nextInterval(source: source, track: track))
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

    private func schedule(after seconds: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    private func nextInterval(source: String, track: NowPlayingTrack?) -> TimeInterval {
        let background = model?.appIsActive == false
        if source == "spotify" {
            if background { return 90 }
            if track == nil { return idleSpotifyPolls > 2 ? 45 : 20 }
            return 15
        }
        if source == "appleMusic" { return background ? 60 : 6 }
        return background ? 60 : 20
    }

    private func spotifyTrack() async -> NowPlayingTrack? {
        guard Date() >= spotifyBackoffUntil else { return model?.profile.nowPlaying }
        switch await SpotifyAuth.shared.currentlyPlaying() {
        case .playing(let title, let artist, let url):
            idleSpotifyPolls = 0
            return NowPlayingTrack(title: title, artist: artist, source: "spotify", url: url)
        case .idle:
            idleSpotifyPolls += 1
            return nil
        case .unauthorized:
            // A rotated token on the other device looks revoked until this
            // account's encrypted backup supplies the newer refresh token.
            if SpotifyAuth.shared.refreshRevoked, let model {
                switch await model.recoverSpotifyLinkFromBackup() {
                case true:
                    return await spotifyTrack()
                case nil:
                    // Backup unreachable. Keep the link and try again later.
                    return model.profile.nowPlaying
                case false:
                    SpotifyAuth.shared.disconnect()
                    model.updateSettings { $0.nowPlayingSource = "off" }
                    model.toast = "Spotify oturumu sona erdi"
                }
            }
            return model?.profile.nowPlaying
        case .notAllowlisted:
            model?.toast = "Bu Spotify hesabı henüz KODE'ye ekli değil."
            return nil
        case .rateLimited(let retry):
            spotifyBackoffUntil = Date().addingTimeInterval(retry)
            return model?.profile.nowPlaying
        case .failed:
            return model?.profile.nowPlaying
        }
    }

    func refreshSoon() {
        Task { await refresh() }
    }

    /// One last refresh while iOS still grants a short background task.
    func flushBeforeSuspend() {
        var task = UIBackgroundTaskIdentifier.invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "kode.nowplaying") {
            if task != .invalid {
                UIApplication.shared.endBackgroundTask(task)
                task = .invalid
            }
        }
        Task { @MainActor in
            await refresh()
            model?.broadcastProfile(force: true)
            if task != .invalid {
                UIApplication.shared.endBackgroundTask(task)
                task = .invalid
            }
        }
    }

    private func requestAppleMusicAccessIfNeeded() {
        let status = MPMediaLibrary.authorizationStatus()
        guard status == .notDetermined else { return }
        MPMediaLibrary.requestAuthorization { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    private func refreshFriendSpotify() async {
        guard let model else { return }
        let now = Date().timeIntervalSince1970
        for contact in model.contacts where !contact.blocked {
            guard let grant = model.friendSpotifyAccess[contact.id], grant.expiry > now + 15 else { continue }
            let outcome = await SpotifyAuth.shared.currentlyPlaying(accessToken: grant.token)
            switch outcome {
            case .playing(let title, let artist, let url):
                if let idx = model.contacts.firstIndex(where: { $0.id == contact.id }) {
                    model.contacts[idx].nowPlaying = NowPlayingTrack(title: title, artist: artist, source: "spotify", url: url)
                }
            case .idle:
                if let idx = model.contacts.firstIndex(where: { $0.id == contact.id }) {
                    model.contacts[idx].nowPlaying = nil
                }
            case .unauthorized:
                model.friendSpotifyAccess[contact.id] = nil
            default:
                break
            }
        }
    }

    /// Apple Music's playback state flickers. Keep the last real track through a
    /// short miss so friends are not sent a clear and then left waiting on the throttle.
    private func stableAppleMusicTrack() -> NowPlayingTrack? {
        if let fresh = appleMusicTrack() ?? systemNowPlayingTrack() {
            appleMusicMisses = 0
            lastAppleMusicTrack = fresh
            return fresh
        }
        appleMusicMisses += 1
        if appleMusicMisses < 3, let lastAppleMusicTrack, lastAppleMusicTrack.isFresh {
            return lastAppleMusicTrack
        }
        lastAppleMusicTrack = nil
        return nil
    }

    private func appleMusicTrack() -> NowPlayingTrack? {
        let status = MPMediaLibrary.authorizationStatus()
        // notDetermined still allows a read after the prompt; denied does not.
        guard status == .authorized || status == .notDetermined else { return nil }
        let player = MPMusicPlayerController.systemMusicPlayer
        guard let item = player.nowPlayingItem else { return nil }
        let state = player.playbackState
        guard state == .playing || state == .interrupted else { return nil }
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
        return NowPlayingTrack(title: title, artist: artist, source: "appleMusic", url: "")
    }
}
