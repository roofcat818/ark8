import SwiftUI
import KODECore

struct WorldStory: Identifiable, Equatable {
    var id: String
    var authorID: String
    var authorName: String
    var caption: String
    var imageJPEG: Data?
    var createdAt: Date
    var expiresAt: Date
}

struct WorldRulesSheet: View {
    @EnvironmentObject var model: AppModel
    var onAccept: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Kurallar")
                    .font(KODEType.title)
                    .foregroundStyle(model.palette.text)
                Text("KODE World herkese açık hikâyeler içindir. Uygunsuz içerik, taciz, spam ve şiddet yasaktır. Bildirilen içerik incelenir ve gerekirse kaldırılır. Sıfır tolerans geçerlidir.")
                    .font(KODEType.body)
                    .foregroundStyle(model.palette.secondary)
                Spacer()
                Button("Kabul ediyorum") {
                    model.acceptWorldRules()
                    onAccept()
                }
                .buttonStyle(KODEPrimaryButtonStyle())
            }
            .padding(24)
            .background(model.palette.background.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton { model.showWorldRules = false } } }
        }
    }
}

struct WorldStoryViewer: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var reportTarget: WorldStory?
    @State private var pageID: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.worldStories.isEmpty {
                Text(model.worldLoading ? "Yükleniyor" : "KODE World henüz boş")
                    .foregroundStyle(.white)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(model.worldStories) { story in
                            worldPage(story)
                                .containerRelativeFrame(.vertical)
                                .id(story.id)
                                .onAppear {
                                    pageID = story.id
                                    Task { await model.prefetchWorld(around: story.id) }
                                }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollIndicators(.hidden)
            }
            VStack {
                HStack {
                    Text("KODE World")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    if let current = model.worldStories.first(where: { $0.id == pageID }) ?? model.worldStories.first {
                        Menu {
                            if current.authorID == model.kodeID {
                                Button("Sil", role: .destructive) {
                                    Task { await model.deleteWorldStory(current) }
                                }
                            } else {
                                Button("Şikayet et") { reportTarget = current }
                                Button("Engelle", role: .destructive) {
                                    Task { await model.blockWorldAuthor(current.authorID) }
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                        }
                    }
                    KCloseButton { dismiss() }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                Spacer()
            }
        }
        .task { await model.refreshWorldStories(reset: true) }
        .confirmationDialog("Şikayet et", isPresented: Binding(
            get: { reportTarget != nil },
            set: { if !$0 { reportTarget = nil } }
        ), titleVisibility: .visible) {
            ForEach(WorldStories.reasons, id: \.self) { reason in
                Button(WorldStories.turkishReason(reason)) {
                    if let reportTarget {
                        Task { await model.reportWorldStory(reportTarget, reason: reason) }
                    }
                    reportTarget = nil
                }
            }
            Button("Vazgeç", role: .cancel) { reportTarget = nil }
        }
    }

    private func worldPage(_ story: WorldStory) -> some View {
        ZStack {
            if let data = story.imageJPEG, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
            } else {
                ProgressView().tint(.white)
            }
            VStack {
                Spacer()
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(story.authorName)
                            .font(.headline)
                            .foregroundStyle(.white)
                        if !story.caption.isEmpty {
                            Text(story.caption)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }
                    Spacer()
                }
                .padding(20)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
            }
        }
        .clipped()
    }
}
