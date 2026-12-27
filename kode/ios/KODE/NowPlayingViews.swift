import SwiftUI
import UIKit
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
