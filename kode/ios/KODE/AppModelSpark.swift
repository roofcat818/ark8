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
    var sparkAvatarMotionEnabled: Bool {
        !pausesAmbientMotion && !UIAccessibility.isReduceMotionEnabled
    }

    func avatarAnimated(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> Bool {
        if pausesAmbientMotion { return false }
        if let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) {
            if resolved == kodeID { return true }
            if let contact = contacts.first(where: { $0.id == resolved }) { return contact.avatarAnimated }
        }
        return true
    }

    var ownsSparkleMistik: Bool {
        ownedSparkItems.contains(SparkStoreCatalog.mistikAvatarItemID)
    }

    func ownsSparkCharacter(_ character: SparkCharacterID) -> Bool {
        ownedSparkItems.contains(character.storeItemID)
    }

    var ownsAnySparkCharacter: Bool {
        SparkCharacterID.availableCases.contains { ownsSparkCharacter($0) }
    }

    /// The Spark character actively shown on the local user's profile avatar, if owned.
    var activeSparkCharacter: SparkCharacterID? {
        guard let ch = profile.avatarPreset.sparkCharacter,
              SparkRelease.isEnabled(ch),
              ownsSparkCharacter(ch) else { return nil }
        return ch
    }

    static let sahneFirstOpenOwnedKey = "kode.sahne.firstOpenOwned"

    /// Sahne sekmesine ilk giriş. Seçilen yüz köşeyi kurar; mağaza satın alması değildir.
    func openSahneCorner(_ character: SparkCharacterID) {
        let item = character.storeItemID
        if !ownedSparkItems.contains(item) {
            ownedSparkItems.insert(item)
            var kept = Set(UserDefaults.standard.stringArray(forKey: Self.sahneFirstOpenOwnedKey) ?? [])
            kept.insert(item)
            UserDefaults.standard.set(Array(kept).sorted(), forKey: Self.sahneFirstOpenOwnedKey)
        }
        equipSparkAvatar(itemID: item)
    }

    func restoreSahneFirstOpenOwned() {
        let kept = SparkStoreCatalog.sanitizedOwnedItems(
            UserDefaults.standard.stringArray(forKey: Self.sahneFirstOpenOwnedKey) ?? []
        )
        guard !kept.isEmpty else { return }
        ownedSparkItems.formUnion(kept)
    }

    /// Gece avatarı kaldırıldı. Eski seçim profil fotoğrafına döner.
    func retireGeceAvatar() {
        if profile.avatarPreset == .classicTwo {
            profile.avatarPreset = .classicOne
            profile.avatarSymbol = AvatarPreset.classicOne.symbol
            profile.frontFace = ProfileFace.photo.rawValue
        }
        for idx in contacts.indices where contacts[idx].avatarPreset == AvatarPreset.classicTwo.rawValue || contacts[idx].avatarPreset == "gece" {
            contacts[idx].avatarPreset = AvatarPreset.classicOne.rawValue
        }
    }

    func retireWithdrawnSparkAvatar() {
        ownedSparkItems = SparkStoreCatalog.sanitizedOwnedItems(ownedSparkItems)
        if AvatarPreset.parse(profile.avatarPreset.rawValue) != profile.avatarPreset {
            profile.avatarPreset = .classicOne
        }
        if let required = profile.avatarPreset.requiredStoreItemID, !ownedSparkItems.contains(required) {
            // An empty local ownership list is "not loaded yet", not "owns nothing".
            // Clearing the avatar here made a saved Kaptan Tuş frame disappear on the next launch.
            if !ownedSparkItems.isEmpty {
                profile.avatarPreset = .classicOne
            }
        }
        if profile.profileCoverStyle.flatMap(SparkProfileCoverStyle.resolved) == nil {
            profile.profileCoverStyle = nil
        }
        profile.callWallpaperStyle = nil
        profile.callWallpaperEnabled = false
        for idx in contacts.indices {
            contacts[idx].avatarPreset = AvatarPreset.parse(contacts[idx].avatarPreset).rawValue
            if let cover = contacts[idx].profileCoverStyle, SparkProfileCoverStyle.resolved(cover) == nil {
                contacts[idx].profileCoverStyle = nil
                contacts[idx].profileCoverEnabled = false
            }
            contacts[idx].callWallpaperStyle = nil
            contacts[idx].callWallpaperEnabled = false
        }
    }

    /// Mağaza yalnızca Spark sekmesinde açılır. Diğer ekranlar buraya yönlenir.
    func openSparkHub(studio: Bool = false) {
        sparkHubStartsInStudio = studio
        worldHubSection = .store
        selectedTab = 2
        showSettings = false
        showOwnProfileCard = false
        showSpark = true
    }

    func setSparkFrameStyle(_ style: SparkFrameStyle, for character: SparkCharacterID) {
        guard style.character == character, !style.isRetired else { return }
        guard ownsSparkCharacter(character) else {
            toast = "Bu çerçeve \(character.displayName) paketiyle açılır"
            showSpark = true
            return
        }
        let live = style.liveEquivalent
        updateProfile {
            switch character {
            case .mistik: $0.mistikFrameStyle = live.rawValue
            case .duman: $0.dumanFrameStyle = live.rawValue
            case .pera: $0.peraFrameStyle = live.rawValue
            case .kaptan: $0.kaptanFrameStyle = live.rawValue
            case .lop, .minder, .sakal: $0.ozelFrameStyles[character.rawValue] = live.rawValue
            }
        }
        flushPersist()
        refreshAdminAlanMistikStyles()
        toast = "Çerçeve: \(style.title)"
    }

    func setSparkInviteCardStyle(_ style: SparkInviteCardStyle, for character: SparkCharacterID) {
        _ = style
        _ = character
    }

    /// Profil pozu. Dokununca anında kaydedilir.
    func setOzelPose(_ pose: SparkProfilePose) {
        setProfilePose(pose)
    }

    func setProfilePose(_ pose: SparkProfilePose) {
        let character = pose.character
        guard ownsSparkCharacter(character) else {
            toast = "Bu poz \(character.displayName) paketiyle açılır"
            return
        }
        guard SparkProfilePose.all(for: character).contains(where: { $0.index == pose.index }) else { return }
        updateProfile {
            $0.ozelPoses[character.rawValue] = pose.index
            if character == .kaptan {
                $0.kaptanPianoScene = pose.index == 1
            }
        }
        toast = "Poz kaydedildi: \(pose.title)"
    }

    /// Kaptan Tuş'un ikinci profil fotoğrafı (piyano sahnesi).
    func setKaptanPianoScene(_ piano: Bool) {
        guard let pose = SparkProfilePose.resolved(piano ? 1 : 0, for: .kaptan) else { return }
        setProfilePose(pose)
    }

    func setAvatarAnimated(_ animated: Bool) {
        updateProfile { $0.avatarAnimated = animated }
        toast = animated ? "Animasyonlu profil avatarı açıldı" : "Hareketsiz profil avatarı seçildi"
    }

    var activeProfileCover: SparkProfileCoverStyle? {
        profile.effectiveProfileCover(ownedItems: ownedSparkItems)
    }

    var ownedProfileCoverStyles: [SparkProfileCoverStyle] {
        SparkProfileCoverStyle.allCases.filter { ownsSparkCharacter($0.character) }
    }

    func setProfileCoverEnabled(_ enabled: Bool) {
        guard !ownedProfileCoverStyles.isEmpty else {
            toast = "Profil kapağı için önce bir Spark paketi aç"
            showSpark = true
            return
        }
        updateProfile { $0.profileCoverEnabled = enabled }
        flushPersist()
        toast = enabled ? "Profil kapağı açıldı" : "Profil kapağı kapatıldı"
    }

    func setProfileCoverStyle(_ style: SparkProfileCoverStyle) {
        guard ownsSparkCharacter(style.character) else {
            toast = "Bu kapak \(style.character.displayName) paketiyle açılır"
            showSpark = true
            return
        }
        updateProfile {
            $0.profileCoverStyle = style.rawValue
            $0.profileCoverEnabled = true
        }
        flushPersist()
        toast = "Profil kapağı: \(style.title)"
    }

    func setMistikFrameStyle(_ style: MistikFrameStyle) {
        guard ownsSparkleMistik else {
            toast = "Bu çerçeve Sparkle Mıstık paketiyle açılır"
            showSpark = true
            return
        }
        updateProfile { $0.mistikFrameStyle = style.rawValue }
        refreshAdminAlanMistikStyles()
        toast = "Çerçeve: \(style.title)"
    }

    func setMistikInviteCardStyle(_ style: MistikInviteCardStyle) {
        _ = style
    }

    func usesSparkAvatar(personID: String? = nil, contact: Contact? = nil) -> Bool {
        if let contact {
            return SparkStoreCatalog.isSparkPremiumPreset(contact.avatarPreset)
        }
        if personID == nil || personID == kodeID {
            return profile.avatarPreset.isSparkPremium
        }
        return SparkStoreCatalog.isSparkPremiumPreset(avatarPreset(personID: personID))
    }

    /// Vibration send buttons use the Sparkle Mıstık icon only while the local user
    /// owns Sparkle Mıstık and is actively showing it as the profile avatar.
    var usesSparkleMistikVibrationIcon: Bool {
        ownedSparkItems.contains(SparkStoreCatalog.mistikAvatarItemID)
            && profile.avatarPreset == .mistik
    }

    func usesMistikAvatar(personID: String? = nil, contact: Contact? = nil) -> Bool {
        if let contact {
            return SparkStoreCatalog.isMistikPreset(contact.avatarPreset)
        }
        if personID == nil || personID == kodeID {
            return profile.avatarPreset == .mistik
        }
        return SparkStoreCatalog.isMistikPreset(avatarPreset(personID: personID))
    }

    func sparkCharacterAvatar(personID: String? = nil, contact: Contact? = nil) -> SparkCharacterID? {
        if let contact {
            return SparkStoreCatalog.character(forPreset: contact.avatarPreset)
        }
        if personID == nil || personID == kodeID {
            return profile.avatarPreset.sparkCharacter
        }
        return SparkStoreCatalog.character(forPreset: avatarPreset(personID: personID))
    }

    func resolvedPeerCallTheme(contactID: String) -> String? {
        _ = contactID
        return nil
    }

    func callSparkCharacter(contactID: String) -> SparkCharacterID? {
        _ = contactID
        return nil
    }

    func callUsesMistikAnimation(contactID: String) -> Bool {
        _ = contactID
        return false
    }
}
