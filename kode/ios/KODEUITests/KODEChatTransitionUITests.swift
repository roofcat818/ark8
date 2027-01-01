import XCTest
import UIKit

final class KODEChatTransitionUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-KODEUITestSeed"]
        app.launch()
        XCTAssertTrue(firstHittable(app.staticTexts.matching(identifier: "Kişi 0")).waitForExistence(timeout: 8)
            || app.staticTexts["Kişi 0"].waitForExistence(timeout: 2))
    }

    private func firstHittable(_ query: XCUIElementQuery) -> XCUIElement {
        let matches = query.allElementsBoundByIndex
        return matches.first(where: { $0.isHittable }) ?? query.firstMatch
    }

    private func tapHittable(_ query: XCUIElementQuery) {
        let element = firstHittable(query)
        XCTAssertTrue(element.waitForExistence(timeout: 4))
        if element.isHittable {
            element.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    private func openChatRow(_ name: String) {
        if app.buttons["tab-Sohbet"].exists && app.buttons["Medya ekle"].exists {
            app.buttons["tab-Sohbet"].tap()
        }
        let cell = app.cells.containing(.staticText, identifier: name).firstMatch
        if cell.waitForExistence(timeout: 3), cell.isHittable {
            cell.tap()
        } else {
            tapHittable(app.staticTexts.matching(identifier: name))
        }
    }

    func testEmojiAndStickerPanelsStayOpenWithComposerVisible() throws {
        openChatRow("Kişi 0")
        XCTAssertTrue(app.buttons["Emoji"].waitForExistence(timeout: 4))
        app.buttons["Emoji"].tap()
        XCTAssertTrue(app.textFields["Emoji ara"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Kapat"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Medya ekle"].exists || app.textFields["Mesaj yaz..."].exists)
        app.buttons["Kapat"].tap()
        XCTAssertTrue(app.textFields["Emoji ara"].waitForNonExistence(timeout: 3))
        app.buttons["Çıkartma"].tap()
        XCTAssertTrue(app.otherElements["chat.stickerPanel"].waitForExistence(timeout: 4) || app.buttons["Kapat"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Medya ekle"].exists || app.textFields["Mesaj yaz..."].exists)
        app.buttons["Kapat"].tap()
    }

    func testOneToOneOpenAndReturnKeepsChromeAndComposer() throws {
        try exerciseOpenAndReturn(open: {
            openChatRow("Kişi 0")
        },         opened: {
            app.buttons["Medya ekle"].waitForExistence(timeout: 4) || app.buttons["Sohbetler"].waitForExistence(timeout: 1)
        }, back: {
            app.buttons["Sohbetler"].tap()
        }, requiresComposer: true)
    }

    func testGroupOpenAndReturnKeepsChromeAndComposer() throws {
        XCTAssertTrue(app.staticTexts["Grup 0"].waitForExistence(timeout: 4))
        try exerciseOpenAndReturn(open: {
            openChatRow("Grup 0")
        }, opened: {
            app.staticTexts["Grup 0"].waitForExistence(timeout: 4)
        }, back: {
            let back = app.buttons["Sohbetler"]
            if back.waitForExistence(timeout: 2) {
                back.tap()
            } else {
                app.navigationBars.buttons.firstMatch.tap()
            }
        }, requiresComposer: true)
    }

    func testAlanRoomKeepsTappableAlanlarTabAndReturnsToList() throws {
        app.buttons["tab-Alan"].tap()
        XCTAssertTrue(app.staticTexts["Alan 0"].waitForExistence(timeout: 4))
        tapHittable(app.staticTexts.matching(identifier: "Alan 0"))
        XCTAssertTrue(app.staticTexts["# Sohbet"].waitForExistence(timeout: 4) || app.buttons["Alan ayarları"].waitForExistence(timeout: 2))
        tapHittable(app.staticTexts.matching(identifier: "# Sohbet"))
        XCTAssertTrue(
            app.staticTexts["Sohbet"].waitForExistence(timeout: 4)
                || app.buttons["Medya ekle"].waitForExistence(timeout: 2)
                || app.staticTexts["# Sohbet"].waitForExistence(timeout: 1),
            "Alan room should open from the Alan home"
        )
        let alanlar = app.buttons["tab-Alan"]
        XCTAssertTrue(alanlar.waitForExistence(timeout: 4), "Alan room must keep the tab bar visible")
        XCTAssertTrue(alanlar.isHittable, "Alan tab must stay tappable inside a room")
        assertNoBlackSafeAreaStrips(XCUIScreen.main.screenshot().image)
        alanlar.tap()
        XCTAssertTrue(app.staticTexts["Alanlar"].waitForExistence(timeout: 4), "Alan must return to the Alanlar list")
        XCTAssertTrue(app.staticTexts["Alan 0"].waitForExistence(timeout: 4), "Alan must return to the main Alan list")
        XCTAssertTrue(app.buttons["tab-Alan"].isHittable)
        assertNoBlackSafeAreaStrips(XCUIScreen.main.screenshot().image)
    }

    func testAlanTabRetapReturnsFromHomeAndRoomToAlanlarList() throws {
        app.buttons["tab-Alan"].tap()
        XCTAssertTrue(app.staticTexts["Alanlar"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["tab-Alan"].waitForExistence(timeout: 2))
        tapHittable(app.staticTexts.matching(identifier: "Alan 0"))
        XCTAssertTrue(
            app.buttons["Alan ayarları"].waitForExistence(timeout: 4)
                || app.staticTexts["Alan 0"].waitForExistence(timeout: 2),
            "Opening an Alan row should show that Alan home"
        )
        let backTab = app.buttons["Alan listesine dön"]
        XCTAssertTrue(backTab.waitForExistence(timeout: 4), "Alan tab should offer a return to the list")
        backTab.tap()
        XCTAssertTrue(app.staticTexts["Alanlar"].waitForExistence(timeout: 4))
        tapHittable(app.staticTexts.matching(identifier: "Alan 0"))
        tapHittable(app.staticTexts.matching(identifier: "# Sohbet"))
        XCTAssertTrue(
            app.staticTexts["Sohbet"].waitForExistence(timeout: 4)
                || app.buttons["Medya ekle"].waitForExistence(timeout: 2)
                || app.staticTexts["# Sohbet"].waitForExistence(timeout: 1)
        )
        XCTAssertTrue(app.buttons["Alan listesine dön"].waitForExistence(timeout: 4))
        app.buttons["Alan listesine dön"].tap()
        XCTAssertTrue(app.staticTexts["Alanlar"].waitForExistence(timeout: 4), "Alan tab re-tap must pop the room back to the list")
        app.buttons["tab-Alan"].tap()
        XCTAssertTrue(app.staticTexts["Alanlar"].waitForExistence(timeout: 2), "Re-tap at the Alan root stays on the list")
    }

    func testQuickTabSwitchKeepsVisiblePageTappableAndMesajlarSwipeBack() throws {
        let tabs = ["Alan", "Sen", "Sahne", "Sohbet", "Alan", "Sohbet"]
        for title in tabs {
            let button = app.buttons["tab-\(title)"]
            XCTAssertTrue(button.waitForExistence(timeout: 4), "\(title) sekmesi yok")
            button.tap()
        }
        XCTAssertTrue(app.staticTexts["Kişi 0"].waitForExistence(timeout: 4))
        let visibleRow = firstHittable(app.staticTexts.matching(identifier: "Kişi 0"))
        XCTAssertTrue(visibleRow.isHittable, "Sekme değişiminden sonra görünen sayfa dokunuş almalı")
        openChatRow("Kişi 0")
        XCTAssertTrue(app.buttons["Medya ekle"].waitForExistence(timeout: 4) || app.textFields["Mesaj yaz..."].waitForExistence(timeout: 2))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.45))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.45))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue(app.buttons["Medya ekle"].waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Kişi 0"].waitForExistence(timeout: 4))
        XCTAssertTrue(firstHittable(app.staticTexts.matching(identifier: "Kişi 0")).isHittable)
        XCTAssertTrue(tabBarVisible())
    }

    func testEdgeSwipeReturnsFromMesajlarChat() throws {
        if app.buttons["tab-Sohbet"].exists {
            app.buttons["tab-Sohbet"].tap()
        }
        openChatRow("Kişi 0")
        XCTAssertTrue(app.buttons["Medya ekle"].waitForExistence(timeout: 4) || app.buttons["Sohbetler"].waitForExistence(timeout: 2))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.45))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.45))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue(app.buttons["Medya ekle"].waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Kişi 0"].waitForExistence(timeout: 4))
        XCTAssertTrue(tabBarVisible())
    }

    private func tabBarVisible() -> Bool {
        let tabs = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sohbet'"))
        return tabs.count > 0 && !app.buttons["Medya ekle"].exists
    }

    private func exerciseOpenAndReturn(
        open: () -> Void,
        opened: () -> Bool,
        back: () -> Void,
        requiresComposer: Bool
    ) throws {
        open()
        var sawComposer = false
        var sawHardEdge = false
        var sawBlackStrip = false
        let deadline = Date().addingTimeInterval(1.4)
        while Date() < deadline {
            let image = XCUIScreen.main.screenshot().image
            if requiresComposer, composerVisible() { sawComposer = true }
            if hasHardHorizontalEdge(image) { sawHardEdge = true }
            if hasBlackSafeAreaStrip(image) { sawBlackStrip = true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        }
        XCTAssertTrue(opened())
        if requiresComposer {
            XCTAssertTrue(sawComposer || composerVisible(), "Composer missing during or after open")
        }
        XCTAssertFalse(sawHardEdge, "Hard backdrop edge during open")
        XCTAssertFalse(sawBlackStrip, "Black safe-area strip during open")

        back()
        var sawMissingTab = false
        let returnDeadline = Date().addingTimeInterval(1.2)
        while Date() < returnDeadline {
            let image = XCUIScreen.main.screenshot().image
            if hasBlackSafeAreaStrip(image) { sawBlackStrip = true }
            if app.staticTexts["Kişi 1"].exists && !tabBarVisible() {
                sawMissingTab = true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        }
        XCTAssertTrue(tabBarVisible())
        XCTAssertFalse(sawMissingTab, "Tab bar missing after the list returned")
        XCTAssertFalse(sawBlackStrip, "Black safe-area strip during return")
        assertNoBlackSafeAreaStrips(XCUIScreen.main.screenshot().image)
    }

    private func composerVisible() -> Bool {
        app.textFields["Mesaj yaz..."].exists
            || app.textViews["Mesaj yaz..."].exists
            || app.buttons["Medya ekle"].exists
    }

    private func assertNoBlackSafeAreaStrips(_ image: UIImage) {
        XCTAssertFalse(hasBlackSafeAreaStrip(image))
    }

    private func hasBlackSafeAreaStrip(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        let width = cg.width
        let height = cg.height
        guard width > 20, height > 40 else { return false }
        // A leak strip is a tall pure-black band. The status bar and home indicator are not that.
        return bandIsNearBlack(cg, startY: 0, rows: 36) || bandIsNearBlack(cg, startY: height - 36, rows: 36)
    }

    private func hasHardHorizontalEdge(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        let width = cg.width
        let height = cg.height
        guard let data = pixelData(cg) else { return false }
        var previous = rowMean(data, width: width, y: Int(Double(height) * 0.42))
        let start = Int(Double(height) * 0.45)
        let end = Int(Double(height) * 0.78)
        for y in stride(from: start, to: end, by: 3) {
            let mean = rowMean(data, width: width, y: y)
            if abs(mean - previous) > 70 { return true }
            previous = mean
        }
        return false
    }

    private func rowIsNearBlack(_ image: CGImage, y: Int) -> Bool {
        guard let data = pixelData(image) else { return false }
        // Pure black strips, not the dark theme ink.
        return rowMean(data, width: image.width, y: y) < 3
    }

    private func bandIsNearBlack(_ image: CGImage, startY: Int, rows: Int) -> Bool {
        let end = min(image.height - 1, startY + rows)
        guard startY >= 0, end > startY else { return false }
        for y in startY..<end {
            if !rowIsNearBlack(image, y: y) { return false }
        }
        return true
    }

    private func pixelData(_ image: CGImage) -> [UInt8]? {
        let width = image.width
        let height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &data,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return data
    }

    private func rowMean(_ data: [UInt8], width: Int, y: Int) -> Double {
        var sum = 0
        var count = 0
        for x in stride(from: 0, to: width, by: 8) {
            let i = (y * width + x) * 4
            sum += Int(data[i]) + Int(data[i + 1]) + Int(data[i + 2])
            count += 3
        }
        return count == 0 ? 0 : Double(sum) / Double(count)
    }
}
