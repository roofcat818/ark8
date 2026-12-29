import XCTest
@testable import KODECore

final class KODEEmojiIndexTests: XCTestCase {
    private func makeIndex(_ emojis: [String]) throws -> KODEEmojiIndex {
        var map: [String: [Int]] = [:]
        for (i, e) in emojis.enumerated() { map[KODEEmojiIndex.key(for: e)!] = [i * 10, 10] }
        let raw: [String: Any] = [
            "unicode": "18.0", "size": 72, "largeSize": 180, "pack": "emoji.pack",
            "emoji": map, "large": ["1f602": [0, 10]],
            "groups": [["title": "Yüzler", "emoji": ["😂"]]],
        ]
        return try KODEEmojiIndex(json: JSONSerialization.data(withJSONObject: raw))
    }

    private let family = "👨‍👩‍👧‍👦"
    private let sample = ["😂", "❤️", "👍🏽", "🇹🇷", "1️⃣", "#️⃣", "👨‍👩‍👧‍👦", "🏳️‍🌈", "🏴󠁧󠁢󠁥󠁮󠁧󠁿", "👩🏻‍❤️‍👨🏿", "☺︎".replacingOccurrences(of: "\u{FE0E}", with: "\u{FE0F}")]

    func testKeysNormalizeVariationSelector() {
        XCTAssertEqual(KODEEmojiIndex.key(for: "❤️"), "2764")
        XCTAssertEqual(KODEEmojiIndex.key(for: "❤"), "2764")
        XCTAssertEqual(KODEEmojiIndex.key(for: "1️⃣"), "31_20e3")
        XCTAssertEqual(KODEEmojiIndex.key(for: "👍🏽"), "1f44d_1f3fd")
        XCTAssertEqual(KODEEmojiIndex.key(for: "🇹🇷"), "1f1f9_1f1f7")
        XCTAssertNil(KODEEmojiIndex.key(for: "😂😂"))
    }

    func testSequencesAreSingleClusters() throws {
        let index = try makeIndex(sample)
        for e in sample {
            XCTAssertEqual(e.count, 1, e)
            XCTAssertEqual(index.segments(e), [.emoji(e, key: KODEEmojiIndex.key(for: e)!)], e)
        }
    }

    func testMixedTextRoundTrip() throws {
        let index = try makeIndex(sample)
        let text = "Selam 😂 nasılsın? \(family) 🇹🇷"
        let parts = index.segments(text)
        XCTAssertEqual(parts.count, 6)
        let joined = parts.map { part -> String in
            switch part {
            case .text(let s): return s
            case .emoji(let s, _): return s
            }
        }.joined()
        XCTAssertEqual(joined, text)
        XCTAssertEqual(parts[1], .emoji("😂", key: "1f602"))
    }

    func testPlainCharactersStayText() throws {
        let index = try makeIndex(sample)
        for s in ["123 #*", "Merhaba dünya", "© 2026", "❤", "☺︎", "🦄"] {
            XCTAssertFalse(index.containsEmoji(s), s)
            XCTAssertEqual(index.segments(s), [.text(s)], s)
        }
        XCTAssertEqual(index.segments(""), [])
    }

    func testUnqualifiedKeycapAndDirectLookup() throws {
        let index = try makeIndex(sample)
        XCTAssertTrue(index.containsEmoji("1\u{20E3}"))
        XCTAssertEqual(index.directKey(for: "❤"), "2764")
        XCTAssertEqual(index.reactionSegments("❤"), [.emoji("❤", key: "2764")])
        XCTAssertNil(index.directKey(for: "🦄"))
        XCTAssertEqual(index.largeSlice(for: "1f602"), .init(offset: 0, length: 10))
        XCTAssertNil(index.largeSlice(for: "2764"))
    }

    func testJumbo() {
        XCTAssertEqual(KODEEmojiIndex.jumboClusters("😂"), ["😂"])
        XCTAssertEqual(KODEEmojiIndex.jumboClusters(" ❤️ 🔥\n👍 "), ["❤️", "🔥", "👍"])
        XCTAssertEqual(KODEEmojiIndex.jumboClusters(family), [family])
        XCTAssertNil(KODEEmojiIndex.jumboClusters("😂😂😂😂"))
        XCTAssertNil(KODEEmojiIndex.jumboClusters("😂 a"))
        XCTAssertNil(KODEEmojiIndex.jumboClusters("12"))
        XCTAssertNil(KODEEmojiIndex.jumboClusters(""))
    }

    func testAnimationCatalog() {
        XCTAssertEqual(KODEEmojiAnimation.catalog.count, 30)
        XCTAssertEqual(KODEEmojiAnimation.animation(for: "❤️"), .heartbeat)
        XCTAssertEqual(KODEEmojiAnimation.animation(for: "👍🏿"), .thumbsUp)
        XCTAssertNil(KODEEmojiAnimation.animation(for: "🦄"))
        let used = Set(KODEEmojiAnimation.catalog.map(\.animation))
        XCTAssertEqual(used, Set(KODEEmojiAnimation.allCases))
    }

