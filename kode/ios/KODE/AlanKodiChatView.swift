import SwiftUI
import KODECore

struct AlanKodiMemberRow: View {
    @EnvironmentObject var model: AppModel
    var compact: Bool

    var body: some View {
        HStack(spacing: 10) {
            KodeBotAvatar(size: compact ? 34 : 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(AlanKodi.botName)
                        .foregroundStyle(model.palette.text)
                    Text(AlanKodi.botLabel)
                        .font(KozFont.mono(8.5, weight: .semibold))
                        .foregroundStyle(Koz.apricot)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Koz.ember.opacity(0.16)))
                }
                Text("Alan yardımcısı")
                    .font(.caption)
                    .foregroundStyle(model.palette.secondary)
            }
            Spacer()
        }
        .accessibilityLabel("\(AlanKodi.botName), bot")
    }
}

private struct AlanKodiPanelEntry: Identifiable {
    let id = UUID()
    var command: String
    var reply: String
    var form: AlanKodiForm?
    var resolved: String?
}

private enum AlanKodiForm: Equatable {
    case welcome
    case text(placeholder: String, command: String)
    case member(command: String)
    case mute
    case unban
    case poll
    case deleteSaved
    case event
    case autoReply
    case autoReplyDelete
    case filter
}

struct AlanKodiChatView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let alanID: String
    @State private var entries: [AlanKodiPanelEntry] = []

    private var alan: KodeAlan? { model.alanlar.first(where: { $0.id == alanID }) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let alan, model.canUseAlanKodi(alan) {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            pickerCard(alan)
                            ForEach(model.alanKodiSaved[alan.id] ?? []) { item in
                                HStack(alignment: .top, spacing: 8) {
                                    kodiBubble(item.text)
                                    Button("Sil") { model.deleteAlanKodiSaved(id: item.id, alanID: alan.id) }
                                        .font(.caption.weight(.semibold))
                                }
                            }
                            ForEach(entries) { entry in
                                entryCard(entry, alan: alan)
                            }
                        }
                        .padding(16)
                    }
                } else {
                    KODEEmptyState(icon: "lock", title: "Alan Kodi kapalı", detail: "Bu paneli yalnızca yönetici ve moderatör açar.")
                }
            }
            .background(KozBackdrop())
            .navigationTitle(AlanKodi.botName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { KCloseButton() }
            }
            .onAppear {
                model.loadAlanKodiLogs()
                model.loadAlanKodiSaved()
                if entries.isEmpty, let alan {
                    entries = model.alanKodiLines(for: alan.id).map {
                        AlanKodiPanelEntry(command: $0.command, reply: $0.reply, resolved: $0.reply)
                    }
                }
            }
        }
    }

    private func pickerCard(_ alan: KodeAlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            kodiBubble("Bu panel yalnızca sana açık. Komutların diğer üyelere görünmez. Bir komuta dokun.")
            SparkHelperChipCloud(items: chips(alan)) { pick($0, alan: alan) }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kozCard(radius: 20, folded: true)
    }

    private func chips(_ alan: KodeAlan) -> [(cmd: String, label: String)] {
        AlanKodi.pickerCommands(isAdmin: alan.canAdminister(model.kodeID)).map { ($0.cmd, $0.label) }
    }

    private func entryCard(_ entry: AlanKodiPanelEntry, alan: KodeAlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.command)
                .font(KozFont.mono(11.5, weight: .semibold))
                .foregroundStyle(Koz.bubbleMineText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Koz.fold(10, sharp: 4).fill(Koz.mineGradient))
            Text(entry.reply)
                .font(KozFont.body(14.5, relativeTo: .subheadline))
                .foregroundStyle(Koz.paper)
                .fixedSize(horizontal: false, vertical: true)
            if let resolved = entry.resolved {
                SparkHelperResolvedNote(text: resolved)
            } else if let form = entry.form {
                formCard(form, entryID: entry.id, alan: alan)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kozCard(radius: 20, folded: true)
    }

    @ViewBuilder
    private func formCard(_ form: AlanKodiForm, entryID: UUID, alan: KodeAlan) -> some View {
        switch form {
        case .welcome:
            AlanKodiWelcomeCard(alan: alan) { command in
                run(command, entryID: entryID, alan: alan)
            }
        case .text(let placeholder, let command):
            AlanKodiTextCard(placeholder: placeholder) { value in
                run("\(command) \(value)", entryID: entryID, alan: alan)
            }
        case .member(let command):
            AlanKodiMemberPickCard(alan: alan) { name in
                run("\(command) \(name)", entryID: entryID, alan: alan)
            }
        case .mute:
            AlanKodiMuteCard(alan: alan) { name, duration in
                run("/sustur \(name) \(duration)", entryID: entryID, alan: alan)
            }
        case .unban:
            AlanKodiUnbanCard(alan: alan) { token in
                run("/yasak-kaldir \(token)", entryID: entryID, alan: alan)
            }
        case .poll:
            AlanKodiPollCard { raw in
                run("/anket \(raw)", entryID: entryID, alan: alan)
            }
        case .deleteSaved:
            AlanKodiDeleteSavedCard(alanID: alan.id) { index in
                run("/sil \(index)", entryID: entryID, alan: alan)
            }
        case .event:
            AlanKodiEventCard { raw in
                run("/etkinlik \(raw)", entryID: entryID, alan: alan)
            }
        case .autoReply:
            AlanKodiPairCard(first: "tetik", second: "cevap", action: "Kaydet") { trigger, reply in
                run("/yanit \(trigger) | \(reply)", entryID: entryID, alan: alan)
            }
        case .autoReplyDelete:
            AlanKodiTextCard(placeholder: "silinecek tetik") { trigger in
                run("/yanit-sil \(trigger)", entryID: entryID, alan: alan)
            }
        case .filter:
            AlanKodiFilterCard { raw in
                run("/filtre \(raw)", entryID: entryID, alan: alan)
            }
        }
    }

    private func pick(_ cmd: String, alan: KodeAlan) {
        let spec = AlanKodi.pickerCommands(isAdmin: alan.canAdminister(model.kodeID)).first { $0.cmd == cmd }
        guard let spec else { return }
        switch spec.argument {
        case .none:
            let id = append(cmd, "Bakıyorum…")
            run(cmd, entryID: id, alan: alan)
        case .optional:
            append(cmd, "Karşılamayı göster veya değiştir.", form: .welcome)
        case .required:
            append(cmd, prompt(for: cmd), form: form(for: cmd))
        }
    }

    private func prompt(for cmd: String) -> String {
        switch cmd {
        case "/at", "/uyar", "/yasakla": return "Hangi üye?"
        case "/sustur": return "Kimi, ne kadar susturalım?"
        case "/yasak-kaldir": return "Hangi yasağı kaldıralım?"
        case "/anket": return "Soruyu ve seçenekleri yaz."
        case "/sil": return "Hangi kaydı silelim?"
        case "/etkinlik": return "Süre ve başlık yaz."
        case "/yanit": return "Tetik ve cevap yaz."
        case "/filtre": return "Filtreyi aç, kapat veya kelime ekle."
        default: return "Kartın içinden tamamla."
        }
    }

    private func form(for cmd: String) -> AlanKodiForm {
        switch cmd {
        case "/at": return .member(command: "/at")
        case "/uyar": return .member(command: "/uyar")
        case "/yasakla": return .member(command: "/yasakla")
        case "/sustur": return .mute
        case "/yasak-kaldir": return .unban
        case "/anket": return .poll
        case "/sil": return .deleteSaved
        case "/etkinlik": return .event
        case "/yanit": return .autoReply
        case "/yanit-sil": return .autoReplyDelete
        case "/filtre": return .filter
        case "/duyuru": return .text(placeholder: "Duyuru metni", command: "/duyuru")
        case "/sakla": return .text(placeholder: "Saklanacak not", command: "/sakla")
        case "/cekilis": return .text(placeholder: "Ödül", command: "/cekilis")
        case "/kurallar": return .text(placeholder: "Kural metni", command: "/kurallar")
        default: return .text(placeholder: "Metin", command: cmd)
        }
    }

    @discardableResult
    private func append(_ command: String, _ reply: String, form: AlanKodiForm? = nil) -> UUID {
        let entry = AlanKodiPanelEntry(command: command, reply: reply, form: form)
        entries.append(entry)
        return entry.id
    }

    private func run(_ command: String, entryID: UUID, alan: KodeAlan) {
        Task { @MainActor in
            let reply = await model.runAlanKodi(command, alan: alan)
            guard let index = entries.firstIndex(where: { $0.id == entryID }) else { return }
            entries[index].command = command
            entries[index].reply = reply
            if alanKodiFailed(reply) {
                entries[index].resolved = nil
            } else {
                entries[index].form = nil
                entries[index].resolved = reply
            }
        }
    }

    private func alanKodiFailed(_ reply: String) -> Bool {
        let folded = reply.lowercased()
        let needles = ["kullanım:", "bilmiyorum", "bulunamadı", "uygulanamadı", "kaydedilemedi", "kaldırılamadı", "kurulamadı", "yazılamadı", "geçersiz", "bu adda", "bu numarada"]
        return needles.contains { folded.contains($0) }
    }

    private func kodiBubble(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            KodeBotAvatar(size: 28)
            Text(text)
                .font(KozFont.body(15))
                .foregroundStyle(model.palette.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
        }
    }
}

