import XCTest

/// Real swipes on the real app in landscape, with sample devices.
final class GestureTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        app = XCUIApplication(); app.launchArguments = ["-shot", "clock"]; app.launch()
        XCTAssertTrue(app.buttons["App Library"].waitForExistence(timeout: 15)); sleep(2)
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "not landscape")
    }
    private func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .init(dx: x, dy: y)) }
    private func drag(_ a: XCUICoordinate, _ b: XCUICoordinate, hold: Double = 0) { a.press(forDuration: 0.02, thenDragTo: b, withVelocity: hold > 0 ? .default : .fast, thenHoldForDuration: hold); sleep(1) }
    private var lamp: XCUIElement { app.buttons["Bedside Lamp, Bedroom"] }

    func testSwipeBetweenScreensAndEdgeBack() {
        drag(at(0.8, 0.6), at(0.2, 0.6))
        XCTAssertTrue(lamp.isHittable, "swipe did not reach Controls")
        drag(at(0.005, 0.5), at(0.45, 0.5))
        XCTAssertFalse(lamp.exists && lamp.isHittable, "edge swipe did not go back to the clock")
    }
    func testEdgeHoldOpensLibraryAndEdgeSwipeCloses() {
        drag(at(0.005, 0.5), at(0.35, 0.5), hold: 1.2)
        XCTAssertTrue(app.staticTexts["App Library"].waitForExistence(timeout: 3), "hold did not open the App Library")
        drag(at(0.005, 0.5), at(0.45, 0.5))
        XCTAssertTrue(app.staticTexts["App Library"].waitForNonExistence(timeout: 3), "edge swipe did not close the app")
    }
    func testSwipeUpOpensAppsAndClosesThem() {
        drag(at(0.5, 0.985), at(0.5, 0.45))
        XCTAssertTrue(app.staticTexts["App Library"].waitForExistence(timeout: 3), "swipe up did not open the apps")
        app.buttons["Notes"].tap()
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 3), "Notes did not open")
        drag(at(0.5, 0.985), at(0.5, 0.45))
        XCTAssertTrue(app.buttons["New note"].waitForNonExistence(timeout: 3), "swipe up did not close the app")
    }
    func testPullDownsOpenPanelAndAsk() {
        drag(app.buttons["Control panel"].coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)), at(0.88, 0.6))
        XCTAssertTrue(app.staticTexts["Lights off"].waitForExistence(timeout: 3) || app.buttons["Lights off"].exists, "pull down did not open the panel")
        drag(at(0.005, 0.5), at(0.45, 0.5))
        drag(at(0.5, 0.09), at(0.5, 0.6))
        XCTAssertTrue(app.staticTexts["Ask Hearth"].waitForExistence(timeout: 3), "pull down from the middle did not open Ask")
    }
    func testEveryAppOpens() {
        for (icon, sign) in [("Music", "Use Apple Music instead"), ("Recipes", "Buttermilk Pancakes, 25 min, serves 3"), ("Timers", "Start"), ("Settings", "Edit screens")] {
            app.buttons["App Library"].tap(); sleep(1); app.buttons[icon].firstMatch.tap()
            XCTAssertTrue(app.buttons[sign].waitForExistence(timeout: 6), "\(icon) did not open")
            app.buttons["Close"].firstMatch.tap(); sleep(1)
        }
    }
    func testTileTapAndHold() {
        drag(at(0.8, 0.6), at(0.2, 0.6))
        XCTAssertTrue(lamp.waitForExistence(timeout: 3)); XCTAssertEqual(lamp.value as? String, "Off")
        lamp.tap(); sleep(1); XCTAssertEqual(lamp.value as? String, "40%")
        lamp.press(forDuration: 0.9)
        XCTAssertTrue(app.buttons["Turn off"].waitForExistence(timeout: 3), "hold did not open the lamp")
    }
}
