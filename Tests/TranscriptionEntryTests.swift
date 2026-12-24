import XCTest
@testable import Voxprint_macOS

final class TranscriptionEntryTests: XCTestCase {
    func testFormattedDuration() {
        XCTAssertEqual(TranscriptionEntry(text: "", duration: 42, model: "m").formattedDuration, "42s")
        XCTAssertEqual(TranscriptionEntry(text: "", duration: 125, model: "m").formattedDuration, "2m 5s")
    }

    func testCodableRoundTrip() throws {
        let e = TranscriptionEntry(text: "hi", duration: 3, model: "tiny")
        let d = try JSONDecoder().decode(TranscriptionEntry.self, from: JSONEncoder().encode(e))
        XCTAssertEqual(d.id, e.id)
        XCTAssertEqual(d.text, "hi")
        XCTAssertNil(d.notes)
    }

    /// Rough notes are saved with the entry, found by search and given to the summary.
    func testRoughNotes() throws {
        var e = TranscriptionEntry(text: "We talked about the launch", duration: 3, model: "tiny")
        XCTAssertEqual(Summarizer.prompt(e.text, notes: e.notes), "Transcript:\nWe talked about the launch")
        e.notes = "ask about pricing"
        let d = try JSONDecoder().decode(TranscriptionEntry.self, from: JSONEncoder().encode(e))
        XCTAssertEqual(d.notes, "ask about pricing")
        XCTAssertTrue(HistoryView.matches(d, "pricing launch"))
        let prompt = Summarizer.prompt(d.text, notes: d.notes)
        XCTAssertTrue(prompt.contains("ask about pricing"))
        XCTAssertTrue(prompt.hasSuffix("Transcript:\nWe talked about the launch"))
    }
}
