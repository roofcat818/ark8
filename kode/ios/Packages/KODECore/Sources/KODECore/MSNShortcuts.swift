import Foundation

public enum MSNShortcuts {
    public static let map: [(String, String)] = [
        (":'(", "😢"),
        (":-D", "😃"),
        (":D", "😃"),
        (":-)", "🙂"),
        (":)", "🙂"),
        (":-(", "🙁"),
        (":(", "🙁"),
        (":-p", "😛"),
        (":-P", "😛"),
        (":p", "😛"),
        (":P", "😛"),
        (";-)", "😉"),
        (";)", "😉"),
        ("<3", "❤️"),
        ("(L)", "❤️"),
        ("(K)", "💋"),
        ("(H)", "😎"),
        ("(Y)", "👍"),
        ("(N)", "👎"),
        (":-O", "😮"),
        (":O", "😮"),
        (":-@", "😡"),
        (":@", "😡"),
        ("O:)", "😇"),
        (":-/", "😕"),
        (":/", "😕"),
        ("B)", "😎"),
        ("B-)", "😎"),
    ]

    public static func convert(_ text: String) -> String {
        let shortcuts = map.sorted { $0.0.count > $1.0.count }
        let protected = linkRanges(in: text)
        var result = ""
        var index = text.startIndex
        while index < text.endIndex {
            if let hit = match(shortcuts, in: text, at: index, protected: protected) {
                result += hit.emoji
                index = hit.end
            } else {
                result.append(text[index])
                index = text.index(after: index)
            }
        }
        return result
    }

    private static func match(
        _ shortcuts: [(String, String)],
        in text: String,
        at index: String.Index,
        protected: [Range<String.Index>]
    ) -> (emoji: String, end: String.Index)? {
        guard isTokenBoundary(before: index, in: text) else { return nil }
        for (shortcut, emoji) in shortcuts {
            guard let end = text.index(index, offsetBy: shortcut.count, limitedBy: text.endIndex) else { continue }
            guard text[index..<end] == shortcut else { continue }
            guard isTokenBoundary(after: end, in: text) else { continue }
            let range = index..<end
            if protected.contains(where: { $0.overlaps(range) }) { continue }
            return (emoji, end)
        }
        return nil
    }

    private static func isTokenBoundary(before index: String.Index, in text: String) -> Bool {
        guard index > text.startIndex else { return true }
        return text[text.index(before: index)].isWhitespace
    }

    private static func isTokenBoundary(after index: String.Index, in text: String) -> Bool {
        guard index < text.endIndex else { return true }
        return text[index].isWhitespace
    }

    private static func linkRanges(in text: String) -> [Range<String.Index>] {
        #if canImport(ObjectiveC)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        let full = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, options: [], range: full).compactMap { match in
            Range(match.range, in: text)
        }
        #else
        guard let regex = try? NSRegularExpression(pattern: "https?://\\S+") else { return [] }
        let full = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, options: [], range: full).compactMap { match in
            Range(match.range, in: text)
        }
        #endif
    }
}
