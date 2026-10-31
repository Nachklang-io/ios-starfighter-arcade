import XCTest

/// Smoke tests on the real app. The game test needs the ROMs bundled from `roms/`
/// and skips itself when the card shows no play button.
@MainActor
final class MenuAndGameUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-forceTouchControls", "YES"] + extra
        app.launch()
        return app
    }

    func testSettingsOpenAndClose() {
        let app = launch()
        let settings = app.buttons["settingsButton"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let done = app.buttons["settingsDone"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
    }

    /// VoiceOver proxy: every button the user can reach must carry a non-empty spoken label.
    private func assertButtonsLabelled(_ app: XCUIApplication, _ screen: String) {
        for button in app.buttons.allElementsBoundByIndex where button.exists && button.isHittable {
            XCTAssertFalse(button.label.trimmingCharacters(in: .whitespaces).isEmpty,
                           "Unlabelled button \(button.identifier) on \(screen)")
        }
    }

    func testAccessibilityLabels() throws {
        let app = launch()
        let play = app.buttons["play-galaga"]
        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 10))
        assertButtonsLabelled(app, "menu")
        try XCTSkipUnless(play.exists, "Galaga ROM not installed")
        play.tap()
        let pause = app.buttons["pauseButton"]
        XCTAssertTrue(pause.waitForExistence(timeout: 15))
        assertButtonsLabelled(app, "game")
        pause.tap()
        XCTAssertTrue(app.buttons["resumeButton"].waitForExistence(timeout: 5))
        assertButtonsLabelled(app, "pause")
    }

    func testStartGameAndPause() throws {
        let app = launch()
        let play = app.buttons["play-galaga"]
        try XCTSkipUnless(play.waitForExistence(timeout: 10), "Galaga ROM not installed")
        play.tap()
        let pause = app.buttons["pauseButton"]
        XCTAssertTrue(pause.waitForExistence(timeout: 15))
        pause.tap()
        XCTAssertTrue(app.buttons["resumeButton"].waitForExistence(timeout: 5))
    }
}
