import XCTest
import WhisperKit
@testable import Voxprint_macOS

/// History: a saved transcript opens back onto the screen as itself, can be given a title, and a file brought in after
/// a meeting takes nothing from that meeting.
@MainActor
final class HistoryTests: XCTestCase {
    private struct WouldWriteRealHistory: Error {}

    override func setUp() async throws {
        // These tests save history. That has to be the test file, never the transcripts kept on this Mac.
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if TranscriptionEngine.historyURL.deletingLastPathComponent().standardizedFileURL.path == documents.standardizedFileURL.path {
            throw WouldWriteRealHistory()
        }
    }

    /// Yesterday's interview with everything an entry can carry, under a newer entry that says the very same words.
    private func history() -> (engine: TranscriptionEngine, old: TranscriptionEntry, new: TranscriptionEntry) {
        let engine = TranscriptionEngine()
        var old = TranscriptionEntry(text: "You: How long were you on nights?\nThem: Two years.", duration: 1800, model: "small")
        old.lines = [TimedLine(start: 0, end: 2, text: "How long were you on nights?", speaker: "You"),
                     TimedLine(start: 2, end: 3.5, text: "Two years.", speaker: "Them")]
        old.summary = TranscriptSummary(summary: "Two years on nights.", actionItems: ["You: send the consent form"])
        old.notes = "ask about the rota"
        let new = TranscriptionEntry(text: old.text, duration: 4, model: "tiny")
        engine.entries = [new, old]
        engine.transcribedText = ""
        return (engine, old, new)
    }

    /// Opening puts the saved entry itself on screen: nothing is added to history, and its timed lines, summary and
    /// notes come with it into every export.
    func testOpenPutsTheSavedTranscriptBackOnScreen() throws {
        let (engine, old, new) = history()
        XCTAssertNil(engine.currentEntry, "nothing on screen yet")
        XCTAssertTrue(engine.canOpen)
        XCTAssertTrue(engine.open(old))
        XCTAssertEqual(engine.transcribedText, old.text)
        XCTAssertEqual(engine.entries.map(\.id), [new.id, old.id], "history is as it was: nothing added, nothing moved")

        let current = try XCTUnwrap(engine.currentEntry)
        XCTAssertEqual(current.id, old.id, "the entry that was opened, not the newer one with the same words")
        XCTAssertEqual(current.date, old.date)
        XCTAssertEqual(current.duration, 1800)
        XCTAssertEqual(current.lines, old.lines)
        XCTAssertEqual(current.summary, old.summary)
        XCTAssertEqual(current.notes, "ask about the rota")
        XCTAssertTrue(Exporter.srt(current).hasPrefix("1\n00:00:00,000 --> 00:00:02,000\nYou: How long were you on nights?"), Exporter.srt(current))
        XCTAssertTrue(Exporter.markdown(current).contains("- [ ] You: send the consent form"))
        XCTAssertTrue(String(decoding: Exporter.docx(current), as: UTF8.self).contains("Two years on nights."))

        XCTAssertTrue(engine.open(new), "and the newer one, when that is the one asked for")
        XCTAssertEqual(engine.currentEntry?.id, new.id)
        XCTAssertNil(engine.currentEntry?.summary)
    }

    /// The badge for an unusual language belongs to the last recording. It does not stay up over an older transcript.
    func testOpenClearsTheLastRecordingsLanguageBadge() {
        let (engine, old, _) = history()
        engine.detectedLanguage = "cy"
        engine.isUnusualLanguage = true
        XCTAssertTrue(engine.open(old))
        XCTAssertNil(engine.detectedLanguage)
        XCTAssertFalse(engine.isUnusualLanguage)
    }

    /// Nothing opens over a recording, a file being transcribed, or Clean Up and Summarize at work, and nothing opens
    /// that is no longer in history. The screen stays as it was.
    func testNothingOpensOverWorkOnScreen() {
        let (engine, old, _) = history()
        engine.transcribedText = "words being heard"
        func refused(_ why: String, line: UInt = #line) {
            XCTAssertFalse(engine.canOpen, why, line: line)
            XCTAssertFalse(engine.open(old), why, line: line)
            XCTAssertEqual(engine.transcribedText, "words being heard", why, line: line)
        }
        engine.isRecording = true; refused("recording"); engine.isRecording = false
        engine.isTranscribing = true; refused("transcribing"); engine.isTranscribing = false
        engine.finishing = 1; refused("the last pass after Stop"); engine.finishing = 0
        engine.isCleaning = true; refused("Clean Up"); engine.isCleaning = false
        engine.isSummarizing = true; refused("Summarize"); engine.isSummarizing = false

        XCTAssertTrue(engine.canOpen)
        let gone = TranscriptionEntry(text: "deleted a while ago", duration: 1, model: "tiny")
        XCTAssertFalse(engine.open(gone), "not in history")
        XCTAssertEqual(engine.transcribedText, "words being heard")
        XCTAssertTrue(engine.open(old))
        XCTAssertEqual(engine.transcribedText, old.text)
    }

