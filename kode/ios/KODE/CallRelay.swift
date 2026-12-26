import Foundation
import KODECore

/// RAM-only encrypted call audio over the relay WebSocket. Frames are never persisted.
final class CallRelay: NSObject, URLSessionWebSocketDelegate {
    var onFrame: ((Data) -> Void)?
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var sequence: UInt32 = 0
    private var secret = Data()
    private var room = ""

    func connect(relayURL: String, room: String, secret: Data) {
        disconnect()
        self.secret = secret
        self.room = room
        sequence = 0
        guard var components = URLComponents(string: relayURL) else { return }
        components.scheme = (components.scheme == "http") ? "ws" : "wss"
        components.path = "/v1/call-ws"
        components.queryItems = [URLQueryItem(name: "room", value: room)]
        guard let url = components.url else { return }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        task = session?.webSocketTask(with: url)
        task?.resume()
        listen()
    }

    func send(pcm: Data) {
        guard let task, !secret.isEmpty else { return }
        sequence &+= 1
        let key = CallFrame.deriveKey(secret: secret, room: room)
        guard let frame = CallFrame.seal(pcm: pcm, sequence: sequence, key: key) else { return }
        task.send(.data(frame)) { _ in }
    }

    func disconnect() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        secret.removeAll()
        room = ""
    }

    private func listen() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure:
                return
            case .success(let message):
                if case .data(let data) = message, !self.secret.isEmpty {
                    let key = CallFrame.deriveKey(secret: self.secret, room: self.room)
                    if let opened = CallFrame.open(data, key: key) {
                        self.onFrame?(opened.pcm)
                    }
                }
                self.listen()
            }
        }
    }
}
