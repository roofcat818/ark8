import Foundation
import KODECore

// MARK: - RelayClient Quest, History & Wishlist Endpoints

extension RelayClient {
    struct QuestClaimResult {
        var ok: Bool
        var code: String?
        var alreadyClaimed: Bool
        var rewardXP: Int
        var rewardSparks: Int
        var unlockedItemID: String?
        var state: QuestStateSnapshot?
        var store: StoreInventory?
    }

    struct SparkHistoryResult {
        var ok: Bool
        var entries: [SparkHistoryEntry]
        var balance: Int
        var earned: Int
        var spent: Int
        var balanceFifths: Int
        var questSparks: Int
    }

    func fetchQuestState() async -> QuestStateSnapshot? {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/quests/state", body: [:]) { ok, json in
                guard ok, let json else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: Self.parseQuestState(json))
            }
        }
    }

    func sendQuestEvent(_ event: String, seconds: Int? = nil, sessionID: String? = nil) async -> QuestStateSnapshot? {
        var body: [String: Any] = ["event": event]
        if let seconds { body["seconds"] = seconds }
        if let sessionID, !sessionID.isEmpty { body["sessionId"] = sessionID }
        return await withCheckedContinuation { continuation in
            postJSON(path: "/v1/quests/event", body: body) { ok, json in
                guard ok, let json else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: Self.parseQuestState(json))
            }
        }
    }

    func claimQuest(questID: String, tier: Int? = nil) async -> QuestClaimResult {
        var body: [String: Any] = ["questId": questID]
        if let tier { body["tier"] = tier }
        return await withCheckedContinuation { continuation in
            postJSON(path: "/v1/quests/claim", body: body) { ok, json in
                guard ok, let json else {
                    continuation.resume(returning: QuestClaimResult(
                        ok: false,
                        code: json?["c"] as? String,
                        alreadyClaimed: false,
                        rewardXP: 0,
                        rewardSparks: 0,
                        unlockedItemID: nil,
                        state: nil,
                        store: nil
                    ))
                    return
                }
                let stateDict = json["state"] as? [String: Any]
                let storeDict = json["store"] as? [String: Any]
                var storeSnap: StoreInventory?
                if let storeDict {
                    let rawCatalog = storeDict["catalog"] as? [[String: Any]] ?? []
                    let catalog = rawCatalog.compactMap { row -> StoreCatalogEntry? in
                        guard let id = row["id"] as? String else { return nil }
                        return StoreCatalogEntry(id: id, price: RelayClient.jsonInt(row["price"]) ?? 0)
                    }
                    storeSnap = StoreInventory(
                        balance: RelayClient.jsonInt(storeDict["balance"]) ?? 0,
                        balanceFifths: RelayClient.jsonInt(storeDict["balanceFifths"]),
                        owned: storeDict["owned"] as? [String] ?? [],
                        wishlist: storeDict["wishlist"] as? [String] ?? [],
                        catalog: catalog
                    )
                }
                continuation.resume(returning: QuestClaimResult(
                    ok: true,
                    code: nil,
                    alreadyClaimed: json["alreadyClaimed"] as? Bool == true,
                    rewardXP: RelayClient.jsonInt(json["rewardXP"]) ?? 0,
                    rewardSparks: RelayClient.jsonInt(json["rewardSparks"]) ?? 0,
                    unlockedItemID: json["unlockedItemId"] as? String,
                    state: stateDict.flatMap(Self.parseQuestState),
                    store: storeSnap
                ))
            }
        }
    }

    func fetchSparkHistory(limit: Int = 100) async -> SparkHistoryResult? {
        await withCheckedContinuation { continuation in
            postJSON(path: "/v1/store/history", body: ["limit": limit]) { ok, json in
                guard ok, let json else {
                    continuation.resume(returning: nil)
                    return
                }
                let raw = json["entries"] as? [[String: Any]] ?? []
                let entries: [SparkHistoryEntry] = raw.compactMap { row in
                    guard let id = row["id"] as? String,
                          let kind = row["kind"] as? String,
                          let direction = row["direction"] as? String,
                          let label = row["label"] as? String else { return nil }
                    let atMs = (row["at"] as? Double) ?? Double(RelayClient.jsonInt(row["at"]) ?? 0)
                    return SparkHistoryEntry(
                        id: id,
                        kind: kind,
                        direction: direction,
                        amount: RelayClient.jsonInt(row["amount"]) ?? 0,
                        amountFifths: RelayClient.jsonInt(row["amountFifths"]) ?? 0,
                        label: label,
                        detail: row["detail"] as? String ?? "",
                        itemID: row["itemId"] as? String,
                        questID: row["questId"] as? String,
                        at: atMs > 1_000_000_000_000 ? atMs / 1000.0 : atMs
                    )
                }
                continuation.resume(returning: SparkHistoryResult(
                    ok: true,
                    entries: entries,
                    balance: RelayClient.jsonInt(json["balance"]) ?? 0,
                    earned: RelayClient.jsonInt(json["earned"]) ?? 0,
                    spent: RelayClient.jsonInt(json["spent"]) ?? 0,
                    balanceFifths: RelayClient.jsonInt(json["balanceFifths"]) ?? 0,
                    questSparks: RelayClient.jsonInt(json["questSparks"]) ?? 0
                ))
            }
        }
    }

    func updateSparkWishlist(action: String, item: String? = nil) async -> [String]? {
        var body: [String: Any] = ["action": action]
        if let item { body["item"] = item }
        return await withCheckedContinuation { continuation in
            postJSON(path: "/v1/store/wishlist", body: body) { ok, json in
                guard ok, let list = json?["wishlist"] as? [String] else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: list)
            }
        }
    }

    private static func parseQuestState(_ json: [String: Any]) -> QuestStateSnapshot {
        let rawQuests = json["quests"] as? [[String: Any]] ?? []
        let quests: [QuestItem] = rawQuests.compactMap { row in
            guard let id = row["id"] as? String,
                  let kindRaw = row["kind"] as? String,
                  let kind = QuestKind(rawValue: kindRaw),
                  let title = row["title"] as? String else { return nil }
            let unit = QuestUnit(rawValue: row["unit"] as? String ?? "count") ?? .count
            return QuestItem(
                id: id,
                kind: kind,
                title: title,
                subtitle: row["subtitle"] as? String ?? "",
                unit: unit,
                tier: RelayClient.jsonInt(row["tier"]) ?? 1,
                progress: RelayClient.jsonInt(row["progress"]) ?? 0,
                target: RelayClient.jsonInt(row["target"]) ?? 1,
                claimable: row["claimable"] as? Bool == true,
                claimed: row["claimed"] as? Bool == true,
                rewardXP: RelayClient.jsonInt(row["rewardXP"]) ?? 0,
                rewardSparks: RelayClient.jsonInt(row["rewardSparks"]) ?? 0,
                rewardItemID: row["rewardItemId"] as? String
            )
        }
        let xp = RelayClient.jsonInt(json["xp"]) ?? 0
        let fallback = ProfileLevelCalculator.computeLevel(totalXP: xp)
        let level = RelayClient.jsonInt(json["level"]) ?? fallback.level
        let curXP = RelayClient.jsonInt(json["currentLevelXP"]) ?? fallback.currentLevelXP
        let nextXP = RelayClient.jsonInt(json["nextLevelXP"]) ?? fallback.nextLevelXP
        let progress = (json["progress"] as? Double) ?? fallback.progress
        return QuestStateSnapshot(
            level: level,
            xp: xp,
            currentLevelXP: curXP,
            nextLevelXP: nextXP,
            progress: progress,
            referralCount: RelayClient.jsonInt(json["referralCount"]) ?? 0,
            alanLiveSeconds: RelayClient.jsonInt(json["alanLiveSeconds"]) ?? 0,
            voiceCallSeconds: RelayClient.jsonInt(json["voiceCallSeconds"]) ?? 0,
            claimableCount: RelayClient.jsonInt(json["claimableCount"]) ?? quests.filter(\.claimable).count,
            quests: quests
        )
    }
}

