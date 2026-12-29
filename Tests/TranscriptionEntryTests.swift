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

    /// History saved before titles has no such field, and the oldest has no summary, lines or notes either.
    /// Both must still open, or an update would set everyone's history aside as unreadable.
    func testOldHistoryStillDecodes() throws {
        let saved = """
        [{"id":"0E8F1C3A-5B7D-4E21-9A6C-2F4B8D1E7A90","text":"Pick up oat milk.","date":786000000,"duration":12.5,"model":"openai_whisper-tiny"},
         {"id":"7C2D9B14-3E6F-4A85-B1D0-9E5A6C3F2B47","text":"You: hello\\nThem: hi","date":788000000.25,"duration":754,"model":"auto",
          "summary":{"summary":"A greeting.","actionItems":["You: call back"]},
          "lines":[{"start":0,"end":1.5,"text":"hello","speaker":"You"},{"start":1.5,"end":2,"text":"hi"}],
          "notes":"ask about Friday"}]
        """
        let entries = try JSONDecoder().decode([TranscriptionEntry].self, from: Data(saved.utf8))
        XCTAssertEqual(entries.count, 2)
        let first = entries[0], second = entries[1]
        XCTAssertEqual(first.id.uuidString, "0E8F1C3A-5B7D-4E21-9A6C-2F4B8D1E7A90")
        XCTAssertEqual(first.text, "Pick up oat milk.")
        XCTAssertEqual(first.date, Date(timeIntervalSinceReferenceDate: 786_000_000))
        XCTAssertEqual(first.duration, 12.5)
        XCTAssertEqual(first.model, "openai_whisper-tiny")
        XCTAssertNil(first.summary)
        XCTAssertNil(first.lines)
        XCTAssertNil(first.notes)
        XCTAssertNil(first.title)
        XCTAssertEqual(second.text, "You: hello\nThem: hi")
        XCTAssertEqual(second.summary, TranscriptSummary(summary: "A greeting.", actionItems: ["You: call back"]))
        XCTAssertEqual(second.lines, [TimedLine(start: 0, end: 1.5, text: "hello", speaker: "You"), TimedLine(start: 1.5, end: 2, text: "hi", speaker: nil)])
        XCTAssertEqual(second.notes, "ask about Friday")
        XCTAssertNil(second.title)
        // Saved again untouched, it has no title field, so nothing changes for an entry nobody named.
        let again = String(decoding: try JSONEncoder().encode(entries), as: UTF8.self)
        XCTAssertFalse(again.contains("title"), again)
    }

    /// A title is one line with no spaces at the ends, is saved with the entry and is found by search.
    func testTitle() throws {
        XCTAssertNil(TranscriptionEntry.title(from: "  \n "))
        XCTAssertEqual(TranscriptionEntry.title(from: "  Ward\n interview   3 "), "Ward interview 3")
        var e = TranscriptionEntry(text: "We talked about the rota", duration: 3, model: "tiny")
        XCTAssertNil(e.title)
        e.title = TranscriptionEntry.title(from: "Ward interview 3")
        let d = try JSONDecoder().decode(TranscriptionEntry.self, from: JSONEncoder().encode(e))
        XCTAssertEqual(d.title, "Ward interview 3")
        XCTAssertEqual(d.id, e.id)
        XCTAssertTrue(HistoryView.matches(d, "ward rota"), "search reads the title too")
        XCTAssertTrue(HistoryView.matches(d, "INTERVIEW"))
        XCTAssertFalse(HistoryView.matches(d, "ward monday"))
    }
}
