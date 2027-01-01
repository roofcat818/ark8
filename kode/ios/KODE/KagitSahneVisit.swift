import SwiftUI
import KODECore

struct SahneIzItem: Identifiable, Equatable {
    var id: String
    var from: String
    var pose: String
    var sentence: String
    var at: Date
}

struct KagitSahneVisitView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let stage: KagitSahneStage
    var onYaz: () -> Void
    @State private var izler: [SahneIzItem] = []
    @State private var showIz = false
    @State private var showAlan = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Kagit.ink)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Sahne")
                    Text("Sahne")
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundStyle(Kagit.ink)
                    Spacer()
                }
                .padding(.horizontal, 8)

                KagitCoverHero(
                    cover: visitCover,
                    character: stage.character,
                    frameStyle: SparkFrameStyle.resolved(model.avatarFrame(personID: stage.personID, name: stage.personName), for: stage.character),
                    pose: model.avatarPose(for: stage.character, personID: stage.personID ?? "", name: stage.personName),
                    level: model.avatarLevel(personID: stage.personID, name: stage.personName),
                    name: stage.personName,
                    coverHeight: 196,
                    faceSize: 72,
                    cornerRadius: 24,
                    animated: !model.pausesAmbientMotion,
                    fadeToColor: Kagit.ink,
                    showsSavedScene: stage.personID == model.kodeID
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Text(stage.personName)
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
                Text("\(stage.circleName) · bugün \(izler.count) iz")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Kagit.muted)
                    .frame(maxWidth: .infinity)

                HStack(spacing: 8) {
                    Button("İz bırak") { showIz = true }
                        .buttonStyle(KagitButtonStyle(kind: .primaryClay, height: 44, radius: 14))
                        .disabled(stage.contactID == nil)
                    Button("Yaz") { onYaz() }
                        .buttonStyle(KagitButtonStyle(kind: .secondary, height: 44, radius: 14))
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                if let alan = sharedAlan {
                    Button {
                        model.lastVisitedAlanID = alan.id
                        showAlan = true
                    } label: {
                        Text(alan.name)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Kagit.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Kagit.sheet))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .accessibilityLabel("\(alan.name) Alan")
                }

                Text("İZLER")
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(1.1)
                    .foregroundStyle(Kagit.muted)
                    .padding(.horizontal, 16)
                    .padding(.top, 18)

                VStack(spacing: 8) {
                    ForEach(izler) { item in
                        HStack(alignment: .top, spacing: 10) {
                            KagitPersonFace(
                                personID: item.from == model.ownRelayIdentity ? model.kodeID : nil,
                                name: name(for: item.from),
                                character: stage.character,
                                avatarSize: 36
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name(for: item.from))
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Kagit.ink)
                                Text(item.sentence)
                                    .font(.system(size: 14))
                                    .foregroundStyle(Kagit.ink)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Kagit.sheet))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .background(Kagit.paper.ignoresSafeArea())
        .sheet(isPresented: $showIz) {
            KagitIzBirakView(stage: stage) {
                showIz = false
                Task { await reload() }
            }
            .environmentObject(model)
        }
        .fullScreenCover(isPresented: $showAlan) {
            NavigationStack {
                KagitAlanHomeView()
            }
            .environmentObject(model)
        }
        .task { await reload() }
    }

    private var visitCover: SparkProfileCoverStyle {
        if stage.personID == model.kodeID || stage.contactID == model.kodeID {
            return model.activeProfileCover ?? stage.character.defaultProfileCoverStyle
        }
        if let id = stage.contactID ?? stage.personID,
           let contact = model.contacts.first(where: { $0.id == id }) {
            return contact.effectiveProfileCover ?? stage.character.defaultProfileCoverStyle
        }
        return stage.character.defaultProfileCoverStyle
    }

    private var sharedAlan: KodeAlan? {
        guard let contactID = stage.contactID else { return model.alanlar.first }
        return model.alanlar.first { alan in
            alan.members.contains { $0.id == contactID || $0.id == model.kodeID }
        } ?? model.alanlar.first
    }

    private func name(for identity: String) -> String {
        if identity == model.ownRelayIdentity { return "Sen" }
        if let contact = model.contacts.first(where: { model.relayIdentity(for: $0.signingPub) == identity }) {
            return contact.shownName
        }
        return "Arkadaş"
    }

    private func reload() async {
        guard let contactID = stage.contactID,
              let contact = model.contacts.first(where: { $0.id == contactID }),
              let host = model.relayIdentity(for: contact.signingPub) else { return }
        await model.recordSahneVisit(host: host)
        izler = await model.listSahneIz(host: host)
    }
}

