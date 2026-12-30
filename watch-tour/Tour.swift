// Throwaway, on the watch-proof branch only: tap through the watch app, one picture per step.
import XCTest

final class Tour: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private var step = 0

    @MainActor
    private func shot(_ name: String, after seconds: UInt32 = 2) {
        sleep(seconds)
        step += 1
        let file = String(format: "%@/%02d-%@.png", env["SHOTS"] ?? "/tmp", step, name)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
    }

    /// Tap if it is there; a missing control is reported at the end and the tour goes on.
    @MainActor
    private func tap(_ element: XCUIElement, _ what: String) {
        if element.waitForExistence(timeout: 10), element.isHittable { element.tap() } else { XCTFail("nothing to tap: \(what)") }
    }

    @MainActor
    func testTour() {
        continueAfterFailure = true
        let app = XCUIApplication()
        let name = env["APP"] ?? ""
        if name == "kernel" {
            app.launchArguments = ["-lines", "({title = Walden; text = \"I went to the woods because I wished to live deliberately.\";}, {title = Meditations; text = \"You have power over your mind, not outside events.\";})"]
        }
        if name == "patois" || name == "machaon" { app.launchArguments = ["-demo"] }
        app.launch()
        shot("open", after: name == "bugle" || name == "costanza" ? 15 : 5)

        switch name {
        case "airwell":
            tap(app.buttons["Start"], "Start")
            shot("inhale", after: 2)
            shot("hold", after: 3)
            shot("exhale", after: 4)
            tap(app.buttons["Stop"], "Stop")
            shot("stopped")
        case "bugle":
            app.swipeUp()
            shot("more")
            app.swipeDown()
            tap(app.cells.firstMatch, "first story")
            shot("story")
            app.swipeUp()
            shot("story-more")
        case "costanza":
            app.swipeUp()
            shot("more")
            app.swipeDown()
            tap(app.cells.firstMatch, "first poem")
            shot("poem")
            app.swipeUp()
            shot("poem-more")
        case "davey":
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()
            shot("placed")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.6)).tap()
            shot("placed-two")
            app.swipeUp()
            shot("palette")
            app.swipeUp()
            shot("palette-more")
        case "pan":
            for curve in 2...4 {
                app.swipeUp()
                shot("curve-\(curve)")
            }
        case "toroid":
            tap(app.buttons["Randomize"], "Randomize")
            shot("random")
            tap(app.buttons["Play"], "Play")
            shot("running", after: 2)
            shot("running-on", after: 2)
            tap(app.buttons["Pause"], "Pause")
            shot("paused")
        case "patois":
            app.swipeUp()
            shot("card")
            app.tap()
            shot("answer")
            app.tap()
            shot("next-card")
        case "coda":
            app.swipeUp()
            shot("answers")
            tap(app.buttons.firstMatch, "an answer")
            shot("answered", after: 3)
            app.swipeUp()
            app.swipeUp()
            shot("streak")
        case "machaon":
            app.swipeUp()
            shot("quick-log")
            tap(app.buttons.firstMatch, "a substance")
            shot("logged", after: 1)
            app.swipeUp()
            shot("history")
        case "kernel":
            app.tap()
            shot("next-line")
        default:
            app.swipeUp()
            shot("page-2")
            app.swipeUp()
            shot("page-3")
        }
    }
}
