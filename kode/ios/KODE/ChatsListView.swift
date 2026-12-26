import SwiftUI

struct ChatsListView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.contacts) { contact in
                    NavigationLink {
                        ChatScreen(contact: contact)
                    } label: {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(model.palette.elevated)
                                .frame(width: 44, height: 44)
                                .overlay(Text(String(contact.displayName.prefix(1))).foregroundStyle(model.palette.accent))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(contact.displayName).foregroundStyle(model.palette.text)
                                Text(preview(for: contact))
                                    .font(.caption)
                                    .foregroundStyle(model.palette.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if let last = model.messages(for: contact.id).last {
                                Text(AutoDestructEngineLabel.short(last.expiresAt))
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(model.palette.accent)
                            }
                        }
                    }
                    .listRowBackground(model.palette.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle(model.t("tab.chats"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Text(model.settings.demoMode ? model.t("common.demo") : (model.relayConnected ? model.t("status.online") : model.t("status.offline")))
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                }
            }
        }
    }

    private func preview(for contact: Contact) -> String {
        model.messages(for: contact.id).last?.text ?? contact.statusText
    }
}

enum AutoDestructEngineLabel {
    static func short(_ date: Date) -> String {
        let remain = max(0, date.timeIntervalSinceNow)
        let h = Int(remain) / 3600
        let m = (Int(remain) % 3600) / 60
        return h > 0 ? "\(h)sa" : "\(m)dk"
    }
}
