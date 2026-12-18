import StoreKitTest
import XCTest

/// Buys Echo Pro in the real app from Apple's local test store: no card, no Apple ID, nothing charged.
/// The plans come from Echo.storekit, so keep its price and trial the same as App Store Connect.
@MainActor
final class PaywallTests: XCTestCase {
    private var store: SKTestSession!
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        store = try SKTestSession(configurationFileNamed: "Echo")
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
    }

    /// The picture is also the App Review image.
    func testPaywallShowsPlansTrialAndRestore() {
        open("UITEST_PAYWALL")
        let screen = waitFor("14.99")
        sleep(4)   // the plans fade in
        picture("paywall")
        for (what, pattern) in [("yearly price", "14\\.99"), ("title", "Echo Pro"), ("monthly price", "[^0-9]1\\.99"), ("3-day trial", "(3|three)[ -]?days?"), ("restore", "restore")] {
            XCTAssertNotNil(screen.range(of: pattern, options: [.regularExpression, .caseInsensitive]), "\(what) missing from: \(screen)")
        }
    }

    /// Locked, buy, unlocked, still unlocked after a restart, locked again once the plan runs out.
    func testBuyUnlocksAndExpiryLocks() throws {
        openSettings()
        waitFor("Get Echo Pro")
        app.buttons["get-pro"].tap()
        waitFor("Try It Free")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Try It Free'")).firstMatch.tap()
        waitFor("You have Echo Pro")
        picture("bought")
        XCTAssertEqual(store.allTransactions().map(\.productIdentifier), ["com.nulljosh.echo.pro.yearly"])

        openSettings()
        waitFor("You have Echo Pro")

        try store.expireSubscription(productIdentifier: "com.nulljosh.echo.pro.yearly")
        openSettings()
        waitFor("Get Echo Pro")
        picture("expired")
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
