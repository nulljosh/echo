import XCTest

/// The Echo Pro screen with the plans from App Store Connect; the picture is also the App Review image.
@MainActor
final class PaywallTests: XCTestCase {
    func testPaywallShowsPlansTrialAndRestore() throws {
        let app = XCUIApplication()
        app.launchArguments += ["UITEST_PAYWALL"]
        app.launch()
        // One whole snapshot every few seconds: a live query times out on a slow CI simulator.
        var screen = ""
        for _ in 0..<12 where !screen.contains("14.99") {
            sleep(8)
            if let now = try? app.snapshot() { screen = labels(in: now).joined(separator: " | ") }
        }
        sleep(4)   // the plans fade in

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "paywall"
        shot.lifetime = .keepAlways
        add(shot)
        for (what, pattern) in [("yearly price", "14\\.99"), ("title", "Echo Pro"), ("monthly price", "[^0-9]1\\.99"), ("3-day trial", "(3|three)[ -]?days?"), ("restore", "restore")] {
            XCTAssertNotNil(screen.range(of: pattern, options: [.regularExpression, .caseInsensitive]), "\(what) missing from: \(screen)")
        }
    }

    private func labels(in element: XCUIElementSnapshot) -> [String] {
        (element.label.isEmpty ? [] : [element.label]) + element.children.flatMap { labels(in: $0) }
    }
}
