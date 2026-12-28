import Foundation

/// Finds KODE Alan and profile links inside chat text.
/// Plain words are never treated as usernames, Alan codes, or invite cards.
public enum ChatKodeLink {
    public static func alanCode(in text: String) -> String? {
        for candidate in candidates(in: text) {
            guard looksLikeExplicitLink(candidate) else { continue }
            if case .alan(let code) = KodeLink.parse(candidate) { return code }
            if looksLikeInviteLink(candidate), let code = AlanInvite.code(from: candidate) { return code }
        }
        return nil
    }


    /// Returns any surrounding message text after removing explicit Alan invite link tokens.
    public static func textWithoutAlanLink(in text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let kept = line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\r" }).filter { token in
                let raw = String(token)
                let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?()[]<>\"'"))
                guard looksLikeExplicitLink(cleaned) else { return true }
                if case .alan = KodeLink.parse(cleaned) { return false }
                if looksLikeInviteLink(cleaned), AlanInvite.code(from: cleaned) != nil { return false }
                return true
            }
            return kept.joined(separator: " ")
        }
        return lines
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    public static func profileUsername(in text: String) -> String? {
        for candidate in candidates(in: text) {
            guard looksLikeProfileLink(candidate) else { continue }
            if case .profile(let name) = KodeLink.parse(candidate) { return name }
        }
        return nil
    }

    /// GIF / short video bubbles require an explicit remote URL, never a bare word.
    public static func isRemoteMediaMessage(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if GIFProxy.isWorkerProxy(trimmed) { return true }
        let lower = trimmed.lowercased()
        guard lower.contains("://") else { return false }
        return lower.contains("giphy.com")
            || lower.contains("klipy.com")
            || lower.contains(".gif")
            || lower.contains(".mp4")
    }

    /// Chat text must contain an explicit invite link. Bare words such as "Hikayene" are not Alan codes.
    public static func looksLikeInviteLink(_ candidate: String) -> Bool {
        let lower = candidate.lowercased()
        return lower.contains("kode://alan/")
            || lower.contains("kode://a/")
            || lower.contains("kode://group/")
            || lower.contains("/a/")
            || lower.contains("/l/alan/")
            || lower.contains("/l/group/")
    }

    public static func looksLikeProfileLink(_ candidate: String) -> Bool {
        let lower = candidate.lowercased()
        if lower.hasPrefix("kode://u/") { return true }
        if lower.contains("/l/u/") { return true }
        guard looksLikeKODEHost(candidate), !looksLikeInviteLink(candidate) else { return false }
        let raw = candidate.contains("://") ? candidate : "https://\(candidate)"
        if case .profile = KodeLink.parse(raw) { return true }
        return false
    }

    public static func looksLikeExplicitLink(_ candidate: String) -> Bool {
        looksLikeInviteLink(candidate) || looksLikeProfileLink(candidate)
    }

    private static func looksLikeKODEHost(_ candidate: String) -> Bool {
        let lower = candidate.lowercased()
        if lower.contains("k.kode-relay.workers.dev/") { return true }
        let raw = candidate.contains("://") ? candidate : "https://\(candidate)"
        guard let host = URL(string: raw)?.host?.lowercased() else { return false }
        let kodeHost = URL(string: KodeLinkConfig.KODE_LINK_BASE)?.host?.lowercased()
        return host == kodeHost
    }

    private static func candidates(in text: String) -> [String] {
        var found: [String] = []
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { found.append(trimmed) }
        #if canImport(ObjectiveC)
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            let full = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, options: [], range: full) {
                if let range = Range(match.range, in: text) {
                    found.append(String(text[range]))
                }
                if let url = match.url { found.append(url.absoluteString) }
            }
        }
        #endif
        for token in text.split(whereSeparator: \.isWhitespace) {
            found.append(String(token))
        }
        return found
    }
}
