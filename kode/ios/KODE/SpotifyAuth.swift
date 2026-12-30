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
    /// Set only when Spotify rejects the refresh token itself (`invalid_grant`).
    private(set) var refreshRevoked = false
    private var accountID = ""
    var onTokensChanged: (() -> Void)?

    var isLinked: Bool {
        guard !accountID.isEmpty else { return false }
        return read("spotify.refresh") != nil || read("spotify.access") != nil
    }

    func bind(accountID: String) {
        let next = accountID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !next.isEmpty else { return }
        self.accountID = next
        migrateLegacyTokens()
    }

    func exportedRefresh(accountID: String) -> String { string("spotify.refresh", accountID: accountID) }
    func exportedAccess(accountID: String) -> String { string("spotify.access", accountID: accountID) }
    func exportedExpiry(accountID: String) -> String { string("spotify.expiry", accountID: accountID) }
    func exportedUpdatedAt(accountID: String) -> Double {
        Double(string("spotify.updated", accountID: accountID)) ?? 0
    }
    func exportedDisconnected(accountID: String) -> Bool {
        string("spotify.disconnected", accountID: accountID) == "1"
    }

    func restoreBackup(
        accountID: String,
        refresh: String,
        access: String,
        expiry: String,
        updatedAt: Double,
        disconnected: Bool,
        expectedAccountID: String
    ) {
        guard !expectedAccountID.isEmpty else { return }
        if !accountID.isEmpty && accountID != expectedAccountID { return }
        bind(accountID: expectedAccountID)
        let localUpdated = exportedUpdatedAt(accountID: expectedAccountID)
        if updatedAt > 0, localUpdated > updatedAt { return }
        if disconnected {
            clearTokens(markDisconnected: true, updatedAt: updatedAt)
            return
        }
        guard !refresh.isEmpty || !access.isEmpty else { return }
        if !refresh.isEmpty { write(refresh, "spotify.refresh") }
        if !access.isEmpty { write(access, "spotify.access") }
        if !expiry.isEmpty { write(expiry, "spotify.expiry") }
        write(String(updatedAt > 0 ? updatedAt : Date().timeIntervalSince1970), "spotify.updated")
        KeychainStore.delete(scoped("spotify.disconnected"))
        refreshRevoked = false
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
        refreshRevoked = false
        onTokensChanged?()
    }

    func disconnect() {
        clearTokens(markDisconnected: true, updatedAt: Date().timeIntervalSince1970)
        refreshRevoked = false
        onTokensChanged?()
    }

    /// Access token for friends. The refresh token never leaves this device.
    func shareableAccess() -> (token: String, expiry: Double)? {
        guard isLinked, let token = accessToken(), !token.isEmpty else { return nil }
        let expiry = read("spotify.expiry").flatMap { String(data: $0, encoding: .utf8) }.flatMap(Double.init) ?? 0
        guard expiry > Date().timeIntervalSince1970 + 30 else { return nil }
        return (token, expiry)
    }

    func currentlyPlaying(accessToken token: String) async -> SpotifyPlaybackParse.Outcome {
        await playback(token: token)
    }

    func currentlyPlaying() async -> SpotifyPlaybackParse.Outcome {
        guard KodeSpotifyConfig.isConfigured, isLinked else { return .idle }
        if needsRefresh { _ = await refreshIfNeeded() }
        guard let token = accessToken() else {
            // A missing access token is not a disconnect. Keep the refresh token and try again later.
            return refreshRevoked ? .unauthorized : .failed
        }
        let outcome = await playback(token: token)
        guard outcome == .unauthorized else { return outcome }
        let refreshed = await refreshIfNeeded(force: true)
        if refreshed, let fresh = accessToken() {
            let retry = await playback(token: fresh)
            if retry != .unauthorized { return retry }
        }
        // Network errors and a still-refreshable session stay linked.
        return refreshRevoked ? .unauthorized : .failed
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    private var needsRefresh: Bool {
        guard let stamp = read("spotify.expiry").flatMap({ String(data: $0, encoding: .utf8) }),
              let expiry = TimeInterval(stamp) else { return true }
        return Date().timeIntervalSince1970 >= expiry - 60
    }

    private func accessToken() -> String? {
        read("spotify.access").flatMap { String(data: $0, encoding: .utf8) }
    }

    private func scoped(_ base: String, accountID: String? = nil) -> String {
        let id = accountID ?? self.accountID
        return id.isEmpty ? base : "\(base).\(id)"
    }

    private func read(_ base: String) -> Data? {
        guard !accountID.isEmpty else { return nil }
        return KeychainStore.get(scoped(base))
    }

    private func write(_ value: String, _ base: String) {
        guard !accountID.isEmpty else { return }
        KeychainStore.set(Data(value.utf8), account: scoped(base))
    }

    private func string(_ base: String, accountID: String) -> String {
        guard !accountID.isEmpty, let data = KeychainStore.get(scoped(base, accountID: accountID)) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func clearTokens(markDisconnected: Bool, updatedAt: Double) {
        guard !accountID.isEmpty else { return }
        KeychainStore.delete(scoped("spotify.access"))
        KeychainStore.delete(scoped("spotify.refresh"))
        KeychainStore.delete(scoped("spotify.expiry"))
        write(String(updatedAt), "spotify.updated")
        if markDisconnected {
            write("1", "spotify.disconnected")
        }
    }

    /// Moves pre-account tokens into this account once, then deletes the shared keys.
    private func migrateLegacyTokens() {
        guard !accountID.isEmpty else { return }
        if KeychainStore.get(scoped("spotify.refresh")) == nil,
           let legacy = KeychainStore.get("spotify.refresh") {
            KeychainStore.set(legacy, account: scoped("spotify.refresh"))
            if let access = KeychainStore.get("spotify.access") {
                KeychainStore.set(access, account: scoped("spotify.access"))
            }
            if let expiry = KeychainStore.get("spotify.expiry") {
                KeychainStore.set(expiry, account: scoped("spotify.expiry"))
            }
            write(String(Date().timeIntervalSince1970), "spotify.updated")
        }
        KeychainStore.delete("spotify.access")
        KeychainStore.delete("spotify.refresh")
        KeychainStore.delete("spotify.expiry")
    }

    private func playback(token: String) async -> SpotifyPlaybackParse.Outcome {
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 12
        guard let (data, response) = try? await KODEHTTP.session.data(for: request),
              let http = response as? HTTPURLResponse else { return .failed }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return SpotifyPlaybackParse.parse(
            status: http.statusCode,
            retryAfter: http.value(forHTTPHeaderField: "Retry-After"),
            json: json
        )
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

    /// Returns true when a usable access token is in the Keychain afterwards.
    @discardableResult
    private func refreshIfNeeded(force: Bool = false) async -> Bool {
        guard force || needsRefresh else { return accessToken() != nil }
        guard let refresh = read("spotify.refresh").flatMap({ String(data: $0, encoding: .utf8) }),
              !refresh.isEmpty else { return false }
        do {
            try await tokenRequest([
                "grant_type": "refresh_token",
                "refresh_token": refresh,
                "client_id": KodeSpotifyConfig.clientID,
            ])
            refreshRevoked = false
            return accessToken() != nil
        } catch let error as SpotifyTokenError where error.revoked {
            refreshRevoked = true
            return false
        } catch {
            // Offline, timeout, or a temporary Spotify error. Leave the stored tokens alone.
            return false
        }
    }

    private func tokenRequest(_ fields: [String: String]) async throws {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formBody(fields)
        let (data, response) = try await KODEHTTP.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard status == 200,
              let access = json?["access_token"] as? String else {
            let code = (json?["error"] as? String) ?? ""
            throw SpotifyTokenError(revoked: code == "invalid_grant")
        }
        write(access, "spotify.access")
        var rotated = false
        if let refresh = json?["refresh_token"] as? String, !refresh.isEmpty {
            let previous = read("spotify.refresh").flatMap { String(data: $0, encoding: .utf8) }
            write(refresh, "spotify.refresh")
            rotated = previous != refresh
        }
        let expires = (json?["expires_in"] as? Double) ?? 3600
        write(String(Date().timeIntervalSince1970 + expires), "spotify.expiry")
        write(String(Date().timeIntervalSince1970), "spotify.updated")
        KeychainStore.delete(scoped("spotify.disconnected"))
        if rotated || fields["grant_type"] == "authorization_code" {
            onTokensChanged?()
        }
    }

    /// Form encoding that escapes `+`, `/` and `=` so refresh tokens survive the POST.
    private static func formBody(_ fields: [String: String]) -> Data? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return fields
            .map { key, value in
                let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
                let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(encodedKey)=\(encodedValue)"
            }
            .joined(separator: "&")
            .data(using: .utf8)
    }
}

private struct SpotifyTokenError: Error {
    var revoked: Bool
}
