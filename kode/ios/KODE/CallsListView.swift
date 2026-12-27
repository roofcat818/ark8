import SwiftUI
import UIKit
import WebRTC
import KODECore

struct CallsListView: View {
    @EnvironmentObject var model: AppModel
    @State private var filter = 0
    @State private var confirmClear = false

    var filtered: [CallRecord] {
        filter == 0 ? model.calls : model.calls.filter(\.missed)
    }

    var body: some View {
        NavigationStack {
        VStack {
                Picker("Filtre", selection: $filter) {
                    Text("Tümü").tag(0)
                    Text("Cevapsız").tag(1)
                }
                .pickerStyle(.segmented)
                .padding()

                List {
                    if filtered.isEmpty {
                        KODEEmptyState(
                            icon: "phone",
                            title: filter == 0 ? "Henüz arama yok" : "Cevapsız arama yok",
                            detail: "Aramalar bir sohbetin içinden başlar."
                        )
                        .listRowBackground(Color.clear)
                    }
                    ForEach(filtered) { call in
                        HStack(spacing: 12) {
                            if let contact = model.contacts.first(where: { $0.id == call.contactID }) {
                                ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: true)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(call.contactName).foregroundStyle(model.palette.text)
                                HStack(spacing: 6) {
                                    Image(systemName: "lock.fill")
                                    if call.relayed { Text("Relay") }
                                    Text(call.missed ? "Cevapsız" : (call.outgoing ? "Giden" : "Gelen"))
                                }
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                            }
                            Spacer()
                            Button(model.t("calls.call")) {
                                if let contact = model.contacts.first(where: { $0.id == call.contactID }) {
                                    model.startCall(with: contact)
                                }
                            }
                        }
                        .listRowBackground(model.palette.surface)
                        .swipeActions {
                            Button("Sil", role: .destructive) { model.deleteCall(call) }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .background(model.palette.background)
            .navigationTitle("Aramalar")
            .navigationBarTitleDisplayMode(.large)
            .refreshable { model.relay.ensureConnected() }
            .kodeScrollChrome()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    AccountAvatarButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        confirmClear = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .foregroundStyle(model.palette.accent)
                    .accessibilityLabel(model.t("calls.clear"))
                }
            }
            .confirmationDialog(model.t("calls.clear"), isPresented: $confirmClear, titleVisibility: .visible) {
                Button(model.t("calls.clear"), role: .destructive) { model.clearCalls() }
                Button(model.t("common.close"), role: .cancel) {}
            }
        }
    }
}

struct VoiceCallView: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord
    @State private var showAddParticipant = false

