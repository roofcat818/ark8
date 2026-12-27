import Foundation

public enum GIFProxy {
    public static func isWorkerProxy(_ raw: String) -> Bool {
        guard let url = URL(string: raw) else { return false }
        return url.path == "/v1/gif"
    }

    public static func isDirectProviderURL(_ raw: String) -> Bool {
        guard let host = URL(string: raw)?.host?.lowercased() else { return false }
        if host == "giphy.com" || host.hasSuffix(".giphy.com") { return true }
        if host == "klipy.com" || host.hasSuffix(".klipy.com") { return true }
        return false
    }

    public static func displayURL(_ raw: String) -> String {
        if isWorkerProxy(raw) { return raw }
        return raw.replacingOccurrences(of: ".mp4", with: ".gif")
    }
}
