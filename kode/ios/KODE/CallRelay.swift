import Foundation
import KODECore

enum KODEHTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 90
        config.httpMaximumConnectionsPerHost = 6
        config.httpShouldUsePipelining = true
        return URLSession(configuration: config)
    }()
}

/// RAM-only encrypted call audio over HTTP/2 long-poll.
/// Grok Build's public edge strips WebSocket upgrades, so POST/GET `/v1/call-audio` is the primary path.
final class CallRelay: NSObject {
    var onFrame: ((Data) -> Void)?
    var onVideo: ((Data) -> Void)?
    var onControl: ((String) -> Void)?
    var onSignal: ((Data) -> Void)?
    private var session: URLSession?
    private var sequence: UInt32 = 0
    private var lastSeq: Int = -1
    private var signalSequence: UInt32 = 0
    private var lastSignalSeq: Int = -1
    private var seenSignalSeq: Set<Int> = []
    private var wsSubscribed = false
    private var secret = Data()
    private var room = ""
    private var peer = ""
    private var relayBase = ""
    private var pollTask: Task<Void, Never>?
    private var signalPollTask: Task<Void, Never>?
    private var wsTask: URLSessionWebSocketTask?
    private var wsLive = false
    private var pendingPCM = Data()
    private let chunkBytes = 3840
    private let audioQueue = DispatchQueue(label: "app.kode.call-audio-post")
    private let videoQueue = DispatchQueue(label: "app.kode.call-video-post")
    private var videoInFlight = false
    private var latestVideo: Data?
    private let seqLock = NSLock()

