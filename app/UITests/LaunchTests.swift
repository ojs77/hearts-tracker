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

        let shot = app.screenshot()
        XCTAssertEqual(shot.image.averageBrightness < 0.5, appearance == .dark, "wrong appearance")
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension UIImage {
    /// 0 is black and 1 is white: the whole image drawn into one grey pixel.
    var averageBrightness: CGFloat {
        var pixel: UInt8 = 0
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        context?.interpolationQuality = .medium
        context?.draw(cgImage!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return CGFloat(pixel) / 255
    }
}
