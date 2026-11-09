import XCTest

final class PresentationTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--skip-onboarding"]
        app.launch()
    }

    func testWishlistCanBeRepeatedlyOpenedAndDismissed() {
        for _ in 0..<4 {
            app.buttons["openWishlistButton"].tap()
            let close = app.buttons["closeWishlist"]
            XCTAssertTrue(close.waitForExistence(timeout: 3))
            XCTAssertEqual(app.scrollViews.count, 0, "The wishlist is a fixed layout")
            let first = app.buttons["wishlistRow-greeting"]
            let last = app.buttons["wishlistRow-secret"]
            XCTAssertTrue(first.exists)
            XCTAssertTrue(last.exists)
            XCTAssertGreaterThan(first.frame.minY, close.frame.maxY)
            XCTAssertLessThan(last.frame.maxY, app.frame.maxY)
            close.tap()
            XCTAssertTrue(app.buttons["openWishlistButton"].waitForExistence(timeout: 3))
        }
        // Backdrop dismissal also restores access to the home controls.
        app.buttons["openWishlistButton"].tap()
        XCTAssertTrue(app.buttons["closeWishlist"].waitForExistence(timeout: 3))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.15)).tap()
        XCTAssertTrue(app.buttons["openWishlistButton"].waitForExistence(timeout: 3))
    }

    func testCabinetAndSettingsStillReturnHome() {
        app.buttons["openCabinetButton"].tap()
        XCTAssertTrue(app.buttons["closeCabinet"].waitForExistence(timeout: 3))
        app.buttons["cabinetHelp"].tap()
        XCTAssertTrue(app.alerts["구슬보관함"].waitForExistence(timeout: 3))
        app.alerts["구슬보관함"].buttons["확인"].tap()
        app.buttons["closeCabinet"].tap()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.switches["notificationsToggle"].waitForExistence(timeout: 3))
        app.buttons["완료"].tap()
        XCTAssertTrue(app.buttons["openWishlistButton"].waitForExistence(timeout: 3))
    }

    func testOrangeAndDayBackgroundToggle() {
        app.terminate()
        app.launchArguments.append("--home-background=skyWall")
        app.launch()
        let toggle = app.buttons["backgroundPreviewToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 3))
        XCTAssertTrue(toggle.label.contains("밝은 낮"))
        toggle.tap()
        XCTAssertTrue(toggle.label.contains("주황"))
        toggle.tap()
        XCTAssertTrue(toggle.label.contains("밝은 낮"))
        app.buttons["homeWishBubble"].tap()
        XCTAssertTrue(app.buttons["closeWishlistGuide"].waitForExistence(timeout: 3))
        app.buttons["continueWishlistGuide"].tap()
        XCTAssertTrue(app.alerts["양파카에 부착해주세요"].waitForExistence(timeout: 3))
        app.alerts.buttons["확인"].tap()
    }

    func testMemoryDetailsUsePopupAndNavigate() {
        app.terminate()
        app.launchArguments += ["--preview-collection", "--cabinet-grid"]
        app.launch()
        let record = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "memoryRecord-")).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 3))
        record.tap()
        let close = app.buttons["closeJournal"]
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        let title = app.staticTexts["detailMemoryTitle"]
        let original = title.label
        let origin = title.frame.origin
        app.scrollViews["detailNotes"].swipeUp()
        XCTAssertEqual(title.frame.origin.y, origin.y, accuracy: 1)
        app.buttons["nextMemory"].tap()
        XCTAssertNotEqual(title.label, original)
        close.tap()
        XCTAssertTrue(app.buttons["closeCabinet"].waitForExistence(timeout: 3))
        XCTAssertTrue(record.exists)
    }
}
