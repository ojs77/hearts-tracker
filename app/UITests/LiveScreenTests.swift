import XCTest

/// The live view of a game that another phone scores. The simulator build has no sign-in
/// settings, so nothing is sent and take-over asks for a sign-in.
@MainActor
final class LiveScreenTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAGameOfAnotherPhoneShowsItsRoundsAndOffersTakeOver() {
        let screen = AppScreen()
        screen.launch(sample: "shared")

        screen.tap("View game")

        screen.assertShown("Running total, lowest wins")
        screen.assertShown("Another phone scores this game.")
        let screenshot = XCTAttachment(screenshot: screen.app.screenshot())
        screenshot.name = "live-view"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        screen.tap("Take over scoring")

        screen.assertShown("Sign in to take over scoring.")
        XCTAssertFalse(screen.app.buttons["hearts-5"].exists)
    }
}
