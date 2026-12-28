import SwiftUI
import UIKit
import WebRTC
import KODECore

struct CallsHistoryView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showNewCall = false
    @State private var confirmClearHistory = false

    private var visibleCalls: [CallRecord] {
        model.calls.filter { AppModel.shouldRecordInCallHistory(contactID: $0.contactID) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if visibleCalls.isEmpty {
                        KODEEmptyState(
                            icon: "phone",
                            title: "Arama yok",
                            detail: "Gelen, giden ve cevapsız aramalar burada durur."
                        )
                        .padding(.top, 32)
                    } else {
                        KODEGroupedCard(title: "Aramalar") {
                            ForEach(visibleCalls) { call in
                                callRow(call)
                                KODEHairline()
                            }
                        }
                    }
                }
                .padding(.vertical, KODESpace.listSection)
            }
            .background(model.palette.background)
            .navigationTitle("Aramalar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 12) {
                        Button {
                            showNewCall = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .accessibilityLabel("Yeni arama")
                        if !visibleCalls.isEmpty {
                            Button {
                                confirmClearHistory = true
                            } label: {
                                Label("Temizle", systemImage: "trash")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(model.palette.danger)
                            }
                            .accessibilityLabel("Arama geçmişini temizle")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton()
                }
            }
            .alert("Arama geçmişi temizlensin mi?", isPresented: $confirmClearHistory) {
                Button("Vazgeç", role: .cancel) {}
                Button("Temizle", role: .destructive) {
                    model.clearCalls()
                }
            } message: {
                Text("Yalnızca arama geçmişin silinir; sohbetlerin, kişilerin ve diğer verilerin etkilenmez.")
            }
            .sheet(isPresented: $showNewCall) {
                CallContactPickerSheet {
                    showNewCall = false
                    model.showCallHistory = false
                }
                .presentationDetents([.height(420), .medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(model.palette.background)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(model.palette.background)
    }

    private func callRow(_ call: CallRecord) -> some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let offline = contact?.displayedPresence == .offline
        return HStack(spacing: 12) {
            Image(systemName: call.missed ? "phone.down.fill" : (call.outgoing ? "phone.arrow.up.right" : "phone.arrow.down.left"))
                .foregroundStyle(call.missed ? model.palette.danger : model.palette.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(call.contactName)
                    .foregroundStyle(model.palette.text)
                Text(call.missed ? "Cevapsız" : (call.outgoing ? "Giden" : "Gelen"))
                    .font(.caption)
                    .foregroundStyle(call.missed ? model.palette.danger : model.palette.secondary)
            }
            Spacer()
            Text(call.startedAt, style: .time)
                .font(.caption2)
                .foregroundStyle(model.palette.secondary)
            if let contact {
                Button("Ara") { model.startCall(with: contact) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(offline ? model.palette.secondary : model.palette.accent)
                    .disabled(offline || contact.blocked)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, KODESpace.listRow)
        .frame(minHeight: KODESpace.listMinRow)
    }
}

struct CallContactPickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var onStarted: () -> Void
    @State private var query = ""

    private var friends: [Contact] {
        let base = model.contacts.filter { $0.friendship == "friends" && !$0.blocked }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = q.isEmpty ? base : base.filter {
            $0.shownName.localizedCaseInsensitiveContains(q) || $0.username.localizedCaseInsensitiveContains(q)
        }
        return filtered.sorted {
            let leftOffline = $0.displayedPresence == .offline
            let rightOffline = $1.displayedPresence == .offline
            if leftOffline != rightOffline { return !leftOffline && rightOffline }
            return $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending
        }
    }

    var body: some View {
        VStack(spacing: KODESpace.listSection) {
            KTextField(placeholder: "Kişi ara", text: $query)
                .textInputAutocapitalization(.never)
                .padding(.horizontal, 14)
                .padding(.top, 12)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if friends.isEmpty {
                        Text("Kişi yok")
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                            .padding(.vertical, 24)
                    }
                    ForEach(friends) { contact in
                        contactRow(contact)
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .background(model.palette.background)
    }

    private func contactRow(_ contact: Contact) -> some View {
        let offline = contact.displayedPresence == .offline
        return HStack(spacing: 10) {
            ContactAvatarView(contact: contact, size: 36, showsOnlineDot: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(contact.shownName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                Text(offline ? "Çevrimdışı" : (contact.presenceNote.isEmpty ? contact.displayedPresence.pillLabel : contact.presenceNote))
                    .font(.caption)
                    .foregroundStyle(offline ? model.palette.secondary : model.palette.accent)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Button {
                start(contact, video: false)
            } label: {
                Image(systemName: "phone.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(offline ? model.palette.secondary : model.palette.onAccent)
                    .frame(width: 34, height: 34)
                    .background(offline ? model.palette.elevated : model.palette.accent)
                    .clipShape(Circle())
            }
            .disabled(offline)
            .accessibilityLabel("Ara")
            Button {
                start(contact, video: true)
            } label: {
                Image(systemName: "video.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(offline ? model.palette.secondary : model.palette.accent)
                    .frame(width: 34, height: 34)
                    .background(model.palette.elevated)
                    .clipShape(Circle())
            }
            .disabled(offline)
            .accessibilityLabel("Görüntülü")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, KODESpace.listRow)
        .frame(minHeight: KODESpace.listMinRow)
        .opacity(offline ? 0.55 : 1)
    }

    private func start(_ contact: Contact, video: Bool) {
        guard contact.displayedPresence != .offline, !contact.blocked else { return }
        dismiss()
        onStarted()
        model.startCall(with: contact)
        if video {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                model.toggleCallCamera()
            }
        }
    }
}

struct CallSystemLine: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord

    var body: some View {
        Button {
            model.callBack(call)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: CallTimelineCopy.icon(missed: call.missed, outgoing: call.outgoing))
                Text(CallTimelineCopy.line(missed: call.missed, outgoing: call.outgoing, duration: call.duration))
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(call.missed ? model.palette.danger : model.palette.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(model.palette.surface)
            .clipShape(Capsule())
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(CallTimelineCopy.line(missed: call.missed, outgoing: call.outgoing, duration: call.duration))
        .accessibilityHint("Geri ara")
    }
}

struct AlanHangoutBar: View {
    @EnvironmentObject var model: AppModel
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            Button {
                if let call = model.activeCall { model.openChat(forCall: call) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "speaker.wave.2.fill")
                    Text(title)
                        .lineLimit(1)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.text)
            }
            .buttonStyle(KODEPressButtonStyle())
            Spacer(minLength: 8)
            Button {
                model.setCallMuted(!model.callMuted)
            } label: {
                Image(systemName: model.callMuted ? "mic.slash.fill" : "mic.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Mikrofon")
            Button {
                model.setCallDeafened(!model.callDeafened)
            } label: {
                Image(systemName: model.callDeafened ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Hoparlör")
            Button("Ayrıl") { model.endCall() }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(model.palette.danger)
                .clipShape(Capsule())
                .buttonStyle(KODEPressButtonStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(model.palette.elevated)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(model.palette.hairline, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

struct VoiceCallView: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord
    @State private var showAddParticipant = false
    @State private var showParticipants = false

    var body: some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let videoActive = model.callCameraOn || model.remoteWebRTCVideo || model.remoteCallJPEG != nil
        let groupCall = call.contactID.hasPrefix("g:")
        let callTheme = (!groupCall && !videoActive) ? model.resolvedPeerCallTheme(contactID: call.contactID) : nil
        let sparkCallChar = callTheme?.character
        let settled = model.callPhase != "ringing"
        let remoteSpeaking = model.speakingIDs.contains(call.contactID) || model.speakingIDs.contains("remote")
        let localSpeaking = model.speakingIDs.contains(model.localCallIdentity) || model.speakingIDs.contains(model.kodeID)
        ZStack {
            if let callTheme {
                SparkCallBackdrop(
                    character: callTheme.character,
                    wallpaperStyle: callTheme,
                    quiet: model.settings.reduceMotion,
                    settled: settled
                )
            } else {
                model.palette.background.ignoresSafeArea()
            }
            if model.groupRemoteVideoTracks.count > 1 {
                cameraGrid
                    .padding(.top, 72)
            } else if videoActive {
                ScreenShareStage(sharingName: call.contactName, localShare: model.callScreenOn && !model.remoteWebRTCVideo) {
                    remoteVideoLayer
                }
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
                    if groupCall {
                        Button { showParticipants = true } label: {
                            Image(systemName: "person.2.fill")
                                .foregroundStyle(model.palette.text)
                                .frame(width: 40, height: 40)
                                .background(model.palette.elevated)
                                .clipShape(Circle())
                        }
                        .accessibilityLabel("Katılımcılar")
                    }
                }
                Spacer(minLength: 12)
                if groupCall, !videoActive {
                    groupCallGrid
                } else {
                if let sparkCallChar {
                    SparkCallStageView(
                        character: sparkCallChar,
                        size: 182,
                        quiet: model.settings.reduceMotion,
                        ringing: !settled,
                        settled: settled,
                        speaking: remoteSpeaking
                    )
                } else if !videoActive {
                    KAvatar(
                        name: contact?.shownName ?? call.contactName,
                        personID: call.contactID,
                        size: 112,
                        speaking: remoteSpeaking,
                        animated: !model.settings.reduceMotion
                    )
                }
                Text(call.contactName).font(.largeTitle.weight(.semibold))
                    .shadow(color: videoActive ? .black.opacity(0.55) : .clear, radius: 8)
                if groupCall {
                    sharedCallRoster
                }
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
                    if !groupCall, !videoActive {
                        HStack(spacing: 8) {
                            KAvatar(
                                name: model.profile.displayName.isEmpty ? "Sen" : model.profile.displayName,
                                personID: model.kodeID,
                                size: 28,
                                speaking: localSpeaking,
                                staticRender: true
                            )
                            Text(model.callMuted ? "Mikrofon kapalı" : (localSpeaking ? "Konuşuyorsun" : "Sen"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(localSpeaking ? Color(hex: "6EE7A8") : model.palette.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(model.palette.surface.opacity(0.75))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke(localSpeaking ? Color(hex: "22C55E") : model.palette.hairline, lineWidth: localSpeaking ? 1.5 : 1)
                        )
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
            if model.callCameraOn {
                VStack {
                    HStack {
                        Spacer()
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
                    ZStack {
                        if ScreenShareCallLogic.isOneToOne(call.contactID) {
                            toggle("Ekranı paylaş", model.callScreenOn, model.callScreenOn ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle") {
                                model.toggleCallScreenShare()
                            }
                        } else {
                            toggle("Ekran Paylaş", model.callScreenOn, model.callScreenOn ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle") {
                                model.toggleCallScreenShare()
                            }
                        }
                        if model.callScreenOn {
                            BroadcastPickerButton()
                                .frame(width: 44, height: 44)
                                .opacity(0.02)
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
                .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { showAddParticipant = false } } }
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showParticipants) {
            NavigationStack {
                List(model.sfuRoster?.participants ?? [], id: \.identity) { person in
                    HStack(spacing: 12) {
                        KAvatar(name: model.callDisplayName(for: person.identity), callIdentity: person.identity, size: 36, speaking: model.speakingIDs.contains(person.identity))
                        Text(model.callDisplayName(for: person.identity))
                        Spacer()
                        if person.cameraOn { Image(systemName: "video.fill").foregroundStyle(model.palette.accent) }
                    }
                }
                .navigationTitle("Katılımcılar")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { showParticipants = false } } }
            }
            .presentationDetents([.medium])
        }
    }

    private var groupCallGrid: some View {
        let people = model.sfuRoster?.participants ?? []
        let columns = [GridItem(.flexible()), GridItem(.flexible())]
        return VStack(spacing: 12) {
            Text(call.contactName)
                .font(.title2.weight(.semibold))
                .foregroundStyle(model.palette.text)
            Text("\(max(people.count, 1)) katılımcı")
                .font(.caption)
                .foregroundStyle(model.palette.secondary)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(people.prefix(KodeLimits.voiceParticipantsMax), id: \.identity) { person in
                    VStack(spacing: 8) {
                        ZStack(alignment: .bottomTrailing) {
                            KAvatar(
                                name: model.callDisplayName(for: person.identity),
                                callIdentity: person.identity,
                                size: 84,
                                speaking: model.speakingIDs.contains(person.identity)
                            )
                            if person.cameraOn {
                                Image(systemName: "video.fill")
                                    .font(.caption2)
                                    .foregroundStyle(model.palette.accent)
                                    .padding(5)
                                    .background(model.palette.elevated)
                                    .clipShape(Circle())
                            }
                        }
                        Text(model.callDisplayName(for: person.identity))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(model.palette.text)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(model.palette.elevated)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .padding(.horizontal, 8)
        }
    }

    private var cameraGrid: some View {
        let tracks = Array(model.groupRemoteVideoTracks.prefix(KodeLimits.simultaneousCamerasMax))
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
        } else if let track = model.activeLocalVideoTrack {
            WebRTCVideoView(track: track)
        } else {
            CallCameraPreview(session: model.callCamera.session)
        }
    }

    private var sharedCallRoster: some View {
        let people = model.sfuRoster?.participants ?? []
        return HStack(spacing: 12) {
            ForEach(people.prefix(KodeLimits.voiceParticipantsMax), id: \.identity) { person in
                VStack(spacing: 4) {
                    KAvatar(
                        name: model.callDisplayName(for: person.identity),
                        callIdentity: person.identity,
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

struct ScreenShareStage<Content: View>: View {
    @EnvironmentObject var model: AppModel
    let sharingName: String
    let localShare: Bool
    @ViewBuilder var content: Content
    @State private var scale: CGFloat = 1
    @State private var pipOffset = CGSize.zero

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            content
                .scaledToFit()
                .scaleEffect(scale)
                .gesture(MagnificationGesture().onChanged { scale = min(4, max(1, $0)) }.onEnded { _ in
                    if scale < 1.05 { scale = 1 }
                })
            Text(localShare ? "Ekran paylaşılıyor · Durdur" : "\(sharingName) ekranını paylaşıyor")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.black.opacity(0.62))
                .clipShape(Capsule())
                .padding(.top, 56)
                .onTapGesture {
                    if localShare { model.toggleCallScreenShare() }
                }
            if !model.groupRemoteVideoTracks.isEmpty {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        ForEach(Array(model.groupRemoteVideoTracks.prefix(3).enumerated()), id: \.offset) { _, track in
                            WebRTCVideoView(track: track)
                                .frame(width: 92, height: 124)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, 180)
                    .offset(pipOffset)
                    .gesture(DragGesture().onChanged { pipOffset = $0.translation })
                }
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
