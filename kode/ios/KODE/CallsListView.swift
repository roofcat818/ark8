import SwiftUI
import UIKit
import WebRTC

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
                    Text(model.t("calls.all")).tag(0)
                    Text(model.t("calls.missed")).tag(1)
                }
                .pickerStyle(.segmented)
                .padding()

                List {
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
            .navigationTitle(model.t("tab.calls"))
            .kodeHeaderChrome()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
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

    var body: some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let sas = SASEmoji.pair(from: contact.map { model.safetyNumber(for: $0) } ?? "A1B2")
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 24) {
                Spacer()
                if model.remoteWebRTCVideo, let track = model.activeRemoteVideoTrack {
                    WebRTCVideoView(track: track)
                        .frame(maxWidth: .infinity)
                        .frame(height: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                        .padding(.horizontal, 20)
                } else if let jpeg = model.remoteCallJPEG, let image = UIImage(data: jpeg) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                        .padding(.horizontal, 20)
                } else {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(model.palette.accent)
                }
                Text(call.contactName).font(.largeTitle.weight(.semibold))
                Text(model.callPhase == "ringing" ? model.t("call.ringing") : model.t("call.encrypted"))
                    .foregroundStyle(model.palette.secondary)
                if model.callPhase == "active", !model.callPathStatus.isEmpty {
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
                Spacer()
                HStack(spacing: 22) {
                    toggle("Sessiz", model.callMuted || model.callEngine.muted, "mic.slash") {
                        model.setCallMuted(!model.callMuted)
                    }
                    toggle("Kamera", model.callCameraOn, model.callCameraOn ? "video.fill" : "video.slash") {
                        model.toggleCallCamera()
                    }
                    speakerRouteButton
                }
                Button(model.t("call.hangup")) { model.endCall() }
                    .buttonStyle(KODEPrimaryButton())
                    .padding(.horizontal, 40)
                    .padding(.bottom, 32)
            }
            if model.callCameraOn {
                Group {
                    if let track = model.activeLocalVideoTrack {
                        WebRTCVideoView(track: track)
                    } else {
                        CallCameraPreview(session: model.callCamera.session)
                    }
                }
                .frame(width: 108, height: 152)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(model.palette.hairline, lineWidth: 1))
                .padding(.top, 56)
                .padding(.trailing, 16)
            }
        }
        .foregroundStyle(model.palette.text)
        .background(model.palette.background.ignoresSafeArea())
        .alert("Kamera izni gerekli", isPresented: $model.cameraDenied) {
            Button("Tamam", role: .cancel) {}
        }
    }

    private var speakerRouteButton: some View {
        VStack {
            AudioRoutePicker()
                .frame(width: 52, height: 52)
                .background(model.callSpeaker ? model.palette.accent.opacity(0.3) : model.palette.elevated)
                .clipShape(Circle())
            Text("Hoparlör / Ses Çıkışı").font(.caption2)
        }
        .accessibilityLabel("Hoparlör / Ses Çıkışı")
        .onTapGesture { model.setCallSpeaker(!model.callSpeaker) }
    }

    private static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func toggle(_ title: String, _ on: Bool, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack {
                Image(systemName: icon)
                    .padding(16)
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
