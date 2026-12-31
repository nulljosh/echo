import XCTest
@testable import Voxprint_macOS

final class RatingPromptTests: XCTestCase {
    /// Asked on the third real transcript, once per version, and never while tests or footage run.
    func testWhenEchoAsksForARating() {
        XCTAssertFalse(RatingPrompt.shouldAsk(transcripts: 2, askedVersion: nil, version: "3.3.0", arguments: []))
        XCTAssertTrue(RatingPrompt.shouldAsk(transcripts: 3, askedVersion: nil, version: "3.3.0", arguments: []))
        XCTAssertFalse(RatingPrompt.shouldAsk(transcripts: 9, askedVersion: "3.3.0", version: "3.3.0", arguments: []))
        XCTAssertTrue(RatingPrompt.shouldAsk(transcripts: 9, askedVersion: "3.2.0", version: "3.3.0", arguments: []))
        XCTAssertFalse(RatingPrompt.shouldAsk(transcripts: 9, askedVersion: nil, version: "3.3.0", arguments: ["UITEST_HISTORY"]))
        XCTAssertFalse(RatingPrompt.shouldAsk(transcripts: 9, askedVersion: nil, version: "3.3.0", arguments: ["-ECHO_DEMO"]))
    }

    func testEmptyRecordingsDoNotCount() {
        let entries = [
            TranscriptionEntry(text: "Call the dentist.", duration: 2, model: "tiny"),
            TranscriptionEntry(text: "  \n", duration: 1, model: "tiny"),
            TranscriptionEntry(text: "", duration: 1, model: "tiny"),
        ]
        XCTAssertEqual(RatingPrompt.transcripts(in: entries), 1)
    }
}
