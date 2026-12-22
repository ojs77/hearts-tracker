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
        screen.assertShown("Round 2")
        attach(screen, "rounds")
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
