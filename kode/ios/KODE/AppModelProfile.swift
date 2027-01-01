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
    func setProfilePhoto(_ data: Data) {
        var cleaned = Self.compressProfilePhotoForBackup(MediaSanitizer.stripEXIF(from: data), maxBytes: 240_000)
            ?? MediaSanitizer.stripEXIF(from: data)
        if let old = profile.photoFile { vault.deleteBlob(old) }
        profile.photoFile = vault.writeBlob(cleaned, name: "avatar.sealed.jpg")
        MemoryZeroize.wipe(&cleaned)
        if canFlipProfileFace(personID: kodeID) {
            profile.frontFace = ProfileFace.photo.rawValue
        }
        persist()
        broadcastProfile(force: true)
        toast = "Profil fotoğrafı güncellendi"
    }

    func removeProfilePhoto() {
        if let file = profile.photoFile { vault.deleteBlob(file) }
        profile.photoFile = nil
        persist()
        broadcastProfile(force: true)
        toast = "Profil fotoğrafı silindi"
    }

    func contactImage(_ contact: Contact) -> UIImage? {
        guard !contact.avatarHidden,
              let file = contact.photoFile, let data = vault.readBlob(file) else { return nil }
        return KODEImageCache.image(key: "contact:\(contact.id):\(file)", data: data)
    }

    func profileThumbnail() -> Data? {
        guard let image = profileImage(), let data = image.jpegData(compressionQuality: 0.72) else { return nil }
        return MediaSanitizer.squareThumbnail(from: data, side: 96)
    }

    func profileImage() -> UIImage? {
        guard let file = profile.photoFile, let data = vault.readBlob(file) else { return nil }
        return KODEImageCache.image(key: "profile:\(file)", data: data)
    }

    func avatarImage(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> UIImage? {
        if let callIdentity {
            if callIdentity == localCallIdentity { return profileImage() }
            if let contact = contacts.first(where: { callIdentityHex($0.signingPub) == callIdentity }) {
                return contactImage(contact)
            }
            for group in groups {
                if let member = group.members.first(where: { member in
                    guard let pub = member.signingPub else { return false }
                    return callIdentityHex(pub) == callIdentity
                }) {
                    return avatarImage(personID: member.id, name: member.displayName)
                }
            }
            for alan in alanlar {
                if let member = alan.members.first(where: { member in
                    guard let pub = member.signingPub else { return false }
                    return callIdentityHex(pub) == callIdentity
                }) {
                    return avatarImage(personID: member.id, name: member.displayName)
                }
            }
        }
        let personID = personID.map(canonicalPersonID)
        if personID == kodeID { return profileImage() }
        if let personID, let contact = contacts.first(where: { $0.id == personID }) {
            return contactImage(contact)
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            if trimmed == profile.displayName || trimmed == ownFeedAuthorName() || trimmed == "Sen" {
                return profileImage()
            }
            if let contact = contacts.first(where: { $0.shownName == trimmed || $0.displayName == trimmed }) {
                return contactImage(contact)
            }
        }
        if let personID, let cached = memberAvatarImage(personID) { return cached }
        return nil
    }

    func avatarPreset(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> String {
        if let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) {
            if resolved == kodeID { return profile.avatarPreset.rawValue }
            if let contact = contacts.first(where: { $0.id == resolved }) {
                if !contact.avatarHidden, contact.avatarPreset == "anonim" || contact.avatarPreset.isEmpty,
                   let member = memberAvatarPreset[resolved], ProfileFace.hasAvatar(preset: member) {
                    return member
                }
                return AvatarPreset.parse(contact.avatarPreset).rawValue
            }
            if let preset = memberAvatarPreset[resolved] { return preset }
        }
        return AvatarPreset.classicOne.rawValue
    }

    /// Çerçeve yuvasındaki seviye. Kendinde görev seviyesi, örnek kişide kayıtlı seviye durur.
    func avatarLevel(personID: String? = nil, name: String = "") -> Int {
        if let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: nil) {
            if resolved == kodeID { return max(1, questState.level) }
            if let stored = peerProfileLevels[resolved] { return max(1, stored) }
        }
        return 1
    }

    func avatarFrame(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> String? {
        if let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) {
            if resolved == kodeID { return profile.effectiveAvatarFrame }
            if let contact = contacts.first(where: { $0.id == resolved }) {
                return contact.avatarFrame ?? AvatarPreset.parse(contact.avatarPreset).frameID
            }
            return memberAvatarFrame[resolved] ?? memberAvatarPreset[resolved].flatMap { AvatarPreset.parse($0).frameID }
        }
        return nil
    }

    func avatarPose(for character: SparkCharacterID, personID: String? = nil, name: String = "", callIdentity: String? = nil) -> Int {
        guard let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) else { return 0 }
        if resolved == kodeID { return profile.ozelPose(for: character) }
        if let contact = contacts.first(where: { $0.id == resolved }) { return contact.avatarPose ?? 0 }
        return memberAvatarPose[resolved] ?? 0
    }

    func resolvedPersonID(personID: String?, name: String, callIdentity: String?) -> String? {
        if let personID, !personID.isEmpty { return canonicalPersonID(personID) }
        if let callIdentity {
            if callIdentity == localCallIdentity { return kodeID }
            if let contact = contacts.first(where: { callIdentityHex($0.signingPub) == callIdentity }) { return contact.id }
            for group in groups {
                if let member = group.members.first(where: { member in
                    guard let pub = member.signingPub else { return false }
                    return callIdentityHex(pub) == callIdentity
                }) { return member.id }
            }
            for alan in alanlar {
                if let member = alan.members.first(where: { member in
                    guard let pub = member.signingPub else { return false }
                    return callIdentityHex(pub) == callIdentity
                }) { return member.id }
            }
        }
        if name == profile.displayName || name == ownFeedAuthorName() || name == "Sen" { return kodeID }
        if let contact = contacts.first(where: { $0.shownName == name || $0.displayName == name }) { return contact.id }
        return nil
    }

    private func memberAvatarImage(_ personID: String) -> UIImage? {
        guard let file = memberAvatarFiles[personID], let data = vault.readBlob(file) else { return nil }
        return UIImage(data: data)
    }

    private func callIdentityHex(_ pub: Data) -> String {
        SHA256.hash(data: pub).map { String(format: "%02x", $0) }.joined()
    }

    var ownUsername: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    var ownNickname: String {
        ProfileNickname.shown(profile.displayName, username: ownUsername)
    }

    var ownNote: String {
        ProfileNotes.shown(notes: profile.notes, selected: profile.selectedNoteIndex, bio: profile.bio)
    }

    func ensureProfileIdentity() {
        var changed = false
        if ProfileNickname.needsFill(profile.displayName) {
            let salt = Int.random(in: 0...2)
            profile.displayName = ProfileNickname.generated(username: ownUsername, salt: salt)
            changed = true
        }
        let notes = ProfileNotes.sanitized(profile.notes, bio: profile.bio)
        if notes != profile.notes {
            profile.notes = notes
            changed = true
        }
        let shown = ProfileNotes.shown(notes: profile.notes, selected: profile.selectedNoteIndex, bio: profile.bio)
        if profile.bio != shown {
            profile.bio = shown
            changed = true
        }
        if changed {
            persist()
            if onboarded { broadcastProfile() }
        }
    }

    func saveOwnNickname(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.displayName = ProfileNickname.needsFill(trimmed)
            ? ProfileNickname.generated(username: ownUsername, salt: Int.random(in: 0...2))
            : trimmed
        persist()
        broadcastProfile()
    }

    func saveOwnNotes(_ notes: [String], selected: Int) {
        profile.notes = ProfileNotes.sanitized(notes, bio: profile.bio)
        profile.selectedNoteIndex = min(max(selected, 0), ProfileNotes.limit - 1)
        profile.bio = ProfileNotes.shown(notes: profile.notes, selected: profile.selectedNoteIndex, bio: profile.bio)
        persist()
        broadcastProfile()
    }

    func updateProfile(_ mutate: (inout ProfileState) -> Void) {
        mutate(&profile)
        profile.statusText = profile.presence.turkishLabel
        profile.avatarSymbol = profile.avatarPreset.symbol
        persist()
        broadcastProfile()
    }

    func broadcastProfile(force: Bool = true) {
        if !force, Date().timeIntervalSince(lastProfileBroadcast) < 90, lastBroadcastPresence == profile.presence {
            return
        }
        lastProfileBroadcast = Date()
        lastBroadcastPresence = profile.presence
        let outgoingPhoto: Data? = force ? (profileThumbnail() ?? Data()) : nil
        let shared = profile.sharedProfile(
            photoJPEG: outgoingPhoto,
            shareAvatar: settings.shareAvatar,
            shareAbout: settings.shareAbout,
            hideNowPlaying: settings.hideNowPlaying,
            hideLastSeen: settings.hideLastSeen,
            ownedSparkItems: ownedSparkItems
        )
        var outgoing = shared
        if settings.spotifyFriendRefresh,
           settings.nowPlayingSource == "spotify",
           !settings.hideNowPlaying,
           settings.shareAbout,
           let grant = SpotifyAuth.shared.shareableAccess() {
            outgoing.spotifyAccess = grant.token
            outgoing.spotifyAccessExpiry = grant.expiry
        }
        guard let data = try? JSONEncoder().encode(outgoing) else { return }
        for contact in contacts where !contact.blocked {
            // Routine presence stays ephemeral so a long-offline mailbox is not filled with profile cards.
            // A forced card is stored once, so someone coming back still learns the latest presence.
            transmit(kind: .profile, body: data, to: contact, replyTo: nil, messageID: nil, ephemeral: !force)
        }
        publishMemberAvatars()
    }

    func publishMemberAvatars() {
        let card = MemberAvatarWire(
            id: kodeID,
            preset: profile.avatarPreset.rawValue,
            frame: profile.effectiveAvatarFrame,
            photoB64: settings.shareAvatar ? (profileThumbnail()?.base64EncodedString() ?? "") : nil,
            pose: profile.effectiveAvatarPose,
            face: ProfileFace.resolved(preset: profile.avatarPreset.rawValue, choice: profile.frontFace).rawValue
        )
        guard let data = try? JSONEncoder().encode(card), let text = String(data: data, encoding: .utf8) else { return }
        // Aynı kartı her durum değişiminde yeniden yollamak röleyi gereksiz yere doldurur.
        let targets = groups.map(\.id) + alanlar.flatMap { alan in alan.rooms.map { "\(alan.id):\($0.id)" } }
        let signature = "\(card.preset)|\(card.frame ?? "")|\(card.pose ?? -1)|\(card.face ?? "")|\(card.photoB64 ?? "-")|\(targets.joined(separator: ","))"
        guard signature != lastMemberAvatarSignature else { return }
        lastMemberAvatarSignature = signature
        for group in groups {
            sendThreadPayload(threadID: "g:\(group.id)", mailbox: group.mailbox, key: group.key, retention: group.retention, text: text, replyTo: nil, kind: "avatar", groupID: group.id, storeLocal: false)
        }
        for alan in alanlar {
            for room in alan.rooms where room.kind != "voice" {
                let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                sendThreadPayload(threadID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id), mailbox: alanRoomMailbox(alan: alan, roomID: room.id), key: key, retention: room.retention, text: text, replyTo: nil, kind: "avatar", alanID: alan.id, roomID: room.id, storeLocal: false)
            }
        }
    }

    func applyMemberAvatar(_ wire: MemberAvatarWire) {
        memberAvatarPreset[wire.id] = wire.preset
        if let frame = wire.frame { memberAvatarFrame[wire.id] = frame } else { memberAvatarFrame.removeValue(forKey: wire.id) }
        if let pose = wire.pose { memberAvatarPose[wire.id] = pose } else { memberAvatarPose.removeValue(forKey: wire.id) }
        if let face = wire.face { memberAvatarFace[wire.id] = face } else { memberAvatarFace.removeValue(forKey: wire.id) }
        if let idx = contacts.firstIndex(where: { $0.id == wire.id }), !contacts[idx].avatarHidden {
            if contacts[idx].avatarPreset == "anonim" || contacts[idx].avatarPreset.isEmpty, ProfileFace.hasAvatar(preset: wire.preset) {
                contacts[idx].avatarPreset = wire.preset
                if let frame = wire.frame { contacts[idx].avatarFrame = frame }
                contacts[idx].avatarPose = wire.pose
            }
            if let face = wire.face { contacts[idx].frontFace = face }
        }
        if let b64 = wire.photoB64 {
            if b64.isEmpty {
                if let old = memberAvatarFiles[wire.id] { vault.deleteBlob(old) }
                memberAvatarFiles.removeValue(forKey: wire.id)
            } else if let data = Data(base64Encoded: b64), !data.isEmpty {
                if let old = memberAvatarFiles[wire.id] { vault.deleteBlob(old) }
                memberAvatarFiles[wire.id] = vault.writeBlob(data, name: "member-\(wire.id).jpg")
            }
        }
        UserDefaults.standard.set(memberAvatarFiles, forKey: "kode.memberAvatarFiles")
        UserDefaults.standard.set(memberAvatarPreset, forKey: "kode.memberAvatarPreset")
        UserDefaults.standard.set(memberAvatarFrame, forKey: "kode.memberAvatarFrame")
        UserDefaults.standard.set(memberAvatarPose, forKey: "kode.memberAvatarPose")
        UserDefaults.standard.set(memberAvatarFace, forKey: "kode.memberAvatarFace")
        objectWillChange.send()
    }

    func applySharedProfile(_ shared: SharedProfile, from contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        applySharedProfile(shared, at: idx)
        persist()
    }

    func applySharedProfile(_ shared: SharedProfile, at idx: Int) {
        applySharedProfile(shared, to: &contacts[idx])
    }

    func applySharedProfile(_ shared: SharedProfile, to contact: inout Contact) {
        if !shared.displayName.isEmpty {
            contact.displayName = shared.displayName
        }
        contact.avatarHidden = shared.avatarHidden
        contact.aboutHidden = shared.aboutHidden
        if shared.avatarHidden {
            if let file = contact.photoFile { vault.deleteBlob(file) }
            contact.photoFile = nil
            contact.avatarPreset = "anonim"
            contact.profileCoverStyle = nil
            contact.profileCoverEnabled = false
            contact.avatarPose = nil
            contact.frontFace = nil
            contact.callWallpaperStyle = nil
            contact.callWallpaperEnabled = false
        } else {
            if let style = shared.avatarStyle, !style.isEmpty {
                contact.avatarPreset = style
            }
            if let face = shared.frontFace { contact.frontFace = face }
            contact.avatarFrame = shared.avatarFrame ?? AvatarPreset.parse(contact.avatarPreset).frameID
            if shared.avatarPose != nil || shared.avatarFrame != nil {
                contact.avatarPose = shared.avatarPose
            }
            if let frame = shared.avatarFrame, !frame.isEmpty {
                contact.mistikFrameStyle = frame
            }
            if let animated = shared.avatarAnimated {
                contact.avatarAnimated = animated
            }
            if let coverEnabled = shared.profileCoverEnabled {
                contact.profileCoverEnabled = coverEnabled
            } else {
                contact.profileCoverEnabled = SparkStoreCatalog.isSparkCharacterPreset(contact.avatarPreset)
            }
            if let coverStyle = shared.profileCoverStyle, !coverStyle.isEmpty {
                contact.profileCoverStyle = coverStyle
            } else if shared.profileCoverEnabled == false {
                contact.profileCoverStyle = nil
            }
            if let callEnabled = shared.callWallpaperEnabled {
                contact.callWallpaperEnabled = callEnabled
            } else {
                contact.callWallpaperEnabled = SparkStoreCatalog.isSparkCharacterPreset(contact.avatarPreset)
            }
            if let callStyle = shared.callWallpaperStyle, !callStyle.isEmpty {
                contact.callWallpaperStyle = callStyle
            } else if !SparkStoreCatalog.isSparkCharacterPreset(contact.avatarPreset) {
                contact.callWallpaperStyle = nil
            }
            if let jpeg = shared.photoJPEG {
                if jpeg.isEmpty {
                    if let old = contact.photoFile { vault.deleteBlob(old) }
                    contact.photoFile = nil
                } else {
                    if let old = contact.photoFile { vault.deleteBlob(old) }
                    contact.photoFile = vault.writeBlob(jpeg, name: "peer-\(contact.id).jpg")
                }
            }
        }
        if shared.aboutHidden {
            contact.bio = ""
            contact.statusText = ""
            contact.nowPlaying = nil
        } else {
            contact.bio = shared.bio ?? contact.bio
            if let raw = shared.presence, let presence = PresenceStatus(rawValue: raw) {
                contact.presence = presence
            }
            contact.statusText = contact.presenceLine
            contact.nowPlaying = shared.nowPlaying
            if let token = shared.spotifyAccess, let expiry = shared.spotifyAccessExpiry, expiry > Date().timeIntervalSince1970 {
                friendSpotifyAccess[contact.id] = (token, expiry)
            } else if shared.nowPlaying == nil || shared.spotifyAccess == nil {
                friendSpotifyAccess[contact.id] = nil
            }
            if settings.hideLastSeen {
                contact.lastSeenAt = nil
            } else if let stamp = shared.lastSeen {
                let reported = Date(timeIntervalSince1970: stamp)
                // A card that waited in the mailbox still proves the peer was reachable when it was sent.
                // Keep the newer of the reported stamp and the moment this card arrived, so a delayed
                // card cannot pin someone offline after they have already come back.
                contact.lastSeenAt = max(contact.lastSeenAt ?? reported, reported, Date())
            } else {
                contact.lastSeenAt = Date()
            }
        }
    }

    func applyLocalNowPlaying(_ track: NowPlayingTrack?) {
        let previous = profile.nowPlaying
        profile.nowPlaying = track
        persist()
        let sameSong = previous?.title == track?.title
            && previous?.artist == track?.artist
            && previous?.source == track?.source
            && (previous == nil) == (track == nil)
        if !sameSong {
            // A stored card, so a friend who is briefly offline still receives the song.
            broadcastProfile(force: true)
            return
        }
        // Keep the friend's copy fresh. The 10 minute expiry otherwise hides a song
        // that is still playing, because routine presence broadcasts are throttled.
        if track != nil, Date().timeIntervalSince(lastProfileBroadcast) >= 120 {
            broadcastProfile(force: true)
        }
    }

    func relayGet(path: String, query: [String: String] = [:]) async -> [String: Any]? {
        await relay.getJSON(path: path, query: query)
    }

    func resolveSongLink(_ raw: String) async -> NowPlayingTrack? {
        guard let json = await relayGet(path: "/v1/now-playing/oembed", query: ["url": raw]),
              let title = json["title"] as? String, !title.isEmpty
        else { return nil }
        return NowPlayingTrack(
            title: title,
            artist: json["artist"] as? String ?? "",
            source: json["source"] as? String ?? "link",
            url: json["url"] as? String ?? raw
        )
    }

    func displayName(for contact: Contact) -> String {
        let live = contacts.first(where: { $0.id == contact.id }) ?? contact
        return live.shownName
    }

    func applyProfileCard(_ card: ProfileCard?, from contact: Contact) {
        guard let card else { return }
        applySharedProfile(
            SharedProfile(
                displayName: card.nickname,
                bio: card.note,
                presence: card.presence.rawValue,
                avatarStyle: card.avatarPreset
            ),
            from: contact
        )
    }
}
