import SwiftUI
import UIKit
import MediaPlayer
import KODECore

/// Spotify branding per https://developer.spotify.com/documentation/design.
enum SpotifyBrand {
    static func isSpotify(_ track: NowPlayingTrack) -> Bool {
        if track.source == "spotify" { return true }
        guard track.source != "manual", let host = URL(string: track.url)?.host?.lowercased() else { return false }
        return host == "spotify.com" || host.hasSuffix(".spotify.com")
    }

    static func link(_ track: NowPlayingTrack) -> URL? {
        if let url = URL(string: track.url), url.scheme == "https", let host = url.host?.lowercased(),
           host == "spotify.com" || host.hasSuffix(".spotify.com") {
            return url
        }
        return URL(string: "https://open.spotify.com")
    }

    static func open(_ track: NowPlayingTrack) {
        if let url = link(track) { UIApplication.shared.open(url) }
    }

    static func metadata(_ track: NowPlayingTrack) -> String {
        track.artist.isEmpty ? track.title : "\(track.artist) – \(track.title)"
    }

    static func artwork(_ track: NowPlayingTrack) async -> UIImage? {
        guard !track.url.isEmpty, var parts = URLComponents(string: "https://open.spotify.com/oembed") else { return nil }
        parts.queryItems = [URLQueryItem(name: "url", value: track.url)]
        guard let url = parts.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let thumb = json["thumbnail_url"] as? String,
              let imageURL = URL(string: thumb),
              let (imageData, _) = try? await URLSession.shared.data(from: imageURL) else { return nil }
        return UIImage(data: imageData)
    }
}

/// Official white Spotify full logo. Minimum width 70pt.
struct SpotifyLogoMark: View {
    var body: some View {
        Image("SpotifyLogo")
            .resizable()
            .scaledToFit()
            .frame(width: 72)
            .accessibilityLabel("Spotify")
    }
}

/// Official white Spotify icon for tight spaces. Minimum 21pt.
struct SpotifyIconMark: View {
    var side: CGFloat = 21
    var body: some View {
        Image("SpotifyIcon")
            .resizable()
            .scaledToFit()
            .frame(width: max(21, side), height: max(21, side))
            .accessibilityLabel("Spotify")
    }
}

struct NowPlayingLine: View {
    @EnvironmentObject var model: AppModel
    let track: NowPlayingTrack?
    @State private var jump = false

    var body: some View {
        if let track, track.isFresh {
            let spotify = SpotifyBrand.isSpotify(track)
            Button {
                jump = true
            } label: {
                if spotify {
                    HStack(spacing: 8) {
                        SpotifyIconMark()
                        Text(SpotifyBrand.metadata(track))
                            .font(.caption2)
                            .foregroundStyle(model.palette.text)
                            .lineLimit(1)
                    }
                } else {
                    Text(track.line)
                        .font(.caption2)
                        .foregroundStyle(model.palette.accent)
                        .lineLimit(1)
                }
            }
            .buttonStyle(KODEPressButtonStyle())
            .confirmationDialog(model.t("nowplaying.jump"), isPresented: $jump, titleVisibility: .visible) {
                if spotify {
                    Button("Spotify'da aç") { SpotifyBrand.open(track) }
                } else if let url = URL(string: track.url), !track.url.isEmpty {
                    Button(model.t("nowplaying.open")) {
                        UIApplication.shared.open(url)
                    }
                }
                Button(model.t("common.close"), role: .cancel) {}
            } message: {
                if spotify { Text(SpotifyBrand.metadata(track)) }
            }
        }
    }
}

/// Spotify track card: uncropped, static artwork with 4pt corners, the Spotify logo and a link back.
struct SpotifyNowPlayingCard: View {
    @EnvironmentObject var model: AppModel
    let track: NowPlayingTrack
    @State private var artwork: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if let artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(model.palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 12) {
                SpotifyLogoMark()
                Spacer(minLength: 8)
                Button("Spotify'da aç") { SpotifyBrand.open(track) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .buttonStyle(.borderless)
            }
        }
        .padding(12)
        .background(model.palette.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .task(id: track.url) {
            artwork = nil
            let image = await SpotifyBrand.artwork(track)
            if !Task.isCancelled { artwork = image }
        }
    }
}

struct OwnNowPlayingCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if model.settings.nowPlayingSource != "off",
           let track = model.profile.nowPlaying,
           track.isFresh {
            if SpotifyBrand.isSpotify(track) {
                SpotifyNowPlayingCard(track: track)
            } else {
                genericCard(track)
            }
        }
    }

    private func genericCard(_ track: NowPlayingTrack) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(model.palette.accent)
                .frame(width: 48, height: 48)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.headline)
                        .foregroundStyle(model.palette.onAccent)
                )
            VStack(alignment: .leading, spacing: 3) {
                Text("Şu an çalıyor")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
                Text(track.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                Text(track.artist.isEmpty ? track.source : track.artist)
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(model.palette.elevated)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(model.palette.accent)
                .frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Top-bar music control. Spotify shows its icon here; the artwork lives on the Spotify card.
struct NowPlayingTopButton: View {
    @EnvironmentObject var model: AppModel
    var side: CGFloat = 32
    @State private var artwork: UIImage?
    @State private var spin = false
    @State private var pulse = false

    private var track: NowPlayingTrack? {
        guard model.settings.nowPlayingSource != "off",
              let track = model.profile.nowPlaying,
              track.isFresh else { return nil }
        return track
    }

    var body: some View {
        Button { model.showNowPlaying = true } label: {
            ZStack {
                if let track, SpotifyBrand.isSpotify(track) {
                    SpotifyIconMark(side: min(24, side))
                } else if let artwork, track != nil {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: side - 4, height: side - 4)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        .scaleEffect(pulse ? 1.04 : 0.96)
                        .id(track?.line ?? "")
                        .transition(.opacity)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: side > 30 ? 16 : 14, weight: .semibold))
                        .foregroundStyle(model.palette.text)
                        .frame(width: side, height: side)
                }
            }
            .frame(width: side, height: side)
            .animation(.easeInOut(duration: 0.35), value: artwork)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Müzik")
        .task(id: track?.line ?? "") { loadArtwork() }
        .onAppear {
            withAnimation(.linear(duration: 12).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private func loadArtwork() {
        artwork = nil
        guard let track, track.source == "appleMusic" else { return }
        artwork = MPMusicPlayerController.systemMusicPlayer.nowPlayingItem?.artwork?.image(at: CGSize(width: 84, height: 84))
    }
}

struct FeedVideoCardView: View {
    @EnvironmentObject var model: AppModel
    let card: FeedVideoCard
    var onPlay: () -> Void

    var body: some View {
        Button(action: onPlay) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    AsyncImage(url: URL(string: card.thumbnailUrl)) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        model.palette.elevated
                    }
                    .frame(height: 148)
                    .clipped()
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(model.palette.accent)
                }
                Text(card.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(2)
                Text(card.author)
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            .padding(10)
            .background(model.palette.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(model.palette.accent.opacity(0.45), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(KODEPressButtonStyle())
        .frame(maxWidth: 260)
    }
}

extension ChatMessage {
    var feedCard: FeedVideoCard? {
        guard kind == .feedVideo, let payloadJSON, let data = payloadJSON.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(FeedVideoCard.self, from: data)
    }
}