struct KagitIzBirakView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let stage: KagitSahneStage
    var onDone: () -> Void
    @State private var poseKey = ""
    @State private var sentence = ""
    @State private var sending = false

    private var character: SparkCharacterID { model.activeSparkCharacter ?? .mistik }
    private var poses: [SparkProfilePose] { Array(SparkProfilePose.all(for: character).prefix(6)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Kagit.ink)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                Text("İz bırak")
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(Kagit.ink)
                Spacer()
            }
            .padding(.horizontal, 8)
            Text("\(stage.personName)’nin sahnesine bir poz ve bir cümle.")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Kagit.muted)
                .padding(.horizontal, 16)
            if let pose = poses.first(where: { $0.key == poseKey }) ?? poses.first {
                Image(pose.fullAsset)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Kagit.sheet))
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(poses) { pose in
                        Button {
                            poseKey = pose.key
                        } label: {
                            VStack(spacing: 4) {
                                Image(pose.avatarAsset)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 72, height: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                Text(pose.title)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Kagit.ink)
                            }
                            .padding(6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(poseKey == pose.key || (poseKey.isEmpty && pose.key == poses.first?.key) ? Kagit.clay : Kagit.line, lineWidth: 2)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 10)
            TextField("Bir cümle", text: $sentence)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Kagit.sheet))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Kagit.line, lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.top, 12)
            Spacer()
            Button(sending ? "Gönderiliyor" : "İz bırak") {
                Task { await send() }
            }
            .buttonStyle(KagitButtonStyle(kind: .primaryClay, height: 48, radius: 16))
            .disabled(sending || sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .background(Kagit.paper.ignoresSafeArea())
        .onAppear {
            if poseKey.isEmpty { poseKey = poses.first?.key ?? "profil" }
        }
    }

    private func send() async {
        guard let contactID = stage.contactID,
              let contact = model.contacts.first(where: { $0.id == contactID }),
              let host = model.relayIdentity(for: contact.signingPub) else { return }
        sending = true
        let ok = await model.leaveSahneIz(host: host, pose: poseKey.isEmpty ? "profil" : poseKey, sentence: sentence)
        sending = false
        if ok {
            onDone()
            dismiss()
        } else {
            model.toast = "İz bırakılamadı"
        }
    }
}

struct KagitCemberView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let stages: [KagitSahneStage]
    var onOpen: (KagitSahneStage) -> Void
    @State private var summary: [String: (iz: Int, visited: Bool)] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Kagit.ink)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Çember")
                            .font(.system(size: 28, weight: .heavy))
                            .foregroundStyle(Kagit.ink)
                        Text(subtitle)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Kagit.muted)
                    }
                    Spacer()
                }
                .padding(.horizontal, 8)

                ZStack {
                    Circle()
                        .stroke(Kagit.line, style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                        .frame(width: 250, height: 250)
                    ForEach(Array(ring.enumerated()), id: \.element.id) { index, stage in
                        let angle = Double(index) / Double(max(ring.count, 1)) * 2 * Double.pi - Double.pi / 2
                        Button { onOpen(stage) } label: {
                            VStack(spacing: 4) {
                                KagitPersonFace(personID: stage.personID, name: stage.personName, character: stage.character, avatarSize: 52)
                                Text(stage.personName)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Kagit.ink)
                            }
                        }
                        .buttonStyle(.plain)
                        .offset(x: CGFloat(cos(angle)) * 118, y: CGFloat(sin(angle)) * 118)
                    }
                    if let me = stages.first(where: { $0.contactID == nil }) {
                        VStack(spacing: 4) {
                            KagitPersonFace(personID: me.personID, name: me.personName, character: me.character, avatarSize: 56)
                            Text("Sen")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Kagit.ink)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .padding(.top, 8)

                VStack(spacing: 0) {
                    ForEach(todos, id: \.title) { todo in
                        Button { onOpen(todo.stage) } label: {
                            HStack(spacing: 10) {
                                KagitPersonFace(personID: todo.stage.personID, name: todo.stage.personName, character: todo.stage.character, avatarSize: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(todo.title)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(Kagit.ink)
                                    Text(todo.detail)
                                        .font(.system(size: 13))
                                        .foregroundStyle(Kagit.muted)
                                }
                                Spacer()
                                Text(todo.action)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Kagit.clay)
                            }
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)
                        Divider().overlay(Kagit.line)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .background(Kagit.paper.ignoresSafeArea())
        .task { await load() }
    }

    private var ring: [KagitSahneStage] { Array(stages.filter { $0.contactID != nil }.prefix(6)) }

    private var subtitle: String {
        let iz = summary.values.reduce(0) { $0 + $1.iz }
        let fresh = summary.values.filter { !$0.visited }.count
        return "\(stages.first?.circleName ?? "Çember") · bugün \(iz) iz · \(fresh) yeni"
    }

    private var todos: [(stage: KagitSahneStage, title: String, detail: String, action: String)] {
        var rows: [(KagitSahneStage, String, String, String)] = []
        for stage in ring {
            guard let contact = model.contacts.first(where: { $0.id == stage.contactID }),
                  let host = model.relayIdentity(for: contact.signingPub),
                  let state = summary[host] else { continue }
            if state.iz > 0 && !state.visited {
                rows.append((stage, "İz geldi", "\(stage.personName) sahnesine \(state.iz) iz", "bak"))
            } else if !state.visited {
                rows.append((stage, "\(stage.personName) soğuyor", "Sahnesine uğramadın", "iz bırak"))
            }
        }
        return rows
    }

    private func load() async {
        var hosts: [String] = []
        for stage in ring {
            if let contact = model.contacts.first(where: { $0.id == stage.contactID }),
               let host = model.relayIdentity(for: contact.signingPub) {
                hosts.append(host)
            }
        }
        let rows = await model.sahneCember(hosts: hosts)
        var next: [String: (iz: Int, visited: Bool)] = [:]
        for row in rows {
            next[row.host] = (row.izCount, row.visitedAt != nil)
        }
        summary = next
    }
}
