import Foundation
import CallKit
import AVFoundation

/// CallKit integration for E2EE voice calls.
/// Media stays on-device; signaling travels inside sealed envelopes.
/// CallKit's system UI cannot show a custom avatar; the in-app screen does.
final class CallKitBridge: NSObject, CXProviderDelegate {
    static let shared = CallKitBridge()
    private let provider: CXProvider
    private let controller = CXCallController()
    var onAnswer: ((UUID) -> Void)?
    var onEnd: ((UUID) -> Void)?
    var onAudioActivate: ((AVAudioSession) -> Void)?
    var onAudioDeactivate: ((AVAudioSession) -> Void)?

    override init() {
        let config = CXProviderConfiguration(localizedName: "KODE")
        config.supportsVideo = false
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.generic]
        config.includesCallsInRecents = false
        config.ringtoneSound = "kode-ringtone.caf"
        provider = CXProvider(configuration: config)
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    func reportIncoming(uuid: UUID, handle: String) {
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: handle)
        update.hasVideo = false
        update.localizedCallerName = handle
        provider.reportNewIncomingCall(with: uuid, update: update) { _ in }
    }

    func startOutgoing(uuid: UUID, handle: String) {
        let handle = CXHandle(type: .generic, value: handle)
        let action = CXStartCallAction(call: uuid, handle: handle)
        controller.request(CXTransaction(action: action)) { _ in }
    }

    func end(uuid: UUID) {
        let action = CXEndCallAction(call: uuid)
        controller.request(CXTransaction(action: action)) { _ in }
        provider.reportCall(with: uuid, endedAt: Date(), reason: .remoteEnded)
    }

    func providerDidReset(_ provider: CXProvider) {}

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        onAnswer?(action.callUUID)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        onEnd?(action.callUUID)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        onAudioActivate?(audioSession)
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        onAudioDeactivate?(audioSession)
    }
}
