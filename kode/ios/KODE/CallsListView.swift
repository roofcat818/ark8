import SwiftUI
import UIKit
import WebRTC
import KODECore

struct CallsHistoryView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var inHub = false
    @State private var showNewCall = false
    @State private var confirmClearHistory = false
    @State private var missedOnly = false

    private var allCalls: [CallRecord] {
        model.calls.filter { AppModel.shouldRecordInCallHistory(contactID: $0.contactID) }
    }

    private var visibleCalls: [CallRecord] {
        let q = inHub ? model.chatsHubQuery.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return allCalls.filter { call in
            if missedOnly && !call.missed { return false }
            return q.isEmpty || call.contactName.localizedCaseInsensitiveContains(q)
        }
    }

    private var todayCalls: [CallRecord] { visibleCalls.filter { Calendar.current.isDateInToday($0.startedAt) } }
    private var earlierCalls: [CallRecord] { visibleCalls.filter { !Calendar.current.isDateInToday($0.startedAt) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !inHub { filterRow }
                    if visibleCalls.isEmpty {
                        KODEEmptyState(
                            icon: "phone",
                            title: missedOnly ? "Cevapsız arama yok" : "Arama yok",
                            detail: "Gelen, giden ve cevapsız aramalar burada durur."
                        )
                        .padding(.top, 24)
                    } else {
                        section("Bugün", todayCalls)
                        section("Daha önce", earlierCalls)
                    }
                }
                .kozContentInsets(horizontal: 0, bottom: KozLayout.fabClearance)
            }
            .modifier(ChatsHubHeaderInset(enabled: inHub, accessory: filterRow))
            .overlay(alignment: .bottomTrailing) {
                Button {
                    KODEHaptics.tap()
                    showNewCall = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "phone.badge.plus").font(.system(size: 17, weight: .bold))
                        Text("Yeni arama").font(KozFont.body(15, weight: .bold))
                    }
                    .foregroundStyle(Koz.onEmber)
                    .padding(.horizontal, 20)
                    .frame(height: 52)
                    .background(Koz.fold(20, sharp: 7).fill(Koz.emberGradient))
                    .overlay(Koz.fold(20, sharp: 7).stroke(Koz.paper.opacity(0.35), lineWidth: 1))
                    .shadow(color: Koz.ember.opacity(0.35), radius: 12, y: 5)
                    .contentShape(Koz.fold(20, sharp: 7))
                }
                .buttonStyle(KODEPressButtonStyle())
                .padding(.trailing, KozLayout.gutter)
                .padding(.bottom, KozLayout.gutter)
            }
            .background(KozBackdrop())
            .navigationTitle("Aramalar")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(EmbeddedTabRootChrome(embedded: inHub))
            .toolbar {
                if !inHub {
                    ToolbarItem(placement: .topBarTrailing) {
                        KCloseButton()
                    }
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

    private var filterRow: some View {
        HStack(spacing: 8) {
            KozChip(title: "Tümü", selected: !missedOnly) { missedOnly = false }
            KozChip(title: "Cevapsız", selected: missedOnly) { missedOnly = true }
            Spacer(minLength: 4)
            if !allCalls.isEmpty {
                Button { confirmClearHistory = true } label: {
                    HStack(spacing: 5) {
                        KozSweepGlyph(size: 14)
                        Text("Temizle").font(KozFont.body(12.5, weight: .semibold, relativeTo: .footnote)).lineLimit(1)
                    }
                    .foregroundStyle(Koz.muted)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 30)
                    .background(Capsule().fill(Koz.layer))
                    .overlay(Capsule().stroke(Koz.line, lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Arama geçmişini temizle")
            }
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [CallRecord]) -> some View {
        if !items.isEmpty {
            KozLabel(text: title).padding(.horizontal, 20)
            LazyVStack(spacing: 8) {
                ForEach(items) { call in
                    callRow(call)
                        .kozListRowFrame()
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func callDetail(_ call: CallRecord) -> String {
        if call.missed { return "Cevapsız" }
        let direction = call.outgoing ? "Giden" : "Gelen"
        let seconds = Int(call.duration)
        guard seconds > 0 else { return direction }
        let length = seconds >= 60 ? "\(seconds / 60) dk" : "\(seconds) sn"
        return "\(direction) · \(length)"
    }

    private func callRow(_ call: CallRecord) -> some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let offline = contact?.displayedPresence == .offline
        let tone = call.missed ? Koz.danger : (call.outgoing ? Koz.water : Koz.ok)
        return HStack(spacing: 12) {
            KozAvatarLink(personID: call.contactID, name: call.contactName) {
                KAvatar(name: call.contactName, personID: call.contactID, size: 46, staticRender: true)
                    .overlay(alignment: .bottomTrailing) { MemberPresenceBadge(memberID: call.contactID, size: 12) }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(call.contactName)
                    .font(KozFont.body(15, weight: .semibold))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: call.missed ? "phone.down.fill" : (call.outgoing ? "arrow.up.right" : "arrow.down.left"))
                        .font(.system(size: 10, weight: .bold))
                    Text(callDetail(call))
                        .font(KozFont.body(12.5, relativeTo: .caption))
                }
                .foregroundStyle(tone)
            }
            Spacer(minLength: 4)
            Text(call.startedAt, style: .time)
                .font(KozFont.mono(10.5))
                .foregroundStyle(Koz.dim)
            if let contact {
                KozIconButton(icon: "phone", label: "Ara", side: 36, tint: offline || contact.blocked ? Koz.dim : Koz.apricot) {
                    model.startCall(with: contact)
                }
                .disabled(offline || contact.blocked)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .frame(minHeight: 64)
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
        .background(KozBackdrop())
    }

    private func contactRow(_ contact: Contact) -> some View {
        let offline = contact.displayedPresence == .offline
        return HStack(spacing: 10) {
            KozAvatarLink(personID: contact.id, name: contact.shownName) {
                ContactAvatarView(contact: contact, size: 36, showsOnlineDot: true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(contact.shownName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .lineLimit(1)
                Text(offline ? "Çevrimdışı" : (contact.presenceNote.isEmpty ? contact.displayedPresence.pillLabel : contact.presenceNote))
                    .font(.caption)
                    .foregroundStyle(contact.displayedPresence.semanticColor)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Button {
                start(contact, video: false)
            } label: {
                Image(systemName: "phone.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(offline ? model.palette.secondary : Koz.onEmber)
                    .frame(width: 38, height: 38)
                    .background(
                        Group {
                            if offline {
                                model.palette.elevated
                            } else {
                                LinearGradient(
                                    colors: [Color(hex: "FFB36B"), model.palette.accent],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            }
                        }
                    )
                    .clipShape(Circle())
                    .overlay(
                        Circle().stroke(
                            offline ? model.palette.hairline : Color(hex: "FFB36B").opacity(0.42),
                            lineWidth: 1
                        )
                    )
            }
            .buttonStyle(KODEPressButtonStyle())
            .disabled(offline)
            .accessibilityLabel("Ara")
            Button {
                start(contact, video: true)
            } label: {
                Image(systemName: "video.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(offline ? model.palette.secondary : model.palette.accent)
                    .frame(width: 38, height: 38)
                    .background(model.palette.elevated)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(model.palette.hairline, lineWidth: 1))
            }
            .buttonStyle(KODEPressButtonStyle())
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
                    .foregroundStyle(model.callMuted ? Color.red : model.palette.text)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Mikrofon")
            CallAudioRouteButton(compact: true)
            Button {
                model.toggleCallDeafened()
            } label: {
                Image(systemName: model.callDeafened ? "speaker.slash.fill" : "speaker.wave.2")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.callDeafened ? model.palette.accent : model.palette.text)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(KODEPressButtonStyle())
            .accessibilityLabel("Sessiz")
            Button("Ayrıl") { model.endCall() }
                .buttonStyle(KODEPillButtonStyle(role: .destructive))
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
    var onCollapseToCard: (() -> Void)? = nil
    @State private var showAddParticipant = false
    @State private var showParticipants = false
    @State private var showExpandedScreenShare = false
    @State private var screenCardOffset = CGSize.zero

    private var remoteScreenSharerName: String {
        if let sharer = model.sfuRoster?.participants.first(where: {
            $0.screenShare && $0.identity != model.localCallIdentity && $0.identity != model.kodeID
        }) {
            return model.callDisplayName(for: sharer.identity)
        }
        return call.contactName
    }

    var body: some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let remoteScreenActive = KODEFeatureFlags.screenSharingEnabled && model.remoteScreenShare && model.remoteScreenTrack != nil
        let remoteCameraActive = (model.remoteWebRTCVideo && !remoteScreenActive) || model.remoteCallJPEG != nil
        let videoActive = remoteCameraActive
        let groupCall = call.contactID.hasPrefix("g:")
        let callTheme = (!groupCall && !remoteCameraActive) ? model.resolvedPeerCallTheme(contactID: call.contactID) : nil
        let sparkCallChar = callTheme?.character
        let settled = model.callPhase != "ringing"
        let remoteSpeaking = model.speakingIDs.contains(call.contactID) || model.speakingIDs.contains("remote")
        let localSpeaking = model.speakingIDs.contains(model.localCallIdentity) || model.speakingIDs.contains(model.kodeID)
        let usesMediaBackdrop = callTheme != nil || videoActive
        let primaryTextColor: Color = usesMediaBackdrop ? .white : model.palette.text
        let pillBg: Color = usesMediaBackdrop ? Koz.ink.opacity(0.68) : model.palette.surface.opacity(0.85)
        let pillStroke: Color = usesMediaBackdrop ? Color.white.opacity(0.16) : model.palette.hairline

        ZStack {
            if model.groupRemoteVideoTracks.count > 1 && !remoteScreenActive {
                cameraGrid
                    .padding(.top, 56)
            } else if remoteCameraActive {
                ScreenShareStage(sharingName: call.contactName, localShare: false) {
                    remoteVideoLayer
                }
            }

            VStack(spacing: 12) {
                // Top bar
                HStack(spacing: 10) {
                    KODEIconButton(systemName: "chevron.down") {
                        if let onCollapseToCard, !groupCall, !call.contactID.hasPrefix("a:"), !model.callCameraOn, !model.remoteWebRTCVideo {
                            onCollapseToCard()
                        } else {
                            model.callMinimized = true
                        }
                    }
                    .accessibilityLabel(groupCall || call.contactID.hasPrefix("a:") ? "Aramayı küçült" : "Arama kartına dön")
                    Spacer()
                    if remoteScreenActive {
                        Button {
                            showExpandedScreenShare = true
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(model.palette.accent)
                                    .frame(width: 7, height: 7)
                                Text("\(remoteScreenSharerName) ekranını paylaşıyor")
                                    .lineLimit(1)
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 11, weight: .bold))
                            }
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .accentTint))
                        .accessibilityLabel("Paylaşılan ekranı büyüt")
                    } else if KODEFeatureFlags.screenSharingEnabled && model.callScreenOn {
                        Button {
                            model.toggleCallScreenShare()
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 7, height: 7)
                                Text("Ekran paylaşılıyor · Durdur")
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(KODEPillButtonStyle(role: .destructive))
                        .accessibilityLabel("Ekran paylaşımını durdur")
                    }
                    if groupCall {
                        KODEIconButton(systemName: "person.2.fill") {
                            showParticipants = true
                        }
                        .accessibilityLabel("Katılımcılar")
                    }
                }
                .padding(.top, 6)

                Spacer(minLength: 8)

                if groupCall, !videoActive {
                    groupCallGrid
                } else {
                    if !groupCall, !videoActive {
                        if let sparkCallChar {
                            SparkCallStageView(
                                character: sparkCallChar,
                                size: 54,
                                quiet: model.pausesAmbientMotion,
                                ringing: !settled,
                                settled: settled,
                                speaking: remoteSpeaking,
                                ozelPose: contact?.avatarPose ?? 0,
                                ozelFrame: SparkFrameStyle.resolved(contact?.avatarFrame, for: sparkCallChar)
                            )
                            .frame(width: 62, height: 62)
                        } else {
                            KAvatar(
                                name: contact?.shownName ?? call.contactName,
                                personID: call.contactID,
                                size: 52,
                                speaking: remoteSpeaking,
                                animated: !model.pausesAmbientMotion
                            )
                        }
                    }
                    if !groupCall, model.remotePeerMuted {
                        Image(systemName: "mic.slash.fill")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Color.red)
                            .accessibilityLabel("Karşı taraf sessizde")
                    }
                    Text(call.contactName)
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(primaryTextColor)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .shadow(color: usesMediaBackdrop ? .black.opacity(0.6) : .clear, radius: 8, y: 2)
                    if groupCall {
                        sharedCallRoster
                    }
                }

                // High-contrast status & timer pill (readable on all wallpapers and themes)
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: "6EE7A8"))
                        Text(model.callPhase == "ringing" ? model.t("call.ringing") : model.t("call.encrypted"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(usesMediaBackdrop ? Color.white.opacity(0.92) : model.palette.text.opacity(0.88))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(pillBg)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(pillStroke, lineWidth: 1))

                    if model.callPhase == "active", let started = model.callConnectedAt {
                        TimelineView(.periodic(from: started, by: 1)) { context in
                            Text(Self.clock(context.date.timeIntervalSince(started)))
                                .font(.title3.weight(.semibold).monospacedDigit())
                                .foregroundStyle(primaryTextColor)
                                .shadow(color: usesMediaBackdrop ? .black.opacity(0.55) : .clear, radius: 6)
                        }
                    }

                    if call.relayed || model.callPathStatus == "Relay üzerinden" {
                        Text("Relay üzerinden")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(usesMediaBackdrop ? .white : model.palette.text)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(pillBg)
                            .clipShape(Capsule())
                    }
                }

                if model.callPhase == "active", !groupCall, !videoActive {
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
                            .foregroundStyle(
                                model.callMuted
                                    ? Color(hex: "F87171")
                                    : (localSpeaking ? Color(hex: "6EE7A8") : (usesMediaBackdrop ? Color.white.opacity(0.88) : model.palette.secondary))
                            )
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(pillBg)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule().stroke(localSpeaking ? Color(hex: "2DD4BF") : pillStroke, lineWidth: localSpeaking ? 1.6 : 1)
                    )
                }

                Spacer(minLength: groupCall || call.contactID.hasPrefix("a:") ? 8 : 2)
            }
            .padding(.horizontal, 20)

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

            if remoteScreenActive, let screenTrack = model.remoteScreenTrack {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        FloatingScreenShareCard(
                            track: screenTrack,
                            sharerName: remoteScreenSharerName,
                            onExpand: { showExpandedScreenShare = true }
                        )
                        .offset(screenCardOffset)
                        .gesture(
                            DragGesture()
                                .onChanged { screenCardOffset = $0.translation }
                        )
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, 16)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if let callTheme {
                SparkCallBackdrop(
                    character: callTheme.character,
                    wallpaperStyle: callTheme,
                    quiet: model.pausesAmbientMotion,
                    settled: settled
                )
                .ignoresSafeArea()
            } else {
                model.palette.background.ignoresSafeArea()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    toggle("Mikrofon", model.callMuted || model.callEngine.muted, (model.callMuted || model.callEngine.muted) ? "mic.slash.fill" : "mic.fill") {
                        model.setCallMuted(!model.callMuted)
                    }
                    if call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:") {
                        toggle("Kamera", model.callCameraOn, model.callCameraOn ? "video.fill" : "video.slash") {
                            model.toggleCallCamera()
                        }
                        if model.callCameraOn {
                            toggle("Çevir", false, "camera.rotate") { model.flipCallCamera() }
                        }
                        toggle("Ekle", false, "person.badge.plus") { showAddParticipant = true }
                        if KODEFeatureFlags.screenSharingEnabled {
                            ZStack {
                                toggle("Ekran", model.callScreenOn, model.callScreenOn ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle") {
                                    model.toggleCallScreenShare()
                                }
                                if model.callScreenOn {
                                    BroadcastPickerButton()
                                        .frame(width: 52, height: 52)
                                        .opacity(0.02)
                                }
                            }
                        }
                        CallAudioRouteButton()
                        toggle("Sessiz", model.callDeafened, model.callDeafened ? "speaker.slash.fill" : "speaker.wave.2") {
                            model.toggleCallDeafened()
                        }
                        CallChatButton()
                    } else {
                        CallAudioRouteButton()
                        CallChatButton()
                        toggle("Kamera", model.callCameraOn, model.callCameraOn ? "video.fill" : "video.slash") {
                            model.toggleCallCamera()
                        }
                        if model.callCameraOn {
                            toggle("Çevir", false, "camera.rotate") { model.flipCallCamera() }
                        }
                        if KODEFeatureFlags.screenSharingEnabled {
                            ZStack {
                                toggle("Ekran", model.callScreenOn, model.callScreenOn ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle") {
                                    model.toggleCallScreenShare()
                                }
                                if model.callScreenOn {
                                    BroadcastPickerButton()
                                        .frame(width: 52, height: 52)
                                        .opacity(0.02)
                                }
                            }
                        }
                    }
                }
                KODECallHangupButton(title: call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:") ? model.t("call.hangup") : "Bitir") {
                    model.endCall()
                }
                .accessibilityIdentifier("call.hangup")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(Koz.ink.opacity(0.62))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
        .foregroundStyle(primaryTextColor)
        .overlay {
            if showExpandedScreenShare {
                ScreenShareViewer(peerName: remoteScreenSharerName) {
                    showExpandedScreenShare = false
                }
                .environmentObject(model)
                .ignoresSafeArea()
            }
        }
        .onChange(of: remoteScreenActive) { _, active in
            if !active {
                showExpandedScreenShare = false
                screenCardOffset = .zero
            }
        }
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
                        KozAvatarLink(name: model.callDisplayName(for: person.identity), callIdentity: person.identity) {
                            KAvatar(name: model.callDisplayName(for: person.identity), callIdentity: person.identity, size: 36, speaking: model.speakingIDs.contains(person.identity))
                        }
                        Text(model.callDisplayName(for: person.identity))
                        Spacer()
                        if model.isParticipantMuted(person.identity) {
                            Image(systemName: "mic.slash.fill").foregroundStyle(Color.red)
                        }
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
                            KozAvatarLink(name: model.callDisplayName(for: person.identity), callIdentity: person.identity) {
                                KAvatar(
                                    name: model.callDisplayName(for: person.identity),
                                    callIdentity: person.identity,
                                    size: 84,
                                    speaking: model.speakingIDs.contains(person.identity)
                                )
                            }
                            if model.isParticipantMuted(person.identity) {
                                Image(systemName: "mic.slash.fill")
                                    .font(.caption2)
                                    .foregroundStyle(Color.red)
                                    .padding(5)
                                    .background(model.palette.elevated)
                                    .clipShape(Circle())
                            } else if person.cameraOn {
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
                    KozAvatarLink(name: model.callDisplayName(for: person.identity), callIdentity: person.identity) {
                        KAvatar(
                            name: model.callDisplayName(for: person.identity),
                            callIdentity: person.identity,
                            size: 44,
                            speaking: model.speakingIDs.contains(person.identity)
                        )
                    }
                    if model.isParticipantMuted(person.identity) {
                        Image(systemName: "mic.slash.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.red)
                    }
                    Text(model.callDisplayName(for: person.identity))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
            }
        }
    }

    private static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func toggle(_ title: String, _ on: Bool, _ icon: String, action: @escaping () -> Void) -> some View {
        KODECallControlButton(title: title, icon: icon, active: on, iconColor: title == "Mikrofon" && on ? Color.red : nil, action: action)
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
            if model.groupRemoteVideoTracks.count > 1 {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        ForEach(Array(model.groupRemoteVideoTracks.dropFirst().prefix(3).enumerated()), id: \.offset) { _, track in
                            WebRTCVideoView(track: track)
                                .frame(width: 92, height: 124)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(model.palette.hairline, lineWidth: 1)
                                )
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

/// Floating expandable shared-screen card shown over the normal call background.
private struct FloatingScreenShareCard: View {
    @EnvironmentObject var model: AppModel
    let track: RTCVideoTrack
    let sharerName: String
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            ZStack {
                Color(hex: "070B12")
                WebRTCVideoView(track: track, fill: false)
                    .allowsHitTesting(false)
                VStack {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(model.palette.accent)
                            .frame(width: 6, height: 6)
                        Text(sharerName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.58))
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 10, weight: .bold))
                        Text("Büyüt")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(Koz.onEmber)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "FFB36B"), model.palette.accent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(Capsule())
                    .padding(.bottom, 8)
                }
            }
            .frame(width: 152, height: 228)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(model.palette.accent.opacity(0.55), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("\(sharerName) ekran paylaşımını büyüt")
        .accessibilityIdentifier("screenshare.floatingCard")
    }
}

struct WebRTCVideoView: UIViewRepresentable {
    let track: RTCVideoTrack
    var fill: Bool = true

    func makeUIView(context: Context) -> WebRTCVideoRenderer {
        let view = WebRTCVideoRenderer()
        view.attach(track)
        view.setFill(fill)
        return view
    }

    func updateUIView(_ uiView: WebRTCVideoRenderer, context: Context) {
        uiView.attach(track)
        uiView.setFill(fill)
    }
}

struct CallAudioRouteButton: View {
    @EnvironmentObject var model: AppModel
    var compact = false
    var masaCompact = false
    var masaLabeled = false
    @State private var showPicker = false

    private var title: String {
        CallAudioRouteLogic.label(for: model.callAudioOutput, pad: UIDevice.current.userInterfaceIdiom == .pad)
    }

    private var icon: String {
        switch model.callAudioOutput {
        case .speaker: return "speaker.wave.2.fill"
        case .headset: return "headphones"
        case .receiver: return "iphone"
        }
    }

    var body: some View {
        Group {
            if compact {
                Button(action: tap) {
                    Image(systemName: icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(model.palette.text)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(KODEPressButtonStyle())
            } else if masaCompact {
                Button(action: tap) {
                    VStack(spacing: 2) {
                        Image(systemName: icon)
                            .font(.system(size: 13, weight: .semibold))
                        Text(title)
                            .font(.system(size: 9, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(AlanSahneTheme.text)
                    .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.plain)
            } else if masaLabeled {
                Button(action: tap) {
                    HStack(spacing: 6) {
                        Image(systemName: icon)
                        Text(title)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.callAudioOutput == .speaker ? Color.black : AlanSahneTheme.text)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(model.callAudioOutput == .speaker ? AlanSahneTheme.accent : AlanSahneTheme.elevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Button(action: tap) {
                    KODECallControlVisual(title: title, icon: icon, active: model.callAudioOutput == .speaker)
                }
                .buttonStyle(KODEPressButtonStyle())
            }
        }
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in showPicker = true })
        .accessibilityLabel(title)
        .accessibilityHint("Dokununca hoparlör ve ahize değişir. Kulaklık bağlıysa veya basılı tutunca çıkış listesi açılır.")
        .sheet(isPresented: $showPicker) {
            CallAudioRouteSheet()
                .environmentObject(model)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func tap() {
        model.tapCallSpeakerRoute { showPicker = true }
    }
}

struct CallAudioRouteSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var choices: [CallAudioRouteChoice] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(choices) { choice in
                        Button {
                            select(choice)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: choice.icon)
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(Koz.paper)
                                    .frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(choice.title)
                                        .font(KozFont.body(16, weight: .semibold))
                                        .foregroundStyle(Koz.paper)
                                    Text(choice.subtitle)
                                        .font(KozFont.body(12))
                                        .foregroundStyle(Koz.muted)
                                }
                                Spacer()
                                if CallAudioController.shared.isRouteActive(choice) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundStyle(Koz.ember)
                                }
                            }
                            .padding(.horizontal, 16)
                            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                            .background(Koz.fold(16, sharp: 6).fill(Koz.layer.opacity(0.9)))
                            .overlay(Koz.fold(16, sharp: 6).stroke(Koz.line, lineWidth: 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack(spacing: 14) {
                        Image(systemName: "airplayaudio")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Koz.paper)
                            .frame(width: 36, height: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("AirPlay ve diğerleri")
                                .font(KozFont.body(16, weight: .semibold))
                                .foregroundStyle(Koz.paper)
                            Text("Sistem çıkış seçici")
                                .font(KozFont.body(12))
                                .foregroundStyle(Koz.muted)
                        }
                        Spacer()
                        AudioRoutePicker()
                            .frame(width: 44, height: 44)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .background(Koz.fold(16, sharp: 6).fill(Koz.layer.opacity(0.9)))
                    .overlay(Koz.fold(16, sharp: 6).stroke(Koz.line, lineWidth: 1))
                }
                .padding(16)
            }
            .background(Koz.ink.ignoresSafeArea())
            .navigationTitle("Ses çıkışı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
        .onAppear { refresh() }
        .onChange(of: model.callAudioOutput) { _, _ in refresh() }
        .onChange(of: model.callHeadsetAvailable) { _, _ in refresh() }
    }

    private func refresh() {
        choices = CallAudioController.shared.routeChoices()
    }

    private func select(_ choice: CallAudioRouteChoice) {
        if let uid = choice.inputUID {
            CallAudioController.shared.selectPreferredInput(uid: uid)
            model.callAudioOutput = CallAudioController.shared.output
            model.callSpeaker = model.callAudioOutput == .speaker
            model.callBluetooth = model.callAudioOutput == .headset
        } else {
            model.selectCallOutput(choice.output)
        }
        refresh()
    }
}
