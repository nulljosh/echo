import XCTest

/// The Echo Pro screen with the plans Apple serves. Buying is tested in StoreTests.
@MainActor
final class PaywallTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws { continueAfterFailure = false }

    /// The picture is also the App Review image: look at it first. Apple can take a day to show a new trial, so
    /// StoreTests checks the three days, not this.
    func testPaywallShowsPlansAndRestore() {
        open("UITEST_PAYWALL")
        let screen = waitFor("14.99")
        sleep(4)   // the plans fade in
        picture("paywall")
        for (what, pattern) in [("yearly price", "14\\.99"), ("title", "Echo Pro"), ("monthly price", "[^0-9]1\\.99"), ("restore", "restore")] {
            XCTAssertNotNil(screen.range(of: pattern, options: [.regularExpression, .caseInsensitive]), "\(what) missing from: \(screen)")
        }
    }

    /// The plans once closed themselves a second after opening.
    func testPlansOpenFromSettingsAndStayOpen() {
        openSettings()
        waitFor("Get Echo Pro")
        app.buttons["get-pro"].tap()
        waitFor("14.99")
        sleep(5)
        waitFor("14.99")
        picture("from settings")
    }

    private func open(_ argument: String) {
        app.terminate()
        app.launchArguments = [argument]
        app.launch()
    }

    private func openSettings() {
        open("UITEST_FINISHED")
        let settings = app.buttons["settings-button"]
        XCTAssertTrue(settings.waitForExistence(timeout: 60), "no Settings button")
        settings.tap()
    }

    /// One whole snapshot every few seconds: a live query times out on a slow CI simulator.
    @discardableResult
    private func waitFor(_ text: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        var screen = ""
        for _ in 0..<15 {
            sleep(3)
            if let now = try? app.snapshot() { screen = labels(in: now).joined(separator: " | ") }
            if screen.contains(text) { return screen }
        }
        picture("missing")
        XCTFail("\(text) missing from: \(screen)", file: file, line: line)
        return screen
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func labels(in element: XCUIElementSnapshot) -> [String] {
        (element.label.isEmpty ? [] : [element.label]) + element.children.flatMap { labels(in: $0) }
    }
}
