import SwiftUI
import KODECore

extension RelayClient {
    /// Same endpoint as KODE World reports, with a scope for feed items and users.
    func reportContent(scope: String, id: String, reason: String) async -> (ok: Bool, code: String?) {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/world/report", body: ["scope": scope, "id": id, "reason": reason]) { ok, json in
                continuation.resume(returning: (ok, json?["c"] as? String))
            }
        }
    }
}

extension AppModel {
    private static var reportedFeedKey: String { "kode.reportedFeedIDs" }

    var reportedFeedIDs: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Self.reportedFeedKey) ?? [])
    }

    @discardableResult
    func reportFeedItem(_ item: KodeFeedItem, reason: String) async -> Bool {
        let result = await relay.reportContent(scope: "feed", id: item.id, reason: reason)
        guard result.ok || result.code == "duplicate_report" else {
            toast = "Şikayet gönderilemedi"
            return false
        }
        var ids = reportedFeedIDs
        ids.insert(item.id)
        UserDefaults.standard.set(Array(ids.suffix(500)), forKey: Self.reportedFeedKey)
        feedItems.removeAll { $0.id == item.id }
        persist()
        toast = result.ok ? "Şikayet alındı" : "Bu içeriği zaten şikayet ettin"
        return true
    }

    func blockFeedAuthor(_ item: KodeFeedItem) {
        guard let contact = contacts.first(where: { $0.id == item.authorID }) else {
            toast = "Kişi bulunamadı"
            return
        }
        setBlocked(contact, true)
        feedItems.removeAll { $0.authorID == item.authorID }
        persist()
        toast = "Engellendi"
    }

    func reportUser(_ contact: Contact, reason: String) async -> Bool {
        guard let target = relayIdentity(for: contact.signingPub) else {
            toast = "Şikayet gönderilemedi"
            return false
        }
        let result = await relay.reportContent(scope: "user", id: target, reason: reason)
        if result.ok { toast = "Şikayet alındı" }
        else if result.code == "duplicate_report" { toast = "Bu kişiyi zaten şikayet ettin" }
        else { toast = "Şikayet gönderilemedi"; return false }
        return true
    }
}

/// Report-reason and block-confirmation dialogs shared by the feed and the story viewer.
struct FeedSafetyDialogs: ViewModifier {
    @EnvironmentObject var model: AppModel
    @Binding var report: KodeFeedItem?
    @Binding var block: KodeFeedItem?
    var onRemoved: () -> Void = {}

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Şikayet et", isPresented: Binding(
                get: { report != nil },
                set: { if !$0 { report = nil } }
            ), titleVisibility: .visible, presenting: report) { target in
                ForEach(WorldStories.reasons, id: \.self) { reason in
                    Button(WorldStories.turkishReason(reason)) {
                        Task {
                            if await model.reportFeedItem(target, reason: reason) { onRemoved() }
                        }
                    }
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .background {
              Color.clear.confirmationDialog("Engelle", isPresented: Binding(
                get: { block != nil },
                set: { if !$0 { block = nil } }
            ), titleVisibility: .visible, presenting: block) { target in
                Button("Engelle", role: .destructive) {
                    model.blockFeedAuthor(target)
                    onRemoved()
                }
                Button("Vazgeç", role: .cancel) {}
            } message: { target in
                Text("\(model.shownFeedName(authorID: target.authorID, stored: target.authorName)) engellenecek ve paylaşımları gizlenecek.")
            }
            }
    }
}
