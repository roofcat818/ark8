import SwiftUI
import UIKit
import KODECore

enum ChatsHubSection: Hashable { case messages, people, calls }
enum WorldHubSection: Hashable { case feed, quests, store }

// MARK: - Sohbetler (Mesajlar + Kişiler + Aramalar)

struct ChatsHubView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            KozBackdrop()
            page(.messages) { ChatsListView(inHub: true) }
            page(.people) { ContactsView(inHub: true) }
            page(.calls) { CallsHistoryView(inHub: true) }
        }
    }

    private func page<Content: View>(_ section: ChatsHubSection, @ViewBuilder content: () -> Content) -> some View {
        let on = model.chatsHubSection == section
        return content()
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .background(KODEPageInteraction(enabled: on))
            .accessibilityHidden(!on)
            .zIndex(on ? 1 : 0)
    }
}

/// Her bölümün kök içeriğine eklenir; açılan sohbet bu başlığı örter.
struct ChatsHubHeader: View {
    @EnvironmentObject var model: AppModel

    private var items: [KozSegmentItem<ChatsHubSection>] {
        let requests = model.contacts.filter { $0.friendship == "pendingIn" }.count
        return [
            KozSegmentItem(id: .messages, title: "Mesajlar", icon: "bubble.left", badge: model.chatsUnreadTotal),
            KozSegmentItem(id: .people, title: "Kişiler", icon: "person.2", badge: requests),
            KozSegmentItem(id: .calls, title: "Aramalar", icon: "phone", badge: model.missedCallCount)
        ]
    }

    var body: some View {
        VStack(spacing: KozLayout.stack) {
            KozSearchField(placeholder: "Kişi, sohbet veya arama ara", text: $model.chatsHubQuery)
            KozSegmented(items: items, selection: $model.chatsHubSection)
        }
        .padding(.horizontal, KozLayout.gutter)
    }
}

struct ChatsHubHeaderInset<Accessory: View>: ViewModifier {
    var enabled: Bool
    var accessory: Accessory

    func body(content: Content) -> some View {
        if enabled {
            content.kozSubHeader {
                ChatsHubHeader()
                accessory
            }
        } else {
            content
        }
    }
}

// MARK: - Spark (Akış + Görevler + Mağaza)

struct WorldHubView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            KozBackdrop()
            KodeFeedView()
                .opacity(model.worldHubSection == .feed ? 1 : 0)
                .allowsHitTesting(model.worldHubSection == .feed)
                .accessibilityHidden(model.worldHubSection != .feed)
            if model.worldHubSection == .quests {
                NavigationStack {
                    QuestsHubView(inHub: true)
                        .kodeTabRoot()
                }
            }
            if model.worldHubSection == .store {
                SparkStoreSheet(inHub: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("kode.openFeed"))) { _ in
            model.worldHubSection = .feed
        }
        .task {
            await model.refreshQuestState()
        }
    }
}

struct WorldHubHeader: View {
    @EnvironmentObject var model: AppModel

    private var items: [KozSegmentItem<WorldHubSection>] {
        [
            KozSegmentItem(id: .feed, title: "Akış", icon: "sparkles", usesSparkGlyph: true),
            KozSegmentItem(id: .quests, title: "Görevler", icon: "flag", badge: model.questState.claimableCount),
            KozSegmentItem(id: .store, title: "Mağaza", icon: "bag")
        ]
    }

    var body: some View {
        VStack(spacing: KozLayout.stack) {
            WorldLevelStrip()
            KozSegmented(items: items, selection: $model.worldHubSection)
        }
        .padding(.horizontal, KozLayout.gutter)
    }
}

struct WorldHubHeaderInset<Accessory: View>: ViewModifier {
    var enabled: Bool
    var accessory: Accessory

    func body(content: Content) -> some View {
        if enabled {
            content.kozSubHeader {
                WorldHubHeader()
                accessory
            }
        } else {
            content
        }
    }
}

struct WorldLevelStrip: View {
    @EnvironmentObject var model: AppModel
    @State private var showSparkExplain = false

    var body: some View {
        Button {
            showSparkExplain = true
        } label: {
            HStack(spacing: 12) {
                SparkEmblemView(size: 36, animated: !model.pausesAmbientMotion, showHalo: true)
                    .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text(SparkPoints.displayText(fifths: model.sparkBalanceFifths))
                        .font(KozFont.display(22))
                        .foregroundStyle(Koz.spark)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.3), value: model.sparkBalanceFifths)
                        .lineLimit(1)
                    Text("Toplam Spark bakiyen")
                        .font(KozFont.body(12, weight: .semibold, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "info.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Koz.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .kozCard(radius: 18, folded: true, stroke: Koz.spark.opacity(0.3))
            .contentShape(Rectangle())
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel("Spark bakiyesi \(SparkPoints.displayText(fifths: model.sparkBalanceFifths)). Açıklama için dokun.")
        .sheet(isPresented: $showSparkExplain) {
            SparkBalanceExplainSheet()
                .environmentObject(model)
                .presentationDetents([.height(280)])
                .presentationDragIndicator(.visible)
        }
    }
}

private struct SparkBalanceExplainSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SparkEmblemView(size: 40, animated: !model.pausesAmbientMotion, showHalo: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SparkPoints.displayText(fifths: model.sparkBalanceFifths))
                        .font(KozFont.display(26))
                        .foregroundStyle(Koz.spark)
                    Text("Toplam Spark bakiyen")
                        .font(KozFont.body(13, weight: .semibold, relativeTo: .caption))
                        .foregroundStyle(Koz.muted)
                }
                Spacer(minLength: 0)
                KCloseButton { dismiss() }
            }
            Text("Paylaşımlarına gelen her beğeni 1 Spark, KODE World hikâyelerine gelen her Spark +0,2 Spark kazandırır. Satın aldığın tüm Spark karakterlerini, profil kapaklarını, çerçevelerini ve Alan davet kartı çerçevelerini Stüdyom sekmesinden anında yönetebilirsin.")
                .font(KODEType.caption)
                .foregroundStyle(model.palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(KozBackdrop())
    }
}

struct KozSparkBalance: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 4) {
            SparkEmblemView(size: 14, animated: false, showHalo: false)
            Text(SparkPoints.displayText(fifths: model.sparkBalanceFifths))
                .font(KozFont.mono(13, weight: .semibold))
                .foregroundStyle(Koz.spark)
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.3), value: model.sparkBalanceFifths)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 32)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Koz.spark.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Koz.spark.opacity(0.4), lineWidth: 1))
    }
}

/// Akışta hazır ödülü tek satırda hatırlatır.
struct KozFeedNudge: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let ready = model.questState.quests.filter { $0.claimable && !$0.claimed }
        if let first = ready.first {
            Button {
                model.worldHubSection = .quests
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "gift")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Koz.teal)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Koz.teal.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(ready.count) ödül hazır")
                            .font(KozFont.body(13.5, weight: .bold, relativeTo: .subheadline))
                            .foregroundStyle(Koz.paper)
                        Text(first.title)
                            .font(KozFont.body(11.5, relativeTo: .caption))
                            .foregroundStyle(Koz.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text("Al")
                        .font(KozFont.body(13, weight: .bold, relativeTo: .footnote))
                        .foregroundStyle(Koz.onEmber)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Koz.fold(11, sharp: 4).fill(Koz.emberGradient))
                }
                .padding(10)
                .kozCard(radius: 16, folded: true, stroke: Koz.teal.opacity(0.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(KODEPressButtonStyle())
        }
    }
}
