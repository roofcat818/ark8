import XCTest
@testable import KODECore

final class KlipyTests: XCTestCase {
    let slug = "hello-8126"

    func testKlipyReferenceRoundTrip() {
        let ref = KlipyRef(slug: slug, rendition: "sm")
        XCTAssertEqual(ref.messageText, "https://klipy.com/gifs/\(slug)#kode-rendition=sm")
        XCTAssertEqual(GIFProxy.klipyRef(in: ref.messageText), ref)
        XCTAssertEqual(GIFProxy.pendingRef(in: ref.messageText), ref)
        XCTAssertTrue(ChatKodeLink.isRemoteMediaMessage(ref.messageText))
        XCTAssertEqual(KlipyRef(slug: slug, rendition: "bogus").rendition, "md")
        XCTAssertNil(GIFProxy.klipyRef(in: "https://klipy.com/gifs/\(slug)"))
        XCTAssertFalse(GIFProxy.isUnavailableLegacyGIF(ref.messageText))
    }

    func testLegacyProviderGIFsAreUnavailableAndStayStoredText() {
        let stored = "https://giphy.com/gifs/uIzXd0KQoF0LVbbhci#kode-rendition=downsized_medium"
        XCTAssertTrue(GIFProxy.isUnavailableLegacyGIF(stored))
        XCTAssertTrue(ChatKodeLink.isRemoteMediaMessage(stored))
        XCTAssertEqual(GIFProxy.displayURL(stored), stored)
        let stable = "https://kode-relay.kode-relay.workers.dev/v1/gif/giphy/uIzXd0KQoF0LVbbhci/200.gif"
        XCTAssertTrue(GIFProxy.isUnavailableLegacyGIF(stable))
        XCTAssertEqual(GIFProxy.displayURL(stable), stable)
        XCTAssertFalse(GIFProxy.isUnavailableLegacyGIF("https://static.klipy.com/ii/\(slug)/md.gif"))
        XCTAssertFalse(GIFProxy.isUnavailableLegacyGIF("naber"))
    }

    func testAPIRequestsUseSafeFilterAndSkipEmptyKeys() {
        XCTAssertFalse(KlipyAPI.isUsableKey(nil))
        XCTAssertFalse(KlipyAPI.isUsableKey(""))
        XCTAssertFalse(KlipyAPI.isUsableKey("$(KLIPY_API_KEY)"))
        XCTAssertTrue(KlipyAPI.isUsableKey("abc"))
        XCTAssertEqual(KlipyAPI.searchURL(apiKey: "k", query: " ")?.path, "/api/v1/k/gifs/trending")
        let search = KlipyAPI.searchURL(apiKey: "k", query: "kedi + köpek")?.absoluteString ?? ""
        XCTAssertTrue(search.hasPrefix("https://api.klipy.com/api/v1/k/gifs/search?"))
        XCTAssertTrue(search.contains("content_filter=high"))
        XCTAssertTrue(search.contains("%2B"))
        XCTAssertFalse(search.contains("ad"))
        XCTAssertEqual(
            KlipyAPI.itemsURL(apiKey: "k", slugs: ["a1", "b2", "x/y"])?.absoluteString,
            "https://api.klipy.com/api/v1/k/gifs/items?slugs=a1,b2&format_filter=gif,jpg"
        )
        XCTAssertNil(KlipyAPI.itemsURL(apiKey: "k", slugs: []))
    }

    func testParseKeepsMediaURLsAndDropsAds() {
        let media = "https://static.klipy.com/ii/\(slug)/md.gif"
        let json = """
        {"result":true,"data":{"data":[
          {"slug":"\(slug)","title":"Kedi","type":"gif","file":{"md":{"gif":{"url":"\(media)"}},"sm":{"jpg":{"url":"https://static.klipy.com/ii/\(slug)/sm.jpg"}}}},
          {"type":"ad","content":"<div>ad</div>"},
          {"slug":"evil","title":"x","type":"gif","file":{"md":{"gif":{"url":"https://evil.example/x.gif"}}}}
        ]}}
        """
        let gifs = KlipyAPI.parse(Data(json.utf8))
        XCTAssertEqual(gifs.count, 1)
        XCTAssertEqual(gifs.first?.mediaURL("md"), media)
        XCTAssertEqual(gifs.first?.thumbURL, "https://static.klipy.com/ii/\(slug)/sm.jpg")
    }
}
