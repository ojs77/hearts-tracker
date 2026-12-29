import XCTest

/// The simulator build holds no sign-in settings, so the app sends nothing.
@MainActor
final class SyncScreenTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheGamesScreenSaysHowManyGamesWait() {
        let screen = AppScreen()
        screen.launch()
        screen.tap("New game")
        for player in ["Player A", "Player B", "Player C", "Player D"] {
            screen.type(player, into: "New player name")
            screen.tap("Add player")
        }
        screen.tap("Start game")
        screen.tap("Pause")

        screen.assertShown("1 game waiting to upload")
        screen.relaunch()
        screen.assertShown("1 game waiting to upload")
    }

    func testAGameOfAnotherPhoneIsShownButNotScored() {
        let screen = AppScreen()
        screen.launch(sample: "shared")

        screen.tap("View game")

        screen.assertShown("Another phone scores this game.")
        XCTAssertFalse(screen.app.buttons["hearts-5"].exists)
        XCTAssertFalse(screen.app.buttons["Pause"].exists)
    }
}
