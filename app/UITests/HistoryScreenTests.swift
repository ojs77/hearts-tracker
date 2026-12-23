import XCTest

/// Corrections, delete and merge on the screens. The sample "server" answers the history requests.
@MainActor
final class HistoryScreenTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAFinishedGameIsCorrectedCountedAndDeleted() {
        let screen = AppScreen()
        screen.launch(sample: "server")
        screen.tap("Player A won with 17")
        screen.tap("Correct or delete game")

        screen.tap("correct-round-2")
        for player in ["Player B", "Player C", "Player D"] {
            screen.tap("Edit \(player)")
            screen.tap("hearts-3")
        }
        screen.tap("Save round")
        screen.assertShown("No player has reached 30 now.")
        screen.tap("Count the result")

        XCTAssertTrue(screen.app.buttons["Delete game"].waitForExistence(timeout: 10))
        screen.app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(screen.row("Player B"), "This round none, total 29")

        screen.tap("Correct or delete game")
        screen.tap("Delete game")
        screen.tap("Delete for everyone")

        screen.assertShown("No games yet")
    }

    func testAMergedPlayerIsListedOnceAndTheGameWithBothIsMarked() {
        let screen = AppScreen()
        screen.launch(sample: "merged")

        screen.assertShown("Player B and Player A are merged, but both played this game.", after: "Continue scoring")
        screen.tap("Pause")
        screen.tap("tab-players")

        XCTAssertTrue(screen.app.buttons["Open Player A"].waitForExistence(timeout: 10))
        XCTAssertFalse(screen.app.buttons["Open Player B"].exists)
    }
}

extension AppScreen {
    /// Taps a button and then expects the text.
    fileprivate func assertShown(_ text: String, after button: String) {
        tap(button)
        assertShown(text)
    }
}
