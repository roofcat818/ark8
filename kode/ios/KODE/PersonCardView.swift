import SwiftUI
import KODECore

struct PersonCardView: View {
    let contact: Contact

    var body: some View {
        ContactProfileSheet(contact: contact)
    }
}

struct ContactProfileSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let contact: Contact
    @State private var confirmRemove = false
    @State private var showGroupCreate = false

    private var live: Contact {
        model.contacts.first(where: { $0.id == contact.id }) ?? contact
    }

    private var sharedGroups: [KodeGroup] {
        model.groups.filter { group in
            group.members.contains(where: { $0.id == live.id })
        }
    }

    private var sharedAlans: [KodeAlan] {
        model.alanlar.filter { alan in
            alan.members.contains(where: { $0.id == live.id })
        }
    }

    private var slogan: String {
        guard !live.aboutHidden else { return "" }
        let bio = live.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        if !bio.isEmpty { return bio }
        return live.presenceNote.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSendLightning: Bool {
        model.usesSparkAvatar()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    coverHero
                    VStack(spacing: 14) {
                        identityBlock
                        actionGrid
                        detailSections
                        dangerActions
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
            }
            .background(Color(hex: "07080C"))
            .foregroundStyle(model.palette.text)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { KCloseButton() }
            }
            .confirmationDialog("Arkadaşlıktan çıkar", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Arkadaşlıktan çıkar", role: .destructive) {
                    model.removeContact(live)
                    dismiss()
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .sheet(isPresented: $showGroupCreate) {
                GrupKurSheet(preselected: live)
            }
            .onAppear {
                if live.effectiveSparkCharacter != nil || model.usesSparkAvatar(contact: live) {
                    SparkSignatureEngine.shared.playSparkla(character: live.effectiveSparkCharacter)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var coverHero: some View {
        let peerAnimated = live.avatarAnimated && model.sparkAvatarMotionEnabled
        return ZStack(alignment: .bottom) {
            if let cover = live.effectiveProfileCover {
                SparkProfileCoverView(
                    style: cover,
                    height: 168,
                    animated: peerAnimated,
                    fadeToColor: Color(hex: "07080C")
                )
                .frame(maxWidth: .infinity)
                .frame(height: 168)
                .clipped()
            } else {
                LinearGradient(
                    colors: [Color(hex: "161B26"), Color(hex: "07080C")],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 132)
            }
            avatarBadge(animated: peerAnimated)
                .offset(y: 36)
        }
        .padding(.bottom, 44)
    }

    @ViewBuilder
    private func avatarBadge(animated: Bool) -> some View {
        if let sparkChar = live.effectiveSparkCharacter {
            SparkHeroProfileAvatar(
                character: sparkChar,
                frameStyle: SparkFrameStyle.resolved(live.avatarFrame, for: sparkChar),
                size: 96,
                animated: animated
            )
        } else {
            KAvatar(
                name: live.shownName,
                personID: live.id,
                size: 88,
                online: live.displayedPresence != .offline,
                animated: model.usesSparkAvatar(contact: live) && model.sparkAvatarMotionEnabled
            )
            .overlay {
                if live.effectiveSparkCharacter == nil && model.usesSparkAvatar(contact: live) {
                    KlasikSparkRingOverlay(size: 88, animated: model.sparkAvatarMotionEnabled)
                }
            }
        }
    }

    private var identityBlock: some View {
        VStack(spacing: 6) {
            Text(live.shownName)
                .font(.title2.weight(.heavy))
                .foregroundStyle(.white)
            if !live.username.isEmpty, !live.hideUsername {
                Text("@\(live.username)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(hex: "94A3B8"))
            }
            HStack(spacing: 8) {
                Text(live.displayedPresence.pillLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: "F4F7FB"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(hex: "181C26"))
                    .clipShape(Capsule())
                if live.effectiveSparkCharacter != nil || model.usesSparkAvatar(contact: live) {
                    Text(live.effectiveSparkCharacter?.displayName ?? "Klasik Spark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color(hex: "2DD4BF"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color(hex: "2DD4BF").opacity(0.14))
                        .clipShape(Capsule())
                }
            }
            if !slogan.isEmpty {
                Text(slogan)
                    .font(.caption)
                    .foregroundStyle(Color(hex: "A1A7B5"))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            NowPlayingLine(track: live.aboutHidden ? nil : live.nowPlaying)
        }
        .frame(maxWidth: .infinity)
    }

    private var actionGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            hubTile("Sohbet Aç", icon: .sohbetler) {
                model.unhideChat(for: live.id)
                model.pendingOpenChatID = live.id
                model.selectedTab = 0
                dismiss()
            }
            hubTile("Sesli Ara", icon: .phone, disabled: live.displayedPresence == .offline || live.blocked) {
                dismiss()
                model.startCall(with: live)
            }
            hubTile("Görüntülü Ara", icon: .camera, disabled: live.displayedPresence == .offline || live.blocked) {
                dismiss()
                model.startCall(with: live)
                model.toggleCallCamera()
            }
            if canSendLightning {
                hubTile("Lightning", icon: .lightning, disabled: live.blocked) {
                    dismiss()
                    model.sendNudge(to: live)
                }
            }
            hubTile("Grup Oluştur", icon: .kisiler) {
                showGroupCreate = true
            }
            hubTile(live.archived ? "Arşivden Çıkar" : "Arşive Al", icon: .invite) {
                model.setArchived(live, !live.archived)
                dismiss()
            }
        }
    }

    private var detailSections: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !sharedGroups.isEmpty {
                detailCard(title: "Ortak gruplar") {
                    ForEach(sharedGroups) { group in
                        Button {
                            model.pendingOpenGroupID = group.id
                            model.selectedTab = 0
                            dismiss()
                        } label: {
                            HStack {
                                GroupAvatarView(name: group.name, size: 32)
                                Text(group.name).foregroundStyle(model.palette.text)
                                Spacer()
                            }
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                }
            }
            if !sharedAlans.isEmpty {
                detailCard(title: "Ortak Alanlar") {
                    ForEach(sharedAlans) { alan in
                        Button {
                            model.selectedTab = 2
                            model.pendingOpenAlanID = alan.id
                            dismiss()
                        } label: {
                            HStack {
                                AlanIconView(alan: alan, size: 32)
                                Text(alan.name).foregroundStyle(model.palette.text).lineLimit(1)
                                Spacer()
                                Text("\(alan.members.count)")
                                    .font(.caption)
                                    .foregroundStyle(model.palette.secondary)
                            }
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                }
            }
        }
    }

    private var dangerActions: some View {
        VStack(spacing: 10) {
            Button(model.isChatMuted(live.id) ? "Sesi aç" : "Sessize al") {
                model.muteChat(live.id, option: model.isChatMuted(live.id) ? "off" : "forever")
            }
            .foregroundStyle(Color(hex: "2DD4BF"))
            Button(live.blocked ? "Engeli kaldır" : "Engelle", role: .destructive) {
                model.setBlocked(live, !live.blocked)
            }
            .foregroundStyle(model.palette.danger)
            Button("Arkadaşlıktan çıkar", role: .destructive) { confirmRemove = true }
                .foregroundStyle(model.palette.danger)
        }
        .font(.subheadline.weight(.semibold))
    }

    private func detailCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(model.palette.secondary)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "101218"))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(hex: "242938"), lineWidth: 1)
        )
    }

    private func hubTile(_ title: String, icon: KODEIconKind, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                KODEIcon(kind: icon, size: 20, stroke: 1.9)
                    .foregroundStyle(disabled ? model.palette.secondary : Color(hex: "2DD4BF"))
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(model.palette.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .background(Color(hex: "181C26"))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color(hex: "242938"), lineWidth: 1)
            )
        }
        .buttonStyle(KODEPressButtonStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
    }
}
