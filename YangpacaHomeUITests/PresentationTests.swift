import XCTest

final class PresentationTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--skip-splash", "--skip-onboarding"]
        app.launch()
    }

    func testWishlistCanBeRepeatedlyOpenedAndDismissed() {
        for _ in 0..<4 {
            app.buttons["openWishlistButton"].tap()
            let close = app.buttons["closeWishlist"]
            XCTAssertTrue(close.waitForExistence(timeout: 3))
            XCTAssertEqual(app.scrollViews.count, 0, "The wishlist is a fixed layout")
            let first = app.staticTexts["wishlistRow-greeting"]
            let last = app.staticTexts["wishlistRow-secret"]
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
        app.buttons["closeCabinet"].tap()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.switches["notificationsToggle"].waitForExistence(timeout: 3))
        app.buttons["완료"].tap()
        XCTAssertTrue(app.buttons["openWishlistButton"].waitForExistence(timeout: 3))
    }

    func testJournalKeepsItsHeaderWhileContentScrolls() {
        app.terminate()
        app.launchArguments.append("--preview-journal")
        app.launch()
        let title = app.staticTexts["양파카의 구슬"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        let origin = title.frame.origin
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertEqual(title.frame.origin.y, origin.y, accuracy: 1)
        XCTAssertTrue(app.staticTexts["성공한 위시리스트"].exists)
        app.buttons["closeJournal"].tap()
        XCTAssertTrue(app.buttons["openWishlistButton"].waitForExistence(timeout: 3))
    }
}