    func connect(relayURL: String, room: String, secret: Data) {
        disconnect()
        self.secret = secret
        self.room = room
        self.relayBase = relayURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.peer = String(CallFrame.roomToken().prefix(16))
        sequence = 0
        lastSeq = -1
        signalSequence = 0
        lastSignalSeq = -1
        seenSignalSeq.removeAll()
        wsSubscribed = false
        pendingPCM.removeAll()
        session = KODEHTTP.session
        openCallSocket()
        pollTask = Task { [weak self] in
            var failures = 0
            while let self, !Task.isCancelled, !self.room.isEmpty, !RelayRegionGate.blocked {
                if self.wsLive {
                    failures = 0
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    continue
                }
                let ok = await self.pollAudio()
                if ok {
                    failures = 0
                } else {
                    let delay = PollBackoff.failureDelay(attempt: failures, jitter: Double.random(in: 0...0.4))
                    failures += 1
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
            }
        }
        signalPollTask = Task { [weak self] in
            var failures = 0
            while let self, !Task.isCancelled, !self.room.isEmpty, !RelayRegionGate.blocked {
                let ok = await self.pollSignal()
                if ok {
                    failures = 0
                    try? await Task.sleep(nanoseconds: 200_000_000)
                } else {
                    let delay = PollBackoff.failureDelay(attempt: failures, jitter: Double.random(in: 0...0.4))
                    failures += 1
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
            }
        }
    }

    private func openCallSocket() {
        guard let url = URL(string: relayBase.replacingOccurrences(of: "https://", with: "wss://").replacingOccurrences(of: "http://", with: "ws://") + "/v1/ws") else { return }
        var request = URLRequest(url: url)
        RelayAuth.apply(to: &request)
        let task = (session ?? KODEHTTP.session).webSocketTask(with: request)
        wsTask = task
        task.resume()
        sendWS(["t": "call.sub", "room": room, "peer": peer])
        listenWS()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self, !self.wsLive else { return }
            self.wsTask?.cancel(with: .goingAway, reason: nil)
            self.wsTask = nil
        }
    }

    private func listenWS() {
        wsTask?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure:
                self.wsLive = false
            case .success(let message):
                self.wsLive = true
                if case .string(let text) = message,
                   let data = text.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let t = json["t"] as? String {
                    if t == "ok" {
                        self.wsSubscribed = true
                    } else if t == "call.audio" {
                        let kind = json["kind"] as? String ?? "audio"
                        if kind == "hangup" || kind == "decline" || kind == "video_off" {
                            self.onControl?(kind)
                        } else if let b64 = json["b"] as? String, let blob = Data(base64Encoded: b64) {
                            if kind == "video" { self.openVideo(blob) } else { self.open(blob) }
                        }
                    } else if t == "call.signal", let b64 = json["b"] as? String, let blob = Data(base64Encoded: b64) {
                        let seq = json["seq"] as? Int ?? -1
                        self.deliverSignal(blob, seq: seq)
                    }
                }
                self.listenWS()
            }
        }
    }

    private func sendWS(_ object: [String: Any], completion: ((Error?) -> Void)? = nil) {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else {
            completion?(NSError(domain: "KODECall", code: 41))
            return
        }
        guard let wsTask else {
            completion?(NSError(domain: "KODECall", code: 42))
            return
        }
        wsTask.send(.string(text)) { error in
            completion?(error)
        }
    }

    func send(pcm: Data) {
        guard !secret.isEmpty, !pcm.isEmpty else { return }
        pendingPCM.append(pcm)
        while pendingPCM.count >= chunkBytes {
            let chunk = pendingPCM.prefix(chunkBytes)
            pendingPCM.removeFirst(chunkBytes)
            postSealed(Data(chunk), kind: "audio")
        }
    }

    func sendControl(_ kind: String) {
        postRaw(Data(kind.utf8), kind: kind)
    }

    func sendSignal(_ blob: Data) {
        guard !blob.isEmpty, !room.isEmpty else { return }
        seqLock.lock()
        signalSequence &+= 1
        let seq = signalSequence
        seqLock.unlock()
        var components = URLComponents(string: "\(relayBase)/v1/call-signal")
        components?.queryItems = [
            URLQueryItem(name: "room", value: room),
            URLQueryItem(name: "sender", value: peer),
            URLQueryItem(name: "seq", value: String(seq)),
        ]
        if wsLive && wsSubscribed {
            sendWS(["t": "call.signal", "room": room, "seq": Int(seq), "b": blob.base64EncodedString()]) { [weak self] error in
                guard error != nil else { return }
                self?.postSignalHTTP(blob, url: components?.url)
            }
            return
        }
        postSignalHTTP(blob, url: components?.url)
    }

    private func postSignalHTTP(_ blob: Data, url: URL?) {
        guard let url else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = blob
        request.timeoutInterval = 8
        RelayAuth.apply(to: &request, body: blob)
        audioQueue.async {
            (self.session ?? KODEHTTP.session).dataTask(with: request) { _, _, _ in }.resume()
        }
    }

    func sendVideo(_ jpeg: Data) {
        guard !secret.isEmpty, !jpeg.isEmpty else { return }
        videoQueue.async { [weak self] in
            guard let self else { return }
            self.latestVideo = jpeg
            self.flushLatestVideo()
        }
    }

    func disconnect() {
        if !pendingPCM.isEmpty, !secret.isEmpty {
            postSealed(pendingPCM, kind: "audio")
            pendingPCM.removeAll()
        }
        pollTask?.cancel()
        pollTask = nil
        signalPollTask?.cancel()
        signalPollTask = nil
        wsTask?.cancel(with: .goingAway, reason: nil)
        wsTask = nil
        wsLive = false
        wsSubscribed = false
        seenSignalSeq.removeAll()
        session = nil
        secret.removeAll()
        room = ""
        pendingPCM.removeAll()
        videoQueue.async { [weak self] in
            self?.latestVideo = nil
            self?.videoInFlight = false
        }
    }

    private func flushLatestVideo() {
        guard !videoInFlight, let jpeg = latestVideo, !secret.isEmpty else { return }
        latestVideo = nil
        videoInFlight = true
        let key = CallFrame.sharedKey(secret)
        let seq = nextSequence()
        guard let frame = CallFrame.seal(pcm: jpeg, sequence: seq, key: key) else {
            videoInFlight = false
            return
        }
        postRaw(frame, kind: "video", seq: seq) { [weak self] in
            self?.videoQueue.async {
                self?.videoInFlight = false
                self?.flushLatestVideo()
            }
        }
    }

    private func postSealed(_ pcm: Data, kind: String) {
        let key = CallFrame.sharedKey(secret)
        let seq = nextSequence()
        guard let frame = CallFrame.seal(pcm: pcm, sequence: seq, key: key) else { return }
        postRaw(frame, kind: kind, seq: seq)
    }

    private func nextSequence() -> UInt32 {
        seqLock.lock()
        sequence &+= 1
        let value = sequence
        seqLock.unlock()
        return value
    }

    private func postRaw(_ body: Data, kind: String, seq: UInt32? = nil, completion: (() -> Void)? = nil) {
        let usedSeq = seq ?? nextSequence()
        var components = URLComponents(string: "\(relayBase)/v1/call-audio")
        components?.queryItems = [
            URLQueryItem(name: "room", value: room),
            URLQueryItem(name: "sender", value: peer),
            URLQueryItem(name: "seq", value: String(usedSeq)),
            URLQueryItem(name: "kind", value: kind),
        ]
        if wsLive {
            sendWS(["t": "call.audio", "room": room, "seq": Int(usedSeq), "kind": kind, "b": body.base64EncodedString()])
            completion?()
            return
        }
        guard let url = components?.url else {
            completion?()
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        request.timeoutInterval = 8
        RelayAuth.apply(to: &request, body: body)
        let queue = kind == "video" ? videoQueue : audioQueue
        queue.async {
            (self.session ?? KODEHTTP.session).dataTask(with: request) { _, _, _ in
                completion?()
            }.resume()
        }
    }

    private func pollAudio() async -> Bool {
        var components = URLComponents(string: "\(relayBase)/v1/call-audio")
        components?.queryItems = [
            URLQueryItem(name: "room", value: room),
            URLQueryItem(name: "peer", value: peer),
            URLQueryItem(name: "after", value: String(lastSeq)),
            URLQueryItem(name: "wait", value: "10000"),
        ]
        guard let url = components?.url, let session else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        RelayAuth.apply(to: &request)
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        if http.statusCode == 451 {
            RelayRegionGate.blocked = true
            return false
        }
        guard http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let frames = json["frames"] as? [[String: Any]] else { return false }
        for frame in frames {
            if let seq = frame["seq"] as? Int { lastSeq = max(lastSeq, seq) }
            let kind = frame["kind"] as? String ?? "audio"
            if kind == "hangup" || kind == "decline" || kind == "video_off" {
                onControl?(kind)
                continue
            }
            if let b64 = frame["dataBase64"] as? String, let blob = Data(base64Encoded: b64) {
                if kind == "video" {
                    openVideo(blob)
                } else {
                    open(blob)
                }
            }
        }
        return true
    }

    private func pollSignal() async -> Bool {
        var components = URLComponents(string: "\(relayBase)/v1/call-signal")
        components?.queryItems = [
            URLQueryItem(name: "room", value: room),
            URLQueryItem(name: "peer", value: peer),
            URLQueryItem(name: "after", value: "-1"),
            URLQueryItem(name: "wait", value: "10000"),
        ]
        guard let url = components?.url, let session else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        RelayAuth.apply(to: &request)
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        if http.statusCode == 451 {
            RelayRegionGate.blocked = true
            return false
        }
        guard http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let frames = json["frames"] as? [[String: Any]] else {
            return false
        }
        for frame in frames {
            let seq = frame["seq"] as? Int ?? -1
            if let b64 = frame["dataBase64"] as? String, let blob = Data(base64Encoded: b64) {
                deliverSignal(blob, seq: seq)
            }
        }
        return true
    }

    private func deliverSignal(_ blob: Data, seq: Int) {
        seqLock.lock()
        if seq >= 0 {
            if seenSignalSeq.contains(seq) {
                seqLock.unlock()
                return
            }
            seenSignalSeq.insert(seq)
            lastSignalSeq = max(lastSignalSeq, seq)
        }
        seqLock.unlock()
        onSignal?(blob)
    }

    private func open(_ data: Data) {
        guard !secret.isEmpty else { return }
        let key = CallFrame.sharedKey(secret)
        if let opened = CallFrame.open(data, key: key) {
            onFrame?(opened.pcm)
        }
    }

    private func openVideo(_ data: Data) {
        guard !secret.isEmpty else { return }
        let key = CallFrame.sharedKey(secret)
        if let opened = CallFrame.open(data, key: key) {
            onVideo?(opened.pcm)
        }
    }
}