private struct AlanKodiField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            .font(KozFont.body(14))
            .foregroundStyle(Koz.paper)
            .tint(Koz.ember)
            .padding(10)
            .background(Koz.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Koz.line, lineWidth: 1))
    }
}

private struct AlanKodiTextCard: View {
    let placeholder: String
    let onSend: (String) -> Void
    @State private var text = ""

    var body: some View {
        SparkHelperCard(title: "Kart", icon: "square.and.pencil") {
            HStack(spacing: 8) {
                AlanKodiField(placeholder: placeholder, text: $text)
                SparkHelperButton(title: "Gönder") {
                    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty else { return }
                    onSend(value)
                }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

private struct AlanKodiWelcomeCard: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let onRun: (String) -> Void
    @State private var text = ""

    var body: some View {
        SparkHelperCard(title: "Karşılama", icon: "hand.wave") {
            SparkHelperButton(title: "Göster", primary: false) { onRun("/hosgeldin") }
            if alan.canAdminister(model.kodeID) {
                HStack(spacing: 8) {
                    AlanKodiField(placeholder: "Hoş geldin {ad}", text: $text)
                    SparkHelperButton(title: "Kaydet") {
                        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !value.isEmpty else { return }
                        onRun("/hosgeldin \(value)")
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct AlanKodiMemberPickCard: View {
    let alan: KodeAlan
    let onPick: (String) -> Void

    var body: some View {
        let members = alan.members
        SparkHelperCard(title: "Üye seç", icon: "person") {
            if members.isEmpty {
                Text("Seçilecek üye yok.")
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
            }
            ForEach(members) { member in
                Button { onPick(member.displayName) } label: {
                    HStack {
                        Text(member.displayName)
                            .font(KozFont.body(14.5, weight: .semibold, relativeTo: .subheadline))
                            .foregroundStyle(Koz.paper)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Koz.ember)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(KODEPressButtonStyle())
            }
        }
    }
}

private struct AlanKodiMuteCard: View {
    let alan: KodeAlan
    let onSend: (String, String) -> Void
    @State private var name = ""
    @State private var duration = "10dk"

    var body: some View {
        SparkHelperCard(title: "Sustur", icon: "mic.slash") {
            ForEach(alan.members) { member in
                Button { name = member.displayName } label: {
                    HStack {
                        Text(member.displayName)
                            .foregroundStyle(Koz.paper)
                        Spacer()
                        if name == member.displayName {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Koz.ember)
                        }
                    }
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            HStack(spacing: 6) {
                ForEach(["10dk", "1sa", "8sa"], id: \.self) { item in
                    KozChip(title: item, selected: duration == item) { duration = item }
                }
            }
            SparkHelperButton(title: "Sustur") { onSend(name, duration) }
                .disabled(name.isEmpty)
        }
    }
}

private struct AlanKodiUnbanCard: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let onPick: (String) -> Void

    var body: some View {
        let bans = model.alanKodiBans[alan.id] ?? []
        SparkHelperCard(title: "Yasak kaldır", icon: "hand.raised") {
            if bans.isEmpty {
                Text("Yasaklı kimse yok.")
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
            }
            ForEach(bans, id: \.self) { id in
                Button { onPick(id) } label: {
                    Text(String(id.prefix(12)))
                        .font(KozFont.mono(12, weight: .semibold))
                        .foregroundStyle(Koz.paper)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(KODEPressButtonStyle())
            }
        }
    }
}

private struct AlanKodiPollCard: View {
    let onSend: (String) -> Void
    @State private var question = ""
    @State private var first = ""
    @State private var second = ""

    var body: some View {
        SparkHelperCard(title: "Anket", icon: "chart.bar") {
            AlanKodiField(placeholder: "Soru", text: $question)
            AlanKodiField(placeholder: "Seçenek", text: $first)
            AlanKodiField(placeholder: "Seçenek", text: $second)
            SparkHelperButton(title: "Yayınla") {
                onSend("\(question) | \(first) | \(second)")
            }
            .disabled(question.isEmpty || first.isEmpty || second.isEmpty)
        }
    }
}

private struct AlanKodiDeleteSavedCard: View {
    @EnvironmentObject var model: AppModel
    let alanID: String
    let onPick: (Int) -> Void

    var body: some View {
        let items = model.alanKodiSaved[alanID] ?? []
        SparkHelperCard(title: "Kayıt sil", icon: "trash") {
            if items.isEmpty {
                Text("Silinecek kayıt yok.")
                    .font(KozFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Koz.muted)
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                Button { onPick(index + 1) } label: {
                    Text("\(index + 1). \(item.text)")
                        .font(KozFont.body(14, relativeTo: .subheadline))
                        .foregroundStyle(Koz.paper)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(KODEPressButtonStyle())
            }
        }
    }
}

private struct AlanKodiEventCard: View {
    let onSend: (String) -> Void
    @State private var duration = "1sa"
    @State private var title = ""

    var body: some View {
        SparkHelperCard(title: "Etkinlik", icon: "calendar") {
            HStack(spacing: 6) {
                ForEach(["30dk", "1sa", "8sa"], id: \.self) { item in
                    KozChip(title: item, selected: duration == item) { duration = item }
                }
            }
            AlanKodiField(placeholder: "Başlık", text: $title)
            SparkHelperButton(title: "Kur") { onSend("\(duration) \(title)") }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

private struct AlanKodiPairCard: View {
    let first: String
    let second: String
    let action: String
    let onSend: (String, String) -> Void
    @State private var left = ""
    @State private var right = ""

    var body: some View {
        SparkHelperCard(title: "Yanıt", icon: "arrowshape.turn.up.left") {
            AlanKodiField(placeholder: first, text: $left)
            AlanKodiField(placeholder: second, text: $right)
            SparkHelperButton(title: action) { onSend(left, right) }
                .disabled(left.isEmpty || right.isEmpty)
        }
    }
}

private struct AlanKodiFilterCard: View {
    let onSend: (String) -> Void
    @State private var word = ""

    var body: some View {
        SparkHelperCard(title: "Filtre", icon: "line.3.horizontal.decrease") {
            HStack(spacing: 8) {
                SparkHelperButton(title: "Aç") { onSend("ac") }
                SparkHelperButton(title: "Kapat", primary: false) { onSend("kapat") }
            }
            HStack(spacing: 8) {
                AlanKodiField(placeholder: "yasak kelime", text: $word)
                SparkHelperButton(title: "Ekle") { onSend("kelime \(word)") }
                    .disabled(word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}
