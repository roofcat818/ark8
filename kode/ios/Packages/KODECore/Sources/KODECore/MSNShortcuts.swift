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
        var out = text
        for (shortcut, emoji) in map.sorted(by: { $0.0.count > $1.0.count }) {
            out = out.replacingOccurrences(of: shortcut, with: emoji)
        }
        return out
    }
}
