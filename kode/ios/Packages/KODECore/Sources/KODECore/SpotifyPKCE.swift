import Foundation
import Crypto

public enum KodeSpotifyConfig {
    /// Owner fills this after registering the Spotify app. Empty hides Spotify in Settings.
    public static let clientID = ""
    public static let redirectURI = "kode://spotify-callback"
    public static let scopes = "user-read-currently-playing user-read-playback-state"
    public static var isConfigured: Bool { !clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

public enum SpotifyPKCE {
    public static func verifier() -> String {
        let bytes = (0..<32).map { _ in UInt8.random(in: 0...255) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func challenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func authorizeURL(clientID: String, challenge: String, state: String) -> URL? {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: KodeSpotifyConfig.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "scope", value: KodeSpotifyConfig.scopes),
        ]
        return components?.url
    }
}

public enum SpotifyPlaybackParse {
    public enum Outcome: Equatable, Sendable {
        case playing(title: String, artist: String, url: String)
        case idle
        case unauthorized
        case rateLimited(retryAfter: TimeInterval)
        case failed
    }

    public static func parse(status: Int, retryAfter: String?, json: [String: Any]?) -> Outcome {
        if status == 204 { return .idle }
        if status == 401 { return .unauthorized }
        if status == 429 {
            let wait = TimeInterval(retryAfter ?? "") ?? 30
            return .rateLimited(retryAfter: max(5, wait))
        }
        guard status == 200, let json else { return .failed }
        let playing = json["is_playing"] as? Bool ?? false
        guard playing, let item = json["item"] as? [String: Any] else { return .idle }
        let title = item["name"] as? String ?? ""
        guard !title.isEmpty else { return .idle }
        let artists = (item["artists"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        let url = ((item["external_urls"] as? [String: Any])?["spotify"] as? String) ?? ""
        return .playing(title: title, artist: artists.joined(separator: ", "), url: url)
    }
}
