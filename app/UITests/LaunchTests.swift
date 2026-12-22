import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheAppOpensOnTheGamesScreenInLightMode() {
        assertGamesScreen(appearance: .light, screenshot: "games-light")
    }

    func testTheAppOpensOnTheGamesScreenInDarkMode() {
        assertGamesScreen(appearance: .dark, screenshot: "games-dark")
    }

    private func assertGamesScreen(appearance: XCUIDevice.Appearance, screenshot name: String) {
        XCUIDevice.shared.appearance = appearance
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.navigationBars["Games"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["First to 100 points"].exists)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
