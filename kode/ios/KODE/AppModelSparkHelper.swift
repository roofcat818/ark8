import Foundation
import SwiftUI
import KODECore

// MARK: - Alan invite entry point

extension AppModel {
    /// Single entry point for opening the invite screen of an Alan.
    /// Swap the destination in `AlanInviteDestination` when the new invite screen lands.
    func presentAlanInvite(alanID: String) {
        guard let alan = alanlar.first(where: { $0.id == alanID }) else {
            toast = "Alan bulunamadı"
            return
        }
        guard canInviteToAlan(alan) else {
            toast = "Yalnızca yönetici davet edebilir"
            return
        }
        KODEKeyboard.dismiss()
        presentedAlanInviteID = alan.id
    }

    /// Mirrors the admin-only rule enforced by `inviteToAlan`.
    func canInviteToAlan(_ alan: KodeAlan) -> Bool {
        alan.members.first(where: { $0.id == kodeID })?.role == .admin
    }

    func invitableAlanlar() -> [KodeAlan] {
        orderedAlanlar().filter { canInviteToAlan($0) }
    }
}

/// The screen shown by `presentAlanInvite(alanID:)`.
struct AlanInviteDestination: View {
    let alan: KodeAlan

    var body: some View {
        AlanFriendInviteSheet(alan: alan)
    }
}

private struct AlanInviteHost: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Color.clear
            .sheet(isPresented: Binding(
                get: { model.presentedAlanInviteID != nil },
                set: { if !$0 { model.presentedAlanInviteID = nil } }
            )) {
                if let id = model.presentedAlanInviteID,
                   let alan = model.alanlar.first(where: { $0.id == id }),
                   model.canInviteToAlan(alan) {
                    AlanInviteDestination(alan: alan)
                        .environmentObject(model)
                }
            }
    }
}

extension View {
    func alanInviteHost() -> some View {
        background { AlanInviteHost() }
    }
}

// MARK: - Spark helper data

struct SparkHelperTable: Identifiable, Equatable {
    var id: String { "\(alanID)/\(roomID)" }
    let alanID: String
    let alanName: String
    let roomID: String
    let roomName: String
    let seated: Int
    let isPrimary: Bool
    let joined: Bool
}

struct SparkHelperStoryGroup: Identifiable, Equatable {
    var id: String { authorID }
    let authorID: String
    let authorName: String
    let startID: String
    let unseenCount: Int
}

/// Data sources for the Spark helper.
/// PRIVACY: Only on-device state (quests, Alans, presence, story availability,
/// store, own status). Never read `messages` or any chat content here.
extension AppModel {
    func sparkHelperOnlineFriends() -> [Contact] {
        contacts
            .filter { $0.friendship == "friends" && !$0.blocked && $0.id != kodeID }
            .filter { contact in
                let shown = contact.displayedPresence
                return shown != .offline && shown != .invisible
            }
            .sorted { $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending }
    }

    func sparkHelperNewStories() -> [SparkHelperStoryGroup] {
        let stories = feedItems.filter { $0.kind == "story" && !$0.isExpired && $0.authorID != kodeID }
        var byID: [String: KodeFeedItem] = [:]
        for story in stories { byID[story.id] = story }
        let slots = WorldStories.groupByAuthor(stories.map { (id: $0.id, authorID: $0.authorID, createdAt: $0.createdAt) })
        return slots.compactMap { slot in
            let unseen = slot.storyIDs.compactMap { byID[$0] }.filter { !seenStoryIDs.contains($0.id) }
            guard let first = unseen.first else { return nil }
            return SparkHelperStoryGroup(
                authorID: slot.authorID,
                authorName: shownFeedName(authorID: slot.authorID, stored: first.authorName),
                startID: first.id,
                unseenCount: unseen.count
            )
        }
    }

    func sparkHelperStoreItems() -> [SparkHelperStoreItem] {
        var ids = SparkCharacterID.allCases.map(\.storeItemID)
        ids.append(SparkStoreCatalog.sparkAvatarItemID)
        for item in sparkCatalog where !ids.contains(item.id) { ids.append(item.id) }
        return ids.filter { !ownedSparkItems.contains($0) }.map { id in
            let fallback = SparkCharacterID.from(itemID: id)?.price ?? SparkStoreCatalog.sparkAvatarPrice
            let price = sparkCatalog.first(where: { $0.id == id })?.price ?? fallback
            return SparkHelperStoreItem(id: id, title: storeItemTitle(for: id), price: price)
        }
    }

