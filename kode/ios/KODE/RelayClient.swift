import Foundation
import KODECore

protocol RelayClientDelegate: AnyObject {
    func relayDidReceive(mailbox: String, id: String, blob: Data)
    func relayDidChange(connected: Bool)
}

final class RelayClient: NSObject, URLSessionWebSocketDelegate {
    weak var delegate: RelayClientDelegate?
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private(set) var connected = false

    func connect(urlString: String) {
        disconnect()
        guard let url = URL(string: urlString) else { return }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        task = session?.webSocketTask(with: url)
        task?.resume()
        listen()
    }

    func disconnect() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        connected = false
        delegate?.relayDidChange(connected: false)
    }

    func subscribe(_ mailboxes: [String]) {
        send(["t": "sub", "m": mailboxes])
    }

    func put(mailbox: String, id: String, blob: Data) {
        send(["t": "put", "m": mailbox, "id": id, "b": blob.base64EncodedString()])
    }

    func ack(mailbox: String, id: String) {
        send(["t": "ack", "m": mailbox, "id": id])
    }

    func putInvite(slot: String, blob: Data) {
        send(["t": "inv.put", "s": slot, "b": blob.base64EncodedString()])
    }

    func takeInvite(slot: String) {
        send(["t": "inv.take", "s": slot])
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
                self.connected = false
                self.delegate?.relayDidChange(connected: false)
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
                    self.delegate?.relayDidReceive(mailbox: mailbox, id: id, blob: blob)
                    self.ack(mailbox: mailbox, id: id)
                }
                self.listen()
            }
        }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        connected = true
        delegate?.relayDidChange(connected: true)
    }
}
