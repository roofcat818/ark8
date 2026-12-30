import Foundation
import SwiftUI
import KODECore

/// Talks to KLIPY directly from the device. Nothing is written to disk.
@MainActor
final class KlipyClient {
    static let shared = KlipyClient()

    private let bundledKey: String?
    private let session: URLSession
    private var runtimeKey: String?
    private var runtimeKeyUntil = Date.distantPast
    private var keyFetch: Task<String?, Never>?
    private var resolved: [String: (gif: KlipyGIF, at: Date)] = [:]
    private var waiting: [String: [CheckedContinuation<KlipyGIF?, Never>]] = [:]
    private var flushScheduled = false
    private let memoryLifetime: TimeInterval = 10 * 60
    private let keyCacheAccount = "klipy.client.key"
    private let keyCacheTTL: TimeInterval = 12 * 60 * 60

    var isConfigured: Bool { bundledKey != nil || cachedRuntimeKey() != nil }

    private init() {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "KLIPYAPIKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        bundledKey = KlipyAPI.isUsableKey(raw) ? raw : nil
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 12
        session = URLSession(configuration: config)
    }

    /// Build-time key wins. Otherwise reuse a cached relay key, then fetch one with a signed request.
    func prepare() async -> Bool {
        await resolvedAPIKey() != nil
    }

    func search(_ query: String, customerID: String?) async -> [KlipyGIF] {
        guard let apiKey = await resolvedAPIKey(),
              let url = KlipyAPI.searchURL(apiKey: apiKey, query: query, customerID: customerID) else { return [] }
        let gifs = await fetch(url)
        remember(gifs)
        return gifs
    }

    /// Resolves a reference to the unmodified media URL KLIPY currently returns.
    func mediaURL(for ref: KlipyRef) async -> String? {
        await gif(slug: ref.slug)?.mediaURL(ref.rendition)
    }

    func forget(_ slug: String) { resolved[slug] = nil }

    private func resolvedAPIKey() async -> String? {
        if let bundledKey { return bundledKey }
        if let runtimeKey, runtimeKeyUntil > Date() { return runtimeKey }
        if let cached = cachedRuntimeKey() {
            runtimeKey = cached.key
            runtimeKeyUntil = cached.expiresAt
            return cached.key
        }
        if let keyFetch { return await keyFetch.value }
        let task = Task { @MainActor in await self.fetchRuntimeKey() }
        keyFetch = task
        let key = await task.value
        keyFetch = nil
        return key
    }

    private func cachedRuntimeKey() -> CachedKlipyKey? {
        guard let data = KeychainStore.get(keyCacheAccount),
              let stored = try? JSONDecoder().decode(CachedKlipyKey.self, from: data),
              KlipyAPI.isUsableKey(stored.key),
              stored.expiresAt > Date() else { return nil }
        return stored
    }

    private func fetchRuntimeKey() async -> String? {
        guard let base = URL(string: RelayConfig.baseURL),
              let url = URL(string: "/v1/klipy/key", relativeTo: base)?.absoluteURL else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 8
        let body = Data("{}".utf8)
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("3", forHTTPHeaderField: "X-KODE-Client")
        RelayAuth.apply(to: &request, body: body)
        guard let (data, response) = try? await KODEHTTP.session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let key = json["key"] as? String,
              KlipyAPI.isUsableKey(key) else { return nil }
        let ttl = (json["ttl"] as? Double) ?? keyCacheTTL
        let expires = Date().addingTimeInterval(max(300, min(ttl, keyCacheTTL)))
        runtimeKey = key
        runtimeKeyUntil = expires
        if let encoded = try? JSONEncoder().encode(CachedKlipyKey(key: key, expiresAt: expires)) {
            KeychainStore.set(encoded, account: keyCacheAccount)
        }
        return key
    }

    private func gif(slug: String) async -> KlipyGIF? {
        guard await resolvedAPIKey() != nil else { return nil }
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
        guard let apiKey = await resolvedAPIKey(), !batch.isEmpty else {
            for (_, continuations) in batch {
                for continuation in continuations { continuation.resume(returning: nil) }
            }
            return
        }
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

private struct CachedKlipyKey: Codable {
    var key: String
    var expiresAt: Date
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
