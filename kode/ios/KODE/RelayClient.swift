import Foundation
import KODECore

enum RelayRegionGate {
    static var blocked = false
}

protocol RelayClientDelegate: AnyObject {
    @discardableResult
    func relayDidReceive(mailbox: String, id: String, blob: Data) -> Bool
    func relayDidChange(connected: Bool)
    func relayRegionBlocked()
    func relayDidCircle(event: String, id: String, kind: String, member: String?)
}

private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func resume(_ body: () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !done else { return }
        done = true
        body()
    }
}

final class RelayClient: NSObject, URLSessionWebSocketDelegate {
    weak var delegate: RelayClientDelegate?
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private(set) var connected = false
    private var httpBase: URL?
    private var useHTTPS = false
    private var inbox = ""
    private var extraMailboxes: [String] = []
    private var regionBlocked = false
    private var pollTask: Task<Void, Never>?
    private var pollLoopRunning = false
    private var processedIDs: [String] = []
    private var failedIDs: Set<String> = []
    private var reconnectWork: DispatchWorkItem?
    private var lastURL = ""
    private var consecutiveFailures = 0
    private var pollWaitMs = 8_000
    private var pingTimer: DispatchSourceTimer?
    private var wsFailures = 0
    private var pendingPuts: [String: (Bool) -> Void] = [:]
    private var putTokens: [String: UUID] = [:]
    private var connecting = false
    private var reconnectAttempt = 0
    private var offlineWork: DispatchWorkItem?
    private var connectGeneration = 0
    private var subscribedKey = ""
    private var pendingAcks: [(mailbox: String, id: String)] = []
    private var ackFlush: DispatchWorkItem?
    var onPollCycle: (() -> Void)?
    var transportName: String { useHTTPS ? "https-poll" : (connected ? "websocket" : "connecting") }

    func setPollWait(_ milliseconds: Int) {
        let next = max(150, milliseconds)
        guard pollWaitMs != next else { return }
        pollWaitMs = next
    }

    func rememberFailed(_ id: String) {
        failedIDs.insert(id.lowercased())
    }

