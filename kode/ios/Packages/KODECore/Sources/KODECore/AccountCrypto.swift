#if canImport(CommonCrypto)
import CommonCrypto
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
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
        let derived = try pbkdf2SHA256(password: Data(password.utf8), salt: salt, iterations: iterations, length: 64)
        return DerivedKeys(authKey: Data(derived.prefix(32)), wrapKey: Data(derived.suffix(32)))
    }

    /// Derives a dedicated 32-byte root key for encrypted vault backups using a separate salt
    /// domain ("kode-backup-v1|...") independent from authKey and identity wrapKey.
    public static func deriveBackupKey(password: String, username: String, iterations: Int = productionIterations) throws -> Data {
        guard let normalized = AccountUsername.normalize(username) else {
            throw AccountCryptoError.badUsername
        }
        let salt = Data(SHA256.hash(data: Data("kode-backup-v1|\(normalized)".utf8)))
        return try pbkdf2SHA256(password: Data(password.utf8), salt: salt, iterations: iterations, length: 32)
    }

    /// Derives a 32-byte migration backup root key from the user's identity private keys.
    /// Used only for already-signed-in users upgrading from older builds before they next enter
    /// their password; login and password-change immediately upgrade backups to password mode.
    public static func deriveIdentityBackupKey(agreementPrivate: Data, signingPrivate: Data, username: String) throws -> Data {
        guard let normalized = AccountUsername.normalize(username) else {
            throw AccountCryptoError.badUsername
        }
        guard agreementPrivate.count == 32, signingPrivate.count == 32 else {
            throw AccountCryptoError.badKey
        }
        var ikm = Data()
        ikm.append(agreementPrivate)
        ikm.append(signingPrivate)
        let salt = Data(SHA256.hash(data: Data("kode-backup-id-v1|\(normalized)".utf8)))
        let info = Data("kode-vault-backup-identity-root-v1|\(normalized)".utf8)
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: ikm),
            salt: salt,
            info: info,
            outputByteCount: 32
        )
        return derived.withUnsafeBytes { Data($0) }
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

    private static func pbkdf2SHA256(password: Data, salt: Data, iterations: Int, length: Int) throws -> Data {
        guard iterations > 0, length > 0 else { throw AccountCryptoError.deriveFailed }
        #if canImport(CommonCrypto)
        var derived = Data(count: length)
        let status = derived.withUnsafeMutableBytes { derivedBytes in
            salt.withUnsafeBytes { saltBytes in
                password.withUnsafeBytes { passwordBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.bindMemory(to: Int8.self).baseAddress,
                        password.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(iterations),
                        derivedBytes.bindMemory(to: UInt8.self).baseAddress,
                        length
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw AccountCryptoError.deriveFailed }
        return derived
        #else
        let key = SymmetricKey(data: password)
        let hashLen = 32
        let blocks = (length + hashLen - 1) / hashLen
        var output = Data()
        output.reserveCapacity(blocks * hashLen)
        for blockIndex in 1...blocks {
            var blockSalt = salt
            var be = UInt32(blockIndex).bigEndian
            withUnsafeBytes(of: &be) { blockSalt.append(contentsOf: $0) }
            var u = Data(HMAC<SHA256>.authenticationCode(for: blockSalt, using: key))
            var t = u
            if iterations > 1 {
                for _ in 2...iterations {
                    u = Data(HMAC<SHA256>.authenticationCode(for: u, using: key))
                    for i in 0..<hashLen {
                        t[i] ^= u[i]
                    }
                }
            }
            output.append(t)
        }
        return Data(output.prefix(length))
        #endif
    }
}

public enum AccountCryptoError: Error {
    case badUsername
    case deriveFailed
    case badKey
}
