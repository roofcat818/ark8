import Foundation
import KODECore
import UIKit

enum Hardening {
    static func applyProcessWide() {
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0, directory: nil)
        URLSession.shared.configuration.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        URLSession.shared.configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    }

    static func excludeFromBackup(_ url: URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = url
        try? mutable.setResourceValues(values)
    }

    static func vaultDirectory() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let supportVault = support.appendingPathComponent("KODEVault", isDirectory: true)
        let existing = FileManager.default.fileExists(atPath: supportVault.appendingPathComponent("store.sealed").path)
        let groupID = PersistenceFallback.usableAppGroup(KODEIdentifiers.appGroup)
        let container = groupID.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
        let base = PersistenceFallback.vaultDirectory(
            appGroupContainer: container,
            applicationSupport: support,
            existingSupportStore: existing
        )
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        excludeFromBackup(base)
        return base
    }
}

enum ScreenShield {
    static func blurIfNeeded(_ hidden: Bool) -> Bool { hidden }
}