    /// After Stop, `isRecording` is false at once, but the last pass still owns the screen and saves what it says as a
    /// new entry. An old transcript opened in that gap would be saved a second time, so it has to wait.
    func testNothingOpensUntilStopIsDone() async {
        final class Gate { var open: CheckedContinuation<Void, Never>? }
        let (engine, old, _) = history()
        let gate = Gate()
        engine.isRecording = true
        // A live pass still in flight when Stop is pressed. Stop waits for it, as it does for a real one.
        engine.recordingTask = Task { await withCheckedContinuation { gate.open = $0 } }
        let stop = Task { await engine.stopRecording() }
        var turns = 0 // counted, so a stop that never says it is at work fails here and does not hang the run
        while gate.open == nil || engine.finishing == 0, turns < 100_000 {
            await Task.yield()
            turns += 1
        }

        XCTAssertFalse(engine.isRecording, "Stop was pressed")
        XCTAssertFalse(engine.canOpen)
        XCTAssertFalse(engine.open(old), "the stop is still at work")
        XCTAssertEqual(engine.transcribedText, "")

        gate.open?.resume()
        await stop.value
        XCTAssertEqual(engine.finishing, 0)
        XCTAssertEqual(engine.entries.count, 2, "nothing was said, and nothing old was saved again")
        XCTAssertTrue(engine.open(old))
    }

    /// A new transcript is the one on screen from then on, even when it says what the opened one said.
    func testANewTranscriptTakesTheScreenBack() {
        let (engine, old, _) = history()
        XCTAssertTrue(engine.open(old))
        var again = TranscriptionEntry(text: old.text, duration: 5, model: "tiny")
        again.lines = [TimedLine(start: 0, end: 5, text: "said again", speaker: nil)]
        engine.transcribedText = again.text
        engine.addEntry(again)
        XCTAssertEqual(engine.entries.count, 3)
        XCTAssertEqual(engine.currentEntry?.id, again.id)
        XCTAssertEqual(engine.currentEntry?.lines, again.lines)
        XCTAssertNil(engine.currentEntry?.summary)

        // Deleted from History while still on screen: the words stay, as a transcript that was never saved.
        let once = TranscriptionEntry(text: "said once", duration: 2, model: "tiny")
        engine.transcribedText = once.text
        engine.addEntry(once)
        XCTAssertEqual(engine.currentEntry?.id, once.id)
        engine.deleteEntry(once)
        XCTAssertNil(engine.currentIndex)
        XCTAssertEqual(engine.currentEntry?.text, "said once")
        XCTAssertEqual(engine.entries.count, 3)
    }

    /// Rename gives one entry a title, a blank one takes it off, and it is saved with the rest of history.
    func testRename() throws {
        let (engine, old, new) = history()
        engine.rename(old, to: "  Ward interview 3\n")
        XCTAssertEqual(engine.entries.map(\.title), [nil, "Ward interview 3"])
        XCTAssertEqual(engine.entries.map(\.id), [new.id, old.id])
        XCTAssertEqual(engine.entries[1].lines, old.lines, "nothing else about the entry changes")
        XCTAssertEqual(engine.entries[1].date, old.date)

        XCTAssertTrue(engine.open(old))
        let current = try XCTUnwrap(engine.currentEntry)
        XCTAssertEqual(current.title, "Ward interview 3")
        XCTAssertEqual(Exporter.fileName(current, as: .word), "Ward interview 3.docx")

        // What is on disk is what the next launch reads.
        TranscriptionEngine.saveQueue.sync {}
        let saved = try JSONDecoder().decode([TranscriptionEntry].self, from: Data(contentsOf: TranscriptionEngine.historyURL))
        XCTAssertEqual(saved.map(\.title), [nil, "Ward interview 3"])
        XCTAssertEqual(saved.map(\.id), [new.id, old.id])

        engine.rename(old, to: "   ")
        XCTAssertEqual(engine.entries.map(\.title), [nil, nil], "a blank title takes it off")
        let gone = TranscriptionEntry(text: "deleted a while ago", duration: 1, model: "tiny")
        engine.rename(gone, to: "No such entry")
        XCTAssertEqual(engine.entries.map(\.id), [new.id, old.id])
    }

    /// The bug: a Mac meeting leaves its loudness frames behind, and an audio file brought in afterwards had its
    /// subtitle lines labelled You or Them from them. A meeting's own lines are still labelled.
    func testFileLinesTakeNoSpeakerFromTheLastMeeting() {
        let engine = TranscriptionEngine()
        // Ten seconds of frames with the mic loud and the call silent, as a meeting leaves them.
        engine.bufferLock.withLock { engine.speakerFrames = Array(repeating: (mic: 0.2, system: 0), count: 100) }
        let heard = [TranscriptionSegment(start: 1, end: 3, text: " Hello there."), TranscriptionSegment(start: 3, end: 6, text: " This is a voice memo.")]

        XCTAssertEqual(engine.timedLines(heard, offset: 0).map(\.speaker), ["You", "You"], "what the same frames say about a meeting's lines")
        let lines = engine.fileLines(heard)
        XCTAssertEqual(lines.map(\.text), ["Hello there.", "This is a voice memo."])
        XCTAssertEqual(lines.map(\.start), [1, 3])
        XCTAssertEqual(lines.map(\.end), [3, 6])
        XCTAssertEqual(lines.map(\.speaker), [nil, nil])

        var entry = TranscriptionEntry(text: "Hello there. This is a voice memo.", duration: 6, model: "tiny")
        entry.lines = lines
        XCTAssertFalse(Exporter.srt(entry).contains("You:") || Exporter.srt(entry).contains("Them:"), Exporter.srt(entry))
        XCTAssertEqual(engine.speakerFrames.count, 100, "a meeting still being recorded keeps its frames")
    }
}