// MARK: - AppModel Quest, Character Progression, Spark History & Wishlist

extension AppModel {
    private static let wishlistDefaultsKey = "kode.sparkWishlist"
    private static let disabledUpgradesDefaultsKey = "kode.disabledCharacterUpgrades"

    func loadLocalQuestPreferences() {
        sparkWishlist = UserDefaults.standard.stringArray(forKey: Self.wishlistDefaultsKey) ?? []
        disabledCharacterUpgrades = Set(UserDefaults.standard.stringArray(forKey: Self.disabledUpgradesDefaultsKey) ?? [])
    }

    func refreshQuestState() async {
        guard let state = await relay.fetchQuestState() else { return }
        questState = state
    }

    func reportQuestEvent(_ event: String, seconds: Int? = nil, sessionID: String? = nil) {
        Task {
            if let state = await relay.sendQuestEvent(event, seconds: seconds, sessionID: sessionID) {
                questState = state
            }
        }
    }

    func trackCallDurationIfEligible(record: CallRecord, connectedAt: Date?) {
        guard let connectedAt else { return }
        let elapsed = Int(Date().timeIntervalSince(connectedAt))
        guard elapsed >= 10 else { return }
        let sessionID = record.id.replacingOccurrences(of: " ", with: "_")
        if record.contactID.hasPrefix("a:") {
            reportQuestEvent("alan_live_seconds", seconds: elapsed, sessionID: sessionID)
        } else if !record.contactID.hasPrefix("g:") {
            reportQuestEvent("voice_call_seconds", seconds: elapsed, sessionID: sessionID)
        }
    }

