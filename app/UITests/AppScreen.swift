import XCTest

/// Drives the app in a test. Each test has its own data folder, so no test sees other data.
@MainActor
struct AppScreen {
    let app = XCUIApplication()
    private let folder: String

    init(folder: String = UUID().uuidString) {
        self.folder = folder
    }

    /// - Parameter sample: Data that the app writes into the folder before it starts.
    func launch(sample: String? = nil, textSize: String? = nil) {
        app.launchArguments = ["-uiTestFolder", folder]
        if let sample { app.launchArguments += ["-uiTestSample", sample] }
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launch()
        XCTAssertTrue(app.navigationBars["Games"].waitForExistence(timeout: 30))
    }

    func relaunch() {
        app.terminate()
        launch()
    }

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func tap(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[identifier].firstMatch
        XCTAssertTrue(
            button.waitForExistence(timeout: 10), "no button \(identifier)", file: file, line: line)
        button.tap()
    }

    func type(_ text: String, into identifier: String) {
        let field = app.textFields[identifier]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no field \(identifier)")
        field.tap()
        field.typeText(text)
    }

    func assertShown(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = app.staticTexts[text].firstMatch
        XCTAssertTrue(
            element.waitForExistence(timeout: 10), "\(text) is not shown", file: file, line: line)
    }

    /// The row of a player on the score screen, for example "This round 5, total 61, leading".
    func row(_ player: String) -> String {
        let row = app.buttons["Edit \(player)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no row for \(player)")
        return row.value as? String ?? ""
    }
}
