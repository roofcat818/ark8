#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

public enum VaultBackupMode: UInt8, Codable, Sendable, Equatable {
    case password = 1
    case identity = 2

    public var wireName: String {
        switch self {
        case .password: return "pw"
        case .identity: return "id"
        }
    }
}

public enum VaultBackupCryptoError: Error, Equatable {
    case badUsername
    case badIdentity
    case badKey
    case badFormat
    case payloadTooLarge
    case decryptFailed
}

public enum VaultBackupCrypto {
    public static let magic = Data("KVB1".utf8)
    public static let saltLength = 32
    public static let headerLength = 4 + 1 + saltLength
    public static let maxPlaintextBytes = 3_800_000

    public static func seal(
        plaintext: Data,
        mode: VaultBackupMode,
        rootKey: Data,
        username: String,
        identityHex: String,
        salt: Data? = nil
    ) throws -> Data {
        guard let normalized = AccountUsername.normalize(username) else {
            throw VaultBackupCryptoError.badUsername
        }
        let id = identityHex.lowercased()
        guard Self.isIdentityHex(id) else {
            throw VaultBackupCryptoError.badIdentity
        }
        guard rootKey.count == 32 else {
            throw VaultBackupCryptoError.badKey
        }
        guard plaintext.count <= maxPlaintextBytes else {
            throw VaultBackupCryptoError.payloadTooLarge
        }

        let perBackupSalt: Data
        if let salt {
            guard salt.count == saltLength else { throw VaultBackupCryptoError.badFormat }
            perBackupSalt = salt
        } else {
            let random = SymmetricKey(size: .bits256)
            perBackupSalt = random.withUnsafeBytes { Data($0) }
        }

        let aad = Self.aad(mode: mode, username: normalized, identityHex: id)
        let encKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: rootKey),
            salt: perBackupSalt,
            info: aad,
            outputByteCount: 32
        )

        guard let combined = try AES.GCM.seal(plaintext, using: encKey, authenticating: aad).combined else {
            throw VaultBackupCryptoError.decryptFailed
        }

        var out = Data()
        out.reserveCapacity(headerLength + combined.count)
        out.append(magic)
        out.append(mode.rawValue)
        out.append(perBackupSalt)
        out.append(combined)
        return out
    }

    public static func peekMode(blob: Data) throws -> VaultBackupMode {
        guard blob.count >= headerLength + 28 else {
            throw VaultBackupCryptoError.badFormat
        }
        guard blob.prefix(4) == magic else {
            throw VaultBackupCryptoError.badFormat
        }
        guard let mode = VaultBackupMode(rawValue: blob[blob.startIndex + 4]) else {
            throw VaultBackupCryptoError.badFormat
        }
        return mode
    }

    public static func open(
        blob: Data,
        rootKey: Data,
        username: String,
        identityHex: String
    ) throws -> (plaintext: Data, mode: VaultBackupMode) {
        guard let normalized = AccountUsername.normalize(username) else {
            throw VaultBackupCryptoError.badUsername
        }
        let id = identityHex.lowercased()
        guard Self.isIdentityHex(id) else {
            throw VaultBackupCryptoError.badIdentity
        }
        guard rootKey.count == 32 else {
            throw VaultBackupCryptoError.badKey
        }
        let mode = try peekMode(blob: blob)
        let saltStart = blob.startIndex + 5
        let saltEnd = saltStart + saltLength
        let perBackupSalt = Data(blob[saltStart..<saltEnd])
        let cipherCombined = Data(blob[saltEnd..<blob.endIndex])

        let aad = Self.aad(mode: mode, username: normalized, identityHex: id)
        let encKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: rootKey),
            salt: perBackupSalt,
            info: aad,
            outputByteCount: 32
        )

        do {
            let box = try AES.GCM.SealedBox(combined: cipherCombined)
            let plain = try AES.GCM.open(box, using: encKey, authenticating: aad)
            return (plain, mode)
        } catch {
            throw VaultBackupCryptoError.decryptFailed
        }
    }

    public static func openAuto(
        blob: Data,
        username: String,
        identityHex: String,
        passwordKey: Data?,
        identityKey: Data?
    ) throws -> (plaintext: Data, mode: VaultBackupMode) {
        let mode = try peekMode(blob: blob)
        switch mode {
        case .password:
            guard let passwordKey else { throw VaultBackupCryptoError.badKey }
            return try open(blob: blob, rootKey: passwordKey, username: username, identityHex: identityHex)
        case .identity:
            guard let identityKey else { throw VaultBackupCryptoError.badKey }
            return try open(blob: blob, rootKey: identityKey, username: username, identityHex: identityHex)
        }
    }

    private static func aad(mode: VaultBackupMode, username: String, identityHex: String) -> Data {
        Data("kode-vault-backup-v1|\(mode.wireName)|\(username)|\(identityHex)".utf8)
    }

    private static func isIdentityHex(_ value: String) -> Bool {
        guard value.count == 64 else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57) || (scalar.value >= 97 && scalar.value <= 102)
        }
    }
}