    var body: some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let sas = SASEmoji.pair(from: contact.map { model.safetyNumber(for: $0) } ?? "A1B2")
        let videoActive = model.callCameraOn || model.callScreenOn || model.remoteWebRTCVideo || model.remoteCallJPEG != nil
        ZStack {
            model.palette.background.ignoresSafeArea()
            if model.groupRemoteVideoTracks.count > 1 {
                cameraGrid
                    .padding(.top, 72)
            } else if videoActive {
                remoteVideoLayer
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            VStack(spacing: 16) {
                HStack {
                    Button {
                        model.callMinimized = true
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.headline)
                            .foregroundStyle(model.palette.text)
                            .frame(width: 40, height: 40)
                            .background(model.palette.elevated)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Aramayı küçült")
                    Spacer()
                }
                Spacer(minLength: 12)
                if !videoActive {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(model.palette.accent)
                }
                Text(call.contactName).font(.largeTitle.weight(.semibold))
                    .shadow(color: videoActive ? .black.opacity(0.55) : .clear, radius: 8)
                if call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:") {
                    sharedCallRoster
                }
                Text(model.callPhase == "ringing" ? model.t("call.ringing") : model.t("call.encrypted"))
                    .foregroundStyle(model.palette.secondary)
                if (model.callPhase == "active" || model.callPhase == "connecting"), !model.callPathStatus.isEmpty {
                    Text(model.callPathStatus)
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                }
                if model.callPhase == "active", let started = model.callConnectedAt {
                    TimelineView(.periodic(from: started, by: 1)) { context in
                        Text(Self.clock(context.date.timeIntervalSince(started)))
                            .font(.title3.monospacedDigit())
                    }
                }
                HStack {
                    ForEach(sas, id: \.self) { item in
                        Text(item)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(model.palette.elevated)
                            .clipShape(Capsule())
                    }
                }
                if call.relayed || model.callPathStatus == "Relay üzerinden" {
                    Text("Relay üzerinden")
                        .font(.caption)
                        .padding(8)
                        .background(model.palette.accent.opacity(0.2))
                        .clipShape(Capsule())
                }
                Spacer(minLength: 12)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 168)
            if model.callCameraOn || model.callScreenOn {
                VStack {
                    HStack {
                        Spacer()
                        Group {
                            if model.callScreenOn && !model.callCameraOn {
                                Text("Ekranını paylaşıyorsun")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(Color.black.opacity(0.72))
                            } else if let track = model.activeLocalVideoTrack {
                                WebRTCVideoView(track: track)
                            } else {
                                CallCameraPreview(session: model.callCamera.session)
                            }
                        }
                        .frame(width: model.callScreenOn && !model.callCameraOn ? 160 : 108, height: model.callScreenOn && !model.callCameraOn ? 220 : 152)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(model.palette.hairline, lineWidth: 1))
                        .padding(.top, 12)
                        .padding(.trailing, 16)
                    }
                    Spacer()
                }
                .allowsHitTesting(false)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    toggle("Mikrofon", model.callMuted || model.callEngine.muted, "mic.slash") {
                        model.setCallMuted(!model.callMuted)
                    }
                    toggle("Kamera", model.callCameraOn, model.callCameraOn ? "video.fill" : "video.slash") {
                        model.toggleCallCamera()
                    }
                    if model.callCameraOn {
                        toggle("Çevir", false, "camera.rotate") { model.flipCallCamera() }
                    }
                    if call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:") {
                        toggle("Ekle", false, "person.badge.plus") { showAddParticipant = true }
                    }
                    if ScreenShareCallLogic.isOneToOne(call.contactID) {
                        toggle("Ekranı paylaş", model.callScreenOn, model.callScreenOn ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle") {
                            model.toggleCallScreenShare()
                        }
                    } else {
                        toggle("Ekran Paylaş", model.callScreenOn, model.callScreenOn ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle") {
                            model.toggleCallScreenShare()
                        }
                    }
                    callRouteMenu
                    CallChatButton()
                }
                Button("Kapat") { model.endCall() }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.red)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.horizontal, 40)
                    .accessibilityIdentifier("call.hangup")
            }
            .padding(.top, 12)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
            .background(model.palette.background.opacity(videoActive ? 0.82 : 1))
        }
        .overlay {
            if ScreenShareCallLogic.showsViewer(localOn: model.callScreenOn, remoteOn: model.remoteScreenShare, contactID: call.contactID) {
                ScreenShareViewer(peerName: call.contactName)
            }
        }
        .foregroundStyle(model.palette.text)
        .alert("Kamera izni gerekli", isPresented: $model.cameraDenied) {
            Button("Tamam", role: .cancel) {}
        }
        .sheet(isPresented: $showAddParticipant) {
            NavigationStack {
                List(model.contacts.filter { $0.displayedPresence != .offline && !$0.blocked }) { contact in
                    Button(contact.shownName) {
                        model.inviteContactToActiveCall(contact)
                        showAddParticipant = false
                    }
                }
                .navigationTitle("Katılımcı ekle")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { showAddParticipant = false } } }
            }
            .presentationDetents([.medium])
        }
    }

    private var cameraGrid: some View {
        let tracks = Array(model.groupRemoteVideoTracks.prefix(4))
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(Array(tracks.enumerated()), id: \.offset) { _, track in
                WebRTCVideoView(track: track)
                    .frame(minHeight: 160)
                    .clipShape(RoundedRectangle(cornerRadius: KODERadius.md, style: .continuous))
            }
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var remoteVideoLayer: some View {
        if model.remoteWebRTCVideo, let track = model.activeRemoteVideoTrack {
            WebRTCVideoView(track: track)
        } else if let jpeg = model.remoteCallJPEG, let image = UIImage(data: jpeg) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else if model.callScreenOn {
            Text("Ekranını paylaşıyorsun")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
        } else if let track = model.activeLocalVideoTrack {
            WebRTCVideoView(track: track)
        } else {
            CallCameraPreview(session: model.callCamera.session)
        }
    }

    private var sharedCallRoster: some View {
        let people = model.sfuRoster?.participants ?? []
        return HStack(spacing: 12) {
            ForEach(people, id: \.identity) { person in
                VStack(spacing: 4) {
                    KAvatar(
                        name: model.callDisplayName(for: person.identity),
                        size: 44,
                        speaking: model.speakingIDs.contains(person.identity)
                    )
                    Text(model.callDisplayName(for: person.identity))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
            }
        }
    }

    private var callRouteMenu: some View {
        Menu {
            Button("Hoparlör") { model.selectCallOutput(.speaker) }
            if UIDevice.current.userInterfaceIdiom != .pad {
                Button("iPhone") { model.selectCallOutput(.receiver) }
            }
            Button("Kulaklık") { model.selectCallOutput(.headset) }
        } label: {
            VStack {
                Image(systemName: model.callAudioOutput == .speaker ? "speaker.wave.2.fill" : (model.callAudioOutput == .headset ? "headphones" : "iphone"))
                    .padding(12)
                    .background(model.palette.elevated)
                    .clipShape(Circle())
                Text(CallAudioRouteLogic.label(for: model.callAudioOutput, pad: UIDevice.current.userInterfaceIdiom == .pad)).font(.caption2)
            }
        }
        .accessibilityLabel("Ses çıkışı")
    }

    private static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func toggle(_ title: String, _ on: Bool, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack {
                Image(systemName: icon)
                    .padding(12)
                    .background(on ? model.palette.accent.opacity(0.3) : model.palette.elevated)
                    .clipShape(Circle())
                Text(title).font(.caption2)
            }
        }
    }
}

struct WebRTCVideoView: UIViewRepresentable {
    let track: RTCVideoTrack

    func makeUIView(context: Context) -> WebRTCVideoRenderer {
        let view = WebRTCVideoRenderer()
        view.attach(track)
        return view
    }

    func updateUIView(_ uiView: WebRTCVideoRenderer, context: Context) {
        uiView.attach(track)
    }
}
