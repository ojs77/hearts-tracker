import XCTest

/// The Mac job runs these tests once in light mode and once in dark mode.
@MainActor
final class ScreenshotTests: XCTestCase {
    private let largeText = "UICTContentSizeCategoryAccessibilityXL"

    override func setUp() {
        continueAfterFailure = false
    }

    func testGamesScreen() {
        let screen = AppScreen()
        screen.launch(sample: "history")
        screen.assertShown("4 players, 1 round")
        attach(screen, "games")
        screen.tap("New game")
        for player in ["Player A", "Player B", "Player C", "Player D"] {
            screen.tap(player)
        }
        attach(screen, "new-game")
    }

    func testGamesScreenWithLargeText() {
        let screen = AppScreen()
        screen.launch(sample: "history", textSize: largeText)
        attach(screen, "games-large-text")
    }

    func testScoreEntryWithFourPlayers() {
        assertScoreEntry(sample: "four", players: "ABCD", name: "entry-4")
    }

    func testScoreEntryWithSixPlayers() {
        assertScoreEntry(sample: "six", players: "ABCDEF", name: "entry-6")
    }

    func testScoreEntryWithFourPlayersAndLargeText() {
        assertScoreEntry(sample: "four", players: "ABCD", name: "entry-4-large-text", textSize: largeText)
    }

    func testScoreEntryWithSixPlayersAndLargeText() {
        assertScoreEntry(sample: "six", players: "ABCDEF", name: "entry-6-large-text", textSize: largeText)
    }

    func testRoundsAndResult() {
        let screen = AppScreen()
        screen.launch(sample: "finished")
        screen.tap("Player A won with 17")
        screen.assertShown("Player A wins with 17")
        attach(screen, "result")
        screen.tap("Rounds")
        XCTAssertTrue(screen.app.buttons["round-2"].waitForExistence(timeout: 10))
        attach(screen, "rounds")
    }

    func testStatisticsScreens() {
        let screen = AppScreen()
        screen.launch(sample: "statistics")
        screen.tap("tab-leaderboard")
        XCTAssertTrue(screen.app.buttons["Open Player A"].waitForExistence(timeout: 10))
        attach(screen, "leaderboard")
        screen.tap("tab-players")
        XCTAssertTrue(screen.app.buttons["Open Player A"].waitForExistence(timeout: 10))
        attach(screen, "players")
        screen.tap("Open Player A")
        screen.assertShown("Form, average of the last 10 games")
        attach(screen, "player")
        screen.app.swipeUp()
        screen.assertShown("Best game")
        attach(screen, "player-lower")
    }

    func testGameChart() {
        let screen = AppScreen()
        screen.launch(sample: "four")
        screen.tap("Continue scoring")
        screen.tap("Rounds")
        screen.assertShown("Running total, lowest wins")
        screen.assertShown("Bold shows who took the Queen of Spades.")
        attach(screen, "game-chart")
    }

    func testGameChartWithSixPlayers() {
        let screen = AppScreen()
        screen.launch(sample: "six")
        screen.tap("Continue scoring")
        screen.tap("Rounds")
        screen.assertShown("Running total, lowest wins")
        attach(screen, "game-chart-6")
    }

    /// Every total, the leader and the Save button are on screen without scrolling.
    private func assertScoreEntry(
        sample: String, players: String, name: String, textSize: String? = nil
    ) {
        let screen = AppScreen()
        screen.launch(sample: sample, textSize: textSize)
        screen.tap("Continue scoring")
        screen.tap("Queen, +13")
        screen.tap("hearts-5")
        for letter in players {
            XCTAssertTrue(screen.app.buttons["Edit Player \(letter)"].isHittable, "Player \(letter) is hidden")
        }
        XCTAssertTrue(screen.app.buttons["Save round"].isHittable)
        XCTAssertTrue(screen.app.buttons["hearts-0"].isHittable)
        XCTAssertTrue(screen.row("Player B").hasSuffix("leading"))
        attach(screen, name)
    }

    private func attach(_ screen: AppScreen, _ name: String) {
        let shot = screen.app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
