import Foundation
import KODECore

enum EmojiCatalog {
    /// Tam KODE Emoji seti; paket okunamazsa temel liste kullanılır.
    static let categories: [(String, [String])] = {
        guard let groups = KODEEmojiStore.shared.index?.groups, !groups.isEmpty else { return fallback }
        var out: [(String, [String])] = groups.map { ($0.title, $0.emoji) }
        for name in ["Jestler", "Kalpler"] {
            if let extra = fallback.first(where: { $0.0 == name }) {
                out.insert((extra.0, extra.1.map(qualified)), at: min(1, out.count))
            }
        }
        return out
    }()

    /// Varyasyon seçicisi eksik emojileri tam nitelikli hale getirir.
    static func qualified(_ emoji: String) -> String {
        let scalars = emoji.unicodeScalars
        guard scalars.count == 1, let first = scalars.first,
              first.properties.isEmoji, !first.properties.isEmojiPresentation else { return emoji }
        return emoji + "\u{FE0F}"
    }

    static let fallback: [(String, [String])] = [
        ("Yüzler", ["😀","😃","😄","😁","😆","😅","😂","🤣","🥲","☺️","😊","😇","🙂","🙃","😉","😌","😍","🥰","😘","😗","😙","😚","😋","😛","😝","😜","🤪","🤨","🧐","🤓","😎","🥸","🤩","🥳","😏","😒","😞","😔","😟","😕","🙁","☹️","😣","😖","😫","😩","🥺","😢","😭","😤","😠","😡","🤬","🤯","😳","🥵","🥶","😱","😨","😰","😥","😓","🤗","🤔","🤭","🤫","🤥","😶","😐","😑","😬","🙄","😯","😦","😧","😮","😲","🥱","😴","🤤","😪","😵","🤐","🥴","🤢","🤮","🤧","😷","🤒","🤕","🤑","🤠","😈","👿","👹","👺","🤡","💩","👻","💀","☠️","👽","👾","🤖","🎃"]),
        ("Jestler", ["👋","🤚","🖐️","✋","🖖","👌","🤌","🤏","✌️","🤞","🤟","🤘","🤙","👈","👉","👆","🖕","👇","☝️","👍","👎","✊","👊","🤛","🤜","👏","🙌","👐","🤲","🤝","🙏","✍️","💅","🤳","💪"]),
        ("Kalpler", ["❤️","🧡","💛","💚","💙","💜","🖤","🤍","🤎","💔","❣️","💕","💞","💓","💗","💖","💘","💝","💟"]),
        ("Hayvanlar", ["🐶","🐱","🐭","🐹","🐰","🦊","🐻","🐼","🐨","🐯","🦁","🐮","🐷","🐸","🐵","🐔","🐧","🐦","🐤","🦄","🐝","🦋","🐢","🐙","🦑","🦐","🐠","🐬","🐳","🦈"]),
        ("Yiyecek", ["🍏","🍎","🍐","🍊","🍋","🍌","🍉","🍇","🍓","🫐","🍒","🍑","🥭","🍍","🥥","🥝","🍅","🥑","🍔","🍟","🍕","🌭","🥪","🌮","🍣","🍜","🍩","🍪","🎂","☕️","🍵"]),
        ("Aktiviteler", ["⚽️","🏀","🏈","⚾️","🎾","🏐","🏉","🎱","🏓","🏸","🥅","⛳️","🏹","🎣","🥊","🥋","🎽","⛸","🎿","🏂","🏋️","🤸","⛹️","🤺","🤾","🏌️","🏇","🧘","🏄","🏊"]),
        ("Nesneler", ["⌚️","📱","💻","⌨️","🖥","🖨","🕹","💾","📷","🎥","📞","☎️","📺","📻","⏰","⌛️","🔋","🔌","💡","🔦","💸","💎","🔧","🔨","🧲","🔑","🚪","🛏","🧸","🎁"]),
        ("Semboller", ["❤️","💯","💢","💥","💫","💦","💨","🕳","💬","🗨","🗯","💭","🔴","🟠","🟡","🟢","🔵","🟣","⚫️","⚪️","✅","❌","⭕️","❗️","❓","‼️","⁉️","🔔","🔕","🔒","🔓"]),
    ]

    static let all: [String] = {
        var seen = Set<String>()
        return categories.flatMap(\.1).filter { seen.insert($0).inserted }
    }()

    static func search(_ query: String) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return all }
        let named = Set(EmojiSearch.search(q))
        let glyphs = all.filter { $0.contains(q) }
        return Array(named.union(glyphs)).sorted()
    }
}

enum KODEStickers {
    static let all: [(String, String)] = [
        ("Mühür", "seal.fill"),
        ("Kalkan", "shield.fill"),
        ("Anahtar", "key.fill"),
        ("Kilit", "lock.fill"),
        ("Sessiz", "speaker.slash.fill"),
        ("Nöbet", "eye.fill"),
        ("Lightning", "bell.and.waves.left.and.right.fill"),
        ("Röle", "antenna.radiowaves.left.and.right"),
        ("İmha", "flame.fill"),
        ("Yıldız", "star.fill"),
        ("Pusula", "location.north.fill"),
        ("Kanat", "paperplane.fill"),
    ]
}