    /// Refreshes occupancy for every room of every Alan, then returns the occupied tables.
    func refreshSparkHelperTables() async -> [SparkHelperTable] {
        var tasks: [Task<Void, Never>] = []
        for alan in alanlar {
            for room in alan.rooms {
                let alanID = alan.id
                let roomID = room.id
                tasks.append(Task { @MainActor in
                    _ = await self.refreshRoomSummary(alanID: alanID, roomID: roomID)
                })
            }
        }
        for task in tasks { await task.value }
        return sparkHelperTables()
    }

    func sparkHelperTables() -> [SparkHelperTable] {
        var tables: [SparkHelperTable] = []
        for alan in orderedAlanlar() {
            let primaryID = masaRoom(for: alan)?.id
            for room in alan.rooms {
                let joined = hangoutAlanID == alan.id && hangoutRoomID == room.id
                let count: Int
                if joined {
                    count = max(1, currentMasaIdentities().count)
                } else {
                    let key = alanRoomKey(alanID: alan.id, roomID: room.id)
                    let summary = demoRoomOccupancy[key] ?? rosterSummaries[key]?.0
                    count = max(summary?.count ?? 0, summary?.identities.count ?? 0)
                }
                guard count > 0 else { continue }
                tables.append(SparkHelperTable(
                    alanID: alan.id,
                    alanName: alan.name,
                    roomID: room.id,
                    roomName: room.name,
                    seated: count,
                    isPrimary: room.id == primaryID,
                    joined: joined
                ))
            }
        }
        return tables
    }

    func joinSparkHelperTable(_ table: SparkHelperTable) {
        guard let alan = alanlar.first(where: { $0.id == table.alanID }),
              let room = alan.rooms.first(where: { $0.id == table.roomID }) else {
            toast = "Masa bulunamadı"
            return
        }
        if hangoutAlanID == alan.id && hangoutRoomID == room.id {
            restoreAlanMasaOrta()
            return
        }
        if masaRoom(for: alan)?.id == room.id {
            sitAtMasa(alan: alan)
            return
        }
        startAlanRoomCall(alan: alan, room: room)
        alanMasaPresentation = .orta
        previewAlanMasaID = nil
        selectedTab = 3
        pendingOpenAlanID = alan.id
        if !callSpeaker { setCallSpeaker(true) }
    }

    /// Sets the profile note friends actually see. Reuses a matching or empty slot
    /// before overwriting the currently selected one.
    func setSparkHelperStatus(_ note: String) -> String {
        let clamped = ProfileNotes.clamp(note)
        guard !clamped.isEmpty else { return ownNote }
        var notes = ProfileNotes.sanitized(profile.notes, bio: profile.bio)
        let current = min(max(profile.selectedNoteIndex, 0), notes.count - 1)
        let index = notes.firstIndex(of: clamped) ?? notes.firstIndex(where: { $0.isEmpty }) ?? current
        notes[index] = clamped
        saveOwnNotes(notes, selected: index)
        return ownNote
    }

    func sparkHelperSavedNotes() -> [String] {
        var seen = Set<String>()
        return ProfileNotes.sanitized(profile.notes, bio: profile.bio).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    func sparkHelperSnapshot() -> SparkHelperContext {
        var context = sparkHelperContext()
        let board = SparkHelperQuests.board(questState.quests)
        context.remainingQuestTitles = ([board.closest].compactMap { $0 } + board.others).map(\.title)
        context.claimableQuestCount = board.claimable.count
        let tables = sparkHelperTables()
        context.alanlar = orderedAlanlar().map { alan in
            SparkHelperAlanSnapshot(
                name: alan.name,
                memberCount: alan.members.count,
                roomCount: alan.rooms.count,
                seatedCount: tables.filter { $0.alanID == alan.id }.map(\.seated).max() ?? 0,
                seatMax: KodeLimits.voiceParticipantsMax
            )
        }
        context.invitableAlanCount = invitableAlanlar().count
        context.onlineFriendCount = sparkHelperOnlineFriends().count
        context.newStoryCount = sparkHelperNewStories().reduce(0) { $0 + $1.unseenCount }
        context.statusNote = ownNote
        return context
    }
}
