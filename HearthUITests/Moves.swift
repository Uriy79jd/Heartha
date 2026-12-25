import XCTest

/// Every move, swiped for real, in landscape.
final class Moves: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() {
        continueAfterFailure = false; XCUIDevice.shared.orientation = .landscapeLeft
        app = XCUIApplication(); app.launchArguments = ["-scene", "clock"]; app.launch()
        XCTAssertTrue(app.buttons["App Library"].waitForExistence(timeout: 20)); sleep(3)
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "not landscape")
    }
    private func spot(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    private func swipe(_ a: XCUICoordinate, _ b: XCUICoordinate, hold: Double = 0) { a.press(forDuration: 0.02, thenDragTo: b, withVelocity: hold > 0 ? .default : .fast, thenHoldForDuration: hold); sleep(1) }
    private var lamp: XCUIElement { app.buttons["Bedside Lamp, Bedroom"] }

    func testSidewaysAndBack() {
        swipe(spot(0.8, 0.6), spot(0.2, 0.6)); XCTAssertTrue(lamp.isHittable, "did not reach Home")
        swipe(spot(0.005, 0.5), spot(0.45, 0.5)); XCTAssertFalse(lamp.exists && lamp.isHittable, "left edge did not go back")
    }
    func testLeftEdgeHold() {
        swipe(spot(0.005, 0.5), spot(0.35, 0.5), hold: 1.2); XCTAssertTrue(app.buttons["Recipes"].waitForExistence(timeout: 5), "hold did not open the App Library")
        swipe(spot(0.005, 0.5), spot(0.45, 0.5)); XCTAssertTrue(app.buttons["Recipes"].waitForNonExistence(timeout: 5), "left edge did not close it")
    }
    func testSwipeUp() {
        swipe(spot(0.5, 0.985), spot(0.5, 0.45)); XCTAssertTrue(app.buttons["Notes"].waitForExistence(timeout: 5), "swipe up did not open the apps")
        app.buttons["Notes"].tap(); XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 5), "Notes did not open")
        swipe(spot(0.5, 0.985), spot(0.5, 0.45)); XCTAssertTrue(app.buttons["New note"].waitForNonExistence(timeout: 5), "swipe up did not close Notes")
    }
    func testPullDowns() {
        swipe(app.buttons["Control panel"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), spot(0.88, 0.6)); XCTAssertTrue(app.buttons["Lights off"].waitForExistence(timeout: 5), "controls did not open")
        swipe(spot(0.005, 0.5), spot(0.45, 0.5)); sleep(1)
        swipe(spot(0.45, 0.09), spot(0.45, 0.6)); XCTAssertTrue(app.buttons["Is the door locked?"].waitForExistence(timeout: 5), "Ask did not open")
        app.buttons["Is the door locked?"].tap(); XCTAssertTrue(app.staticTexts["Yes, it’s locked."].waitForExistence(timeout: 5))
    }
    func testTiles() {
        swipe(spot(0.8, 0.6), spot(0.2, 0.6)); XCTAssertEqual(lamp.value as? String, "Off")
        lamp.tap(); sleep(1); XCTAssertEqual(lamp.value as? String, "40%")
        lamp.press(forDuration: 0.9); XCTAssertTrue(app.buttons["Turn off"].waitForExistence(timeout: 5), "hold did not open the lamp")
    }
    func testRearrange() {
        app.buttons["App Library"].tap(); let recipes = app.buttons["Recipes"], photos = app.buttons["Photos"]; XCTAssertTrue(recipes.waitForExistence(timeout: 5)); sleep(1)
        let before = recipes.frame
        recipes.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.8, thenDragTo: photos.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.4); sleep(1)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), "hold did not start editing")
        XCTAssertTrue(app.buttons["Remove Timers"].waitForExistence(timeout: 5)); app.buttons["Remove Timers"].tap(); sleep(1); XCTAssertFalse(app.buttons["Remove Timers"].exists, "remove did not work")
        app.buttons["Unpin Notes"].tap(); sleep(1); app.buttons["Pin Weather"].tap(); sleep(1); XCTAssertTrue(app.buttons["Unpin Weather"].exists, "pin did not work")
        app.buttons["Resize Music widget"].tap(); sleep(1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.lifetime = .keepAlways; add(shot)
        app.buttons["Done"].tap(); sleep(1); XCTAssertNotEqual(recipes.frame, before, "Recipes did not move")
        XCTAssertTrue(recipes.isHittable); recipes.tap(); XCTAssertTrue(app.buttons["Buttermilk pancakes"].waitForExistence(timeout: 5), "Recipes did not open after editing")
    }
    func testMusicChoice() {
        app.buttons["App Library"].tap(); XCTAssertTrue(app.buttons["Music"].waitForExistence(timeout: 5)); app.buttons["Music"].tap()
        XCTAssertTrue(app.staticTexts["Glass Music"].waitForExistence(timeout: 5)); app.buttons["Use Apple Music"].tap(); sleep(2)
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons.matching(NSPredicate(format: "label IN {'Allow', 'OK'}")).firstMatch; if ask.waitForExistence(timeout: 6) { ask.tap(); sleep(1) }
        XCTAssertTrue(app.buttons["Use Glass Music"].waitForExistence(timeout: 5)); app.buttons["Use Glass Music"].tap(); XCTAssertTrue(app.buttons["Use Apple Music"].waitForExistence(timeout: 5), "could not go back to Glass Music")
    }
    func testAppsOpen() {
        for (name, proof) in [("Music", "Use Apple Music"), ("Recipes", "Buttermilk pancakes"), ("Timers", "Start"), ("Calendar", "New event"), ("Settings", "Edit screens")] {
            let start = Date(); defer { print("TIMING \(name) \(Int(Date().timeIntervalSince(start)))s") }
            app.buttons["App Library"].tap(); XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 5)); app.buttons[name].tap()
            XCTAssertTrue(app.buttons[proof].waitForExistence(timeout: 6), "\(name) did not open"); app.buttons["Close"].firstMatch.tap(); sleep(1)
        }
    }
}