    func testMotionStartsAndEndsAtRest() {
        for kind in KODEEmojiAnimation.allCases {
            XCTAssertEqual(KODEEmojiMotion.pose(kind, at: 0), KODEEmojiPose())
            XCTAssertEqual(KODEEmojiMotion.pose(kind, at: 1), KODEEmojiPose())
            var moved = false
            var particles = false
            for i in 1..<50 {
                let t = Double(i) / 50
                let pose = KODEEmojiMotion.pose(kind, at: t)
                XCTAssertTrue(pose.scaleX.isFinite && pose.rotation.isFinite && pose.dx.isFinite && pose.dy.isFinite)
                XCTAssertTrue((0.5...1.6).contains(pose.scaleX), "\(kind)")
                if pose != KODEEmojiPose() { moved = true }
                let ps = KODEEmojiMotion.particles(kind, at: t)
                if !ps.isEmpty { particles = true }
                for p in ps { XCTAssertTrue(p.radius >= 0 && p.alpha >= -0.0001 && p.alpha <= 1.0001, "\(kind)") }
            }
            XCTAssertTrue(moved, "\(kind)")
            XCTAssertTrue(particles, "\(kind)")
            let end = KODEEmojiMotion.pose(kind, at: 0.999)
            XCTAssertEqual(end.scaleX, 1, accuracy: 0.02, "\(kind)")
            XCTAssertEqual(end.rotation, 0, accuracy: 1, "\(kind)")
            XCTAssertEqual(end.dy, 0, accuracy: 0.01, "\(kind)")
        }
        XCTAssertEqual(KODEEmojiMotion.pop(at: 1), 1)
        XCTAssertLessThan(KODEEmojiMotion.pop(at: 0), 1)
    }

    private func bundledPack() throws -> (KODEEmojiIndex, URL) {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("KODE/KODEEmoji")
        let jsonURL = root.appendingPathComponent("index.json")
        guard FileManager.default.fileExists(atPath: jsonURL.path) else {
            throw XCTSkip("KODEEmoji paketi bulunamadı")
        }
        return (try KODEEmojiIndex(json: Data(contentsOf: jsonURL)), root)
    }

    func testNorthernCyprusFlagIsOneClusterAndResolves() throws {
        let kktc = KODECustomEmoji.northernCyprusFlag
        XCTAssertEqual(kktc.count, 1)
        XCTAssertEqual(kktc.unicodeScalars.count, 6)
        XCTAssertEqual(KODEEmojiIndex.key(for: kktc), KODECustomEmoji.northernCyprusFlagKey)
        XCTAssertTrue(KODEEmojiIndex.isEmojiCluster(try XCTUnwrap(kktc.first)))

        let (index, root) = try bundledPack()
        let key = try XCTUnwrap(index.directKey(for: kktc))
        XCTAssertEqual(key, KODECustomEmoji.northernCyprusFlagKey)
        let pack = try Data(contentsOf: root.appendingPathComponent(index.pack))
        for slice in [try XCTUnwrap(index.slice(for: key)), try XCTUnwrap(index.largeSlice(for: key))] {
            XCTAssertLessThanOrEqual(slice.offset + slice.length, pack.count)
            let bytes = pack.subdata(in: slice.offset..<(slice.offset + slice.length))
            XCTAssertEqual(String(decoding: bytes.prefix(4), as: UTF8.self), "RIFF")
        }

        // "Selam 🇹🇷<KKTC>": iki bayrak da paketteki görsele çözülür.
        let text = "Selam 🇹🇷" + kktc
        XCTAssertEqual(text.count, 8)
        let parts = index.segments(text)
        XCTAssertEqual(parts, [.text("Selam "), .emoji("🇹🇷", key: "1f1f9_1f1f7"), .emoji(kktc, key: key)])
        XCTAssertEqual(index.reactionSegments(kktc), [.emoji(kktc, key: key)])
        XCTAssertEqual(KODEEmojiIndex.jumboClusters("🇹🇷" + kktc), ["🇹🇷", kktc])

        // Seçici: Bayraklar grubunun önünde, 🇹🇷 hemen KKTC'den önce.
        let flags = try XCTUnwrap(index.groups.first { $0.title == "Bayraklar" }).emoji
        let tr = try XCTUnwrap(flags.firstIndex(of: "🇹🇷"))
        XCTAssertEqual(flags[tr + 1], kktc)
        XCTAssertLessThan(tr, 12)
    }

    func testNorthernCyprusFlagSearchKeywords() {
        let kktc = KODECustomEmoji.northernCyprusFlag
        for q in ["kktc", "KKTC", "kıbrıs", "kuzey kıbrıs", "cyprus"] {
            XCTAssertTrue(EmojiSearch.search(q).contains(kktc), q)
        }
    }

    func testBundledPackCoversEveryEntry() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("KODE/KODEEmoji")
        let jsonURL = root.appendingPathComponent("index.json")
        guard FileManager.default.fileExists(atPath: jsonURL.path) else {
            throw XCTSkip("KODEEmoji paketi bulunamadı")
        }
        let index = try KODEEmojiIndex(json: Data(contentsOf: jsonURL))
        let pack = try Data(contentsOf: root.appendingPathComponent(index.pack))
        XCTAssertGreaterThan(index.count, 3700)
        XCTAssertEqual(index.largeCount, 301)
        for key in index.allKeys {
            let slice = try XCTUnwrap(index.slice(for: key))
            XCTAssertLessThanOrEqual(slice.offset + slice.length, pack.count, key)
            let glyph = String(String.UnicodeScalarView(key.split(separator: "_").compactMap { UInt32($0, radix: 16).flatMap(Unicode.Scalar.init) }))
            XCTAssertEqual(glyph.count, 1, key)
            XCTAssertEqual(index.directKey(for: glyph), key)
        }
        for entry in KODEEmojiAnimation.catalog {
            let key = try XCTUnwrap(index.directKey(for: entry.emoji))
            XCTAssertNotNil(index.largeSlice(for: key), entry.emoji)
        }
        for group in index.groups {
            XCTAssertEqual(Set(group.emoji).count, group.emoji.count, group.title)
            for e in group.emoji { XCTAssertTrue(index.containsEmoji(e), e) }
        }
    }
}
