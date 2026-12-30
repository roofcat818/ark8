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

    /// Mavi Yankı stays owned, but while withdrawn the worn avatar moves to another owned character.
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
        guard !SparkRelease.maviYankiEnabled else { return }
        let wearingYanki = profile.avatarPreset == .yanki
            || profile.profileCoverStyle?.contains("yanki") == true
            || profile.callWallpaperStyle?.contains("yanki") == true
        guard wearingYanki else { return }
        let replacement = SparkCharacterID.availableCases.first(where: { ownsSparkCharacter($0) })
        if let replacement, let preset = AvatarPreset(rawValue: replacement.rawValue) {
            profile.avatarPreset = preset
        } else {
            profile.avatarPreset = .classicOne
        }
        if profile.profileCoverStyle?.localizedCaseInsensitiveContains("yanki") == true {
            profile.profileCoverStyle = nil
            profile.profileCoverEnabled = false
        }
        if profile.callWallpaperStyle?.localizedCaseInsensitiveContains("yanki") == true {
            profile.callWallpaperStyle = nil
            profile.callWallpaperEnabled = false
        }
    }

    func setSparkFrameStyle(_ style: SparkFrameStyle, for character: SparkCharacterID) {
        guard ownsSparkCharacter(character) else {
            toast = "Bu çerçeve \(character.displayName) paketiyle açılır"
            showSpark = true
            return
        }
        updateProfile {
            switch character {
            case .mistik: $0.mistikFrameStyle = style.rawValue
            case .duman: $0.dumanFrameStyle = style.rawValue
            case .pera: $0.peraFrameStyle = style.rawValue
            case .kaptan: $0.kaptanFrameStyle = style.rawValue
            case .yanki: $0.yankiFrameStyle = style.rawValue
            case .lop, .minder, .sakal: $0.ozelFrameStyles[character.rawValue] = style.rawValue
            }
        }
        refreshAdminAlanMistikStyles()
        toast = "Çerçeve: \(style.title)"
    }

    func setSparkInviteCardStyle(_ style: SparkInviteCardStyle, for character: SparkCharacterID) {
        if style.isPremium && !ownsSparkCharacter(character) {
            toast = "Özel davet kartı çerçeveleri \(character.displayName) paketiyle açılır"
            showSpark = true
            return
        }
        updateProfile {
            switch character {
            case .mistik: $0.mistikInviteCardStyle = style.rawValue
            case .duman: $0.dumanInviteCardStyle = style.rawValue
            case .pera: $0.peraInviteCardStyle = style.rawValue
            case .kaptan: $0.kaptanInviteCardStyle = style.rawValue
            case .yanki: $0.yankiInviteCardStyle = style.rawValue
            case .lop, .minder, .sakal: $0.ozelInviteCardStyles[character.rawValue] = style.rawValue
            }
        }
        refreshAdminAlanMistikStyles()
        toast = "Davet kartı çerçevesi: \(style.title)"
    }

    /// ÖZEL karakterin profil pozu. Dokununca anında kaydedilir.
    func setOzelPose(_ pose: OzelSparkPose) {
        let character = pose.character
        guard ownsSparkCharacter(character) else {
            toast = "Bu poz \(character.displayName) paketiyle açılır"
            return
        }
        updateProfile { $0.ozelPoses[character.rawValue] = pose.index }
        toast = "Poz kaydedildi: \(pose.title)"
    }

    /// Kaptan Tuş'un ikinci profil fotoğrafı (piyano sahnesi). Dokununca anında kaydedilir.
    func setKaptanPianoScene(_ piano: Bool) {
        guard profile.kaptanPianoScene != piano else { return }
        updateProfile { $0.kaptanPianoScene = piano }
        toast = piano ? "Kaptan Tuş piyano sahnesi kaydedildi" : "Kaptan Tuş kayık sahnesi kaydedildi"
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

    struct AlanCoverChoice: Identifiable {
        var character: SparkCharacterID
        var id: String { character.rawValue }
        var title: String { character.displayName }
        var assetName: String {
            switch character {
            case .mistik: return "MistikAlanCover"
            case .duman: return "DumanAlanCover"
            case .pera: return "PeraAlanCover"
            case .kaptan: return "KaptanAlanCover"
            case .yanki: return "YankiProfileCover"
            case .lop: return "LopAlanCover"
            case .minder: return "MinderAlanCover"
            case .sakal: return "SakalAlanCover"
            }
        }
    }

    var ownedAlanCoverChoices: [AlanCoverChoice] {
        SparkCharacterID.availableCases.compactMap { character in
            guard ownsSparkCharacter(character) else { return nil }
            return AlanCoverChoice(character: character)
        }
    }

    func setProfileCoverEnabled(_ enabled: Bool) {
        guard activeSparkCharacter != nil else {
            toast = "Profil kapağı yalnızca Spark avatar kullanıcılarında aktiftir"
            return
        }
        updateProfile { $0.profileCoverEnabled = enabled }
        toast = enabled ? "Profil kapağı açıldı" : "Profil kapağı kapatıldı"
    }

    func setProfileCoverStyle(_ style: SparkProfileCoverStyle) {
        guard ownsSparkCharacter(style.character) else {
            toast = "Bu kapak \(style.character.displayName) paketiyle açılır"
            showSpark = true
            return
        }
        guard activeSparkCharacter != nil else {
            toast = "Profil kapağı için önce bir Spark avatarı seç"
            return
        }
        updateProfile {
            $0.profileCoverStyle = style.rawValue
            $0.profileCoverEnabled = true
        }
        toast = "Profil kapağı: \(style.title)"
    }

    var activeCallWallpaper: SparkCallWallpaperStyle? {
        profile.effectiveCallWallpaper(ownedItems: ownedSparkItems)
    }

    var ownedCallWallpaperStyles: [SparkCallWallpaperStyle] {
        SparkCallWallpaperStyle.allCases.filter { ownsSparkCharacter($0.character) }
    }

    func setCallWallpaperEnabled(_ enabled: Bool) {
        guard ownsAnySparkCharacter else {
            toast = "Özel arama ekranı Spark karakter paketleriyle açılır"
            return
        }
        updateProfile { $0.callWallpaperEnabled = enabled }
        toast = enabled ? "Özel arama ekranı açıldı" : "Özel arama ekranı kapatıldı"
    }

    func setCallWallpaperStyle(_ style: SparkCallWallpaperStyle) {
        guard ownsSparkCharacter(style.character) else {
            toast = "Bu arama ekranı \(style.character.displayName) paketiyle açılır"
            showSpark = true
            return
        }
        updateProfile {
            $0.callWallpaperStyle = style.rawValue
            $0.callWallpaperEnabled = true
        }
        toast = "Arama ekranı: \(style.title)"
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
        if style.isPremium && !ownsSparkleMistik {
            toast = "Özel davet kartı çerçeveleri Sparkle Mıstık paketiyle açılır"
            showSpark = true
            return
        }
        updateProfile { $0.mistikInviteCardStyle = style.rawValue }
        refreshAdminAlanMistikStyles()
        toast = "Davet kartı çerçevesi: \(style.title)"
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

    /// Returns the call screen theme/wallpaper selected by the remote participant in their Stüdyom
    /// (defaults to their active Spark character if they didn't pick a different one).
    /// Both caller and callee always see the OTHER participant's chosen call screen.
    func resolvedPeerCallTheme(contactID: String) -> SparkCallWallpaperStyle? {
        if contactID.hasPrefix("g:") || contactID.hasPrefix("a:") { return nil }
        return contacts.first(where: { $0.id == contactID })?.effectiveCallWallpaper
    }

    /// Returns the Spark character to animate for a 1:1 call based on the remote participant's call theme.
    func callSparkCharacter(contactID: String) -> SparkCharacterID? {
        resolvedPeerCallTheme(contactID: contactID)?.character
    }

    /// True for normal 1:1 calls when either caller or local user equips Sparkle Mıstık.
    func callUsesMistikAnimation(contactID: String) -> Bool {
        callSparkCharacter(contactID: contactID) == .mistik
    }
}
