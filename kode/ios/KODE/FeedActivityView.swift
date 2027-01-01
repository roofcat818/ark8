import SwiftUI
import KODECore

struct FeedActivityView: View {
    @EnvironmentObject var model: AppModel
    @State private var clearedItems: [FeedActivityItem] = []
    @State private var clearedMissedIDs: Set<String> = []
    @State private var undoToken: UUID?

    var groups: [(String, [FeedActivityItem])] {
        Dictionary(grouping: model.feedActivity.filter { NotificationCopy.belongsInInbox(kind: $0.kind) }, by: \.postID)
            .map { ($0.key, $0.value) }
            .sorted { lhs, rhs in
                let leftUnread = lhs.1.contains { !$0.read }
                let rightUnread = rhs.1.contains { !$0.read }
                if leftUnread != rightUnread { return leftUnread && !rightUnread }
                return (lhs.1.first?.createdAt ?? .distantPast) > (rhs.1.first?.createdAt ?? .distantPast)
            }
    }

    var body: some View {
        let rows = groups
        let unread = rows.filter { $0.1.contains { !$0.read } }.count
        VStack(spacing: 0) {
            header(unread: unread, empty: rows.isEmpty)
            if rows.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(rows, id: \.0) { postID, items in
                            notificationRow(postID: postID, rows: items)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KozBackdrop())
        .overlay(alignment: .bottom) {
            if undoToken != nil {
                undoBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: undoToken)
        .task(id: undoToken) {
            guard undoToken != nil else { return }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            undoToken = nil
            clearedItems = []
            clearedMissedIDs = []
        }
    }

    private func header(unread: Int, empty: Bool) -> some View {
        HStack(spacing: 12) {
            KozIconButton(icon: "chevron.left", label: "Geri") { model.showFeedActivity = false }
            VStack(alignment: .leading, spacing: 2) {
                Text("Bildirimler")
                    .font(KozFont.display(22))
                    .foregroundStyle(Koz.paper)
                if unread > 0 {
                    Text("\(unread) yeni")
                        .font(KozFont.body(12, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                }
            }
            Spacer()
            if !empty {
                Button(action: clearAll) {
                    HStack(spacing: 6) {
                        KozSweepGlyph(size: 16)
                        Text("Temizle").font(KozFont.body(13, weight: .bold, relativeTo: .subheadline))
                    }
                    .foregroundStyle(Koz.emberSoft)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(Koz.fold(19, sharp: 6).fill(Koz.ember.opacity(0.16)))
                    .overlay(Koz.fold(19, sharp: 6).stroke(Koz.ember.opacity(0.55), lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(KODEPressButtonStyle())
                .accessibilityLabel("Bildirimleri temizle")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bell")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Koz.apricot)
                .frame(width: 72, height: 72)
                .kozCard(radius: 24, folded: true)
            Text("Henüz bildirim yok")
                .font(KozFont.display(20))
                .foregroundStyle(Koz.paper)
                .padding(.top, 6)
            Text("Her şey tertemiz.")
                .font(KozFont.body(13))
                .foregroundStyle(Koz.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var undoBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Koz.ok)
            Text("Bildirimler temizlendi")
                .font(KozFont.body(13.5, weight: .medium))
                .foregroundStyle(Koz.paper)
            Spacer()
            Button("Geri al") {
                model.restoreNotifications(clearedItems, missedCallIDs: clearedMissedIDs)
                clearedItems = []
                clearedMissedIDs = []
                undoToken = nil
            }
            .font(KozFont.body(14, weight: .bold))
            .foregroundStyle(Koz.apricot)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Koz.raised))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Koz.lineStrong, lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
    }

    private func clearAll() {
        KODEHaptics.tap()
        clearedItems = model.feedActivity
        clearedMissedIDs = Set(model.calls.filter(\.missed).map(\.id))
        model.clearNotifications()
        undoToken = UUID()
    }

    private func notificationRow(postID: String, rows: [FeedActivityItem]) -> some View {
        let item = rows[0]
        let unread = rows.contains { !$0.read }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                KozAvatarLink(personID: item.actorID, name: item.actorName) {
                    KAvatar(name: item.actorName, personID: item.actorID, size: 44, staticRender: true)
                }
                Button {
                    open(item, postID: postID)
                } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.actorName)
                                .font(KozFont.body(14.5, weight: .semibold))
                                .foregroundStyle(Koz.paper)
                                .lineLimit(1)
                            KODEEmojiText(NotificationCopy.action(kind: item.kind, text: item.text), size: 12.5, relativeTo: .caption)
                                .font(KozFont.body(12.5, relativeTo: .caption))
                                .foregroundStyle(Koz.muted)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 6) {
                            Text(NotificationCopy.relativeTime(from: item.createdAt))
                                .font(KozFont.mono(10.5))
                                .foregroundStyle(Koz.dim)
                            if unread {
                                Circle().fill(Koz.ember).frame(width: 7, height: 7)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(KODEPressButtonStyle())
            }
            if item.kind == "friend", let contact = model.contacts.first(where: { $0.id == postID && $0.friendship == "pendingIn" }) {
                HStack(spacing: 8) {
                    KozButton(title: "Reddet", ghost: true, compact: true, expand: true) { model.declineFriend(contact) }
                    KozButton(title: "Kabul et", compact: true, expand: true) { model.acceptFriend(contact) }
                }
            }
        }
        .padding(12)
        .kozCard(radius: 20, folded: true)
        .opacity(unread ? 1 : 0.72)
    }

    private func open(_ item: FeedActivityItem, postID: String) {
        model.markActivityRead(postID: postID)
        model.showFeedActivity = false
        if item.kind == "friend" {
            model.selectedTab = 1
        } else if item.kind == "missed" || item.kind == "nudge" {
            model.pendingOpenChatID = item.actorID
            model.selectedTab = 0
        }
    }
}
