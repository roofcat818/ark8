import SwiftUI
import UIKit
import MediaPlayer
import KODECore

struct NowPlayingLine: View {
    @EnvironmentObject var model: AppModel
    let track: NowPlayingTrack?
    @State private var jump = false

    var body: some View {
        if let track, track.isFresh {
            Button {
                jump = true
            } label: {
                Text(track.line)
                    .font(.caption2)
                    .foregroundStyle(model.palette.accent)
                    .lineLimit(1)
            }
            .buttonStyle(KODEPressButtonStyle())
            .confirmationDialog(model.t("nowplaying.jump"), isPresented: $jump, titleVisibility: .visible) {
                if let url = URL(string: track.url), !track.url.isEmpty {
                    Button(model.t("nowplaying.open")) {
                        UIApplication.shared.open(url)
                    }
                }
                Button(model.t("common.close"), role: .cancel) {}
            }
        }
    }
}

struct OwnNowPlayingCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if model.settings.nowPlayingSource != "off",
           let track = model.profile.nowPlaying,
           track.isFresh {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: "1DB954"))
                    .frame(width: 48, height: 48)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.headline)
                            .foregroundStyle(.white)
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text("Şu an çalıyor")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(hex: "1DB954"))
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
                    .fill(Color(hex: "1DB954"))
                    .frame(width: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

/// Top-bar music control. Reads the already published now-playing track; it does not fetch Spotify.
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
                if let artwork, track != nil {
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
        .task(id: track?.line ?? "") { await loadArtwork() }
        .onAppear {
            withAnimation(.linear(duration: 12).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private func loadArtwork() async {
        artwork = nil
        guard let track else { return }
        if track.source == "manual" || track.source == "link" { return }
        if track.source == "appleMusic", let image = appleArtwork() {
            artwork = image
            return
        }
        if track.source == "spotify", let url = spotifyOEmbedURL(track.url) {
            artwork = await fetchArtwork(url)
        }
    }

    private func appleArtwork() -> UIImage? {
        let item = MPMusicPlayerController.systemMusicPlayer.nowPlayingItem
        return item?.artwork?.image(at: CGSize(width: 84, height: 84))
    }

    private func spotifyOEmbedURL(_ trackURL: String) -> URL? {
        guard !trackURL.isEmpty,
              var parts = URLComponents(string: "https://open.spotify.com/oembed") else { return nil }
        parts.queryItems = [URLQueryItem(name: "url", value: trackURL)]
        return parts.url
    }

    private func fetchArtwork(_ url: URL) async -> UIImage? {
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let thumb = json["thumbnail_url"] as? String,
              let imageURL = URL(string: thumb),
              let (imageData, _) = try? await URLSession.shared.data(from: imageURL) else { return nil }
        return UIImage(data: imageData)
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
