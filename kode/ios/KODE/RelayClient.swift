import Foundation
import KODECore

protocol RelayClientDelegate: AnyObject {
    @discardableResult
    func relayDidReceive(mailbox: String, id: String, blob: Data) -> Bool
    func relayDidChange(connected: Bool)
}

final class RelayClient: NSObject, URLSessionWebSocketDelegate {
    weak var delegate: RelayClientDelegate?
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private(set) var connected = false
    private var httpBase: URL?
    private var useHTTPS = false
    private var inbox = ""
    private var pollTask: Task<Void, Never>?
    private var processedIDs: [String] = []
    private var reconnectWork: DispatchWorkItem?
    private var lastURL = ""
    private var consecutiveFailures = 0
    private var pollWaitMs = 5_000
    var onPollCycle: (() -> Void)?

    func setPollWait(_ milliseconds: Int) {
        let next = max(150, milliseconds)
        guard pollWaitMs != next else { return }
        pollWaitMs = next
        if useHTTPS { startInboxPoll() }
    }

    func connect(urlString: String) {
        disconnect()
        lastURL = urlString
        guard let endpoint = Self.normalized(urlString) else { return }
        useHTTPS = false
        httpBase = endpoint.httpBase
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        var request = URLRequest(url: endpoint.wsURL)
        RelayAuth.apply(to: &request)
        task = session?.webSocketTask(with: request)
        task?.resume()
        listen()
        // If the upgrade fails, fall back to HTTPS long-poll.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self, !self.connected, !self.useHTTPS else { return }
            self.startHTTPS(base: endpoint.httpBase)
        }
    }

    func disconnect() {
        reconnectWork?.cancel()
        reconnectWork = nil
        pollTask?.cancel()
        pollTask = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        connected = false
        useHTTPS = false
        delegate?.relayDidChange(connected: false)
    }

    func watchInbox(_ token: String) {
        inbox = token.lowercased()
        if useHTTPS {
            startInboxPoll()
        } else if !inbox.isEmpty {
            send(["t": "sub", "m": [inbox]])
        }
    }

    func put(mailbox: String, id: String, blob: Data, completion: ((Bool) -> Void)? = nil) {
        if useHTTPS {
            postJSON(path: "/v1/send", body: [
                "mailbox": mailbox,
                "id": id,
                "b": blob.base64EncodedString(),
            ]) { ok, _ in
                completion?(ok)
            }
            return
        }
        send(["t": "put", "m": mailbox, "id": id, "b": blob.base64EncodedString()])
        completion?(connected)
    }

    func ack(mailbox: String, id: String) {
        if useHTTPS {
            postJSON(path: "/v1/ack", body: ["mailbox": mailbox, "id": id]) { _, _ in }
            return
        }
        send(["t": "ack", "m": mailbox, "id": id])
    }

    func putInvite(slot: String, blob: Data) {
        if useHTTPS {
            postJSON(path: "/invite", body: ["s": slot, "b": blob.base64EncodedString()]) { _, _ in }
            return
        }
        send(["t": "inv.put", "s": slot, "b": blob.base64EncodedString()])
    }

    func takeInvite(slot: String) {
        send(["t": "inv.take", "s": slot])
    }

    func createHandshake(slot: String, card: Data, completion: @escaping (Bool) -> Void) {
        postJSON(path: "/v1/handshake/create", body: ["slot": slot, "b": card.base64EncodedString()]) { ok, _ in
            completion(ok)
        }
    }

    func claimHandshake(slot: String, card: Data, completion: @escaping (Data?) -> Void) {
        postJSON(path: "/v1/handshake/claim", body: ["slot": slot, "b": card.base64EncodedString()]) { ok, json in
            guard ok, let b64 = json?["b"] as? String, let blob = Data(base64Encoded: b64) else {
                completion(nil)
                return
            }
            completion(blob)
        }
    }

    func pollHandshake(slot: String, completion: @escaping (Data?) -> Void) {
        postJSON(path: "/v1/handshake/poll", body: ["slot": slot]) { ok, json in
            guard ok, let b64 = json?["b"] as? String, let blob = Data(base64Encoded: b64) else {
                completion(nil)
                return
            }
            completion(blob)
        }
    }

    func purgeInbox(_ mailbox: String, completion: (() -> Void)? = nil) {
        postJSON(path: "/v1/inbox/purge", body: ["mailbox": mailbox]) { _, _ in
            completion?()
        }
    }

    func putAndWait(mailbox: String, id: String, blob: Data) async -> Bool {
        await withCheckedContinuation { continuation in
            put(mailbox: mailbox, id: id, blob: blob) { ok in
                continuation.resume(returning: ok)
            }
        }
    }

    func purgeAndWait(_ mailbox: String) async {
        await withCheckedContinuation { continuation in
            purgeInbox(mailbox) {
                continuation.resume()
            }
        }
    }

    private func startHTTPS(base: URL) {
        useHTTPS = true
        httpBase = base
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        checkHealthThenPoll()
    }

    private func checkHealthThenPoll() {
        guard let base = httpBase else { return }
        var request = URLRequest(url: base.appendingPathComponent("health"))
        request.httpMethod = "GET"
        RelayAuth.apply(to: &request)
        KODEHTTP.session.dataTask(with: request) { [weak self] data, response, _ in
            guard let self else { return }
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
                && (data.flatMap { String(data: $0, encoding: .utf8) }?.contains("\"ok\":true") ?? false)
            DispatchQueue.main.async {
                if ok {
                    self.noteSuccess()
                    self.startInboxPoll()
                } else {
                    self.noteFailure()
                }
            }
        }.resume()
    }

    private func startInboxPoll() {
        guard useHTTPS, !inbox.isEmpty else { return }
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while let self, !Task.isCancelled, self.useHTTPS {
                let ok = await self.pollOnce(mailbox: self.inbox)
                await MainActor.run { self.onPollCycle?() }
                if !ok {
                    let delay = min(3, max(1, self.consecutiveFailures))
                    try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
                }
            }
        }
    }

    private func pollOnce(mailbox: String) async -> Bool {
        guard let base = httpBase else { return false }
        var request = URLRequest(url: base.appendingPathComponent("v1/poll"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60
        let payload = (try? JSONSerialization.data(withJSONObject: [
            "mailbox": mailbox,
            "waitMs": pollWaitMs,
        ])) ?? Data()
        request.httpBody = payload
        RelayAuth.apply(to: &request, body: payload)
        do {
            let client = KODEHTTP.session
            let (data, response) = try await client.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let envelopes = json["envelopes"] as? [[String: Any]] else {
                await MainActor.run { self.noteFailure() }
                return false
            }
            await MainActor.run {
                self.noteSuccess()
                for env in envelopes {
                    guard let id = env["id"] as? String else { continue }
                    if let b64 = env["b"] as? String, let blob = Data(base64Encoded: b64) {
                        _ = self.delegate?.relayDidReceive(mailbox: mailbox, id: id, blob: blob)
                    }
                    _ = self.rememberProcessed(id)
                    self.ack(mailbox: mailbox, id: id)
                }
            }
            return true
        } catch {
            if Task.isCancelled { return false }
            await MainActor.run { self.noteFailure() }
            return false
        }
    }

    private func noteSuccess() {
        consecutiveFailures = 0
        if !connected {
            connected = true
            delegate?.relayDidChange(connected: true)
        } else {
            connected = true
        }
    }

    private func noteFailure() {
        consecutiveFailures += 1
        if consecutiveFailures >= 3, connected {
            connected = false
            delegate?.relayDidChange(connected: false)
        }
    }

    private func rememberProcessed(_ id: String) -> Bool {
        let key = id.lowercased()
        if processedIDs.contains(key) { return false }
        processedIDs.append(key)
        if processedIDs.count > 512 {
            processedIDs.removeFirst(processedIDs.count - 512)
        }
        return true
    }

    func fetchTurnCredentials() async -> [IceServerConfig] {
        let fallback = IceServers.stunOnly
        guard let base = httpBase ?? URL(string: RelayConfig.baseURL) else { return fallback }
        var request = URLRequest(url: base.appendingPathComponent("v1/turn-credentials"))
        request.httpMethod = "POST"
        request.timeoutInterval = 8
        let body = Data("{}".utf8)
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        RelayAuth.apply(to: &request, body: body)
        guard let (data, response) = try? await KODEHTTP.session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return fallback }
        return IceServers.parse(json)
    }

    func getJSON(path: String, query: [String: String] = [:]) async -> [String: Any]? {
        let base = httpBase ?? URL(string: RelayConfig.baseURL)
        guard let base else { return nil }
        var components = URLComponents(url: URL(string: path, relativeTo: base)?.absoluteURL ?? base, resolvingAgainstBaseURL: false)
        if !query.isEmpty {
            components?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        RelayAuth.apply(to: &request)
        guard let (data, response) = try? await KODEHTTP.session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func postJSON(path: String, body: [String: Any], completion: @escaping (Bool, [String: Any]?) -> Void) {
        guard let base = httpBase else {
            completion(false, nil)
            return
        }
        var request = URLRequest(url: base.appendingPathComponent(String(path.drop(while: { $0 == "/" }))))
        // appendingPathComponent drops leading slash handling; build manually
        request.url = URL(string: path, relativeTo: base)?.absoluteURL
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60
        let payload = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        request.httpBody = payload
        RelayAuth.apply(to: &request, body: payload)
        KODEHTTP.session.dataTask(with: request) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { completion(ok, json) }
        }.resume()
    }

    private func scheduleReconnect() {
        reconnectWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.lastURL.isEmpty else { return }
            let token = self.inbox
            self.connect(urlString: self.lastURL)
            if !token.isEmpty {
                self.watchInbox(token)
            }
        }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    private func send(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else { return }
        task?.send(.string(text)) { _ in }
    }

    private func listen() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure:
                if !self.useHTTPS {
                    if let base = self.httpBase {
                        self.startHTTPS(base: base)
                    } else {
                        self.connected = false
                        self.delegate?.relayDidChange(connected: false)
                    }
                }
            case .success(let message):
                self.connected = true
                self.delegate?.relayDidChange(connected: true)
                if case .string(let text) = message,
                   let data = text.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let t = json["t"] as? String,
                   t == "env",
                   let mailbox = json["m"] as? String,
                   let id = json["id"] as? String,
                   let b64 = json["b"] as? String,
                   let blob = Data(base64Encoded: b64) {
                    _ = self.delegate?.relayDidReceive(mailbox: mailbox, id: id, blob: blob)
                    _ = self.rememberProcessed(id)
                    self.ack(mailbox: mailbox, id: id)
                }
                self.listen()
            }
        }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        // A real 101 upgrade is required. Some proxies answer 200 with HTML and never open.
        connected = true
        delegate?.relayDidChange(connected: true)
        if !inbox.isEmpty {
            send(["t": "sub", "m": [inbox]])
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if task is URLSessionWebSocketTask, !useHTTPS, let base = httpBase {
            startHTTPS(base: base)
        }
    }

    private struct Endpoint {
        var httpBase: URL
        var wsURL: URL
        var preferHTTPS: Bool
    }

    private static func normalized(_ raw: String) -> Endpoint? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("wss://") { text = "https://" + text.dropFirst(6) }
        if text.hasPrefix("ws://") { text = "http://" + text.dropFirst(5) }
        guard let http = URL(string: text), let host = http.host else { return nil }
        var wsComponents = URLComponents(url: http, resolvingAgainstBaseURL: false)
        wsComponents?.scheme = http.scheme == "http" ? "ws" : "wss"
        wsComponents?.path = "/v1/ws"
        guard let ws = wsComponents?.url else { return nil }
        return Endpoint(httpBase: http, wsURL: ws, preferHTTPS: false)
    }
}
