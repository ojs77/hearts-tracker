import XCTest

@MainActor
final class DataTestTests: XCTestCase {
    private let savedItems = ["note-value", "note-saved-at", "keychain-value", "keychain-saved-at"]

    override func setUp() {
        continueAfterFailure = false
    }

    func testTheSavedNoteAndKeychainValueAreStillShownAfterARelaunch() {
        let app = XCUIApplication()
        app.launch()
        openDataTest(in: app)

        let before = shownValues(in: app)
        app.buttons["Save both"].tap()
        let changed = NSPredicate { _, _ in
            MainActor.assumeIsolated {
                zip(self.shownValues(in: app), before).allSatisfy { $0 != $1 }
            }
        }
        wait(for: [XCTNSPredicateExpectation(predicate: changed, object: nil)], timeout: 10)
        let saved = shownValues(in: app)

        app.terminate()
        app.launch()
        openDataTest(in: app)

        XCTAssertEqual(shownValues(in: app), saved)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "data-test"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openDataTest(in app: XCUIApplication) {
        let button = app.navigationBars["Games"].buttons["Data test"]
        XCTAssertTrue(button.waitForExistence(timeout: 30), "no Data test button on the Games screen")
        button.tap()
        XCTAssertTrue(app.navigationBars["Data test"].waitForExistence(timeout: 10))
    }

    private func shownValues(in app: XCUIApplication) -> [String] {
        savedItems.map { identifier in
            let text = app.staticTexts[identifier]
            XCTAssertTrue(text.waitForExistence(timeout: 10), "\(identifier) is not shown")
            return text.label
        }
    }
}