public enum VaultBackupGuard {
    public struct StateSummary: Equatable, Sendable {
        public var contacts: Int
        public var groups: Int
        public var alanlar: Int
        public var messages: Int
        public var feedKeys: Int
        public var onboarded: Bool
        public var storeUnreadable: Bool
        public var restoreCompleted: Bool

        public init(
            contacts: Int,
            groups: Int,
            alanlar: Int,
            messages: Int,
            feedKeys: Int,
            onboarded: Bool,
            storeUnreadable: Bool,
            restoreCompleted: Bool
        ) {
            self.contacts = contacts
            self.groups = groups
            self.alanlar = alanlar
            self.messages = messages
            self.feedKeys = feedKeys
            self.onboarded = onboarded
            self.storeUnreadable = storeUnreadable
            self.restoreCompleted = restoreCompleted
        }

        public var isEmpty: Bool {
            contacts == 0 && groups == 0 && alanlar == 0 && messages == 0
        }
    }

    public static func canAutoUpload(
        summary: StateSummary,
        knownServerRev: Int,
        isSignOut: Bool
    ) -> Bool {
        guard summary.onboarded, !summary.storeUnreadable, summary.restoreCompleted else {
            return false
        }
        if knownServerRev > 0 && summary.isEmpty && !isSignOut {
            return false
        }
        return true
    }

    public static func shouldPreserveMessage(
        isExpired: Bool,
        isKept: Bool,
        kindRaw: String,
        listened: Bool,
        playbackEnded: Bool,
        viewOnceOpened: Bool,
        hasLocalAudioFile: Bool
    ) -> Bool {
        if kindRaw == "destructedVoice" { return false }
        if kindRaw == "voice" {
            if listened || playbackEnded || hasLocalAudioFile { return false }
        }
        if (kindRaw == "viewOncePhoto" || kindRaw == "viewOnceVideo") && viewOnceOpened {
            return false
        }
        if isExpired && !isKept {
            return false
        }
        return true
    }

    public static func contentDigest(canonicalJSON: Data) -> String {
        let digest = SHA256.hash(data: canonicalJSON)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func shouldSkipUpload(
        currentDigest: String,
        lastUploadedDigest: String?,
        knownServerRev: Int,
        forceReupload: Bool
    ) -> Bool {
        guard !forceReupload, knownServerRev > 0, let last = lastUploadedDigest, !last.isEmpty else {
            return false
        }
        return last == currentDigest
    }

    public static func canChangePassword(summary: StateSummary) -> Bool {
        summary.onboarded && !summary.storeUnreadable && summary.restoreCompleted
    }

    public static func shouldAllowSafeSignOutWithoutUpload(summary: StateSummary) -> Bool {
        summary.onboarded && !summary.restoreCompleted
    }

    public static func mergeOrderedIDs(local: [String], server: [String]) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        for id in local where seen.insert(id).inserted {
            result.append(id)
        }
        for id in server where seen.insert(id).inserted {
            result.append(id)
        }
        return result
    }

    public static let messageTombstoneTTL: TimeInterval = 48 * 60 * 60

    public static func liveMessageTombstones(_ tombstones: [String: Double], now: Date = Date()) -> [String: Double] {
        let cutoff = now.timeIntervalSince1970 - messageTombstoneTTL
        return tombstones.filter { $0.value >= cutoff }
    }

    public static func mergeMessageTombstones(local: [String: Double], server: [String: Double], now: Date = Date()) -> [String: Double] {
        liveMessageTombstones(mergeTimestamps(local: local, server: server), now: now)
    }

    public static func messagesSurvivingTombstones<T>(
        _ messages: [T],
        id: (T) -> String,
        tombstones: [String: Double]
    ) -> [T] {
        messages.filter { tombstones[id($0)] == nil }
    }

    public static func mergeTimestamps(local: [String: Double], server: [String: Double]) -> [String: Double] {
        var merged = server
        for (key, value) in local {
            if let existing = merged[key] {
                merged[key] = max(existing, value)
            } else {
                merged[key] = value
            }
        }
        return merged
    }
}
