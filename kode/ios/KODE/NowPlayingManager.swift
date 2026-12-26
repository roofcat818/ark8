import Foundation
import MediaPlayer
import AuthenticationServices
import CryptoKit
import UIKit
import KODECore

@MainActor
final class NowPlayingManager: NSObject, ASWebAuthenticationPresentationContextProviding {
    weak var model: AppModel?
    private var timer: Timer?
    private var authSession: ASWebAuthenticationSession?
    private var spotifyVerifier = ""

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
            track = appleMusicTrack()
        case "spotify":
            track = await spotifyTrack()
        case "lastfm":
            track = await lastFmTrack(user: model.settings.lastFmUsername)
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

    func connectSpotify() {
        guard let model, !model.settings.spotifyClientID.isEmpty else {
            model?.toast = model?.t("nowplaying.spotify.needClient")
            return
        }
        spotifyVerifier = Self.randomVerifier()
        let challenge = Self.challenge(for: spotifyVerifier)
        var parts = URLComponents(string: "https://accounts.spotify.com/authorize")
        parts?.queryItems = [
            URLQueryItem(name: "client_id", value: model.settings.spotifyClientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: "kode://spotify-callback"),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "scope", value: "user-read-currently-playing user-read-playback-state"),
        ]
        guard let url = parts?.url else { return }
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "kode") { [weak self] callback, _ in
            Task { @MainActor in
                await self?.finishSpotify(callback)
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = true
        authSession = session
        session.start()
    }

    func handleSpotifyCallback(_ url: URL) {
        Task { await finishSpotify(url) }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    private func appleMusicTrack() -> NowPlayingTrack? {
        MPMediaLibrary.requestAuthorization { _ in }
        guard let item = MPMusicPlayerController.systemMusicPlayer.nowPlayingItem else { return nil }
        let title = item.title ?? ""
        guard !title.isEmpty else { return nil }
        let artist = item.artist ?? ""
        let url = item.assetURL?.absoluteString ?? ""
        return NowPlayingTrack(title: title, artist: artist, source: "appleMusic", url: url)
    }

    private func lastFmTrack(user: String) async -> NowPlayingTrack? {
        let trimmed = user.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let model else { return nil }
        guard let json = await model.relayGet(path: "/v1/now-playing/lastfm", query: ["user": trimmed]) else { return nil }
        guard let title = json["title"] as? String, !title.isEmpty else { return nil }
        return NowPlayingTrack(
            title: title,
            artist: json["artist"] as? String ?? "",
            source: "lastfm",
            url: json["url"] as? String ?? ""
        )
    }

    private func spotifyTrack() async -> NowPlayingTrack? {
        guard let token = KeychainStore.get("spotify.access").flatMap({ String(data: $0, encoding: .utf8) }) else { return nil }
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let item = json["item"] as? [String: Any],
              let title = item["name"] as? String
        else { return nil }
        let artists = (item["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ") ?? ""
        let url = ((item["external_urls"] as? [String: Any])?["spotify"] as? String) ?? ""
        return NowPlayingTrack(title: title, artist: artists, source: "spotify", url: url)
    }

    private func finishSpotify(_ url: URL?) async {
        guard
            let model,
            let url,
            let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?
                .first(where: { $0.name == "code" })?
                .value
        else { return }
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = [
            "client_id": model.settings.spotifyClientID,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": "kode://spotify-callback",
            "code_verifier": spotifyVerifier,
        ]
        .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
        .joined(separator: "&")
        request.httpBody = Data(body.utf8)
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String
        else { return }
        KeychainStore.set(Data(access.utf8), account: "spotify.access")
        model.updateSettings { $0.nowPlayingSource = "spotify" }
        await refresh()
    }

    private static func randomVerifier() -> String {
        let chars = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return String((0..<64).map { _ in chars.randomElement()! })
    }

    private static func challenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
