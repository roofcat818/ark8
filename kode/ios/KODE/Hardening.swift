import Foundation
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
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KODEVault", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        excludeFromBackup(base)
        return base
    }
}

enum ScreenShield {
    static func blurIfNeeded(_ hidden: Bool) -> Bool { hidden }
}
