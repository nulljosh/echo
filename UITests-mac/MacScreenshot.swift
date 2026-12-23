import StoreKitTest
import XCTest

/// The Mac app as it really looks, for the App Store page, plus its plans. Sample text, the real windows.
/// Pictures are kept as attachments: `xcrun xcresulttool export attachments`.
@MainActor
final class MacScreenshot: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// A labelled meeting next to History, its summary, live recording, and Settings.
    func testCaptureMacScreenshot() throws {
        for theme in ["light", "dark"] {
            launch("UITEST_FINISHED", theme: theme)
            let sidebar = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch
            XCTAssertTrue(sidebar.waitForExistence(timeout: 30), "no sidebar button in: \(app.debugDescription)")
            sidebar.click()
            sleep(2)
            try picture("1-meeting-\(theme)")

            launch("UITEST_SUMMARY", theme: theme)
            try picture("2-summary-\(theme)")

            launch("UITEST_RECORDING", theme: theme)
            try picture("3-recording-\(theme)")

            launch("UITEST_FINISHED", theme: theme)
            openSettings()
            try picture("4-settings-\(theme)")
        }
    }

    /// The plans open from Settings on the Mac, with the price, the trial and Restore. The plans come from the
    /// .storekit file. What the sheet says is printed, since a runner's macOS can ignore a test store.
    func testPlansOpenOnTheMac() throws {
        let store = try SKTestSession(configurationFileNamed: "Echo")
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
        launch("UITEST_FINISHED", theme: "light")
        openSettings()
        let get = app.buttons["get-pro"].firstMatch
        XCTAssertTrue(get.waitForExistence(timeout: 30), "no Get Echo Pro in: \(app.debugDescription)")
        get.click()
        sleep(12)   // the plans load and fade in
        try picture("5-plans")
        let words = labels(in: try app.snapshot()).joined(separator: " | ")
        print("PLANS ON THE MAC: \(words)")
        for (what, pattern) in [("yearly plan", "Echo Pro Yearly"), ("monthly plan", "Echo Pro Monthly"), ("trial", "free"), ("restore", "restore"), ("terms", "terms"), ("privacy", "privacy")] {
            XCTAssertNotNil(words.range(of: pattern, options: [.regularExpression, .caseInsensitive]), "\(what) missing from: \(words)")
        }
    }

    private func launch(_ state: String, theme: String) {
        app.terminate()
        // The dash matters: on the Mac a bare word is taken as a document to open and no window shows.
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-app_theme", theme, "-\(state)"]
        app.launch()
        app.activate()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 60), "no window for \(state)")
        sleep(2)
        // 1080 x 700 points, so the picture needs no scaling on the store page.
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -2, dy: -2))
        let size = window.frame.size
        corner.click(forDuration: 0.3, thenDragTo: corner.withOffset(CGVector(dx: 1080 - size.width, dy: 700 - size.height)))
        sleep(2)
    }

    private func openSettings() {
        let settings = app.buttons["settings-button"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 30), "no Settings button in: \(app.debugDescription)")
        settings.click()
        sleep(3)
    }

    private func picture(_ name: String) throws {
        let window = app.windows.firstMatch
        print("PICTURE \(name) \(window.frame)")
        let shot = XCTAttachment(screenshot: window.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func labels(in element: XCUIElementSnapshot) -> [String] {
        let own = [element.label, element.title, element.value as? String ?? ""].filter { !$0.isEmpty }
        return own + element.children.flatMap { labels(in: $0) }
    }
}
