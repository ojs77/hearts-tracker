import XCTest

@MainActor
final class ScoringTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAFullGameFromNewPlayersToTheSharedResult() {
        let screen = AppScreen()
        screen.launch()
        screen.tap("New game")
        for player in ["Player A", "Player B", "Player C", "Player D"] {
            screen.type(player, into: "New player name")
            screen.tap("Add player")
        }
        screen.type("40", into: "Points to play to")
        screen.tap("Start game")

        screen.tap("Queen, +13")
        screen.tap("hearts-5")
        screen.tap("hearts-4")
        XCTAssertFalse(screen.app.buttons["hearts-5"].isEnabled, "an impossible number is not greyed out")
        screen.tap("hearts-3")
        screen.tap("Save round")

        XCTAssertTrue(screen.app.navigationBars["Round 2"].waitForExistence(timeout: 10))
        XCTAssertEqual(screen.row("Player A"), "This round none, total 18")
        XCTAssertEqual(screen.row("Player D"), "This round none, total 1, leading")

        screen.tap("Edit Player B")
        screen.tap("Shot the moon")
        screen.tap("Save round")

        screen.assertShown("Player B wins with 4")
        XCTAssertEqual(screen.row("Player B"), "This round none, total 4, winner")
        XCTAssertTrue(screen.app.buttons["Share result"].isHittable)

        screen.relaunch()
        screen.assertShown("Player B won with 4")
    }

    func testAPausedGameStaysWhileAnotherStartsAndCanBeEndedEarly() {
        let screen = AppScreen()
        screen.launch(sample: "four")
        screen.tap("Continue scoring")
        screen.tap("Pause")

        screen.tap("New game")
        for player in ["Player C", "Player D", "Player E", "Player F"] {
            screen.tap(player)
        }
        screen.tap("Start game")
        screen.tap("Pause")

        screen.relaunch()
        screen.tap("Resume Player A, Player B, Player C, Player D")
        XCTAssertEqual(screen.row("Player B"), "This round none, total 28, leading")

        screen.tap("Rounds")
        screen.tap("End game early")
        screen.tap("Count the result")
        screen.assertShown("Player B wins with 28")
    }

    func testAnEditThatRemovesTheResultAsksToReopenOrCount() {
        let screen = AppScreen()
        screen.launch(sample: "finished")
        screen.tap("Player A won with 17")
        screen.tap("Rounds")
        screen.tap("round-2")
        for player in ["Player B", "Player C", "Player D"] {
            screen.tap("Edit \(player)")
            screen.tap("hearts-3")
        }
        screen.tap("Save round")

        screen.assertShown("No player has reached 30 now.")
        XCTAssertTrue(screen.app.buttons["Count the result"].exists)
        screen.tap("Reopen the game")
        XCTAssertTrue(screen.app.buttons["End game early"].waitForExistence(timeout: 10))
    }

    func testADamagedGameFileIsShownAndKept() {
        let screen = AppScreen()
        screen.launch(sample: "damaged")
        screen.assertShown("1 file cannot be read")

        screen.relaunch()
        screen.assertShown("1 file cannot be read")
    }
}
