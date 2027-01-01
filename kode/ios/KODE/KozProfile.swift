import SwiftUI
import UIKit
import KODECore

/// Herhangi bir avatara dokununca o kişinin profil kartını açar.
struct KozAvatarLink<Content: View>: View {
    @EnvironmentObject var model: AppModel
    var personID: String? = nil
    var name: String = ""
    var callIdentity: String? = nil
    var onPresentationChange: ((Bool) -> Void)? = nil
    @ViewBuilder var content: () -> Content
    @State private var showCard = false

    var body: some View {
        Button {
            KODEHaptics.tap()
            showCard = true
        } label: {
            content()
                .allowsHitTesting(false)
                .contentShape(Rectangle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(name.isEmpty ? "Profil kartı" : "\(name) profil kartı")
        .onChange(of: showCard) { _, open in onPresentationChange?(open) }
        .sheet(isPresented: $showCard) {
            KozPersonCard(
                personID: model.resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity),
                name: name
            )
            .environmentObject(model)
        }
    }
}

struct KozPersonCard: View {
    @EnvironmentObject var model: AppModel
    let personID: String?
    let name: String

    var body: some View {
        if personID == model.kodeID {
            SettingsHubView(profileOnly: true)
        } else if let personID, let contact = model.contacts.first(where: { $0.id == personID }) {
            ContactDetailSheet(contact: contact, editNickname: {}, standalone: true)
        } else {
            KozStrangerCard(personID: personID, name: name)
        }
    }
}

/// Spark kapağı + avatar başlığı. Arkadaş olmayan kişiler ve üye kartları için.
struct KozProfileHero: View {
    @EnvironmentObject var model: AppModel
    let personID: String?
    let name: String

    var body: some View {
        let preset = model.avatarPreset(personID: personID, name: name)
        let character = SparkStoreCatalog.character(forPreset: preset)
        let motion = !model.pausesAmbientMotion && model.avatarAnimated(personID: personID, name: name)
        VStack(spacing: 0) {
            if let character {
                let cover = coverStyle(for: character)
                if let cover {
                    SparkProfileCoverView(style: cover, height: 240, animated: motion, fadeToColor: Koz.ink)
                        .id(cover.rawValue)
                }
                ProfileCardAvatarButton(personID: personID ?? "", name: name, heroSize: 112) {
                    SparkHeroProfileAvatar(
                        character: character,
                        frameStyle: SparkFrameStyle.resolved(model.avatarFrame(personID: personID, name: name), for: character),
                        size: 112,
                        animated: motion,
                        showsSavedScene: personID == model.kodeID,
                        ozelPose: model.avatarPose(for: character, personID: personID ?? "", name: name),
                        level: model.avatarLevel(personID: personID, name: name)
                    )
                }
                .padding(.top, cover != nil ? -84 : 12)
            } else {
                let cover = peerCover
                if let cover {
                    SparkProfileCoverView(style: cover, height: 240, animated: motion, fadeToColor: Koz.ink)
                        .id(cover.rawValue)
                }
                ProfileCardAvatarButton(personID: personID ?? "", name: name, plainSize: 104) {
                    BasicProfileFrameAvatar(assetName: "profile_basic", size: 104, level: model.avatarLevel(personID: personID, name: name), animated: motion) {
                        KAvatar(name: name, personID: personID, size: 104)
                    }
                }
                .padding(.top, cover != nil ? -84 : 20)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func coverStyle(for character: SparkCharacterID) -> SparkProfileCoverStyle? {
        _ = character
        return peerCover
    }

    private var peerCover: SparkProfileCoverStyle? {
        if personID == model.kodeID { return model.activeProfileCover }
        if let personID, let contact = model.contacts.first(where: { $0.id == personID }) {
            return contact.effectiveProfileCover
        }
        return nil
    }
}

struct KozCharacterTag: View {
    let character: SparkCharacterID
    var body: some View {
        HStack(spacing: 5) {
            SparkEmblemShape().fill(Koz.spark).frame(width: 11, height: 11)
            Text(character.displayName)
                .font(KozFont.body(11.5, weight: .semibold, relativeTo: .caption))
                .foregroundStyle(Koz.paper)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Koz.ink.opacity(0.72)))
        .overlay(Capsule().stroke(character.primaryColor.opacity(0.5), lineWidth: 1))
    }
}

struct KozStrangerCard: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let personID: String?
    let name: String

    private var sharedAlanlar: [KodeAlan] {
        guard let personID else { return [] }
        return model.alanlar.filter { alan in alan.members.contains { $0.id == personID } }
    }

    private var shownName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "KODE kullanıcısı" : trimmed
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                KozProfileHero(personID: personID, name: shownName)
                Text(shownName)
                    .font(KozFont.display(24))
                    .foregroundStyle(Koz.paper)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                if !sharedAlanlar.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        KozLabel(text: "Ortak Alanlar")
                        Text(sharedAlanlar.map(\.name).joined(separator: ", "))
                            .font(KozFont.body(14))
                            .foregroundStyle(Koz.paper)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .kozCard()
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 24)
        }
        .background(KozBackdrop())
        .overlay(alignment: .topTrailing) {
            KCloseButton { dismiss() }.padding(14)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// Kendi profil kartındaki ayar kutucuğu.
struct KozProfileTile: View {
    let icon: String
    let title: String
    let detail: String
    var tint: Color = Koz.apricot

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KozFont.body(12.5, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(Koz.paper)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(detail)
                    .font(KozFont.body(11, relativeTo: .caption2))
                    .foregroundStyle(Koz.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .kozCard(radius: 16, folded: true)
        .contentShape(Rectangle())
    }
}

enum KozNavigation {
    /// İç içe açılmış sayfaları kapatır; profil kartından sohbete geçerken kullanılır.
    @MainActor
    static func dismissAllSheets() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            for window in scene.windows where window.isKeyWindow {
                if let root = window.rootViewController, root.presentedViewController != nil {
                    root.dismiss(animated: true)
                }
            }
        }
    }
}
