import Foundation
import SwiftUI
import KODECore

/// Talks to KLIPY directly from the device. Nothing is written to disk.
@MainActor
final class KlipyClient {
    static let shared = KlipyClient()

    private let apiKey: String?
    private let session: URLSession
    private var resolved: [String: (gif: KlipyGIF, at: Date)] = [:]
    private var waiting: [String: [CheckedContinuation<KlipyGIF?, Never>]] = [:]
    private var flushScheduled = false
    private let memoryLifetime: TimeInterval = 10 * 60

    var isConfigured: Bool { apiKey != nil }

    private init() {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "KLIPYAPIKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = KlipyAPI.isUsableKey(raw) ? raw : nil
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 12
        session = URLSession(configuration: config)
    }

    func search(_ query: String, customerID: String?) async -> [KlipyGIF] {
        guard let apiKey, let url = KlipyAPI.searchURL(apiKey: apiKey, query: query, customerID: customerID) else { return [] }
        let gifs = await fetch(url)
        remember(gifs)
        return gifs
    }

    /// Resolves a reference to the unmodified media URL KLIPY currently returns.
    func mediaURL(for ref: KlipyRef) async -> String? {
        await gif(slug: ref.slug)?.mediaURL(ref.rendition)
    }

    func forget(_ slug: String) { resolved[slug] = nil }

    private func gif(slug: String) async -> KlipyGIF? {
        guard apiKey != nil else { return nil }
        if let hit = resolved[slug], Date().timeIntervalSince(hit.at) < memoryLifetime { return hit.gif }
        return await withCheckedContinuation { continuation in
            waiting[slug, default: []].append(continuation)
            guard !flushScheduled else { return }
            flushScheduled = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 80_000_000)
                await self.flush()
            }
        }
    }

    private func flush() async {
        flushScheduled = false
        let batch = waiting
        waiting = [:]
        guard let apiKey, !batch.isEmpty else { return }
        let slugs = Array(batch.keys)
        var found: [String: KlipyGIF] = [:]
        var start = 0
        while start < slugs.count {
            let chunk = Array(slugs[start..<min(start + 50, slugs.count)])
            start += 50
            guard let url = KlipyAPI.itemsURL(apiKey: apiKey, slugs: chunk) else { continue }
            let gifs = await fetch(url)
            remember(gifs)
            for gif in gifs { found[gif.slug] = gif }
        }
        for (slug, continuations) in batch {
            for continuation in continuations { continuation.resume(returning: found[slug]) }
        }
    }

    private func remember(_ gifs: [KlipyGIF]) {
        let now = Date()
        if resolved.count > 300 { resolved = resolved.filter { now.timeIntervalSince($0.value.at) < memoryLifetime } }
        for gif in gifs { resolved[gif.slug] = (gif, now) }
    }

    private func fetch(_ url: URL) async -> [KlipyGIF] {
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
        return KlipyAPI.parse(data)
    }
}

/// KLIPY attribution shown wherever GIF results appear.
struct KlipyAttributionMark: View {
    var body: some View {
        Text("Powered by KLIPY")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityLabel("Powered by KLIPY")
    }
}
