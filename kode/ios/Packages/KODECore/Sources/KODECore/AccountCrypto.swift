import CommonCrypto
import CryptoKit
import Foundation

public enum AccountUsername {
    public static let reserved: Set<String> = [
        "admin", "administrator", "kode", "support", "system", "root", "null", "undefined",
        "me", "official", "moderator", "help", "api", "www", "login", "register", "account",
        "health", "a", "l", "v1",
    ]

    public static func normalize(_ raw: String) -> String? {
        let username = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789_.")
        guard username.count >= 3, username.count <= 20 else { return nil }
        guard username.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        guard !reserved.contains(username) else { return nil }
        return username
    }
}

public enum AccountCrypto {
    public static let productionIterations = 600_000

    public struct DerivedKeys: Equatable {
        public var authKey: Data
        public var wrapKey: Data
    }

    public static func derive(password: String, username: String, iterations: Int = productionIterations) throws -> DerivedKeys {
        guard let normalized = AccountUsername.normalize(username) else {
            throw AccountCryptoError.badUsername
        }
        let salt = Data(SHA256.hash(data: Data("kode-account-v1|\(normalized)".utf8)))
        var derived = Data(count: 64)
        let passwordData = Data(password.utf8)
        let status = derived.withUnsafeMutableBytes { derivedBytes in
            salt.withUnsafeBytes { saltBytes in
                passwordData.withUnsafeBytes { passwordBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.bindMemory(to: Int8.self).baseAddress,
                        passwordData.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(iterations),
                        derivedBytes.bindMemory(to: UInt8.self).baseAddress,
                        64
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw AccountCryptoError.deriveFailed }
        return DerivedKeys(authKey: derived.prefix(32), wrapKey: derived.suffix(32))
    }

    public static func sealIdentity(agreementPrivate: Data, signingPrivate: Data, wrapKey: Data) throws -> Data {
        guard agreementPrivate.count == 32, signingPrivate.count == 32, wrapKey.count == 32 else {
            throw AccountCryptoError.badKey
        }
        var payload = Data()
        payload.append(agreementPrivate)
        payload.append(signingPrivate)
        let box = try ChaChaPoly.seal(payload, using: SymmetricKey(data: wrapKey))
        return box.combined
    }

    public static func openIdentity(blob: Data, wrapKey: Data) throws -> (agreement: Data, signing: Data) {
        let box = try ChaChaPoly.SealedBox(combined: blob)
        let payload = try ChaChaPoly.open(box, using: SymmetricKey(data: wrapKey))
        guard payload.count == 64 else { throw AccountCryptoError.badKey }
        return (Data(payload.prefix(32)), Data(payload.suffix(32)))
    }
}

public enum AccountCryptoError: Error {
    case badUsername
    case deriveFailed
    case badKey
}