    func claimQuestReward(_ quest: QuestItem) async -> Bool {
        let result = await relay.claimQuest(questID: quest.id, tier: quest.kind == .recurring ? quest.tier : nil)
        guard result.ok else {
            toast = result.code == "quest_not_ready" ? "Bu görev henüz tamamlanmadı" : "Ödül alınamadı"
            return false
        }
        if let state = result.state {
            questState = state
        }
        if let store = result.store {
            sparkCount = store.balance
            sparkBalanceFifths = store.balanceFifths ?? store.balance * SparkPoints.fifthsPerPoint
            ownedSparkItems = SparkStoreCatalog.sanitizedOwnedItems(store.owned)
            UserDefaults.standard.set(Array(ownedSparkItems), forKey: "kode.ownedSparkItems")
            sparkWishlist = store.wishlist
            UserDefaults.standard.set(sparkWishlist, forKey: Self.wishlistDefaultsKey)
        }
        if result.alreadyClaimed {
            toast = "Bu ödül daha önce alındı"
            return true
        }
        if let unlocked = result.unlockedItemID, unlocked == SparkStoreCatalog.sparkAvatarItemID {
            toast = KODELevelDisplay.isVisible ? "Klasik Spark avatarı açıldı! (+\(result.rewardXP) XP)" : "Klasik Spark avatarı açıldı!"
            broadcastProfile()
        } else if result.rewardSparks > 0 {
            toast = KODELevelDisplay.isVisible ? "+\(result.rewardSparks) Spark ve +\(result.rewardXP) XP kazandın" : "+\(result.rewardSparks) Spark kazandın"
        } else {
            toast = KODELevelDisplay.isVisible ? "+\(result.rewardXP) XP kazandın" : "Görev ödülü alındı"
        }
        return true
    }

    func refreshSparkHistory() async {
        guard let result = await relay.fetchSparkHistory(limit: 100) else { return }
        sparkHistory = result.entries
        sparkEarnedTotal = result.earned
        sparkSpentTotal = result.spent
        sparkCount = result.balance
        sparkBalanceFifths = result.balanceFifths
    }

    func isWishlisted(_ itemID: String) -> Bool {
        sparkWishlist.contains(itemID) && !ownedSparkItems.contains(itemID)
    }

    func toggleSparkWishlist(itemID: String) {
        guard !ownedSparkItems.contains(itemID) else { return }
        // Optimistic update for responsive UI
        if let idx = sparkWishlist.firstIndex(of: itemID) {
            sparkWishlist.remove(at: idx)
        } else {
            sparkWishlist.append(itemID)
        }
        UserDefaults.standard.set(sparkWishlist, forKey: Self.wishlistDefaultsKey)
        Task {
            if let serverList = await relay.updateSparkWishlist(action: "toggle", item: itemID) {
                sparkWishlist = serverList
                UserDefaults.standard.set(sparkWishlist, forKey: Self.wishlistDefaultsKey)
            }
        }
    }

    func syncWishlistFromServer(_ list: [String]) {
        let filtered = list.filter { !ownedSparkItems.contains($0) }
        sparkWishlist = filtered
        UserDefaults.standard.set(filtered, forKey: Self.wishlistDefaultsKey)
    }

    func isCharacterUpgradeActive(_ upgrade: SparkCharacterUpgrade) -> Bool {
        guard upgrade.isUnlocked(atLevel: questState.level) else { return false }
        return !disabledCharacterUpgrades.contains(upgrade.id)
    }

    /// Parked progressive character rewards. Quests still grant Spark, and quest
    /// progress still grants Classic Spark. The old overlay ids stay in code.
    func activeUpgradeIDs(for character: SparkCharacterID) -> Set<String> {
        _ = character
        return []
    }

    /// Kept so a later build can turn the parked progression overlays back on.
    func parkedActiveUpgradeIDs(for character: SparkCharacterID) -> Set<String> {
        let unlocked = SparkCharacterUpgrade.unlockedUpgrades(for: character, level: questState.level)
        return Set(unlocked.map(\.id).filter { !disabledCharacterUpgrades.contains($0) })
    }

    func toggleCharacterUpgrade(_ upgrade: SparkCharacterUpgrade) {
        guard upgrade.isUnlocked(atLevel: questState.level) else { return }
        if disabledCharacterUpgrades.contains(upgrade.id) {
            disabledCharacterUpgrades.remove(upgrade.id)
        } else {
            disabledCharacterUpgrades.insert(upgrade.id)
        }
        UserDefaults.standard.set(Array(disabledCharacterUpgrades), forKey: Self.disabledUpgradesDefaultsKey)
    }

    func storeItemTitle(for itemID: String) -> String {
        if let found = sparkCatalog.first(where: { $0.id == itemID }) {
            return found.title
        }
        if itemID == SparkStoreCatalog.sparkAvatarItemID {
            return "Klasik Spark Avatarı"
        }
        if let ch = SparkCharacterID.from(itemID: itemID) {
            return ch.displayName
        }
        return itemID
    }

    func storeItemPrice(for itemID: String) -> Int {
        if let found = sparkCatalog.first(where: { $0.id == itemID }) {
            return found.price
        }
        return SparkStoreCatalog.sparkAvatarPrice
    }
}