    func connect(urlString: String) {
        if lastURL == urlString, task != nil, connecting || (connected && !useHTTPS) {
            resubscribe()
            return
        }
        tearDownSocket(keepSession: false)
        lastURL = urlString
        guard let endpoint = Self.normalized(urlString) else { return }
        connecting = true
        useHTTPS = false
        httpBase = endpoint.httpBase
        connectGeneration += 1
        let generation = connectGeneration
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        config.waitsForConnectivity = true
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        var request = URLRequest(url: endpoint.wsURL)
        RelayAuth.apply(to: &request)
        task = session?.webSocketTask(with: request)
        task?.resume()
        listen()
        startPing()
        DeliveryMetrics.event("ws-connect", detail: endpoint.wsURL.absoluteString)
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.connectGeneration == generation, !self.connected || self.useHTTPS else { return }
            if let base = self.httpBase { self.startHTTPS(base: base, keepTryingSocket: true) }
        }
    }

    func ensureConnected() {
        if regionBlocked { return }
        if connected && !useHTTPS {
            resubscribe()
            return
        }
        if connecting { return }
        if !lastURL.isEmpty {
            connect(urlString: lastURL)
            resubscribe()
        }
    }

    func keepWarm() {
        ensureConnected()
        if connected && !useHTTPS {
            sendKeepalive()
            DeliveryMetrics.event("ws-warm")
        }
        startPing(interval: 45)
    }

    func disconnect() {
        tearDownSocket(keepSession: false)
        pollTask?.cancel()
        pollTask = nil
        pollLoopRunning = false
        useHTTPS = false
        connecting = false
        markOffline(immediate: true)
    }

    private func tearDownSocket(keepSession: Bool) {
        reconnectWork?.cancel()
        reconnectWork = nil
        pingTimer?.cancel()
        pingTimer = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        if !keepSession {
            session?.invalidateAndCancel()
            session = nil
        }
        connecting = false
        subscribedKey = ""
    }

    func watchInbox(_ token: String) {
        inbox = token.lowercased()
        resubscribe()
    }

    func watchMailboxes(_ tokens: [String]) {
        extraMailboxes = tokens.map { $0.lowercased() }.filter { !$0.isEmpty && $0 != inbox }
        resubscribe()
    }

    private func watchedMailboxes() -> [String] {
        var boxes = extraMailboxes
        if !inbox.isEmpty { boxes.insert(inbox, at: 0) }
        return boxes
    }

    private func resubscribe(force: Bool = false) {
        if useHTTPS {
            startInboxPoll()
            return
        }
        let boxes = watchedMailboxes()
        guard !boxes.isEmpty else { return }
        let key = boxes.sorted().joined(separator: ",")
        if !force, key == subscribedKey { return }
        subscribedKey = key
        send(["t": "sub", "m": boxes])
    }

    private func noteRegionBlock() {
        regionBlocked = true
        RelayRegionGate.blocked = true
        connecting = false
        connected = false
        pollTask?.cancel()
        pollTask = nil
        pollLoopRunning = false
        reconnectWork?.cancel()
        reconnectWork = nil
        delegate?.relayRegionBlocked()
        delegate?.relayDidChange(connected: false)
    }

    func put(mailbox: String, id: String, blob: Data, ephemeral: Bool = false, soft: Bool = false, completion: ((Bool) -> Void)? = nil) {
        let started = Date()
        let mailbox = mailbox.lowercased()
        let id = id.lowercased()
        var body: [String: Any] = [
            "mailbox": mailbox,
            "id": id,
            "b": blob.base64EncodedString(),
        ]
        if ephemeral { body["e"] = true }
        if soft { body["s"] = true }
        if useHTTPS || !connected {
            postJSON(path: "/v1/send", body: body) { ok, _ in
                DeliveryMetrics.mark("send-https", startedAt: started, detail: ok ? "ok" : "fail")
                completion?(ok)
            }
            return
        }
        var payload: [String: Any] = ["t": "put", "m": mailbox, "id": id, "b": blob.base64EncodedString()]
        if ephemeral { payload["e"] = true }
        if soft { payload["s"] = true }
        let envelopeID = id
        pendingPuts[envelopeID] = { [weak self] ok in
            guard let self else {
                completion?(ok)
                return
            }
            if ok {
                DeliveryMetrics.mark("send-ws", startedAt: started, detail: "ok")
                completion?(true)
                return
            }
            self.postJSON(path: "/v1/send", body: body) { fallback, _ in
                DeliveryMetrics.mark("send-https-fallback", startedAt: started, detail: fallback ? "ok" : "fail")
                completion?(fallback)
            }
        }
        send(payload) { [weak self] sent in
            guard let self else { return }
            if !sent {
                let waiter = self.pendingPuts.removeValue(forKey: envelopeID)
                waiter?(false)
            }
        }
        let token = UUID()
        putTokens[envelopeID] = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.putTokens[envelopeID] == token else { return }
            self.putTokens.removeValue(forKey: envelopeID)
            guard let waiter = self.pendingPuts.removeValue(forKey: envelopeID) else { return }
            waiter(false)
        }
    }

    func ack(mailbox: String, id: String) {
        pendingAcks.append((mailbox, id))
        if pendingAcks.count >= 8 {
            flushAcks()
            return
        }
        ackFlush?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flushAcks() }
        ackFlush = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func flushAcks() {
        ackFlush?.cancel()
        ackFlush = nil
        let batch = pendingAcks
        pendingAcks.removeAll()
        guard !batch.isEmpty else { return }
        if useHTTPS {
            for item in batch {
                postJSON(path: "/v1/ack", body: ["mailbox": item.mailbox, "id": item.id]) { _, _ in }
            }
            return
        }
        for item in batch {
            send(["t": "ack", "m": item.mailbox, "id": item.id])
        }
    }

    func putAlanInvite(slot: String, blob: Data, completion: ((Bool) -> Void)? = nil) {
        postJSON(path: "/v1/alan/put", body: ["s": slot, "b": blob.base64EncodedString()]) { ok, _ in
            completion?(ok)
        }
    }

    func putCircle(id: String, kind: String, owner: String, members: [String], slots: [String], roles: [String: String] = [:]) {
        var body: [String: Any] = ["id": id, "kind": kind, "owner": owner, "members": members, "slots": slots]
        if !roles.isEmpty { body["roles"] = roles }
        postJSON(path: "/v1/circle/put", body: body) { _, _ in }
    }

    func moderateCircle(id: String, action: String, target: String, role: String?) {
        guard !target.isEmpty else { return }
        var body: [String: Any] = ["id": id, "action": action, "target": target]
        if let role { body["role"] = role }
        postJSON(path: "/v1/circle/moderate", body: body) { _, _ in }
    }

    func moderateSFU(room: String, alanID: String, alanRoom: String, target: String, action: String, completion: @escaping (Bool) -> Void) {
        postJSON(path: "/v1/sfu/moderate", body: [
            "room": room,
            "alan": alanID,
            "alanRoom": alanRoom,
            "target": target,
            "action": action,
        ]) { ok, json in
            completion(ok && (json?["ok"] as? Bool ?? false))
        }
    }

    func alanKodiModerate(id: String, action: String, target: String, seconds: TimeInterval?, completion: @escaping (Bool) -> Void) {
        var body: [String: Any] = ["id": id, "action": action, "target": target]
        if let seconds { body["seconds"] = seconds }
        postJSON(path: "/v1/alan/kodi", body: body) { ok, json in
            completion(ok && (json?["ok"] as? Bool ?? false))
        }
    }

    func alanKodiPlay(id: String, action: String, body: [String: Any] = [:], completion: @escaping (Bool, [String: Any]?) -> Void) {
        var payload = body
        payload["id"] = id
        payload["action"] = action
        postJSON(path: "/v1/alan/kodi", body: payload) { ok, json in
            completion(ok && (json?["ok"] as? Bool ?? false), json)
        }
    }

    func alanKodiMailboxes(id: String, mailboxes: [String]) {
        postJSON(path: "/v1/alan/kodi", body: ["id": id, "action": "mailboxes", "mailboxes": mailboxes]) { _, _ in }
    }

    func alanKodi(id: String, action: String, on: Bool?, welcome: String?, completion: @escaping (Bool, [String: Any]?) -> Void) {
        var body: [String: Any] = ["id": id, "action": action]
        if let on { body["on"] = on }
        if let welcome { body["welcome"] = welcome }
        postJSON(path: "/v1/alan/kodi", body: body) { ok, json in
            completion(ok && (json?["ok"] as? Bool ?? false), json)
        }
    }

    func syncCircles(completion: @escaping ([String: Any]?) -> Void) {
        postJSON(path: "/v1/circle/sync", body: [:]) { ok, json in
            completion(ok ? json : nil)
        }
    }

    func dropAlanInvite(slot: String) {
        postJSON(path: "/v1/alan/drop", body: ["s": slot]) { _, _ in }
    }

    func peekAlanInvite(code: String, completion: @escaping (Bool) -> Void) {
        guard let base = httpBase ?? URL(string: RelayConfig.baseURL) else {
            completion(false)
            return
        }
        let path = "/v1/public/alan/\(code)"
        guard let url = URL(string: path, relativeTo: base)?.absoluteURL else {
            completion(false)
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        RelayAuth.apply(to: &request)
        KODEHTTP.session.dataTask(with: request) { data, response, _ in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                completion(code == 200 && (json?["exists"] as? Bool) == true)
            }
        }.resume()
    }

    func takeAlanInvite(slot: String, completion: @escaping (Data?) -> Void) {
        postJSON(path: "/v1/alan/take", body: ["s": slot]) { ok, json in
            guard ok, let b64 = json?["b"] as? String else {
                completion(nil)
                return
            }
            completion(Data(base64Encoded: b64))
        }
    }

    func recordSahneVisit(host: String) async -> Bool {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/sahne/visit", body: ["host": host]) { ok, _ in
                continuation.resume(returning: ok)
            }
        }
    }

    func leaveSahneIz(host: String, pose: String, sentence: String) async -> Bool {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/sahne/iz", body: ["host": host, "pose": pose, "sentence": sentence]) { ok, _ in
                continuation.resume(returning: ok)
            }
        }
    }

    func listSahneIz(host: String) async -> [SahneIzItem] {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/sahne/list", body: ["host": host]) { ok, json in
                let raw = (ok ? json?["items"] as? [[String: Any]] : nil) ?? []
                let items = raw.compactMap { row -> SahneIzItem? in
                    guard let id = row["id"] as? String,
                          let from = row["from"] as? String,
                          let pose = row["pose"] as? String,
                          let sentence = row["sentence"] as? String else { return nil }
                    let at = (row["at"] as? Double) ?? Double(row["at"] as? Int ?? 0)
                    return SahneIzItem(id: id, from: from, pose: pose, sentence: sentence, at: Date(timeIntervalSince1970: at / 1000))
                }
                continuation.resume(returning: items)
            }
        }
    }

    func sahneCember(hosts: [String]) async -> [(host: String, izCount: Int, visitedAt: Double?)] {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/sahne/cember", body: ["hosts": hosts]) { ok, json in
                let raw = (ok ? json?["stages"] as? [[String: Any]] : nil) ?? []
                let rows = raw.compactMap { row -> (String, Int, Double?)? in
                    guard let host = row["host"] as? String else { return nil }
                    let count = row["izCount"] as? Int ?? 0
                    let visited = row["visitedAt"] as? Double
                    return (host, count, visited)
                }
                continuation.resume(returning: rows)
            }
        }
    }

    func listFeed(parent: String) async -> [String] {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/feed/list", body: ["parent": parent]) { ok, json in
                continuation.resume(returning: (ok ? json?["ids"] as? [String] : nil) ?? [])
            }
        }
    }

    func listFeed(author: String) async -> [String] {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/feed/list", body: ["author": author]) { ok, json in
                continuation.resume(returning: (ok ? json?["ids"] as? [String] : nil) ?? [])
            }
        }
    }

    func putFeed(id: String, kind: String, blob: Data, parent: String? = nil, reactKind: String? = nil) async -> Bool {
        await putFeedDetailed(id: id, kind: kind, blob: blob, parent: parent, reactKind: reactKind).ok
    }

    func putFeedDetailed(id: String, kind: String, blob: Data, parent: String? = nil, reactKind: String? = nil) async -> (ok: Bool, code: String?) {
        await withCheckedContinuation { continuation in
            var body: [String: Any] = ["id": id, "kind": kind, "b": blob.base64EncodedString()]
            if let parent { body["parent"] = parent }
            if let reactKind { body["reactKind"] = reactKind }
            postJSON(path: "/v1/feed/put", body: body) { ok, json in
                continuation.resume(returning: (ok, json?["c"] as? String))
            }
        }
    }

    func addScore(author: String, item: String, kind: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            postJSON(path: "/v1/score/add", body: ["author": author, "item": item, "kind": kind]) { _, _ in
                continuation.resume()
            }
        }
    }

    func fetchScore(author: String? = nil) async -> Int {
        await withCheckedContinuation { continuation in
            var body: [String: Any] = [:]
            if let author { body["author"] = author }
            postJSON(path: "/v1/score/get", body: body) { ok, json in
                continuation.resume(returning: (ok ? json?["points"] as? Int : nil) ?? 0)
            }
        }
    }

    /// Reads an integer JSON field that may arrive as Int, Double or NSNumber.
    static func jsonInt(_ value: Any?) -> Int? {
        if let n = value as? Int { return n }
        if let n = value as? NSNumber { return n.intValue }
        if let n = value as? Double { return Int(n) }
        return nil
    }

    /// Exact Spark balance in fifths of a point. Older relays without fifths fall back to whole points.
    func fetchScoreFifths(author: String? = nil) async -> Int? {
        await withCheckedContinuation { continuation in
            var body: [String: Any] = [:]
            if let author { body["author"] = author }
            postJSON(path: "/v1/score/get", body: body) { ok, json in
                guard ok, let json else {
                    continuation.resume(returning: nil)
                    return
                }
                if let fifths = RelayClient.jsonInt(json["fifths"]) {
                    continuation.resume(returning: fifths)
                } else if let points = RelayClient.jsonInt(json["points"]) {
                    continuation.resume(returning: points * SparkPoints.fifthsPerPoint)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    func sparkWorldStory(id: String) async -> (ok: Bool, code: String?, sparkCount: Int?) {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/world/spark", body: ["id": id]) { ok, json in
                continuation.resume(returning: (ok, json?["c"] as? String, RelayClient.jsonInt(json?["sparkCount"])))
            }
        }
    }

    struct StoreCatalogEntry {
        var id: String
        var price: Int
    }

    struct StoreInventory {
        var balance: Int
        /// Exact balance in fifths of a point; nil when the relay does not report it.
        var balanceFifths: Int?
        var owned: [String]
        var wishlist: [String] = []
        var catalog: [StoreCatalogEntry]
    }

    struct StorePurchaseResult {
        var ok: Bool
        var code: String?
        var balance: Int
        var balanceFifths: Int?
        var owned: [String]
        var wishlist: [String] = []
    }

    func fetchStoreInventory() async -> StoreInventory? {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/store/inventory", body: [:]) { ok, json in
                guard ok, let json else {
                    continuation.resume(returning: nil)
                    return
                }
                let catalog = (json["catalog"] as? [[String: Any]] ?? []).compactMap { row -> StoreCatalogEntry? in
                    guard let id = row["id"] as? String else { return nil }
                    return StoreCatalogEntry(id: id, price: row["price"] as? Int ?? 0)
                }
                // A missing or non-string owned list is not "owns nothing".
                // Treating it as empty used to wipe Kaptan Tuş and lock its frames.
                guard let owned = json["owned"] as? [String] else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: StoreInventory(
                    balance: json["balance"] as? Int ?? 0,
                    balanceFifths: RelayClient.jsonInt(json["balanceFifths"]),
                    owned: owned,
                    wishlist: json["wishlist"] as? [String] ?? [],
                    catalog: catalog
                ))
            }
        }
    }

    func purchaseStoreItem(item: String, requestId: String) async -> StorePurchaseResult? {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/store/purchase", body: ["item": item, "requestId": requestId]) { ok, json in
                continuation.resume(returning: StorePurchaseResult(
                    ok: ok,
                    code: json?["c"] as? String,
                    balance: json?["balance"] as? Int ?? 0,
                    balanceFifths: RelayClient.jsonInt(json?["balanceFifths"]),
                    owned: json?["owned"] as? [String] ?? [],
                    wishlist: json?["wishlist"] as? [String] ?? []
                ))
            }
        }
    }

    func putWorldStory(id: String, name: String, caption: String, jpeg: Data, acceptRules: Bool) async -> (ok: Bool, code: String?) {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/world/put", body: [
                "id": id,
                "name": name,
                "caption": caption,
                "b": jpeg.base64EncodedString(),
                "acceptRules": acceptRules,
            ]) { ok, json in
                continuation.resume(returning: (ok, json?["c"] as? String))
            }
        }
    }

    func listWorldStories(cursor: String?, limit: Int) async -> (items: [[String: Any]], nextCursor: String?) {
        await withCheckedContinuation { continuation in
            var body: [String: Any] = ["limit": limit]
            if let cursor { body["cursor"] = cursor }
            postJSON(path: "/v1/world/list", body: body) { ok, json in
                continuation.resume(returning: (
                    (ok ? json?["items"] as? [[String: Any]] : nil) ?? [],
                    json?["nextCursor"] as? String
                ))
            }
        }
    }

    func getWorldStory(id: String) async -> Data? {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/world/get", body: ["id": id]) { ok, json in
                continuation.resume(returning: ok ? (json?["b"] as? String).flatMap { Data(base64Encoded: $0) } : nil)
            }
        }
    }

    func deleteWorldStory(id: String) async -> Bool {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/world/delete", body: ["id": id]) { ok, _ in
                continuation.resume(returning: ok)
            }
        }
    }

    func reportWorldStory(id: String, reason: String) async -> (ok: Bool, code: String?) {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/report", body: ["scope": "world", "id": id, "reason": reason]) { ok, json in
                continuation.resume(returning: (ok, json?["c"] as? String))
            }
        }
    }

    func setWorldBlock(target: String, blocked: Bool) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            postJSON(path: blocked ? "/v1/world/block" : "/v1/world/unblock", body: ["target": target]) { _, _ in
                continuation.resume()
            }
        }
    }

    func listWorldBlocks() async -> [String] {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/world/blocks", body: [:]) { ok, json in
                continuation.resume(returning: (ok ? json?["blocked"] as? [String] : nil) ?? [])
            }
        }
    }

    func registerVoIP(token: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            postJSON(path: "/v1/voip/register", body: ["token": token]) { _, _ in
                continuation.resume()
            }
        }
    }

    func wakeVoIP(to: String, callID: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            postJSON(path: "/v1/voip/wake", body: ["to": to, "callId": callID]) { _, _ in
                continuation.resume()
            }
        }
    }

    func registerPushToken(_ token: String, prefs: [String: Any]? = nil) async {
        var body: [String: Any] = ["token": token]
        if let prefs {
            body["prefs"] = prefs
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            postJSON(path: "/v1/push/register", body: body) { _, _ in
                continuation.resume()
            }
        }
    }

    func updatePushPrefs(_ prefs: [String: Any]) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            postJSON(path: "/v1/push/prefs", body: ["prefs": prefs]) { _, _ in
                continuation.resume()
            }
        }
    }

    func sendPushNotify(to recipients: [String], kind: String, eventId: String? = nil, threadId: String? = nil) async {
        guard !recipients.isEmpty else { return }
        var body: [String: Any] = ["to": recipients, "kind": kind]
        if let eventId, !eventId.isEmpty {
            body["eventId"] = eventId
        }
        if let threadId, !threadId.isEmpty {
            body["threadId"] = threadId
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            postJSON(path: "/v1/push/notify", body: body) { _, _ in
                continuation.resume()
            }
        }
    }

    func putAlanCover(id: String, blob: Data) async -> Bool {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/alan/cover/put", body: ["id": id, "b": blob.base64EncodedString()]) { ok, _ in
                continuation.resume(returning: ok)
            }
        }
    }

    func getAlanCover(id: String) async -> Data? {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/alan/cover/get", body: ["id": id]) { ok, json in
                guard ok, let b64 = json?["b"] as? String else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: Data(base64Encoded: b64))
            }
        }
    }

    func dropAlanCover(id: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            postJSON(path: "/v1/alan/cover/drop", body: ["id": id]) { _, _ in
                continuation.resume()
            }
        }
    }

    func getFeed(id: String) async -> Data? {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/feed/get", body: ["id": id]) { ok, json in
                guard ok, let b64 = json?["b"] as? String else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: Data(base64Encoded: b64))
            }
        }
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

    func pollHandshake(slot: String, waitMs: Int = 20_000, completion: @escaping (Data?) -> Void) {
        postJSON(path: "/v1/handshake/poll", body: ["slot": slot, "waitMs": waitMs]) { ok, json in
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
            let gate = ResumeOnce()
            put(mailbox: mailbox, id: id, blob: blob) { ok in
                gate.resume { continuation.resume(returning: ok) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                gate.resume { continuation.resume(returning: false) }
            }
        }
    }

    func purgeAndWait(_ mailbox: String) async {
        await withCheckedContinuation { continuation in
            let gate = ResumeOnce()
            purgeInbox(mailbox) {
                gate.resume { continuation.resume() }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                gate.resume { continuation.resume() }
            }
        }
    }

    private func startHTTPS(base: URL, keepTryingSocket: Bool = false) {
        useHTTPS = true
        httpBase = base
        if !keepTryingSocket {
            task?.cancel(with: .goingAway, reason: nil)
            task = nil
        }
        DeliveryMetrics.event("https-fallback", detail: keepTryingSocket ? "ws-slow" : "ws-down")
        checkHealthThenPoll()
        if keepTryingSocket {
            scheduleReconnect()
        }
    }

    private func checkHealthThenPoll() {
        guard let base = httpBase, !regionBlocked else { return }
        var request = URLRequest(url: base.appendingPathComponent("health"))
        request.httpMethod = "GET"
        RelayAuth.apply(to: &request)
        KODEHTTP.session.dataTask(with: request) { [weak self] data, response, _ in
            guard let self else { return }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 451 {
                DispatchQueue.main.async { self.noteRegionBlock() }
                return
            }
            let ok = code == 200
                && (data.flatMap { String(data: $0, encoding: .utf8) }?.contains("\"ok\":true") ?? false)
            DispatchQueue.main.async {
                if ok {
                    self.noteSuccess()
                    self.startInboxPoll()
                } else {
                    self.noteFailure()
                    let delay = PollBackoff.failureDelay(attempt: self.consecutiveFailures, jitter: Double.random(in: 0...0.4))
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                        self?.checkHealthThenPoll()
                    }
                }
            }
        }.resume()
    }

    private func startInboxPoll() {
        guard useHTTPS, !inbox.isEmpty else { return }
        guard !pollLoopRunning else { return }
        pollLoopRunning = true
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            defer {
                Task { @MainActor in
                    self?.pollLoopRunning = false
                    self?.pollTask = nil
                }
            }
            var failureAttempt = 0
            while let self, !Task.isCancelled, self.useHTTPS, !self.regionBlocked {
                let started = Date()
                var outcome = PollBackoff.Outcome.empty
                for box in self.watchedMailboxes() {
                    if self.regionBlocked { break }
                    let next = await self.pollOnce(mailbox: box, wait: true)
                    outcome = Self.combine(outcome, next)
                }
                await MainActor.run { self.onPollCycle?() }
                let delay: TimeInterval
                if outcome == .failed {
                    delay = PollBackoff.failureDelay(attempt: failureAttempt, jitter: Double.random(in: 0...0.4))
                    failureAttempt += 1
                } else {
                    failureAttempt = 0
                    let longPoll = max(TimeInterval(self.pollWaitMs) / 1000, PollBackoff.minimumInterval)
                    delay = PollBackoff.delayAfterCycle(
                        outcome: outcome,
                        elapsed: Date().timeIntervalSince(started),
                        longPoll: longPoll
                    )
                }
                if delay > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
            }
        }
    }

    private static func combine(_ current: PollBackoff.Outcome, _ next: PollBackoff.Outcome) -> PollBackoff.Outcome {
        if current == .failed || next == .failed { return .failed }
        if current == .deliveredNew || next == .deliveredNew { return .deliveredNew }
        if current == .seenOnly || next == .seenOnly { return .seenOnly }
        return .empty
    }

    /// One-shot non-blocking drain across the user's inbox and all watched group/Alan mailboxes (used on background APNs wake).
    func drainAllMailboxesOnce(fallbackURLString: String? = nil, maxPasses: Int = 24) async -> Bool {
        if httpBase == nil, let url = fallbackURLString, let endpoint = Self.normalized(url) {
            httpBase = endpoint.httpBase
        } else if httpBase == nil {
            httpBase = URL(string: RelayConfig.baseURL)
        }
        let boxes = watchedMailboxes()
        guard !boxes.isEmpty else { return false }
        var deliveredAny = false
        for _ in 0..<max(1, maxPasses) {
            var passDelivered = false
            for box in boxes {
                let outcome = await pollOnce(mailbox: box, wait: false)
                if outcome == .deliveredNew {
                    passDelivered = true
                    deliveredAny = true
                }
            }
            if !passDelivered { break }
        }
        await flushAcksAsync()
        return deliveredAny
    }

    /// Awaits HTTP /v1/ack for all queued acknowledgments before background suspension.
    func flushAcksAsync() async {
        let batch: [(mailbox: String, id: String)] = await MainActor.run {
            self.ackFlush?.cancel()
            self.ackFlush = nil
            let items = self.pendingAcks
            self.pendingAcks.removeAll()
            return items
        }
        guard !batch.isEmpty else { return }
        guard let base = httpBase ?? URL(string: RelayConfig.baseURL) else { return }
        let url = base.appendingPathComponent("v1/ack")
        for item in batch {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 8
            let payload = (try? JSONSerialization.data(withJSONObject: [
                "mailbox": item.mailbox,
                "id": item.id,
            ])) ?? Data()
            request.httpBody = payload
            RelayAuth.apply(to: &request, body: payload)
            _ = try? await KODEHTTP.session.data(for: request)
        }
    }

    private func pollOnce(mailbox: String, wait: Bool = true) async -> PollBackoff.Outcome {
        guard let base = httpBase else { return .failed }
        var request = URLRequest(url: base.appendingPathComponent("v1/poll"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60
        let payload = (try? JSONSerialization.data(withJSONObject: [
            "mailbox": mailbox,
            "waitMs": wait ? pollWaitMs : 0,
        ])) ?? Data()
        request.httpBody = payload
        RelayAuth.apply(to: &request, body: payload)
        do {
            let client = KODEHTTP.session
            let (data, response) = try await client.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 451 {
                await MainActor.run { self.noteRegionBlock() }
                return .failed
            }
            if code == 429 {
                await MainActor.run { self.noteFailure() }
                return .failed
            }
            guard code == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let envelopes = json["envelopes"] as? [[String: Any]] else {
                await MainActor.run { self.noteFailure() }
                return .failed
            }
            var sawNew = false
            var sawSeen = false
            await MainActor.run {
                self.noteSuccess()
                for env in envelopes {
                    guard let id = env["id"] as? String else { continue }
                    let key = id.lowercased()
                    if self.failedIDs.contains(key) || !self.rememberProcessed(id) {
                        sawSeen = true
                        self.ack(mailbox: mailbox, id: id)
                        continue
                    }
                    if let b64 = env["b"] as? String, let blob = Data(base64Encoded: b64) {
                        let started = Date()
                        let accepted = self.delegate?.relayDidReceive(mailbox: mailbox, id: id, blob: blob) ?? false
                        DeliveryMetrics.mark("recv-poll", startedAt: started, detail: accepted ? "ok" : "defer")
                        if accepted {
                            sawNew = true
                            self.ack(mailbox: mailbox, id: id)
                        } else {
                            sawSeen = true
                            self.failedIDs.insert(key)
                            self.ack(mailbox: mailbox, id: id)
                        }
                    }
                }
            }
            if envelopes.isEmpty { return .empty }
            if envelopes.count >= 24 {
                // A full page means more mail may still be waiting from a long offline stretch.
                _ = await self.pollOnce(mailbox: mailbox, wait: false)
            }
            if sawNew { return .deliveredNew }
            if sawSeen { return .seenOnly }
            return .empty
        } catch {
            if Task.isCancelled { return .failed }
            await MainActor.run { self.noteFailure() }
            return .failed
        }
    }

    private func noteSuccess() {
        consecutiveFailures = 0
        reconnectAttempt = 0
        connecting = false
        offlineWork?.cancel()
        offlineWork = nil
        if !connected {
            connected = true
            delegate?.relayDidChange(connected: true)
        } else {
            connected = true
        }
    }

    private func noteFailure() {
        consecutiveFailures += 1
        if consecutiveFailures >= 4 {
            markOffline(immediate: false)
        }
    }

    private func markOffline(immediate: Bool) {
        offlineWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.consecutiveFailures >= 4 || immediate else { return }
            guard self.connected else { return }
            self.connected = false
            self.connecting = false
            self.delegate?.relayDidChange(connected: false)
        }
        offlineWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (immediate ? 0 : 8), execute: work)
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
        guard let (data, response) = try? await KODEHTTP.session.data(for: request) else { return nil }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 451 {
            await MainActor.run { self.noteRegionBlock() }
            return nil
        }
        guard code == 200 else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    func postJSON(path: String, body: [String: Any], completion: @escaping (Bool, [String: Any]?) -> Void) {
        if regionBlocked || RelayRegionGate.blocked {
            completion(false, ["c": "region_not_allowed"])
            return
        }
        let base = httpBase ?? URL(string: RelayConfig.baseURL)
        guard let base else {
            completion(false, nil)
            return
        }
        if httpBase == nil { httpBase = base }
        var request = URLRequest(url: base.appendingPathComponent(String(path.drop(while: { $0 == "/" }))))
        request.url = URL(string: path, relativeTo: base)?.absoluteURL
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60
        let payload = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        request.httpBody = payload
        RelayAuth.apply(to: &request, body: payload)
        KODEHTTP.session.dataTask(with: request) { data, response, _ in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 451 {
                DispatchQueue.main.async {
                    self.noteRegionBlock()
                    completion(false, ["c": "region_not_allowed"])
                }
                return
            }
            let ok = code == 200
            var json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            if code == 429 {
                json = json ?? [:]
                json?["c"] = "rate_limited"
            }
            if code == 413 {
                var body = json ?? [:]
                if body["c"] == nil { body["c"] = "too_large" }
                json = body
            }
            DispatchQueue.main.async { completion(ok, json) }
        }.resume()
    }

    private func scheduleReconnect() {
        reconnectWork?.cancel()
        let base = min(30.0, pow(2.0, Double(min(reconnectAttempt, 4))))
        let delay = base + Double.random(in: 0...0.4) * base
        reconnectAttempt += 1
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.lastURL.isEmpty, !self.regionBlocked else { return }
            if self.connected && !self.useHTTPS { return }
            let token = self.inbox
            self.connecting = false
            self.task = nil
            self.connect(urlString: self.lastURL)
            if !token.isEmpty {
                self.watchInbox(token)
            }
        }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func send(_ object: [String: Any], completion: ((Bool) -> Void)? = nil) {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else {
            completion?(false)
            return
        }
        guard let task else {
            completion?(false)
            return
        }
        task.send(.string(text)) { error in
            completion?(error == nil)
        }
    }

    private func startPing(interval: TimeInterval = 45) {
        pingTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [weak self] in
            guard let self, !self.useHTTPS, self.task != nil else { return }
            self.sendKeepalive()
        }
        pingTimer = timer
        timer.resume()
    }

    private func sendKeepalive() {
        task?.sendPing { [weak self] error in
            guard error != nil else { return }
            DispatchQueue.main.async { self?.noteFailure() }
        }
    }

    private func listen() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure:
                self.wsFailures += 1
                self.connecting = false
                if let base = self.httpBase {
                    self.startHTTPS(base: base, keepTryingSocket: true)
                } else {
                    self.noteFailure()
                }
            case .success(let message):
                self.noteSuccess()
                self.useHTTPS = false
                self.wsFailures = 0
                self.pollTask?.cancel()
                self.pollTask = nil
                self.pollLoopRunning = false
                if case .string(let text) = message,
                   let data = text.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let t = json["t"] as? String {
                    if t == "ok", let id = json["id"] as? String, let waiter = self.pendingPuts.removeValue(forKey: id.lowercased()) {
                        waiter(true)
                    } else if t == "err" {
                        let code = json["c"] as? String ?? ""
                        if ["too_large", "rate_limited", "bad_msg", "queue_full", "bad_bucket"].contains(code) {
                            if let id = json["id"] as? String, let waiter = self.pendingPuts.removeValue(forKey: id.lowercased()) {
                                waiter(false)
                            } else if code != "rate_limited" {
                                let waiters = self.pendingPuts
                                self.pendingPuts.removeAll()
                                waiters.values.forEach { $0(false) }
                            }
                        }
                    }
                }
                if case .string(let text) = message,
                   let data = text.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let t = json["t"] as? String,
                   t == "circle",
                   let event = json["event"] as? String,
                   let id = json["id"] as? String,
                   let kind = json["kind"] as? String {
                    self.delegate?.relayDidCircle(event: event, id: id, kind: kind, member: json["member"] as? String)
                }
                if case .string(let text) = message,
                   let data = text.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let t = json["t"] as? String,
                   t == "env",
                   let mailbox = json["m"] as? String,
                   let id = json["id"] as? String,
                   let b64 = json["b"] as? String,
                   let blob = Data(base64Encoded: b64) {
                    if self.failedIDs.contains(id.lowercased()) || !self.rememberProcessed(id) {
                        self.ack(mailbox: mailbox, id: id)
                    } else {
                        let started = Date()
                        let accepted = self.delegate?.relayDidReceive(mailbox: mailbox, id: id, blob: blob) ?? false
                        DeliveryMetrics.mark("recv-ws", startedAt: started, detail: accepted ? "ok" : "defer")
                        if accepted {
                            self.ack(mailbox: mailbox, id: id)
                        } else {
                            self.failedIDs.insert(id.lowercased())
                            self.ack(mailbox: mailbox, id: id)
                        }
                    }
                }
                self.listen()
            }
        }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        // A real 101 upgrade is required. Some proxies answer 200 with HTML and never open.
        useHTTPS = false
        pollTask?.cancel()
        pollTask = nil
        noteSuccess()
        DeliveryMetrics.event("ws-open")
        subscribedKey = ""
        resubscribe(force: true)
        startPing()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if task is URLSessionWebSocketTask, let base = httpBase {
            connecting = false
            startHTTPS(base: base, keepTryingSocket: true)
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
