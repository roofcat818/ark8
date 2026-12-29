import Foundation

/// A resolved Spark helper request.
public struct SparkHelperRequest: Equatable, Sendable {
    public var command: String
    public var argument: String

    public init(command: String, argument: String = "") {
        self.command = command
        self.argument = argument
    }
}

/// On-device intent matching for the text typed into the Spark chat.
/// Never feed chat messages into this matcher.
public enum SparkHelperIntent {
    /// Lowercases and strips Turkish and other diacritics.
    public static func fold(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let mapped = trimmed
            .replacingOccurrences(of: "İ", with: "i")
            .replacingOccurrences(of: "I", with: "i")
            .replacingOccurrences(of: "ı", with: "i")
        return mapped
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
    }

    static func tokens(_ folded: String) -> [String] {
        folded
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) })
            .map(String.init)
    }

    public static func resolve(_ raw: String) -> SparkHelperRequest? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !SparkHelper.asksForSummary(trimmed) else { return nil }

        if let exact = SparkHelper.canonicalCommand(trimmed) {
            return SparkHelperRequest(command: exact)
        }

        if trimmed.hasPrefix("/") {
            let parts = trimmed.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
            guard let head = parts.first else { return nil }
            if let command = SparkHelper.canonicalCommand(String(head)) {
                let argument = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
                return SparkHelperRequest(command: command, argument: argument)
            }
            return nil
        }

        guard let command = freeForm(trimmed) else { return nil }
        return SparkHelperRequest(command: command)
    }

    /// Commands suggested while the user is typing a slash command.
    public static func suggestions(for draft: String, includeAdmin: Bool, includeInvite: Bool = true) -> [(cmd: String, label: String)] {
        let trimmed = draft.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("/"), !trimmed.contains(where: { $0.isWhitespace }) else { return [] }
        let query = String(fold(trimmed).dropFirst())
        var pool = SparkHelper.commands.filter { includeInvite || $0.cmd != "/alan-davet" }
        if includeAdmin { pool += SparkHelper.adminCommands }
        guard !query.isEmpty else { return pool }
        return pool.filter { item in
            let name = String(item.cmd.dropFirst())
            return name.hasPrefix(query) || name.contains(query) || fold(item.label).contains(query)
        }
    }

    static func freeForm(_ raw: String) -> String? {
        let words = tokens(fold(raw))
        guard !words.isEmpty else { return nil }

        func has(_ stems: [String]) -> Bool {
            words.contains { word in stems.contains { word.hasPrefix($0) } }
        }
        func isAny(_ options: [String]) -> Bool {
            words.contains { options.contains($0) }
        }

        if has(["yardim", "komut"]) || (has(["neler", "ne"]) && has(["yapabil", "yaparsin", "biliyorsun"])) {
            return "/yardim"
        }
        if has(["yonetici", "admin", "moderator"]) {
            return "/yonetici-yap"
        }
        if has(["oda"]) && (isAny(["ac", "acalim", "acsana", "acar", "kur", "kuralim", "ekle", "yeni"]) || has(["olustur", "yarat"])) {
            return "/oda-ac"
        }
        if has(["masa", "koltuk", "canli"]) {
            return "/masa-durumu"
        }
        if has(["gorev", "odul", "quest"]) {
            return "/gorevler"
        }
        if has(["davet", "cagir", "invite"]) {
            return "/alan-davet"
        }
        if has(["hikaye", "hikay", "story", "stories"]) {
            return "/hikaye"
        }
        if has(["ipucu", "ipuc", "tavsiye", "taktik", "kazan"]) {
            return "/spark-ipucu"
        }
        if has(["magaza", "market", "dukkan", "store", "satin", "alabil", "bakiye", "alisveris", "istek"]) {
            return "/magaza"
        }
        if isAny(["pre", "premade"]) || has(["ilan", "lfg", "takim"]) {
            return "/pre-ilani"
        }
        if has(["cevrimici", "online", "aktif", "musait", "burada", "bagli"]) {
            return "/kim-cevrimici"
        }
        if isAny(["kim", "kimler", "kimi"]) && isAny(["var", "burda", "nerede", "nerde"]) {
            return "/kim-cevrimici"
        }
        if has(["durum", "status", "notum", "notu"]) || isAny(["not"]) {
            return "/durum"
        }
        if has(["spark"]) {
            return "/spark-ipucu"
        }
        return nil
    }
}

public enum SparkHelperQuests {
    public struct Board: Equatable, Sendable {
        public var claimable: [QuestItem]
        /// The in-progress quest closest to completion.
        public var closest: QuestItem?
        /// Remaining in-progress quests after `closest`, nearest first.
        public var others: [QuestItem]
    }

    /// In-progress quests ordered from closest to completion.
    public static func ranked(_ quests: [QuestItem]) -> [QuestItem] {
        let open = quests.enumerated().filter { !$0.element.claimed && !$0.element.claimable }
        return open.sorted { lhs, rhs in
            let a = lhs.element.clampedProgressFraction
            let b = rhs.element.clampedProgressFraction
            if a != b { return a > b }
            let leftA = max(0, lhs.element.target - lhs.element.progress)
            let leftB = max(0, rhs.element.target - rhs.element.progress)
            if leftA != leftB { return leftA < leftB }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    public static func board(_ quests: [QuestItem]) -> Board {
        let claimable = quests.filter { $0.claimable && !$0.claimed }
        let ordered = ranked(quests)
        return Board(claimable: claimable, closest: ordered.first, others: Array(ordered.dropFirst()))
    }
}

public struct SparkHelperStoreItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var price: Int

    public init(id: String, title: String, price: Int) {
        self.id = id
        self.title = title
        self.price = price
    }
}

public struct SparkHelperStoreSummary: Equatable, Sendable {
    public var affordable: [SparkHelperStoreItem]
    public var target: SparkHelperStoreItem?
    public var missingFifths: Int
}

public enum SparkHelperStore {
    /// `items` should only contain items the user does not own yet.
    public static func summary(
        items: [SparkHelperStoreItem],
        balanceFifths: Int,
        wishlist: [String],
        targetQuery: String = "",
        targetID: String? = nil
    ) -> SparkHelperStoreSummary {
        let affordable = items.filter { SparkPoints.canSpend(balanceFifths: balanceFifths, price: $0.price) }
        let target = pickTarget(items: items, balanceFifths: balanceFifths, wishlist: wishlist, query: targetQuery, id: targetID)
        let missing = target.map { max(0, $0.price * SparkPoints.fifthsPerPoint - max(0, balanceFifths)) } ?? 0
        return SparkHelperStoreSummary(affordable: affordable, target: target, missingFifths: missing)
    }

    static func pickTarget(items: [SparkHelperStoreItem], balanceFifths: Int, wishlist: [String], query: String, id: String?) -> SparkHelperStoreItem? {
        if let id, let chosen = items.first(where: { $0.id == id }) { return chosen }
        let wanted = SparkHelperIntent.fold(query)
        if !wanted.isEmpty {
            let match = items.first { item in
                let title = SparkHelperIntent.fold(item.title)
                return title.contains(wanted) || wanted.contains(title)
            }
            if let match { return match }
        }
        for wish in wishlist {
            if let item = items.first(where: { $0.id == wish }) { return item }
        }
        let locked = items.filter { !SparkPoints.canSpend(balanceFifths: balanceFifths, price: $0.price) }
        if let next = locked.min(by: { $0.price < $1.price }) { return next }
        return items.min(by: { $0.price < $1.price })
    }
}
