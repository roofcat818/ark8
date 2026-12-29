import Foundation
import SwiftUI
import KODECore

/// Talks to GIPHY directly from the device. Nothing is written to disk.
@MainActor
final class GiphyClient {
    static let shared = GiphyClient()

    private let apiKey: String?
    private let session: URLSession
    private var resolved: [String: (gif: GiphyGIF, at: Date)] = [:]
    private var waiting: [String: [CheckedContinuation<GiphyGIF?, Never>]] = [:]
    private var flushScheduled = false
    private let memoryLifetime: TimeInterval = 10 * 60

    var isConfigured: Bool { apiKey != nil }

    private init() {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "GIPHYAPIKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = GiphyAPI.isUsableKey(raw) ? raw : nil
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 12
        session = URLSession(configuration: config)
    }

    func search(_ query: String) async -> [GiphyGIF] {
        guard let apiKey, let url = GiphyAPI.searchURL(apiKey: apiKey, query: query) else { return [] }
        let gifs = await fetch(url)
        remember(gifs)
        return gifs
    }

    func creator(for id: String) -> String? {
        guard let hit = resolved[id], !hit.gif.creator.isEmpty else { return nil }
        return hit.gif.creator
    }

    /// Resolves a reference to the unmodified media URL GIPHY currently returns.
    func mediaURL(for ref: GiphyRef) async -> String? {
        await gif(id: ref.id)?.mediaURL(ref.rendition)
    }

    func forget(_ id: String) { resolved[id] = nil }

    private func gif(id: String) async -> GiphyGIF? {
        guard apiKey != nil else { return nil }
        if let hit = resolved[id], Date().timeIntervalSince(hit.at) < memoryLifetime { return hit.gif }
        return await withCheckedContinuation { continuation in
            waiting[id, default: []].append(continuation)
            guard !flushScheduled else { return }
            flushScheduled = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 80_000_000)
                await self.flush()
            }
        }
    }

    /// Batches lookups that arrive together into one Get GIFs by ID call.
    private func flush() async {
        flushScheduled = false
        let batch = waiting
        waiting = [:]
        guard let apiKey, !batch.isEmpty else { return }
        let ids = Array(batch.keys)
        var found: [String: GiphyGIF] = [:]
        var start = 0
        while start < ids.count {
            let chunk = Array(ids[start..<min(start + 100, ids.count)])
            start += 100
            guard let url = GiphyAPI.byIDsURL(apiKey: apiKey, ids: chunk) else { continue }
            let gifs = await fetch(url)
            remember(gifs)
            for gif in gifs { found[gif.id] = gif }
        }
        for (id, continuations) in batch {
            for continuation in continuations { continuation.resume(returning: found[id]) }
        }
    }

    private func remember(_ gifs: [GiphyGIF]) {
        let now = Date()
        if resolved.count > 300 { resolved = resolved.filter { now.timeIntervalSince($0.value.at) < memoryLifetime } }
        for gif in gifs { resolved[gif.id] = (gif, now) }
    }

    private func fetch(_ url: URL) async -> [GiphyGIF] {
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
        return GiphyAPI.parse(data)
    }
}

/// Official GIPHY attribution mark from https://media.giphy.com/giphy-attribution-marks.zip.
struct GiphyAttributionMark: View {
    var body: some View {
        Image("PoweredByGiphy")
            .resizable()
            .scaledToFit()
            .frame(width: 150)
            .accessibilityLabel("Powered by GIPHY")
    }
}
