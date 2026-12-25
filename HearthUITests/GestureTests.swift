import XCTest

/// Real swipes on the real app, with sample devices.
final class GestureTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication(); app.launchArguments = ["-shot", "clock"]; app.launch()
        XCTAssertTrue(app.buttons["Ask Hearth"].waitForExistence(timeout: 15)); sleep(2)
    }
    private func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .init(dx: x, dy: y)) }
    private func toControls() { at(0.85, 0.5).press(forDuration: 0.02, thenDragTo: at(0.15, 0.5), withVelocity: .fast, thenHoldForDuration: 0); sleep(1) }

    func testSwipeBetweenScreensAndEdgeBack() {
        toControls()
        XCTAssertTrue(app.staticTexts["Bedroom"].isHittable, "swipe did not reach Controls")
        at(0.01, 0.5).press(forDuration: 0.02, thenDragTo: at(0.5, 0.5), withVelocity: .fast, thenHoldForDuration: 0); sleep(1)
        XCTAssertFalse(app.staticTexts["Bedroom"].isHittable, "edge swipe did not go back to the clock")
    }
    func testEdgeHoldOpensLibraryAndEdgeSwipeCloses() {
        at(0.01, 0.5).press(forDuration: 0.02, thenDragTo: at(0.4, 0.5), withVelocity: .default, thenHoldForDuration: 1.2)
        XCTAssertTrue(app.staticTexts["App Library"].waitForExistence(timeout: 3), "hold did not open the App Library")
        sleep(1)
        at(0.01, 0.5).press(forDuration: 0.02, thenDragTo: at(0.5, 0.5), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(app.staticTexts["App Library"].waitForNonExistence(timeout: 3), "edge swipe did not close the app")
    }
    func testPullDownOpensControlPanel() {
        at(0.88, 0.105).press(forDuration: 0.05, thenDragTo: at(0.88, 0.4), withVelocity: .default, thenHoldForDuration: 0)
        XCTAssertTrue(app.staticTexts["Lights off"].waitForExistence(timeout: 3) || app.buttons["Lights off"].exists, "pull down did not open the panel")
    }
    func testTileTapAndHold() {
        toControls()
        let lamp = app.buttons["Bedside Lamp, Bedroom"]
        XCTAssertTrue(lamp.waitForExistence(timeout: 3)); XCTAssertEqual(lamp.value as? String, "Off")
        lamp.tap(); sleep(1); XCTAssertEqual(lamp.value as? String, "40%")
        lamp.press(forDuration: 0.9)
        XCTAssertTrue(app.buttons["Turn off"].waitForExistence(timeout: 3), "hold did not open the lamp")
    }
}
