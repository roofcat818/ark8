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
    var alanUnreadTotal: Int {
        alanlar.reduce(0) { $0 + alanUnreadCount($1) }
    }

    func alanUnreadCount(_ alan: KodeAlan) -> Int {
        alan.rooms.reduce(0) { $0 + unreadCount(for: CallChrome.alanRoomContactID(alanID: alan.id, roomID: $1.id)) }
    }

    func roomUnreadCount(alanID: String, roomID: String) -> Int {
        unreadCount(for: CallChrome.alanRoomContactID(alanID: alanID, roomID: roomID))
    }

    var isAlanHangout: Bool {
        activeCall?.contactID.hasPrefix("a:") == true
    }

    var hangoutAlanID: String? {
        guard let contactID = activeCall?.contactID else { return nil }
        return CallChrome.alanRoomIDs(from: contactID)?.alanID
    }

    var hangoutRoomID: String? {
        guard let contactID = activeCall?.contactID else { return nil }
        return CallChrome.alanRoomIDs(from: contactID)?.roomID
    }

    var showsAlanHangoutBar: Bool {
        showsMiniMasaBar
    }

    var showsExpandedAlanMasa: Bool {
        selectedTab == 3 && alanMasaPresentation == .buyuk && (isAlanHangout || previewAlanMasaID != nil)
    }

    var showsMiniMasaBar: Bool {
        guard isAlanHangout else { return false }
        if showsExpandedAlanMasa { return false }
        return alanMasaPresentation == .kucuk || selectedTab != 3 || showsAlanList || (viewingAlanID != nil && viewingAlanID != hangoutAlanID)
    }

    func masaRoom(for alan: KodeAlan) -> KodeAlanRoom? {
        alan.rooms.first(where: \.isVoice) ?? alan.rooms.first
    }

    func orderedAlanlar() -> [KodeAlan] {
        let pinned = pinnedAlanIDs.compactMap { id in alanlar.first(where: { $0.id == id }) }
        let rest = alanlar.filter { alan in !pinnedAlanIDs.contains(alan.id) }
        return pinned + rest
    }

    var latestAlan: KodeAlan? {
        if let latestAlanID, let match = alanlar.first(where: { $0.id == latestAlanID }) { return match }
        return alanlar.first
    }

    /// Yeni ve henüz açılmamış Alan varsa onu, yoksa son ziyaret edileni, o da yoksa en yeniyi seçer.
    var alanSelectorAlan: KodeAlan? {
        if latestAlanIsNew, let latest = latestAlan { return latest }
        if let lastVisitedAlanID, let match = alanlar.first(where: { $0.id == lastVisitedAlanID }) { return match }
        return latestAlan
    }

    func rememberVisitedAlan(_ alanID: String) {
        guard alanlar.contains(where: { $0.id == alanID }) else { return }
        lastVisitedAlanID = alanID
        UserDefaults.standard.set(alanID, forKey: "kode.lastVisitedAlanID")
        markLatestAlanSeen(alanID)
    }

    func noteLatestAlan(_ alanID: String) {
        latestAlanID = alanID
        latestAlanIsNew = true
        UserDefaults.standard.set(alanID, forKey: "kode.latestAlanID")
        UserDefaults.standard.set(true, forKey: "kode.latestAlanIsNew")
    }

    func markLatestAlanSeen(_ alanID: String) {
        guard latestAlanIsNew, latestAlanID == alanID else { return }
        latestAlanIsNew = false
        UserDefaults.standard.set(false, forKey: "kode.latestAlanIsNew")
    }

    func isAlanPinned(_ alanID: String) -> Bool {
        pinnedAlanIDs.contains(alanID)
    }

    func pinAlanToFront(_ alanID: String) {
        var next = pinnedAlanIDs.filter { $0 != alanID }
        next.insert(alanID, at: 0)
        pinnedAlanIDs = next
        UserDefaults.standard.set(next, forKey: "kode.pinnedAlanIDs")
    }

    func unpinAlan(_ alanID: String) {
        pinnedAlanIDs.removeAll { $0 == alanID }
        UserDefaults.standard.set(pinnedAlanIDs, forKey: "kode.pinnedAlanIDs")
    }

    func isSeatedAtMasa(alanID: String) -> Bool {
        hangoutAlanID == alanID || masaConnectingAlanID == alanID
    }

    func sitAtMasa(alan: KodeAlan, seat: Int? = nil) {
        guard let room = masaRoom(for: alan) else {
            toast = "Masaya oturmak için bir oda gerekli"
            return
        }
        if let seat, (0...7).contains(seat) {
            masaPreferredSeat = seat
        } else if masaPreferredSeat == nil {
            masaPreferredSeat = firstOpenMasaSeat(identities: masaPreviewIdentities(for: alan))
        }
        let keepExpanded = alanMasaPresentation == .buyuk || previewAlanMasaID == alan.id
        masaConnectingAlanID = alan.id
        masaConnectStatus = "Bağlanıyor"
        KODESignpost.event("alan-sit")
        alanMasaPresentation = keepExpanded ? .buyuk : .orta
        previewAlanMasaID = nil
        selectedTab = 3
        pendingOpenAlanID = alan.id
        if !callSpeaker { setCallSpeaker(true) }
        restoreVisibleChrome()
        if settings.demoMode {
            seatDemoMasa(alan: alan, room: room)
            return
        }
        if RelayRegionGate.blocked {
            finishMasaConnect(success: false)
            toast = "KODE şu an yalnızca Türkiye'de kullanılabilir."
            return
        }
        Task { @MainActor in
            async let history: Void = self.prefetchAlanRoom(alan: alan, room: room)
            self.startAlanRoomCall(alan: alan, room: room)
            await history
        }
    }

    /// Demo Masa has no relay. Seat the local user so Katıl and Masaya Otur
    /// actually place them at the table.
    private func seatDemoMasa(alan: KodeAlan, room: KodeAlanRoom) {
        let contactID = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        activeCall = CallRecord(
            id: UUID().uuidString,
            contactID: contactID,
            contactName: "\(alan.name) · \(room.name)",
            outgoing: true,
            missed: false,
            startedAt: Date(),
            duration: 0,
            relayed: false,
            expiresAt: AutoDestructEngine.expiry(createdAt: Date(), interval: .twentyFourHours)
        )
        callMinimized = true
        callPhase = "active"
        callMuted = false
        var identities = masaPreviewIdentities(for: alan)
        if !identities.contains(localCallIdentity) {
            identities.append(localCallIdentity)
        }
        sfuRoster = SFURosterSnapshot(
            room: contactID,
            participants: identities.map {
                SFURosterParticipant(identity: $0, sessionId: $0, cameraOn: false, screenShare: false, tracks: [])
            },
            cameras: 0,
            epoch: 1
        )
        finishMasaConnect(success: true)
    }

    func finishMasaConnect(success: Bool) {
        guard masaConnectingAlanID != nil else { return }
        if success {
            masaConnectingAlanID = nil
            masaConnectStatus = nil
            KODESignpost.event("alan-seated")
        } else {
            masaConnectingAlanID = nil
            masaConnectStatus = nil
            masaPreferredSeat = nil
            toast = "Masaya bağlanılamadı. Yeniden deneyin."
        }
    }

    private func prefetchAlanRoom(alan: KodeAlan, room: KodeAlanRoom) async {
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        requestHistoryIfNeeded(threadID: thread, mailbox: alanRoomMailbox(alan: alan, roomID: room.id), key: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id))
        _ = await refreshRoomSummary(alanID: alan.id, roomID: room.id)
    }

    /// Alanlar sekmesine her dokunuş, açık Alan veya oda ne olursa olsun listeye döner.
    func returnToAlanlarList() {
        pendingOpenAlanID = nil
        pendingOpenRoomID = nil
        viewingAlanDetail = false
        alanScreenTabOpen = false
        showAlanScreenViewer = false
        showsAlanList = true
        if alanMasaPresentation == .buyuk {
            if isAlanHangout {
                alanMasaPresentation = .kucuk
            } else {
                previewAlanMasaID = nil
                alanMasaPresentation = .orta
            }
        }
        alanListResetTick += 1
        restoreVisibleChrome()
    }

    func minimizeAlanMasa() {
        if isAlanHangout {
            alanMasaPresentation = .kucuk
        } else {
            previewAlanMasaID = nil
            alanMasaPresentation = .orta
        }
        restoreVisibleChrome()
    }

    func expandAlanMasa(alan: KodeAlan? = nil) {
        selectedTab = 3
        if isAlanHangout {
            if let alanID = hangoutAlanID { pendingOpenAlanID = alanID }
            previewAlanMasaID = nil
        } else if let alanID = alan?.id ?? previewAlanMasaID ?? viewingAlanID {
            previewAlanMasaID = alanID
            pendingOpenAlanID = alanID
        } else {
            return
        }
        // Seats stay above the chat. A full-screen Masa cover hid the conversation.
        alanMasaPresentation = .orta
        showsAlanList = false
        restoreVisibleChrome()
    }

    func restoreAlanMasaOrta() {
        selectedTab = 3
        if isAlanHangout {
            if let alanID = hangoutAlanID { pendingOpenAlanID = alanID }
            alanMasaPresentation = .orta
        } else {
            previewAlanMasaID = nil
            alanMasaPresentation = .orta
        }
        restoreVisibleChrome()
    }

    func moveMasaSeat(to seat: Int) {
        guard isAlanHangout, (0...7).contains(seat) else { return }
        let identities = currentMasaIdentities()
        let occupied = masaSeatAssignments(identities: identities).filter { index, identity in
            index != masaPreferredSeat && !isLocalMasaIdentity(identity)
        }
        guard occupied[seat] == nil else { return }
        masaPreferredSeat = seat
        KODEHaptics.light()
    }

    func tapMasaSeat(_ seat: Int, alan: KodeAlan) {
        guard (0...7).contains(seat) else { return }
        if isSeatedAtMasa(alanID: alan.id) {
            if masaPreferredSeat == seat { return }
            moveMasaSeat(to: seat)
        } else {
            KODEHaptics.light()
            sitAtMasa(alan: alan, seat: seat)
        }
    }

    func masaPreviewIdentities(for alan: KodeAlan) -> [String] {
        if isSeatedAtMasa(alanID: alan.id) {
            return currentMasaIdentities()
        }
        guard let room = masaRoom(for: alan) else { return [] }
        return rosterSummaries[room.id]?.0.identities ?? demoRoomOccupancy[room.id]?.identities ?? []
    }

    func currentMasaIdentities() -> [String] {
        if let roster = sfuRoster?.participants.map(\.identity), !roster.isEmpty {
            return Array(roster.prefix(KodeLimits.voiceParticipantsMax))
        }
        return [localCallIdentity]
    }

    func masaSeatAssignments(identities: [String]) -> [Int: String] {
        var assigned: [Int: String] = [:]
        var remaining = identities
        if let local = remaining.first(where: isLocalMasaIdentity),
           let preferred = masaPreferredSeat,
           (0...7).contains(preferred) {
            assigned[preferred] = local
            remaining.removeAll { $0 == local }
        }
        remaining.sort()
        var seat = 0
        for identity in remaining {
            while assigned[seat] != nil { seat += 1 }
            guard seat <= 7 else { break }
            assigned[seat] = identity
            seat += 1
        }
        return assigned
    }

    func firstOpenMasaSeat(identities: [String]) -> Int {
        let taken = Set(masaSeatAssignments(identities: identities).keys)
        return (0...7).first(where: { !taken.contains($0) }) ?? 0
    }

    func isLocalMasaIdentity(_ identity: String) -> Bool {
        identity == localCallIdentity || identity == kodeID
    }

    func toggleMasaSpeaker() {
        tapCallSpeakerRoute(openPicker: {})
    }

    func masaSeatDurationLabel(for identity: String, now: Date = Date()) -> String {
        let started = masaSeatJoinedAt[identity] ?? activeCall?.startedAt ?? now
        let seconds = max(0, Int(now.timeIntervalSince(started)))
        if seconds < 60 { return "\(seconds) sn" }
        return "\(seconds / 60) dk"
    }

    func noteMasaRoster(_ snapshot: SFURosterSnapshot?) {
        guard let snapshot else {
            if !isAlanHangout { masaSeatJoinedAt = [:] }
            return
        }
        let live = Set(snapshot.participants.map(\.identity))
        var next = masaSeatJoinedAt.filter { live.contains($0.key) }
        let now = Date()
        for identity in live where next[identity] == nil {
            next[identity] = now
        }
        masaSeatJoinedAt = next
    }
}
