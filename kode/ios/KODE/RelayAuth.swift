import CryptoKit
import Foundation

enum RelayAuth {
    static var signingPrivate: Curve25519.Signing.PrivateKey?
    static var signingPublic: Data?

    static func configure(privateKey: Curve25519.Signing.PrivateKey) {
        signingPrivate = privateKey
        signingPublic = privateKey.publicKey.rawRepresentation
    }

    static func apply(to request: inout URLRequest, body: Data = Data()) {
        guard
            let privateKey = signingPrivate,
            let publicKey = signingPublic,
            let url = request.url
        else { return }
        let method = request.httpMethod ?? "GET"
        let path = pathWithQuery(url)
        let ts = String(Int(Date().timeIntervalSince1970 * 1000))
        let nonce = randomNonce()
        let bodyHash = SHA256.hash(data: body).compactMap { String(format: "%02x", $0) }.joined()
        let payload = ["kode-relay-auth-v1", method.uppercased(), path, ts, nonce, bodyHash].joined(separator: "\n")
        guard let signature = try? privateKey.signature(for: Data(payload.utf8)) else { return }
        request.setValue(b64url(publicKey), forHTTPHeaderField: "X-KODE-Key")
        request.setValue(ts, forHTTPHeaderField: "X-KODE-Ts")
        request.setValue(nonce, forHTTPHeaderField: "X-KODE-Nonce")
        request.setValue(b64url(signature), forHTTPHeaderField: "X-KODE-Sig")
        request.setValue("3", forHTTPHeaderField: "X-KODE-Client")
    }

    static func pathWithQuery(_ url: URL) -> String {
        let path = url.path.isEmpty ? "/" : url.path
        if let query = url.query, !query.isEmpty { return path + "?" + query }
        return path
    }

    private static func randomNonce() -> String {
        var bytes = [UInt8](repeating: 0, count: 18)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return b64url(Data(bytes))
    }

    static func b64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
