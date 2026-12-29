import XCTest
@testable import KODECore

final class GiphyTests: XCTestCase {
    let id = "uIzXd0KQoF0LVbbhci"

    func testReferenceRoundTrip() {
        let ref = GiphyRef(id: id, rendition: "downsized_medium")
        XCTAssertEqual(ref.messageText, "https://giphy.com/gifs/\(id)#kode-rendition=downsized_medium")
        XCTAssertEqual(GIFProxy.ref(in: ref.messageText), ref)
        XCTAssertTrue(ChatKodeLink.isRemoteMediaMessage(ref.messageText))
        XCTAssertEqual(MSNShortcuts.convert(ref.messageText), ref.messageText)
        XCTAssertEqual(GiphyRef(id: id, rendition: "bogus").rendition, "fixed_height")
        XCTAssertNil(GIFProxy.ref(in: "https://giphy.com/gifs/\(id)"))
        XCTAssertEqual(GIFProxy.pendingRef(in: ref.messageText), ref)
        XCTAssertNil(GIFProxy.pendingRef(in: "https://media.giphy.com/media/\(id)/200.gif"))
    }

    func testLegacyURLsMapToGiphyID() {
        let stable = "https://kode-relay.kode-relay.workers.dev/v1/gif/giphy/\(id)/200.gif"
        let legacy = "https://kode-relay.kode-relay.workers.dev/v1/gif?src=https%3A%2F%2Fmedia4.giphy.com%2Fmedia%2Fv1.Y2lkPTk%2F\(id)%2F200w.gif%3Fcid%3Dx&exp=1&sig=ab"
        XCTAssertTrue(GIFProxy.isWorkerProxy(stable))
        XCTAssertTrue(GIFProxy.isWorkerProxy(legacy))
        XCTAssertEqual(GIFProxy.ref(in: stable), GiphyRef(id: id, rendition: "fixed_height"))
        XCTAssertEqual(GIFProxy.ref(in: legacy), GiphyRef(id: id, rendition: "fixed_width"))
        XCTAssertEqual(GIFProxy.displayURL(stable), GiphyRef(id: id).messageText)
        XCTAssertEqual(GIFProxy.displayURL("https://media.giphy.com/media/\(id)/giphy.mp4"), GiphyRef(id: id).messageText)
        XCTAssertEqual(GIFProxy.displayURL("https://evil.example/v1/gif/giphy/\(id)/100.webp"), GiphyRef(id: id, rendition: "fixed_height_small").messageText)
        XCTAssertTrue(ChatKodeLink.isRemoteMediaMessage(stable))
        XCTAssertNil(GIFProxy.giphyID(in: "https://static.klipy.com/media/abc/a.gif"))
        XCTAssertFalse(GIFProxy.isGiphyID("a/b"))
        XCTAssertTrue(GIFProxy.isDirectProviderURL("https://media.giphy.com/media/x/giphy.gif"))
        XCTAssertFalse(GIFProxy.isDirectProviderURL(stable))
    }

    func testLegacyKlipyProxyLoadsSourceDirectly() {
        let legacy = "https://kode-relay.kode-relay.workers.dev/v1/gif?src=https%3A%2F%2Fstatic.klipy.com%2Fa.gif&exp=1&sig=ab"
        XCTAssertEqual(GIFProxy.displayURL(legacy), "https://static.klipy.com/a.gif")
    }

    func testAPIRequests() {
        XCTAssertFalse(GiphyAPI.isUsableKey(nil))
        XCTAssertFalse(GiphyAPI.isUsableKey(""))
        XCTAssertFalse(GiphyAPI.isUsableKey("$(GIPHY_API_KEY)"))
        XCTAssertTrue(GiphyAPI.isUsableKey("abc"))
        XCTAssertEqual(GiphyAPI.searchURL(apiKey: "k", query: " ")?.path, "/v1/gifs/trending")
        let search = GiphyAPI.searchURL(apiKey: "k", query: "kedi + köpek")?.absoluteString ?? ""
        XCTAssertTrue(search.hasPrefix("https://api.giphy.com/v1/gifs/search?api_key=k"))
        XCTAssertTrue(search.contains("%2B"))
        XCTAssertEqual(GiphyAPI.byIDsURL(apiKey: "k", ids: ["a1", "b2", "x/y"])?.absoluteString, "https://api.giphy.com/v1/gifs?api_key=k&ids=a1,b2&rating=pg")
        XCTAssertNil(GiphyAPI.byIDsURL(apiKey: "k", ids: []))
    }

    func testParseKeepsMediaURLsUnmodified() {
        let media = "https://media2.giphy.com/media/v1.Y2lk/\(id)/200.gif?cid=abc&ep=v1_gifs_trending&rid=200.gif&ct=g"
        let json = """
        {"data":[{"id":"\(id)","title":"Kedi","username":"kedi_tv","images":{"fixed_height":{"url":"\(media)"},"original":{"url":"https://evil.example/media/\(id)/giphy.gif"}}}]}
        """
        let gifs = GiphyAPI.parse(Data(json.utf8))
        XCTAssertEqual(gifs.count, 1)
        XCTAssertEqual(gifs.first?.mediaURL("fixed_height"), media)
        XCTAssertEqual(gifs.first?.mediaURL("downsized"), media)
        XCTAssertNil(gifs.first?.images["original"])
        XCTAssertEqual(gifs.first?.creator, "kedi_tv")
    }
}
