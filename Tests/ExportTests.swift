import XCTest
import AppKit
import Carbon.HIToolbox
@testable import Voxprint_macOS

@MainActor
final class ExportTests: XCTestCase {
    /// Export: Markdown bolds speakers and lists action items, SRT has numbered timed cues.
    func testExportFormats() {
        var e = TranscriptionEntry(text: "You: send the budget\nThem: tomorrow morning", duration: 6, model: "tiny")
        e.summary = TranscriptSummary(summary: "Budget talk.", actionItems: ["Them: email the budget"])
        e.lines = [TimedLine(start: 0, end: 2.5, text: "send the budget", speaker: "You"),
                   TimedLine(start: 3, end: 61.25, text: "tomorrow morning", speaker: "Them")]
        let md = Exporter.markdown(e)
        XCTAssertTrue(md.contains("**You:** send the budget"))
        XCTAssertTrue(md.contains("- [ ] Them: email the budget"))
        let srt = Exporter.srt(e)
        XCTAssertTrue(srt.hasPrefix("1\n00:00:00,000 --> 00:00:02,500\nYou: send the budget"), srt)
        XCTAssertTrue(srt.contains("2\n00:00:03,000 --> 00:01:01,250\nThem: tomorrow morning"), srt)
        XCTAssertEqual(Exporter.stamp(3725.5), "01:02:05,500")
        // DOCX is a real zip Word can open: unzip must pass its CRC check and find the speaker line.
        let docx = FileManager.default.temporaryDirectory.appendingPathComponent("echo-test.docx")
        try? Exporter.docx(e).write(to: docx)
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-p", docx.path, "word/document.xml"]
        let pipe = Pipe(); unzip.standardOutput = pipe
        try? unzip.run(); unzip.waitUntilExit()
        XCTAssertEqual(unzip.terminationStatus, 0)
        // Cocoa's own Word reader opens it, with the speaker name in bold.
        let doc = try? NSAttributedString(data: Exporter.docx(e), options: [.documentType: NSAttributedString.DocumentType.officeOpenXML], documentAttributes: nil)
        XCTAssertTrue(doc?.string.contains("You: send the budget") == true, doc?.string ?? "unreadable")
        if let doc, case let r = (doc.string as NSString).range(of: "You:"), r.location != NSNotFound {
            XCTAssertTrue((doc.attribute(.font, at: r.location, effectiveRange: nil) as? NSFont)?.fontDescriptor.symbolicTraits.contains(.bold) == true)
        }
        XCTAssertTrue(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).contains("<w:b/></w:rPr><w:t xml:space=\"preserve\">You: </w:t>"))
    }

    /// The save panel starts with the transcript's title when it has one, else "Echo" and the day it was made.
    /// Either way the name holds nothing a Mac, a PC or a shared drive would refuse.
    func testExportFileName() {
        var e = TranscriptionEntry(text: "hello", duration: 1, model: "tiny")
        let dated = Exporter.fileName(e, as: .text)
        XCTAssertTrue(dated.hasPrefix("Echo ") && dated.hasSuffix(".txt"), dated)
        XCTAssertGreaterThan(dated.count, "Echo .txt".count, "the date is in it")
        XCTAssertNil(dated.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\:")), dated)
        e.title = "Ward interview 3"
        XCTAssertEqual(Exporter.fileName(e, as: .text), "Ward interview 3.txt")
        XCTAssertEqual(Exporter.fileName(e, as: .markdown), "Ward interview 3.md")
        XCTAssertEqual(Exporter.fileName(e, as: .subtitles), "Ward interview 3.srt")
        XCTAssertEqual(Exporter.fileName(e, as: .word), "Ward interview 3.docx")
        e.title = "Nights: ward 4/5\\6, who said \"no\"?"
        XCTAssertEqual(Exporter.fileName(e, as: .word), "Nights ward 4 5 6, who said no.docx")
        e.title = ".hidden"
        XCTAssertEqual(Exporter.fileName(e, as: .text), "hidden.txt")
        e.title = " ./: "
        XCTAssertEqual(Exporter.fileName(e, as: .text), dated, "nothing left to name it by")
        e.title = String(repeating: "a long title ", count: 40)
        let long = Exporter.fileName(e, as: .word)
        XCTAssertLessThanOrEqual(long.utf8.count, 255, "a longer name does not save")
        XCTAssertTrue(long.hasPrefix("a long title a long title") && long.hasSuffix(".docx"), long)
        XCTAssertFalse(long.contains(" .docx"), long)
    }

    /// The Mac hot key registers at launch and a real Carbon hot-key event reaches Echo. The recorder is swapped out so the mic stays off.
    func testDictationHotKey() {
        XCTAssertEqual(HotKey.status, noErr, "Control-Shift-Space is held by another app")
        let fired = expectation(description: "hot key")
        let original = HotKey.onPress
        HotKey.onPress = { fired.fulfill() }
        defer { HotKey.onPress = original }
        var event: EventRef?
        XCTAssertEqual(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, EventAttributes(kEventAttributeNone), &event), noErr)
        XCTAssertEqual(SendEventToEventTarget(event, GetApplicationEventTarget()), noErr)
        wait(for: [fired], timeout: 2)
    }
}
