import Foundation
import SwiftUI
import Combine
import LocalAuthentication
import UserNotifications
import UIKit
import AVFoundation
import ActivityKit
import CryptoKit
import KODECore
import WebRTC

extension AppModel {
    var missedCallCount: Int {
        calls.filter(\.missed).count
    }

    func startCall(with contact: Contact) {
        if contact.blocked {
            toast = "Bu kişi engelli"
            return
        }
        if !settings.demoMode && !relayConnected {
            toast = "Çevrimdışısınız. Arama başlatılamadı."
            return
        }
        if !settings.demoMode && contact.displayedPresence == .offline {
            toast = "Kişi çevrimdışı. Arama başlatılamadı."
            return
        }
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.micDenied = true
                    self.toast = "KODE şifreli arama için mikrofon izni gerekli"
                    return
                }
                self.beginOutgoingCall(with: contact)
            }
        }
    }

    private func beginOutgoingCall(with contact: Contact) {
        let now = Date()
        let record = CallRecord(
            id: UUID().uuidString,
            contactID: contact.id,
            contactName: contact.displayName,
            outgoing: true,
            missed: false,
            startedAt: now,
            duration: 0,
            relayed: false,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: .twentyFourHours)
        )
        activeCall = record
        callMinimized = false
        markChatRead(record.contactID)
        callPhase = "ringing"
        callRoom = CallFrame.roomToken()
        callKey = CallFrame.freshCallKey()
        relay.setPollWait(200)
        let ringExtra: [String: String] = [
            "room": callRoom,
            "callKey": callKey.base64EncodedString(),
            "callWallpaper": activeCallWallpaper?.rawValue ?? "none",
        ]
        sendCallSignal(type: "ring", callID: record.id, to: contact, extra: ringExtra)
        retryMailboxSignal(type: "ring", callID: record.id, to: contact, extra: ringExtra)
        wakeCalleeVoIP(contact: contact, callID: record.id)
        haptics.playCallTone("tone-ringback", loop: true)
        ringTimeout?.cancel()
        ringTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            guard let self, !Task.isCancelled, self.callPhase == "ringing", self.activeCall?.id == record.id else { return }
            self.toast = "Yanıt yok"
            self.endCall(localOnly: true, missed: true, reason: "ring-timeout", path: "beginOutgoingCall")
        }
    }

    func answerIncomingCall() {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.micDenied = true
                    self.toast = "KODE şifreli arama için mikrofon izni gerekli"
                    return
                }
                self.finishAnsweringIncomingCall()
            }
        }
    }

    private func finishAnsweringIncomingCall() {
        if let call = incomingCall, call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:") {
            answerSharedCall()
            return
        }
        guard var call = incomingCall, let contact = contacts.first(where: { $0.id == call.contactID }) else { return }
        incomingCall = nil
        call.missed = false
        activeCall = call
        callMinimized = false
        markChatRead(call.contactID)
        callPhase = "connecting"
        callConnectedAt = nil
        let answerExtra: [String: String] = [
            "room": callRoom,
            "callKey": callKey.base64EncodedString(),
            "callWallpaper": activeCallWallpaper?.rawValue ?? "none",
        ]
        sendCallSignal(type: "answer", callID: call.id, to: contact, extra: answerExtra)
        retryMailboxSignal(type: "answer", callID: call.id, to: contact, extra: answerExtra)
        relay.setPollWait(200)
        // Stop ringtone before CallAudioController claims .playAndRecord; playing an .ambient
        // tone here triggers an AVAudioSession interruption(.began) right as CallKit activates.
        haptics.stopCallTone()
        haptics.softTick()
        if let uuid = UUID(uuidString: call.id), callsBridge.owns(uuid) {
            callsBridge.answer(uuid: uuid)
        }
        startCallAudio(with: contact)
    }

    func declineIncomingCall() {
        guard let call = incomingCall else { return }
        if call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:") {
            haptics.stopCallTone()
            incomingCall = nil
            callPhase = ""
            if !applyingCallKitEnd, let uuid = UUID(uuidString: call.id) { callsBridge.end(uuid: uuid) }
            return
        }
        guard let contact = contacts.first(where: { $0.id == call.contactID }) else { return }
        haptics.stopCallTone()
        haptics.playCallTone("tone-ended", loop: false)
        sendCallSignal(type: "decline", callID: call.id, to: contact)
        if !callRoom.isEmpty, !callKey.isEmpty {
            callRelay.connect(relayURL: Self.liveRelayURL, room: callRoom, secret: callKey)
            callRelay.sendControl("decline")
            callRelay.disconnect()
        }
        var missed = call
        missed.missed = true
        if settings.callLogRule == .twentyFourHours, Self.shouldRecordInCallHistory(contactID: missed.contactID) { calls.insert(missed, at: 0) }
        incomingCall = nil
        callPhase = ""
        if !applyingCallKitEnd, let uuid = UUID(uuidString: call.id) { callsBridge.end(uuid: uuid) }
        persist()
    }

    func endCall() {
        endCall(localOnly: false, missed: false, reason: "user-hangup", path: "endCall")
    }

    func callDiagnosticKind() -> String {
        if isAlanHangout || callContactID?.hasPrefix("a:") == true || activeCall?.contactID.hasPrefix("a:") == true {
            return "alan"
        }
        if callContactID?.hasPrefix("g:") == true || activeCall?.contactID.hasPrefix("g:") == true {
            return "group"
        }
        return "one-to-one"
    }

    func setCallMuted(_ muted: Bool) {
        if !muted, sfuRoster?.muted.contains(where: { $0 == localCallIdentity || $0 == kodeID }) == true {
            return
        }
        callMuted = muted
        callEngine.muted = muted
        webrtc.muted = muted
        sfu.muted = muted
        publishSelfMute(muted)
    }

    func isParticipantMuted(_ identity: String) -> Bool {
        if identity == localCallIdentity || identity == kodeID { return callMuted }
        if sfuRoster?.selfMuted.contains(identity) == true || sfuRoster?.muted.contains(identity) == true { return true }
        if remotePeerMuted, activeCall?.contactID.hasPrefix("g:") != true, activeCall?.contactID.hasPrefix("a:") != true {
            return true
        }
        return false
    }

    private func publishSelfMute(_ muted: Bool) {
        if !callRoom.isEmpty, sfuRoster != nil || usingSFU || isAlanHangout {
            let room = callRoom
            Task { @MainActor in
                if let snapshot = await SFUClient.setSelfMuted(room: room, muted: muted) {
                    self.sfuRoster = snapshot
                }
            }
        } else if activeCall != nil {
            sendWebRTCSignal(type: "mute", cameraOn: muted)
        }
    }

    func setCallDeafened(_ deafened: Bool) {
        if deafened {
            if !callDeafened { micMutedBeforeDeafen = callMuted }
            callDeafened = true
            setCallMuted(true)
        } else {
            callDeafened = false
            setCallMuted(micMutedBeforeDeafen)
        }
        CallAudioController.shared.setDeafened(deafened)
    }

    func toggleCallDeafened() {
        setCallDeafened(!callDeafened)
    }

    /// Hoparlör never touches the mic. Headphones/Bluetooth open the route sheet; otherwise speaker ↔ ahize.
    func tapCallSpeakerRoute(openPicker: () -> Void) {
        if callHeadsetAvailable || CallAudioController.shared.headsetAvailable {
            openPicker()
            return
        }
        if callAudioOutput == .speaker {
            selectCallOutput(.receiver)
        } else {
            selectCallOutput(.speaker)
        }
    }

    func setCallSpeaker(_ speaker: Bool) {
        selectCallOutput(speaker ? .speaker : (callHeadsetAvailable ? .headset : .receiver))
    }

    func setCallBluetooth(_ bluetooth: Bool) {
        selectCallOutput(bluetooth ? .headset : .receiver)
    }

    func selectCallOutput(_ output: CallAudioOutput) {
        if output == .headset && !CallAudioController.shared.headsetAvailable {
            toast = "Kulaklık bağlı değil"
            return
        }
        CallAudioController.shared.select(output)
        callAudioOutput = CallAudioController.shared.output
        callSpeaker = callAudioOutput == .speaker
        callBluetooth = callAudioOutput == .headset
    }

    func restoreCallAudio() {
        CallAudioController.shared.ensureAlive()
        webrtc.muted = callMuted
        sfu.muted = callMuted
        callEngine.muted = callMuted
    }

    private func startSpeakingLoop() {
        speakingTask?.cancel()
        speakingTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.activeCall != nil {
                self.refreshSpeaking()
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
    }

    func refreshSpeaking() {
        var next = Set<String>()
        let localActive = !callMuted && !callEngine.muted && (
            sfu.isSpeaking(localCallIdentity)
            || webrtc.isLocalSpeaking
            || callEngine.isLocalSpeaking
        )
        if localActive {
            next.insert(localCallIdentity)
            next.insert(kodeID)
        }
        if let roster = sfuRoster {
            let anySpecificRemote = roster.participants.contains { $0.identity != localCallIdentity && sfu.isSpeaking($0.identity) }
            for person in roster.participants where person.tracks.contains(where: { $0.kind == "audio" }) {
                if person.identity == localCallIdentity {
                    if localActive { next.insert(person.identity) }
                } else if sfu.isSpeaking(person.identity) || (!anySpecificRemote && sfu.isSpeaking("remote")) {
                    next.insert(person.identity)
                }
            }
        } else if let call = activeCall, !call.contactID.hasPrefix("g:"), !call.contactID.hasPrefix("a:") {
            if webrtc.isRemoteSpeaking || callEngine.isRemoteSpeaking {
                next.insert(call.contactID)
                next.insert("remote")
            }
        }
        if speakingIDs != next { speakingIDs = next }
        var levels = sfu.speakingLevels
        if let local = levels[localCallIdentity] {
            levels[kodeID] = local
        }
        if speakingLevels != levels { speakingLevels = levels }
    }

    func speakingLevel(for identity: String) -> Double {
        if let level = speakingLevels[identity] { return level }
        if identity == localCallIdentity || identity == kodeID {
            return speakingLevels[localCallIdentity] ?? speakingLevels[kodeID] ?? 0
        }
        return speakingIDs.contains(identity) ? 0.35 : 0
    }

    static func shouldRecordInCallHistory(contactID: String) -> Bool {
        !contactID.hasPrefix("g:") && !contactID.hasPrefix("a:")
    }

    func noteCallVideoChanged() {
        guard activeCall != nil else { return }
        let shared = activeCall?.contactID.hasPrefix("g:") == true || activeCall?.contactID.hasPrefix("a:") == true
        // Screen share is video only. It must not flip the call into video-chat routing
        // or re-apply the audio port; that blocked the main thread past the watchdog.
        CallAudioController.shared.updateVideo(callCameraOn || remoteWebRTCVideo, shared: shared)
    }

    func flipCallCamera() {
        callCamera.flip()
    }

    func inviteContactToActiveCall(_ contact: Contact) {
        guard contact.displayedPresence != .offline else {
            toast = "Kişi çevrimdışı"
            return
        }
        if let call = activeCall, call.contactID.hasPrefix("g:"),
           let group = groups.first(where: { "g:\($0.id)" == call.contactID }) {
            inviteToGroup(contact, group: group)
            return
        }
        if let call = activeCall, call.contactID.hasPrefix("a:") {
            toast = "Alan aramasına yalnızca Alan üyeleri katılabilir"
            return
        }
        toast = "Kişi eklemek için grup araması gerekir"
    }

    func toggleCallCamera() {
        if callCameraOn {
            stopCallCamera()
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.cameraDenied = true
                    self.toast = "Kamera izni gerekli"
                    return
                }
                if self.usingSFU {
                    if let roster = self.sfuRoster, !roster.cameraSlotsFree, !self.callCameraOn {
                        self.toast = "Aynı anda en fazla 4 kamera açılabilir"
                        return
                    }
                    let ok = await self.sfu.setCameraEnabled(true)
                    if ok {
                        self.callCameraOn = true
                        self.callScreenOn = false
                        self.noteScreenShareSession()
                        self.noteCallVideoChanged()
                    } else {
                        self.toast = "Kamera açılamadı"
                    }
                } else if self.fallbackMachine.usesRelayMedia {
                    do {
                        self.callCamera.onJPEG = { [weak self] jpeg in
                            self?.callRelay.sendVideo(jpeg)
                        }
                        try self.callCamera.start()
                        self.callCameraOn = true
                        self.noteCallVideoChanged()
                    } catch {
                        self.toast = "Kamera başlatılamadı"
                    }
                } else {
                    self.webrtc.setCameraEnabled(true)
                    self.callCameraOn = true
                    self.sendWebRTCSignal(type: "camera", cameraOn: true)
                    self.noteCallVideoChanged()
                }
            }
        }
    }

    func toggleCallScreenShare() {
        CallDiagnosticLog.shared.record(
            "share-tapped",
            detail: "kind=\(callDiagnosticKind()) on=\(callScreenOn) path=\(usingSFU ? "sfu" : "p2p")"
        )
        guard KODEFeatureFlags.screenSharingEnabled else {
            callScreenOn = false
            remoteScreenShare = false
            return
        }
        guard activeCall != nil else {
            toast = "Ekran paylaşımı için önce ses odasına katıl"
            return
        }
        if callScreenOn {
            CallDiagnosticLog.shared.record("broadcast-stopped", detail: "by=local path=toggleCallScreenShare")
            Task { @MainActor in
                if self.usingSFU {
                    _ = await self.sfu.setScreenShareEnabled(false)
                } else {
                    self.webrtc.setScreenShareEnabled(false)
                }
                self.callScreenOn = false
                self.noteScreenShareSession()
                self.webrtcLocalTrack = nil
                self.sfu.muted = self.callMuted
                self.webrtc.muted = self.callMuted
                if !self.usingSFU {
                    self.sendWebRTCSignal(type: "screen", cameraOn: false)
                }
                self.noteCallVideoChanged()
            }
            return
        }
        Task { @MainActor in
            if self.usingSFU {
                if self.sfuRoster?.participants.contains(where: {
                    $0.screenShare && $0.identity != self.localCallIdentity && $0.identity != self.kodeID
                }) == true {
                    self.toast = "Şu anda başka biri ekran paylaşıyor"
                    return
                }
                self.sfu.onBroadcastStopped = { [weak self] in
                    Task { @MainActor in
                        guard let self, self.callScreenOn else { return }
                        self.toggleCallScreenShare()
                    }
                }
                let ok = await self.sfu.setScreenShareEnabled(true)
                if ok {
                    self.callScreenOn = true
                    self.callCameraOn = false
                    self.webrtcLocalTrack = nil
                    self.noteScreenShareSession()
                    self.sfu.muted = self.callMuted
                    self.noteCallVideoChanged()
                } else if self.sfuRoster?.participants.contains(where: {
                    $0.screenShare && $0.identity != self.localCallIdentity && $0.identity != self.kodeID
                }) == true {
                    self.toast = "Şu anda başka biri ekran paylaşıyor"
                } else {
                    self.toast = "Ekran paylaşımı başlatılamadı"
                }
                return
            }
            if self.isAlanHangout || self.activeCall?.contactID.hasPrefix("g:") == true {
                self.toast = "Ekran paylaşımı için ses odası bağlantısı gerekli"
                return
            }
            self.webrtc.setCameraEnabled(false)
            self.webrtc.onBroadcastStopped = { [weak self] in
                Task { @MainActor in
                    guard let self, self.callScreenOn else { return }
                    self.toggleCallScreenShare()
                }
            }
            self.webrtc.onBroadcastStarted = { [weak self] in
                Task { @MainActor in
                    guard let self, self.activeCall != nil, !self.callScreenOn else { return }
                    self.callScreenOn = true
                    self.callCameraOn = false
                    self.webrtcLocalTrack = nil
                    self.sendWebRTCSignal(type: "screen", cameraOn: true)
                    self.noteScreenShareSession()
                    self.noteCallVideoChanged()
                }
            }
            self.webrtc.setScreenShareEnabled(true)
            self.callCameraOn = false
            self.webrtcLocalTrack = nil
        }
    }

    func noteScreenShareSession() {
        if callScreenOn {
            if screenShareStartedAt == nil { screenShareStartedAt = Date() }
            startScreenShareActivity()
            startScreenShareWatch()
        } else {
            screenShareStartedAt = nil
            endScreenShareActivity()
            stopScreenShareWatch()
        }
    }

    private func startScreenShareWatch() {
        screenShareWatch?.invalidate()
        ScreenShareIPC.beatHeartbeat()
        screenShareWatch = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.callScreenOn else { return }
                ScreenShareIPC.beatHeartbeat()
                if ScreenShareIPC.defaults()?.bool(forKey: ScreenShareIPC.defaultsStopKey) == true {
                    CallDiagnosticLog.shared.record("broadcast-stopped", detail: "by=extension path=stopFlag")
                    self.toggleCallScreenShare()
                }
            }
        }
        guard !screenShareWatching else { return }
        screenShareWatching = true
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            observer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                let model = Unmanaged<AppModel>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in
                    guard model.callScreenOn else { return }
                    CallDiagnosticLog.shared.record("broadcast-stopped", detail: "by=extension path=darwinStop")
                    model.toggleCallScreenShare()
                }
            },
            ScreenShareIPC.darwinStop,
            nil,
            .deliverImmediately
        )
    }

    private func stopScreenShareWatch() {
        screenShareWatch?.invalidate()
        screenShareWatch = nil
        if screenShareWatching {
            CFNotificationCenterRemoveObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                Unmanaged.passUnretained(self).toOpaque(),
                CFNotificationName(ScreenShareIPC.darwinStop),
                nil
            )
            screenShareWatching = false
        }
    }

    private func startScreenShareActivity() {
        guard ScreenShareSafety.shareContinues(liveActivityStarted: false, appGroupAvailable: ScreenShareIPC.containerURL() != nil) else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = ScreenShareAttributes.ContentState(
            startedAt: screenShareStartedAt ?? Date(),
            peerName: activeCall?.contactName ?? "KODE"
        )
        if let screenShareActivity {
            Task {
                await screenShareActivity.update(ActivityContent(state: state, staleDate: nil))
            }
            return
        }
        let attributes = ScreenShareAttributes(callID: activeCall?.id ?? UUID().uuidString)
        Task { @MainActor in
            do {
                self.screenShareActivity = try Activity.request(
                    attributes: attributes,
                    content: ActivityContent(state: state, staleDate: nil),
                    pushType: nil
                )
            } catch {
                self.screenShareActivity = nil
            }
        }
    }

    private func endScreenShareActivity() {
        let current = screenShareActivity
        screenShareActivity = nil
        Task {
            await current?.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func wakeCalleeVoIP(contact: Contact, callID: String) {
        guard let to = relayIdentity(for: contact.signingPub) else { return }
        Task { await relay.wakeVoIP(to: to, callID: callID) }
    }

    private func reportIncomingCallIfNeeded(callID: String, name: String) {
        if pendingVoIPCallID == callID { return }
        guard UIApplication.shared.applicationState != .active else { return }
        guard let uuid = UUID(uuidString: callID) else { return }
        callsBridge.reportIncoming(uuid: uuid, handle: name)
    }

    private func stopCallCamera(notifyRemote: Bool = true) {
        let wasOn = callCameraOn
        callCamera.stop()
        webrtc.setCameraEnabled(false)
        if usingSFU {
            Task { _ = await sfu.setCameraEnabled(false) }
        }
        callCameraOn = false
        webrtcLocalTrack = nil
        if notifyRemote { noteCallVideoChanged() }
        if wasOn && notifyRemote {
            if fallbackMachine.usesRelayMedia {
                callRelay.sendControl("video_off")
            } else {
                sendWebRTCSignal(type: "camera", cameraOn: false)
            }
        }
    }

    func endCall(localOnly: Bool, missed: Bool, reason: String = "unspecified", path: String = "endCall") {
        CallDiagnosticLog.shared.record(
            "call-end",
            detail: "reason=\(reason) path=\(path) localOnly=\(localOnly) kind=\(callDiagnosticKind())"
        )
        guard var record = activeCall else { return }
        ringTimeout?.cancel()
        ringTimeout = nil
        if !localOnly, let contact = contacts.first(where: { $0.id == record.contactID }) {
            sendCallSignal(type: "hangup", callID: record.id, to: contact)
            sendWebRTCSignal(type: "hangup")
            callRelay.sendControl("hangup")
        }
        if SharedCallRing.announcesJoin(contactID: record.contactID) {
            announceSharedCallEnd(contactID: record.contactID, callID: record.id)
        }
        haptics.stopCallTone()
        let connectedAt = callConnectedAt
        callConnectedAt = nil
        stopCallAudio()
        haptics.playCallTone("tone-ended", loop: false)
        trackCallDurationIfEligible(record: record, connectedAt: connectedAt)
        record.missed = missed || record.missed
        record.duration = Date().timeIntervalSince(record.startedAt)
        if settings.callLogRule == .twentyFourHours, Self.shouldRecordInCallHistory(contactID: record.contactID) {
            calls.insert(record, at: 0)
        }
        noteMissedCall(record)
        activeCall = nil
        callMinimized = false
        callDeafened = false
        micMutedBeforeDeafen = false
        callPhase = ""
        if record.contactID.hasPrefix("a:") {
            alanMasaPresentation = .orta
            previewAlanMasaID = nil
            if masaConnectingAlanID != nil {
                finishMasaConnect(success: false)
            }
        }
        restoreVisibleChrome()
        persist()
    }

    func restoreVisibleChrome() {
        KODEKeyboard.dismiss()
        KODEKeyboardGate.shared.reconcile()
    }

    func minimizeCallToChat() {
        guard let call = activeCall else { return }
        callMinimized = true
        openChat(forCall: call)
    }

    func restoreCallScreen() {
        guard activeCall != nil, !isAlanHangout else { return }
        callMinimized = false
    }

    var activeCallUnreadCount: Int {
        guard let id = activeCall?.contactID else { return 0 }
        return unreadCount(for: id)
    }

    func groupCallRoom(_ groupID: String) -> String {
        String(SHA256.hash(data: Data("group-\(groupID)".utf8)).map { String(format: "%02x", $0) }.joined().prefix(32))
    }

    func refreshGroupVoice(_ group: KodeGroup) async {
        let room = groupCallRoom(group.id)
        guard let summary = await SFUClient.summary(room: room) else { return }
        rosterSummaries[room] = (summary, Date())
    }

    func calls(for threadID: String) -> [CallRecord] {
        calls.filter { $0.contactID == threadID }
    }

    func callTimelineMessages(for threadID: String) -> [ChatMessage] {
        calls(for: threadID).map { call in
            ChatMessage(
                id: "call-\(call.id)",
                contactID: call.contactID,
                kind: .system,
                text: CallTimelineCopy.line(missed: call.missed, outgoing: call.outgoing, duration: call.duration),
                audioFile: nil,
                mediaFile: nil,
                outgoing: call.outgoing,
                createdAt: call.startedAt,
                expiresAt: call.expiresAt,
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false,
                payloadJSON: "{\"card\":\"call\",\"callID\":\"\(call.id)\"}"
            )
        }
    }

    func callRecord(forTimelineMessage message: ChatMessage) -> CallRecord? {
        guard message.payloadJSON?.contains("\"card\":\"call\"") == true else { return nil }
        let id = message.id.hasPrefix("call-") ? String(message.id.dropFirst(5)) : message.id
        return calls.first(where: { $0.id == id })
    }

    func callBack(_ call: CallRecord) {
        if call.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == call.contactID }) {
            startGroupCall(group)
            return
        }
        if let ids = CallChrome.alanRoomIDs(from: call.contactID),
           let alan = alanlar.first(where: { $0.id == ids.alanID }),
           let room = alan.rooms.first(where: { $0.id == ids.roomID }) {
            startAlanRoomCall(alan: alan, room: room)
            return
        }
        if let contact = contacts.first(where: { $0.id == call.contactID }) {
            startCall(with: contact)
        }
    }

    func noteMissedCall(_ record: CallRecord) {
        guard record.missed else { return }
        feedActivity.insert(FeedActivityItem(
            id: "missed-\(record.id)",
            postID: record.contactID,
            kind: "missed",
            actorID: record.contactID,
            actorName: record.contactName,
            text: "Cevapsız arama",
            createdAt: record.startedAt,
            read: false
        ), at: 0)
    }

    var minimizedCallElapsed: TimeInterval {
        let started = callConnectedAt ?? activeCall?.startedAt ?? Date()
        return Date().timeIntervalSince(started)
    }

    private func sendCallSignal(type: String, callID: String, to contact: Contact, extra: [String: String] = [:]) {
        var body: [String: String] = ["type": type, "callId": callID]
        extra.forEach { body[$0.key] = $0.value }
        let data = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        transmit(kind: .callSignal, body: data, to: contact, replyTo: nil, messageID: nil)
    }

    private func startCallAudio(with contact: Contact) {
        ringTimeout?.cancel()
        ringTimeout = nil
        if callKey.count != 32,
           let secret = try? PairwiseSession.sharedSecret(
            myAgreementPrivate: identity.identity.agreementPrivate,
            theirAgreementPublic: contact.agreementPub
           ) {
            callKey = CallFrame.deriveKey(secret: secret, room: callRoom).withUnsafeBytes { Data($0) }
        }
        callSecret = callKey
        callContactID = contact.id
        callMuted = false
        callSpeaker = false
        callBluetooth = KODEAudioSession.externalRouteActive()
        beginCallAudio(callID: activeCall?.id ?? UUID().uuidString, handle: contact.shownName, outgoing: activeCall?.outgoing == true)
        callEngine.muted = false
        relay.setPollWait(200)
        callRelay.onFrame = { [weak self] pcm in
            Task { @MainActor in
                self?.callEngine.play(pcm)
            }
        }
        callRelay.onVideo = { [weak self] jpeg in
            Task { @MainActor in
                self?.remoteCallJPEG = jpeg
            }
        }
        guard !callRoom.isEmpty, callKey.count == 32 else {
            toast = "Arama odası kurulamadı"
            return
        }
        callRelay.onControl = { [weak self] kind in
            Task { @MainActor in
                guard let self else { return }
                if kind == "decline" || kind == "hangup" {
                    self.endCall(localOnly: true, missed: kind == "decline", reason: kind, path: "callRelay.onControl")
                } else if kind == "video_off" {
                    self.remoteCallJPEG = nil
                }
            }
        }
        callRelay.onSignal = { [weak self] blob in
            Task { @MainActor in
                self?.handleCallSignalBlob(blob, contact: contact)
            }
        }
        callRelay.connect(relayURL: Self.liveRelayURL, room: callRoom, secret: callKey)
        startSpeakingLoop()
        startPreferredCallTransport(with: contact)
    }

    private func startPreferredCallTransport(with contact: Contact) {
        Task { @MainActor in
            let status = await SFUClient.status()
            let mediaKey = CallMediaKey.derive(callKey: self.callKey, room: self.callRoom, epoch: self.mediaEpoch)
            let choice = CallTransportPolicy.choose(
                sfuAvailable: status.available,
                frameE2EEReady: mediaKey.count == 32,
                preferSFU: true
            )
            if choice == .sfu {
                await self.startSFU(mediaKey: mediaKey)
            } else {
                self.startWebRTC(with: contact)
            }
        }
    }

    func startSFU(mediaKey: Data) async {
        usingSFU = true
        callPathStatus = ""
        let ice = await relay.fetchTurnCredentials()
        let identityHex = SHA256.hash(data: identity.publicIdentity.signing).map { String(format: "%02x", $0) }.joined()
        sfu.muted = callMuted
        sfu.onConnected = { [weak self] in
            Task { @MainActor in
                self?.sfuRecoverAttempts = 0
                self?.markCallMediaConnected()
            }
        }
        sfu.onFailed = { [weak self] in
            Task { @MainActor in
                guard let self, self.usingSFU, self.activeCall != nil else { return }
                if self.isAlanHangout || self.callContactID?.hasPrefix("g:") == true {
                    await self.recoverSFUConnection()
                    return
                }
                self.usingSFU = false
                self.sfu.stop()
                if let contact = self.contacts.first(where: { $0.id == self.callContactID }) {
                    self.startWebRTC(with: contact)
                } else {
                    self.toast = "Grup araması bağlanamadı"
                    self.callPhase = "failed"
                }
            }
        }
        sfu.onRemoteVideo = { [weak self] track in
            Task { @MainActor in
                self?.applyRemoteVideoTrack(track)
            }
        }
        sfu.onRemoteVideos = { [weak self] tracks in
            Task { @MainActor in
                self?.applyRemoteVideoTracks(tracks)
            }
        }
        sfu.onLocalVideo = { [weak self] track in
            Task { @MainActor in
                self?.webrtcLocalTrack = track
            }
        }
        sfu.onRoster = { [weak self] snapshot in
            Task { @MainActor in
                guard let self else { return }
                let previous = self.sfuRoster?.participants.count ?? 0
                let wasPresent = self.rosterContainsSelf(self.sfuRoster)
                self.sfuRoster = snapshot
                if self.callMuted, snapshot.selfMuted.contains(self.localCallIdentity) == false {
                    self.publishSelfMute(true)
                }
                if snapshot.muted.contains(where: { $0 == self.localCallIdentity || $0 == self.kodeID }) {
                    self.setCallMuted(true)
                }
                if wasPresent, !self.rosterContainsSelf(snapshot) {
                    CallDiagnosticLog.shared.record("roster-omitted-self", detail: "path=sfu.onRoster")
                    self.endCall(localOnly: true, missed: false, reason: "roster-omitted-self", path: "sfu.onRoster")
                }
                let remoteSharing = KODEFeatureFlags.screenSharingEnabled && snapshot.participants.contains {
                    $0.screenShare && $0.identity != self.localCallIdentity && $0.identity != self.kodeID
                }
                let shareStarted = remoteSharing && !self.remoteScreenShare
                self.remoteScreenShare = remoteSharing
                if shareStarted, self.isAlanHangout {
                    // Open the in-room screen tab. Do not also force a full-screen cover:
                    // presenting both while the SFU renegotiates crashed both devices.
                    self.alanScreenTabOpen = true
                }
                if !remoteSharing {
                    self.showAlanScreenViewer = false
                    self.alanScreenTabOpen = false
                }
                self.reconcileRemoteVideoWithRoster()
                if SFUPullPlan.shouldRotateMediaKey(
                    contactID: self.callContactID ?? "",
                    previousCount: previous,
                    currentCount: snapshot.participants.count
                ) {
                    self.rotateCallMediaKey()
                }
                self.refreshSpeaking()
            }
        }
        do {
            try await sfu.start(room: callRoom, identity: identityHex, mediaKey: mediaKey, iceServers: ice)
            sfu.applyRoute(speaker: callSpeaker, bluetooth: callBluetooth)
            restoreCallAudio()
            if !sfu.e2eeReady {
                throw NSError(domain: "KODECall", code: 30, userInfo: [NSLocalizedDescriptionKey: "E2EE yok"])
            }
        } catch {
            if isAlanHangout || callContactID?.hasPrefix("g:") == true {
                await recoverSFUConnection()
                return
            }
            usingSFU = false
            sfu.stop()
            if let contact = contacts.first(where: { $0.id == callContactID }) {
                startWebRTC(with: contact)
            } else {
                toast = "Grup araması bağlanamadı"
                callPhase = "failed"
            }
        }
    }

    private func rosterContainsSelf(_ snapshot: SFURosterSnapshot?) -> Bool {
        snapshot?.participants.contains(where: { $0.identity == localCallIdentity || $0.identity == kodeID }) == true
    }

    private func recoverSFUConnection() async {
        guard activeCall != nil, !sfuRecovering else { return }
        sfuRecovering = true
        defer { sfuRecovering = false }
        sfuRecoverAttempts += 1
        if sfuRecoverAttempts > 3 {
            CallDiagnosticLog.shared.record("call-end", detail: "reason=sfu-recover-exhausted path=recoverSFUConnection")
            toast = "Ses odası bağlantısı koptu"
            callPhase = "failed"
            return
        }
        toast = "Bağlantı yenileniyor"
        usingSFU = true
        let mediaKey = CallMediaKey.derive(callKey: callKey, room: callRoom, epoch: mediaEpoch)
        await startSFU(mediaKey: mediaKey)
    }

    func presentSharedCall(contactID: String, title: String, callID: String) {
        guard SharedCallRing.shouldPresent(
            event: .ring,
            callID: callID,
            seen: seenSharedCallIDs,
            alreadyInCall: activeCall != nil,
            alreadyRinging: incomingCall != nil,
            contactID: contactID
        ) else { return }
        seenSharedCallIDs.insert(callID)
        incomingCall = CallRecord(
            id: callID,
            contactID: contactID,
            contactName: title,
            outgoing: false,
            missed: false,
            startedAt: Date(),
            duration: 0,
            relayed: false,
            expiresAt: AutoDestructEngine.expiry(createdAt: Date(), interval: .twentyFourHours)
        )
        callPhase = "incoming"
        if PresenceRules.shouldRingIncomingCall(local: profile.presence.kind) {
            haptics.playCallTone("kode-ringtone", loop: true)
            haptics.nudgeBurst()
        }
        reportIncomingCallIfNeeded(callID: callID, name: title)
    }

    func endSharedCallRing(callID: String) {
        guard SharedCallRing.shouldStopRinging(event: .end, callID: callID, ringingCallID: incomingCall?.id) else { return }
        haptics.stopCallTone()
        incomingCall = nil
        if callPhase == "incoming" { callPhase = "" }
    }

    func answerSharedCall() {
        guard let call = incomingCall else { return }
        haptics.stopCallTone()
        incomingCall = nil
        if call.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == call.contactID }) {
            startGroupCall(group, announce: false, callID: call.id)
        } else if let ids = CallChrome.alanRoomIDs(from: call.contactID),
                  let alan = alanlar.first(where: { $0.id == ids.alanID }),
                  let room = alan.rooms.first(where: { $0.id == ids.roomID }) {
            startAlanRoomCall(alan: alan, room: room, announce: false, callID: call.id)
        }
    }

    private func rotateCallMediaKey() {
        guard callKey.count == 32, !callRoom.isEmpty else { return }
        let rotated = CallMediaKey.rotate(callKey: callKey, room: callRoom, epoch: mediaEpoch)
        mediaEpoch = rotated.epoch
        sfu.rotateMediaKey(rotated.key, epoch: mediaEpoch)
        restoreCallAudio()
        if let contact = contacts.first(where: { $0.id == callContactID }), let callID = activeCall?.id {
            sendCallSignal(type: "media-key", callID: callID, to: contact, extra: [
                "epoch": String(mediaEpoch),
                "room": callRoom,
            ])
        }
    }

    private func retryMailboxSignal(type: String, callID: String, to contact: Contact, extra: [String: String]) {
        mailboxSignalRetry?.cancel()
        mailboxSignalRetry = Task { @MainActor [weak self] in
            for delay in CallSignalDelivery.mailboxRetryDelaysMs {
                try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000)
                guard let self, !Task.isCancelled else { return }
                if type == "ring", self.callPhase != "ringing" { return }
                if type == "answer", self.activeCall?.id != callID { return }
                self.sendCallSignal(type: type, callID: callID, to: contact, extra: extra)
            }
        }
    }

    private func startWebRTC(with contact: Contact) {
        fallbackTimer?.cancel()
        sdpRetransmitTask?.cancel()
        fallbackMachine = CallFallbackMachine()
        fallbackMachine.start(nowMs: Int64(Date().timeIntervalSince1970 * 1000))
        callSession.begin(
            role: activeCall?.outgoing == true ? .caller : .callee,
            callId: activeCall?.id ?? "",
            nowMs: Int64(Date().timeIntervalSince1970 * 1000)
        )
        if activeCall?.outgoing == true { callSession.markAnsweredByCaller() }
        callPathStatus = fallbackMachine.statusTR
        relayMediaStarted = false
        signalSeq = 0
        webrtcReady = false
        pendingCallSignalBlobs.removeAll()
        webrtc.muted = callMuted
        webrtc.onLocalSDP = { [weak self] sdp in
            Task { @MainActor in
                guard let self else { return }
                let resolved: String
                if sdp.type == .offer {
                    resolved = self.signalSeq == 0 ? "offer" : "renegotiate"
                } else {
                    resolved = self.fallbackMachine.phase == .p2p || self.callCameraOn ? "renegotiate-answer" : "answer"
                }
                self.sendWebRTCSignal(
                    type: resolved,
                    sdp: sdp.sdp,
                    sdpType: sdp.type == .offer ? "offer" : "answer",
                    fingerprint: CallSignaling.extractFingerprint(from: sdp.sdp)
                )
                self.startSDPRetransmit()
            }
        }
        webrtc.onIceCandidate = { [weak self] candidate in
            Task { @MainActor in
                self?.sendWebRTCSignal(
                    type: "ice",
                    candidate: candidate.sdp,
                    sdpMid: candidate.sdpMid,
                    sdpMLineIndex: candidate.sdpMLineIndex,
                    fingerprint: self?.webrtc.localFingerprint
                )
            }
        }
        webrtc.onConnected = { [weak self] in
            Task { @MainActor in
                guard let self, self.fallbackMachine.phase == .connecting || self.fallbackMachine.phase == .p2p else { return }
                self.fallbackMachine.iceConnected()
                self.callSession.iceConnected()
                self.callPathStatus = self.fallbackMachine.statusTR
                self.fallbackTimer?.cancel()
                self.sdpRetransmitTask?.cancel()
                self.markCallMediaConnected()
            }
        }
        webrtc.onFailed = { [weak self] in
            Task { @MainActor in
                self?.enterRelayFallback(notifyPeer: true)
            }
        }
        webrtc.onRemoteVideo = { [weak self] track in
            Task { @MainActor in
                self?.applyRemoteVideoTrack(track)
                if track == nil { self?.remoteCallJPEG = nil }
            }
        }
        webrtc.onLocalVideo = { [weak self] track in
            Task { @MainActor in
                self?.webrtcLocalTrack = track
            }
        }
        webrtc.onRemoteDescriptionApplied = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let flushed = self.callSession.markRemoteDescriptionSet()
                self.applyCallDecisions(flushed.map { .apply($0) }, contact: contact)
            }
        }
        Task { @MainActor in
            let ice = await self.relay.fetchTurnCredentials()
            do {
                try self.webrtc.start(polite: self.activeCall?.outgoing != true, preferSpeaker: self.callSpeaker, iceServers: ice)
                self.webrtc.applyRoute(speaker: self.callSpeaker, bluetooth: self.callBluetooth)
                self.restoreCallAudio()
                self.webrtcReady = true
                let ready = self.callSession.markLocalReady()
                self.applyCallDecisions(ready.map { .apply($0) }, contact: contact)
                self.flushPendingCallSignals(contact: contact)
                if self.activeCall?.outgoing == true {
                    self.webrtc.createOffer()
                }
                self.fallbackTimer?.cancel()
                self.fallbackTimer = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(CallSignaling.iceTimeoutMs) * 1_000_000)
                    guard let self, !Task.isCancelled else { return }
                    if self.fallbackMachine.tick(nowMs: Int64(Date().timeIntervalSince1970 * 1000)) {
                        self.callSession.tick(nowMs: Int64(Date().timeIntervalSince1970 * 1000))
                        self.enterRelayFallback(notifyPeer: true)
                    }
                }
            } catch {
                self.enterRelayFallback(notifyPeer: true)
            }
        }
        _ = contact
    }

    var activeRemoteVideoTrack: RTCVideoTrack? { remoteScreenTrack ?? webrtcRemoteTrack }
    var activeLocalVideoTrack: RTCVideoTrack? { webrtcLocalTrack }

    var remoteScreenSharerName: String {
        if let sharer = sfuRoster?.participants.first(where: {
            $0.screenShare && $0.identity != localCallIdentity && $0.identity != kodeID
        }) {
            return callDisplayName(for: sharer.identity)
        }
        return activeCall?.contactName ?? "Katılımcı"
    }

    var remoteScreenTrack: RTCVideoTrack? {
        guard remoteScreenShare else { return nil }
        if let sharer = sfuRoster?.participants.first(where: {
            $0.screenShare && $0.identity != localCallIdentity && $0.identity != kodeID
        }) {
            let names = Set(sharer.tracks.filter { $0.kind == "screen" }.map(\.trackName))
            if let match = groupRemoteVideoTracks.first(where: { names.contains($0.trackId) }) {
                return match
            }
        }
        return webrtcRemoteTrack ?? groupRemoteVideoTracks.first
    }

    private func rosterConfirmsRemoteVideo() -> Bool {
        guard let roster = sfuRoster else { return false }
        return CallChrome.rosterConfirmsRemoteVideo(
            participants: roster.participants.map { ($0.identity, $0.cameraOn, $0.screenShare) },
            localIdentity: localCallIdentity,
            kodeID: kodeID
        )
    }

    private func applyRemoteVideoTrack(_ track: RTCVideoTrack?) {
        if track != nil, remoteScreenShare {
            CallDiagnosticLog.shared.record("remote-screen-track", detail: "path=applyRemoteVideoTrack")
        }
        webrtcRemoteTrack = track
        remoteWebRTCVideo = CallChrome.remoteVideoIsLive(
            trackPresent: track != nil,
            trackEnabled: track?.isEnabled ?? false,
            usingSFU: usingSFU,
            rosterConfirmsRemoteVideo: rosterConfirmsRemoteVideo()
        )
        noteCallVideoChanged()
    }

    private func applyRemoteVideoTracks(_ tracks: [RTCVideoTrack]) {
        let live = tracks.filter(\.isEnabled)
        if usingSFU && !rosterConfirmsRemoteVideo() {
            groupRemoteVideoTracks = []
        } else {
            groupRemoteVideoTracks = live
        }
    }

    private func reconcileRemoteVideoWithRoster() {
        let confirmed = rosterConfirmsRemoteVideo()
        if !confirmed {
            groupRemoteVideoTracks = []
            remoteWebRTCVideo = false
            remoteCallJPEG = nil
            if !KODEFeatureFlags.screenSharingEnabled { remoteScreenShare = false }
            noteCallVideoChanged()
            return
        }
        applyRemoteVideoTrack(webrtcRemoteTrack)
        applyRemoteVideoTracks(groupRemoteVideoTracks)
    }

    private func handleCallSignalBlob(_ blob: Data, contact: Contact) {
        if !webrtcReady {
            pendingCallSignalBlobs.append(blob)
            return
        }
        let key = CallFrame.sharedKey(callKey)
        guard let message = CallSignaling.open(blob, key: key),
              CallSignaling.verify(message, publicKey: contact.signingPub),
              message.callId == (activeCall?.id ?? incomingCall?.id) else { return }
        applyCallDecisions([callSession.ingest(message)], contact: contact)
    }

    private func flushPendingCallSignals(contact: Contact) {
        let queued = pendingCallSignalBlobs
        pendingCallSignalBlobs.removeAll()
        for blob in queued {
            handleCallSignalBlob(blob, contact: contact)
        }
    }

    private func applyCallDecisions(_ decisions: [CallSignalDecision], contact: Contact) {
        for decision in decisions {
            guard case .apply(let message) = decision else { continue }
            switch message.type {
            case "offer", "renegotiate":
                guard let sdp = message.sdp, let fingerprint = message.fingerprint else { continue }
                webrtc.applyRemote(sdp: RTCSessionDescription(type: .offer, sdp: sdp), expectedFingerprint: fingerprint)
            case "answer", "renegotiate-answer":
                guard let sdp = message.sdp, let fingerprint = message.fingerprint else { continue }
                webrtc.applyRemote(sdp: RTCSessionDescription(type: .answer, sdp: sdp), expectedFingerprint: fingerprint)
            case "ice":
                guard let candidate = message.candidate else { continue }
                webrtc.addIce(RTCIceCandidate(sdp: candidate, sdpMLineIndex: message.sdpMLineIndex ?? 0, sdpMid: message.sdpMid))
            case "camera":
                if message.cameraOn != true {
                    remoteWebRTCVideo = false
                    webrtcRemoteTrack = nil
                    remoteScreenShare = false
                }
            case "screen":
                remoteScreenShare = KODEFeatureFlags.screenSharingEnabled && (message.cameraOn == true)
                if message.cameraOn != true {
                    remoteWebRTCVideo = false
                }
            case "fallback":
                callSession.peerRequestedFallback()
                enterRelayFallback(notifyPeer: false)
            case "mute":
                remotePeerMuted = message.cameraOn == true
            case "hangup":
                endCall(localOnly: true, missed: callPhase != "active", reason: "peer-hangup", path: "applyCallDecisions")
            default:
                break
            }
        }
        _ = contact
    }

    private func startSDPRetransmit() {
        sdpRetransmitTask?.cancel()
        sdpRetransmitTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.callSession.shouldRetransmitSDP {
                try? await Task.sleep(nanoseconds: UInt64(CallSignalDelivery.retransmitIntervalMs) * 1_000_000)
                guard !Task.isCancelled, self.callSession.shouldRetransmitSDP, let last = self.callSession.lastLocalSDP else { return }
                self.callRelay.sendSignal(
                    (try? CallSignaling.seal(last, key: CallFrame.sharedKey(self.callKey), sequence: last.seq)) ?? Data()
                )
            }
        }
    }

    func markCallMediaConnected() {
        if callPhase != "active" {
            callPhase = "active"
        }
        if isAlanHangout {
            KODESignpost.event("alan-ice")
            finishMasaConnect(success: true)
        }
        if !usingSFU, !isAlanHangout, callMuted {
            sendWebRTCSignal(type: "mute", cameraOn: true)
        }
        if callConnectedAt == nil {
            callConnectedAt = Date()
            haptics.stopCallTone()
            let shared = activeCall?.contactID.hasPrefix("g:") == true || activeCall?.contactID.hasPrefix("a:") == true
            if let call = activeCall, call.outgoing, !shared, let uuid = UUID(uuidString: call.id) {
                callsBridge.reportOutgoingConnected(uuid: uuid)
            }
            if (shared || settings.preferSpeaker),
               !CallAudioController.shared.userChoseOutput,
               CallAudioController.shared.output != .headset {
                selectCallOutput(.speaker)
            }
            if settings.cameraDefaultOn, !callCameraOn { toggleCallCamera() }
        }
        startSpeakingLoop()
        mailboxSignalRetry?.cancel()
        // Media is up: re-assert the call session and WebRTC audio in case
        // activation or an interruption left the audio unit disabled.
        restoreCallAudio()
    }

    private func sendWebRTCSignal(
        type: String,
        sdp: String? = nil,
        sdpType: String? = nil,
        candidate: String? = nil,
        sdpMid: String? = nil,
        sdpMLineIndex: Int32? = nil,
        fingerprint: String? = nil,
        cameraOn: Bool? = nil
    ) {
        guard let callID = activeCall?.id ?? incomingCall?.id, callKey.count == 32 else { return }
        signalSeq &+= 1
        let message = CallSignalMessage(
            callId: callID,
            type: type,
            sdp: sdp,
            sdpType: sdpType,
            candidate: candidate,
            sdpMid: sdpMid,
            sdpMLineIndex: sdpMLineIndex,
            fingerprint: fingerprint ?? (webrtc.localFingerprint.isEmpty ? nil : webrtc.localFingerprint),
            cameraOn: cameraOn,
            seq: signalSeq
        )
        guard let signed = try? CallSignaling.sign(message, privateKey: identity.identity.signingPrivate),
              let sealed = try? CallSignaling.seal(signed, key: CallFrame.sharedKey(callKey), sequence: signalSeq) else { return }
        if type == "offer" || type == "answer" || type == "renegotiate" || type == "renegotiate-answer" {
            callSession.rememberLocalSDP(signed)
        }
        callRelay.sendSignal(sealed)
    }

    private func enterRelayFallback(notifyPeer: Bool) {
        guard fallbackMachine.phase == .connecting || fallbackMachine.phase == .p2p else { return }
        fallbackMachine.iceFailed()
        callSession.iceFailed()
        callPathStatus = fallbackMachine.statusTR
        fallbackTimer?.cancel()
        sdpRetransmitTask?.cancel()
        markCallMediaConnected()
        if notifyPeer { sendWebRTCSignal(type: "fallback") }
        webrtc.stop()
        webrtcRemoteTrack = nil
        webrtcLocalTrack = nil
        remoteWebRTCVideo = false
        restoreCallAudio()
        startRelayMedia()
        if var record = activeCall {
            record.relayed = true
            activeCall = record
        }
    }

    func startRelayMedia() {
        guard !relayMediaStarted else { return }
        relayMediaStarted = true
        callEngine.onCaptured = { [weak self] pcm in
            self?.callRelay.send(pcm: pcm)
        }
        do {
            try callEngine.start(preferSpeaker: callSpeaker)
            callEngine.applyRoute(speaker: callSpeaker, bluetooth: callBluetooth)
            restoreCallAudio()
        } catch {
            toast = "Arama sesi başlatılamadı"
        }
        if callCameraOn {
            callCamera.onJPEG = { [weak self] jpeg in
                self?.callRelay.sendVideo(jpeg)
            }
            try? callCamera.start()
        }
    }

    private func stopCallAudio() {
        fallbackTimer?.cancel()
        fallbackTimer = nil
        sdpRetransmitTask?.cancel()
        sdpRetransmitTask = nil
        mailboxSignalRetry?.cancel()
        mailboxSignalRetry = nil
        fallbackMachine.hangup()
        callSession.hangup()
        webrtcReady = false
        pendingCallSignalBlobs.removeAll()
        callPathStatus = ""
        webrtc.stop()
        sfu.stop()
        usingSFU = false
        sfuRecovering = false
        sfuRecoverAttempts = 0
        if usingFrameVoice, !frameVoiceSession.isEmpty, !callRoom.isEmpty {
            let leavingRoom = callRoom
            let leavingSession = frameVoiceSession
            Task { await SFUClient.leave(room: leavingRoom, sessionId: leavingSession) }
        }
        usingFrameVoice = false
        frameVoiceSession = ""
        frameVoiceRosterTask?.cancel()
        frameVoiceRosterTask = nil
        callScreenOn = false
        noteScreenShareSession()
        remoteScreenShare = false
        showAlanScreenViewer = false
        alanScreenTabOpen = false
        mediaEpoch = 1
        sfuRoster = nil
        remotePeerMuted = false
        groupRemoteVideoTracks = []
        webrtcRemoteTrack = nil
        webrtcLocalTrack = nil
        remoteWebRTCVideo = false
        relayMediaStarted = false
        callRelay.disconnect()
        callEngine.stop()
        stopCallCamera(notifyRemote: false)
        remoteCallJPEG = nil
        speakingTask?.cancel()
        speakingTask = nil
        speakingIDs = []
        callSecret.removeAll()
        callKey.removeAll()
        callContactID = nil
        callRoom = ""
        callMuted = false
        callAudioOutput = .receiver
        CallAudioController.shared.endCall()
        if !applyingCallKitEnd, let id = activeCall?.id, let uuid = UUID(uuidString: id) {
            callsBridge.end(uuid: uuid)
        }
        relay.setPollWait(5_000)
    }

    func beginCallAudio(callID: String, handle: String, outgoing: Bool) {
        let shared = activeCall?.contactID.hasPrefix("g:") == true || activeCall?.contactID.hasPrefix("a:") == true
        let uuid = UUID(uuidString: callID)
        // Group and Alan voice stay in-app. CallKit activation is only for 1:1 calls.
        if !shared, outgoing, let uuid {
            callsBridge.startOutgoing(uuid: uuid, handle: handle)
        }
        let callKitExpected = !shared && (uuid.map { callsBridge.owns($0) } ?? false)
        CallAudioController.shared.beginCall(video: callCameraOn, shared: shared, callKitExpected: callKitExpected)
        // Sideloaded builds may never receive CallKit activation. Keep a fallback
        // that only forces takeover after CallKit has had time to activate.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if let self, self.activeCall?.id == callID {
                CallAudioController.shared.ensureAlive(forceTakeover: true)
            }
        }
    }

    func deleteCall(_ record: CallRecord) {
        calls.removeAll { $0.id == record.id }
        persist()
    }

    func clearCalls() {
        calls.removeAll()
        persist()
    }

    func handleCallSignal(_ body: Data, from contact: Contact) {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: String],
              let type = json["type"], let callID = json["callId"] else { return }
        switch type {
        case "ring":
            if contact.blocked { return }
            if incomingCall?.id == callID || activeCall?.id == callID { return }
            let room = json["room"].flatMap { $0.isEmpty ? nil : $0 } ?? CallFrame.roomID(callID: callID)
            callRoom = room
            if let encoded = json["callKey"], let key = Data(base64Encoded: encoded), key.count == 32 {
                callKey = key
            }
            if let cw = json["callWallpaper"], let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                contacts[idx].callWallpaperEnabled = (cw != "none")
                contacts[idx].callWallpaperStyle = (cw == "none" ? nil : cw)
            }
            incomingCall = CallRecord(
                id: callID,
                contactID: contact.id,
                contactName: contact.displayName,
                outgoing: false,
                missed: true,
                startedAt: Date(),
                duration: 0,
                relayed: false,
                expiresAt: AutoDestructEngine.expiry(createdAt: Date(), interval: .twentyFourHours)
            )
            callPhase = "incoming"
            relay.setPollWait(200)
            if PresenceRules.shouldRingIncomingCall(local: profile.presence.kind) {
                let ringtone = callSparkCharacter(contactID: contact.id)?.ringtoneFilename.replacingOccurrences(of: ".caf", with: "") ?? "kode-ringtone"
                haptics.playCallTone(ringtone, loop: true)
                haptics.nudgeBurst()
                reportIncomingCallIfNeeded(callID: callID, name: contact.shownName)
            } else if let missed = incomingCall {
                incomingCall = nil
                callPhase = ""
                if settings.callLogRule == .twentyFourHours, Self.shouldRecordInCallHistory(contactID: missed.contactID) {
                    calls.insert(missed, at: 0)
                }
                noteMissedCall(missed)
                persist()
            }
        case "answer":
            if activeCall?.id == callID, callPhase == "connecting" || callPhase == "active" { return }
            if let room = json["room"], !room.isEmpty { callRoom = room }
            if let encoded = json["callKey"], let key = Data(base64Encoded: encoded), key.count == 32 {
                callKey = key
            }
            if let cw = json["callWallpaper"], let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                contacts[idx].callWallpaperEnabled = (cw != "none")
                contacts[idx].callWallpaperStyle = (cw == "none" ? nil : cw)
            }
            callPhase = "connecting"
            callConnectedAt = nil
            callSession.markAnsweredByCaller()
            relay.setPollWait(200)
            // Stop ringback before CallKit/CallAudioController activates .playAndRecord.
            haptics.stopCallTone()
            haptics.softTick()
            startCallAudio(with: contact)
        case "decline":
            ringTimeout?.cancel()
            haptics.stopCallTone()
            if let uuid = UUID(uuidString: callID) {
                callsBridge.end(uuid: uuid)
            }
            stopCallAudio()
            haptics.playCallTone("tone-ended", loop: false)
            if incomingCall?.id == callID { incomingCall = nil }
            if var record = activeCall, record.id == callID {
                record.missed = true
                if settings.callLogRule == .twentyFourHours, Self.shouldRecordInCallHistory(contactID: record.contactID) { calls.insert(record, at: 0) }
                noteMissedCall(record)
                activeCall = nil
                callMinimized = false
            }
            callPhase = ""
            toast = "Arama reddedildi"
            persist()
        case "hangup":
            ringTimeout?.cancel()
            haptics.stopCallTone()
            callConnectedAt = nil
            if let uuid = UUID(uuidString: callID) {
                callsBridge.end(uuid: uuid)
            }
            stopCallAudio()
            haptics.playCallTone("tone-ended", loop: false)
            if incomingCall?.id == callID { incomingCall = nil }
            if activeCall?.id == callID {
                activeCall = nil
                callMinimized = false
            }
            callPhase = ""
        case "media-key":
            if let raw = json["epoch"], let epoch = UInt32(raw), callKey.count == 32,
               (json["room"] == nil || json["room"] == callRoom) {
                mediaEpoch = epoch
                let key = CallMediaKey.derive(callKey: callKey, room: callRoom, epoch: epoch)
                sfu.rotateMediaKey(key, epoch: epoch)
            }
        default:
            break
        }
    }
}
