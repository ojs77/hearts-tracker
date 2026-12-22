import XCTest

@MainActor
final class BackupTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheBackupScreenSharesTheGamesAndTheLogAndShowsTheStateOfThePhone() {
        let app = XCUIApplication()
        app.launch()

        let open = app.navigationBars["Games"].buttons["Backup"]
        XCTAssertTrue(open.waitForExistence(timeout: 30), "no Backup button on the Games screen")
        open.tap()
        XCTAssertTrue(app.navigationBars["Backup"].waitForExistence(timeout: 10))

        XCTAssertTrue(app.buttons["share-games"].waitForExistence(timeout: 10), "no export to share")
        XCTAssertTrue(app.buttons["share-log"].exists, "no log to share")
        // Other tests can leave games on the simulator, so only the form of the count is checked.
        XCTAssertNotNil(Int(app.staticTexts["games-not-uploaded"].label))
        // A simulator app has no provisioning profile.
        XCTAssertEqual(app.staticTexts["signature-expiry"].label, "Unknown")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "backup"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTheExportHoldsTheNamesOfThePlayers() {
        let screen = AppScreen()
        screen.launch(sample: "four")

        screen.app.navigationBars["Games"].buttons["Backup"].tap()

        screen.assertShown(
            "The file holds each game that is not uploaded, and the names of 8 players. "
                + "Keep it outside this app.")
    }
}
