import Foundation

/// Finds KODE Alan and profile links inside chat text.
public enum ChatKodeLink {
    public static func alanCode(in text: String) -> String? {
        for candidate in candidates(in: text) {
            if case .alan(let code) = KodeLink.parse(candidate) { return code }
            if let code = AlanInvite.code(from: candidate) { return code }
        }
        return nil
    }

    public static func profileUsername(in text: String) -> String? {
        for candidate in candidates(in: text) {
            if case .profile(let name) = KodeLink.parse(candidate) { return name }
        }
        return nil
    }

    private static func candidates(in text: String) -> [String] {
        var found: [String] = []
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { found.append(trimmed) }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            let full = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, options: [], range: full) {
                if let range = Range(match.range, in: text) {
                    found.append(String(text[range]))
                }
                if let url = match.url { found.append(url.absoluteString) }
            }
        }
        for token in text.split(whereSeparator: \.isWhitespace) {
            found.append(String(token))
        }
        return found
    }
}
