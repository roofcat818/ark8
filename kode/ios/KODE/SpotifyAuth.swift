import AuthenticationServices
import Foundation
import KODECore
import UIKit

@MainActor
final class SpotifyAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = SpotifyAuth()
    private var session: ASWebAuthenticationSession?
    private var verifier = ""
    private var expectedState = ""

    var isLinked: Bool {
        KeychainStore.get("spotify.refresh") != nil || KeychainStore.get("spotify.access") != nil
    }

    func connect() async throws {
        guard KodeSpotifyConfig.isConfigured else {
            throw NSError(domain: "KODESpotify", code: 1, userInfo: [NSLocalizedDescriptionKey: "Spotify henüz yapılandırılmadı"])
        }
        verifier = SpotifyPKCE.verifier()
        expectedState = UUID().uuidString
        guard let url = SpotifyPKCE.authorizeURL(
            clientID: KodeSpotifyConfig.clientID,
            challenge: SpotifyPKCE.challenge(for: verifier),
            state: expectedState
        ) else {
            throw NSError(domain: "KODESpotify", code: 2, userInfo: [NSLocalizedDescriptionKey: "Spotify bağlantısı kurulamadı"])
        }
        let callback = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "kode") { callback, error in
                if let callback {
                    continuation.resume(returning: callback)
                } else {
                    continuation.resume(throwing: error ?? NSError(domain: "KODESpotify", code: 3))
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = true
            self.session = session
            session.start()
        }
        try await exchange(callback)
    }

    func disconnect() {
        KeychainStore.delete("spotify.access")
        KeychainStore.delete("spotify.refresh")
        KeychainStore.delete("spotify.expiry")
    }

    func currentlyPlaying() async -> SpotifyPlaybackParse.Outcome {
        guard KodeSpotifyConfig.isConfigured, isLinked else { return .idle }
        if needsRefresh { await refreshIfNeeded() }
        guard let token = accessToken() else { return .unauthorized }
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 12
        guard let (data, response) = try? await KODEHTTP.session.data(for: request),
              let http = response as? HTTPURLResponse else { return .failed }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let outcome = SpotifyPlaybackParse.parse(
            status: http.statusCode,
            retryAfter: http.value(forHTTPHeaderField: "Retry-After"),
            json: json
        )
        if outcome == .unauthorized {
            await refreshIfNeeded(force: true)
        }
        return outcome
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    private var needsRefresh: Bool {
        guard let raw = KeychainStore.get("spotify.expiry"),
              let stamp = String(data: raw, encoding: .utf8),
              let expiry = TimeInterval(stamp) else { return true }
        return Date().timeIntervalSince1970 >= expiry - 60
    }

    private func accessToken() -> String? {
        KeychainStore.get("spotify.access").flatMap { String(data: $0, encoding: .utf8) }
    }

    private func exchange(_ url: URL) async throws {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let code = items.first(where: { $0.name == "code" })?.value ?? ""
        let state = items.first(where: { $0.name == "state" })?.value ?? ""
        guard !code.isEmpty, state == expectedState else {
            throw NSError(domain: "KODESpotify", code: 4, userInfo: [NSLocalizedDescriptionKey: "Spotify yanıtı doğrulanamadı"])
        }
        try await tokenRequest([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": KodeSpotifyConfig.redirectURI,
            "client_id": KodeSpotifyConfig.clientID,
            "code_verifier": verifier,
        ])
    }

    private func refreshIfNeeded(force: Bool = false) async {
        guard force || needsRefresh else { return }
        guard let refresh = KeychainStore.get("spotify.refresh").flatMap({ String(data: $0, encoding: .utf8) }) else { return }
        try? await tokenRequest([
            "grant_type": "refresh_token",
            "refresh_token": refresh,
            "client_id": KodeSpotifyConfig.clientID,
        ])
    }

    private func tokenRequest(_ fields: [String: String]) async throws {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = fields
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)
        let (data, response) = try await KODEHTTP.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String else {
            throw NSError(domain: "KODESpotify", code: 5, userInfo: [NSLocalizedDescriptionKey: "Spotify jetonu alınamadı"])
        }
        KeychainStore.set(Data(access.utf8), account: "spotify.access")
        if let refresh = json["refresh_token"] as? String {
            KeychainStore.set(Data(refresh.utf8), account: "spotify.refresh")
        }
        let expires = (json["expires_in"] as? Double) ?? 3600
        KeychainStore.set(Data(String(Date().timeIntervalSince1970 + expires).utf8), account: "spotify.expiry")
    }
}
