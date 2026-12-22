import XCTest

@MainActor
final class AccountTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The simulator build holds no client ID and no API address.
    func testWithoutSetUpTheAccountScreenSaysSoAndScoringStillWorks() {
        let screen = AppScreen()
        screen.launch()

        let open = screen.app.navigationBars["Games"].buttons["Account"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "no Account button on the Games screen")
        open.tap()

        XCTAssertTrue(screen.app.navigationBars["Account"].waitForExistence(timeout: 10))
        screen.assertShown("Sign-in is not set up")
        XCTAssertFalse(screen.app.buttons["Sign in with Google"].exists)

        let attachment = XCTAttachment(screenshot: screen.app.screenshot())
        attachment.name = "account-not-set-up"
        attachment.lifetime = .keepAlways
        add(attachment)

        screen.app.navigationBars["Account"].buttons.firstMatch.tap()
        screen.tap("New game")
        XCTAssertTrue(screen.app.navigationBars["New game"].waitForExistence(timeout: 10))
    }
}
