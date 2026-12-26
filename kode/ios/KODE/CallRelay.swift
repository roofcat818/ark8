import Foundation
import KODECore

/// RAM-only encrypted call audio over HTTP/2 long-poll.
/// Grok Build's public edge strips WebSocket upgrades, so POST/GET `/v1/call-audio` is the primary path.
final class CallRelay: NSObject {
    var onFrame: ((Data) -> Void)?
    var onVideo: ((Data) -> Void)?
    var onControl: ((String) -> Void)?
    private var session: URLSession?
    private var sequence: UInt32 = 0
    private var lastSeq: Int = -1
    private var secret = Data()
    private var room = ""
    private var peer = ""
    private var relayBase = ""
    private var pollTask: Task<Void, Never>?
    private var pendingPCM = Data()
    private let chunkBytes = 3840

    func connect(relayURL: String, room: String, secret: Data) {
        disconnect()
        self.secret = secret
        self.room = room
        self.relayBase = relayURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.peer = String(CallFrame.roomToken().prefix(16))
        sequence = 0
        lastSeq = -1
        pendingPCM.removeAll()
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 15
        config.httpMaximumConnectionsPerHost = 4
        session = URLSession(configuration: config)
        pollTask = Task { [weak self] in
            while let self, !Task.isCancelled, !self.room.isEmpty {
                await self.pollAudio()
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

    func sendVideo(_ jpeg: Data) {
        guard !secret.isEmpty, !jpeg.isEmpty else { return }
        postSealed(jpeg, kind: "video")
    }

    func disconnect() {
        if !pendingPCM.isEmpty, !secret.isEmpty {
            postSealed(pendingPCM, kind: "audio")
            pendingPCM.removeAll()
        }
        pollTask?.cancel()
        pollTask = nil
        session?.finishTasksAndInvalidate()
        session = nil
        secret.removeAll()
        room = ""
        pendingPCM.removeAll()
    }

    private func postSealed(_ pcm: Data, kind: String) {
        let key = CallFrame.sharedKey(secret)
        sequence &+= 1
        guard let frame = CallFrame.seal(pcm: pcm, sequence: sequence, key: key) else { return }
        postRaw(frame, kind: kind, seq: sequence)
    }

    private func postRaw(_ body: Data, kind: String, seq: UInt32? = nil) {
        if seq == nil { sequence &+= 1 }
        let usedSeq = seq ?? sequence
        var components = URLComponents(string: "\(relayBase)/v1/call-audio")
        components?.queryItems = [
            URLQueryItem(name: "room", value: room),
            URLQueryItem(name: "sender", value: peer),
            URLQueryItem(name: "seq", value: String(usedSeq)),
            URLQueryItem(name: "kind", value: kind),
        ]
        guard let url = components?.url else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        (session ?? URLSession.shared).dataTask(with: request).resume()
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
            if kind == "hangup" || kind == "decline" {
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
