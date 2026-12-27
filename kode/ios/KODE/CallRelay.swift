import Foundation
import KODECore

enum KODEHTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        config.waitsForConnectivity = true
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
    private var secret = Data()
    private var room = ""
    private var peer = ""
    private var relayBase = ""
    private var pollTask: Task<Void, Never>?
    private var signalPollTask: Task<Void, Never>?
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
        pendingPCM.removeAll()
        session = KODEHTTP.session
        pollTask = Task { [weak self] in
            while let self, !Task.isCancelled, !self.room.isEmpty {
                await self.pollAudio()
            }
        }
        signalPollTask = Task { [weak self] in
            while let self, !Task.isCancelled, !self.room.isEmpty {
                await self.pollSignal()
            }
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
        guard let url = components?.url else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = blob
        request.timeoutInterval = 8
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
        guard let url = components?.url else {
            completion?()
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        request.timeoutInterval = 8
        let queue = kind == "video" ? videoQueue : audioQueue
        queue.async {
            (self.session ?? KODEHTTP.session).dataTask(with: request) { _, _, _ in
                completion?()
            }.resume()
        }
    }

    private func pollAudio() async {
        var components = URLComponents(string: "\(relayBase)/v1/call-audio")
        components?.queryItems = [
            URLQueryItem(name: "room", value: room),
            URLQueryItem(name: "peer", value: peer),
            URLQueryItem(name: "after", value: String(lastSeq)),
            URLQueryItem(name: "wait", value: "10000"),
        ]
        guard let url = components?.url, let session else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let (data, _) = try? await session.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let frames = json["frames"] as? [[String: Any]] else { return }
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
    }

    private func pollSignal() async {
        var components = URLComponents(string: "\(relayBase)/v1/call-signal")
        components?.queryItems = [
            URLQueryItem(name: "room", value: room),
            URLQueryItem(name: "peer", value: peer),
            URLQueryItem(name: "after", value: String(lastSignalSeq)),
            URLQueryItem(name: "wait", value: "10000"),
        ]
        guard let url = components?.url, let session else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let frames = json["frames"] as? [[String: Any]] else {
            try? await Task.sleep(nanoseconds: 400_000_000)
            return
        }
        for frame in frames {
            if let seq = frame["seq"] as? Int { lastSignalSeq = max(lastSignalSeq, seq) }
            if let b64 = frame["dataBase64"] as? String, let blob = Data(base64Encoded: b64) {
                onSignal?(blob)
            }
        }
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
