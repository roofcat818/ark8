import KODECore
import SwiftUI

struct CloseFriendsPickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var mutualFriends: [Contact] {
        let all = model.contacts
            .filter { $0.friendship == "friends" && !$0.blocked }
            .sorted { $0.shownName.localizedCaseInsensitiveCompare($1.shownName) == .orderedAscending }
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter { $0.shownName.localizedCaseInsensitiveContains(q) || $0.username.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Yakın Arkadaşlar hikâyeleri ayrı bir anahtarla şifrelenir. Yalnızca burada seçtiğin arkadaşlar okuyabilir.")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                        .listRowBackground(model.palette.surface)
                }

                Section("Arkadaşlar (\(model.eligibleCloseFriends().count) seçili)") {
                    if mutualFriends.isEmpty {
                        Text("Henüz ekli arkadaş yok")
                            .foregroundStyle(model.palette.secondary)
                            .listRowBackground(model.palette.surface)
                    } else {
                        ForEach(mutualFriends) { contact in
                            let selected = model.isCloseFriend(contact.id)
                            HStack(spacing: 12) {
                            KozAvatarLink(personID: contact.id, name: contact.shownName) {
                                KAvatar(name: contact.shownName, personID: contact.id, size: 36)
                            }
                            Button {
                                KODEHaptics.soft()
                                model.toggleCloseFriend(contact.id)
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(contact.shownName)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(model.palette.text)
                                        if !contact.username.isEmpty && !contact.hideUsername {
                                            Text("@\(contact.username)")
                                                .font(.caption2)
                                                .foregroundStyle(model.palette.secondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: selected ? "star.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(selected ? Color(hex: "FF7A6B") : model.palette.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            }
                            .listRowBackground(model.palette.surface)
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Arkadaş ara")
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .listStyle(.insetGrouped)
            .navigationTitle("Yakın Arkadaşlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton { dismiss() }
                }
            }
        }
    }
}

struct StoryCloseFriendsBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
                .font(.system(size: 9, weight: .bold))
            Text("Yakın Arkadaşlar")
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(Color(hex: "0C0F1B"))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color(hex: "FF7A6B"))
        .clipShape(Capsule())
    }
}

struct StoryEmojiSummaryStrip: View {
    let summaries: [StoryEmojiSummary]
    let onTap: (String) -> Void

    var body: some View {
        if !summaries.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(summaries) { item in
                        Button {
                            onTap(item.emoji)
                        } label: {
                            HStack(spacing: 4) {
                                KODEEmojiGlyph(emoji: item.emoji, size: 15)
                                Text("\(item.count)")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(item.reactedByMe ? Color(hex: "FFB36B") : .white)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(item.reactedByMe ? Color(hex: "FF7A6B").opacity(0.28) : Color.black.opacity(0.45))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(
                                    item.reactedByMe ? Color(hex: "FFB36B").opacity(0.8) : Color.white.opacity(0.2),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(KODEPressButtonStyle())
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}
