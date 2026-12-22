import XCTest

@MainActor
final class StatisticsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheTabsLeadToTheLeaderboardAndThePlayerPages() {
        let screen = AppScreen()
        screen.launch(sample: "statistics")

        screen.tap("tab-leaderboard")
        XCTAssertTrue(screen.app.buttons["Open Player H"].waitForExistence(timeout: 10))
        screen.assertShown("Provisional")
        screen.tap("filter-players")
        screen.tap("6 players")
        XCTAssertTrue(screen.app.buttons["filter-players"].label.contains("6 players"))
        screen.tap("sort-Games")

        screen.tap("tab-players")
        screen.tap("Open Player A")
        XCTAssertTrue(screen.app.navigationBars["Player A"].waitForExistence(timeout: 10))
        screen.assertShown("Head to head")

        screen.app.navigationBars["Player A"].buttons.firstMatch.tap()
        screen.tap("tab-games")
        XCTAssertTrue(screen.app.buttons["New game"].waitForExistence(timeout: 10))
    }

    /// A UI test adds about a second to each tap, so the limit here is wide.
    /// The HeartsCore test measures the calculation itself.
    func testWithFiveHundredGamesThePagesOpenWithoutAWait() {
        let screen = AppScreen()
        screen.launch(sample: "large")
        XCTAssertTrue(screen.app.staticTexts["Finished"].waitForExistence(timeout: 120))

        var times: [String] = []
        func open(_ name: String, tapping button: String, until shown: XCUIElement) {
            let element = screen.app.buttons[button].firstMatch
            XCTAssertTrue(element.waitForExistence(timeout: 10), "no button \(button)")
            let start = Date()
            element.tap()
            XCTAssertTrue(shown.waitForExistence(timeout: 10), "\(name) did not open")
            let seconds = Date().timeIntervalSince(start)
            times.append("\(name): \(String(format: "%.2f", seconds)) s")
            XCTAssertLessThan(seconds, 4, "\(name) is slow")
        }

        open("Leaderboard", tapping: "tab-leaderboard", until: screen.app.buttons["Open Player A"])
        open("Player page", tapping: "Open Player A", until: screen.app.staticTexts["Head to head"])
        // Eight names with no figures: this time is mostly the cost of the test itself.
        open("Players list, for comparison", tapping: "tab-players", until: screen.app.navigationBars["Players"])

        let attachment = XCTAttachment(string: times.joined(separator: "\n"))
        attachment.name = "open-times"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
