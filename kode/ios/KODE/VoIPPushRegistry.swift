import Foundation
import PushKit
import UIKit

/// Registers a PushKit VoIP token and reports every VoIP push to CallKit immediately.
final class VoIPPushRegistry: NSObject, PKPushRegistryDelegate {
    static let shared = VoIPPushRegistry()
    private var registry: PKPushRegistry?
    var onToken: ((String) -> Void)?
    var onIncoming: ((UUID, String) -> Void)?

    func start() {
        guard registry == nil else { return }
        let next = PKPushRegistry(queue: .main)
        next.delegate = self
        next.desiredPushTypes = [.voIP]
        registry = next
    }

    func pushRegistry(_ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType) {
        guard type == .voIP else { return }
        let token = pushCredentials.token.map { String(format: "%02x", $0) }.joined()
        onToken?(token)
    }

    func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
        guard type == .voIP else { return }
        onToken?("")
    }

    func pushRegistry(
        _ registry: PKPushRegistry,
        didReceiveIncomingPushWith payload: PKPushPayload,
        for type: PKPushType,
        completion: @escaping () -> Void
    ) {
        defer { completion() }
        guard type == .voIP else { return }
        let raw = payload.dictionaryPayload
        let callID = (raw["callId"] as? String) ?? UUID().uuidString
        let uuid = UUID(uuidString: callID) ?? UUID()
        let name = (raw["caller"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "KODE"
        // Apple requires a CallKit report for every VoIP push, including duplicates.
        CallKitBridge.shared.reportIncoming(uuid: uuid, handle: name)
        onIncoming?(uuid, callID)
    }
}
