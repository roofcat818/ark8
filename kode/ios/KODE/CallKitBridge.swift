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
    private var reported = Set<UUID>()
    private var answeredInApp = Set<UUID>()
    var onAnswer: ((UUID) -> Void)?
    var onEnd: ((UUID) -> Void)?
    var onAudioActivate: ((AVAudioSession) -> Void)?
    var onAudioDeactivate: ((AVAudioSession) -> Void)?

    func owns(_ uuid: UUID) -> Bool { reported.contains(uuid) }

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
        reported.insert(uuid)
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: handle)
        update.hasVideo = false
        update.localizedCallerName = handle
        provider.reportNewIncomingCall(with: uuid, update: update) { _ in }
    }

    func startOutgoing(uuid: UUID, handle: String) {
        reported.insert(uuid)
        let handle = CXHandle(type: .generic, value: handle)
        let action = CXStartCallAction(call: uuid, handle: handle)
        controller.request(CXTransaction(action: action)) { _ in }
    }

    func answer(uuid: UUID) {
        guard reported.contains(uuid) else { return }
        answeredInApp.insert(uuid)
        let action = CXAnswerCallAction(call: uuid)
        controller.request(CXTransaction(action: action)) { [weak self] error in
            if error != nil {
                self?.answeredInApp.remove(uuid)
            }
        }
    }

    func reportOutgoingConnected(uuid: UUID) {
        guard reported.contains(uuid) else { return }
        provider.reportOutgoingCall(with: uuid, connectedAt: Date())
    }

    func end(uuid: UUID) {
        reported.remove(uuid)
        answeredInApp.remove(uuid)
        let action = CXEndCallAction(call: uuid)
        controller.request(CXTransaction(action: action)) { _ in }
        provider.reportCall(with: uuid, endedAt: Date(), reason: .remoteEnded)
    }

    func providerDidReset(_ provider: CXProvider) {
        reported.removeAll()
        answeredInApp.removeAll()
        Task { @MainActor in
            CallAudioController.shared.resetFromProviderReset()
        }
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        onEnd?(action.callUUID)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        CallAudioController.sessionQueue.async {
            let session = AVAudioSession.sharedInstance()
            if session.category != .playAndRecord || session.mode != .voiceChat {
                try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP, .allowBluetoothA2DP])
            }
            DispatchQueue.main.async {
                action.fulfill()
                provider.reportOutgoingCall(with: action.callUUID, startedConnectingAt: Date())
            }
        }
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        CallAudioController.sessionQueue.async {
            let session = AVAudioSession.sharedInstance()
            if session.category != .playAndRecord || session.mode != .voiceChat {
                try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP, .allowBluetoothA2DP])
            }
            DispatchQueue.main.async {
                let fromInApp = self.answeredInApp.remove(action.callUUID) != nil
                if !fromInApp {
                    self.onAnswer?(action.callUUID)
                }
                action.fulfill()
            }
        }
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        onAudioActivate?(audioSession)
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        onAudioDeactivate?(audioSession)
    }
}
