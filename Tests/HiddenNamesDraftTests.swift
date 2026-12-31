import XCTest
import AppKit
@testable import Voxprint_macOS

/// The Hide Names screen's own logic: the two lists, a name added by hand, what is read and what is saved, and the key.
@MainActor
final class HiddenNamesDraftTests: XCTestCase {
    private let interview = "I worked for Maria Lopez in Halifax. Maria's shifts were long. We flew from Muroc with Roxanah Yancey. "
        + "Lopez called me at 902-555-0142. Dolores cooked, and dolores drove. MARIA LOPEZ, it said on the door."

    /// What the search hands the screen, without Apple's model: the names it would know switched on, the second net's off.
    private func draft() -> HiddenNames.Draft {
        var entry = TranscriptionEntry(text: interview, duration: 9, model: "tiny")
        entry.summary = TranscriptSummary(summary: "Maria ran the ward in Halifax.", actionItems: ["Call Lopez"])
        entry.lines = [TimedLine(start: 0, end: 2, text: "I worked for Maria Lopez in Halifax.", speaker: "Them")]
        let found = HiddenNames.group([(.person, "Maria Lopez"), (.place, "Halifax"), (.person, "Maria"), (.contact, "902-555-0142")])
        return HiddenNames.Draft(entry, items: found + HiddenNames.maybes(in: HiddenNames.hide(found, in: entry.allText)))
    }

    /// Two lists: what was named is hidden, and what is only written like a name is offered and left alone.
    func testTwoLists() {
        let d = draft()
        XCTAssertEqual(d.found.map(\.names), [["Maria Lopez", "Maria", "Lopez"], ["Halifax"], ["902-555-0142"]])
        XCTAssertEqual(d.unsure.map(\.names), [["Muroc"], ["Roxanah Yancey"]])
        XCTAssertTrue(d.found.allSatisfy(\.isHidden))
        XCTAssertFalse(d.unsure.contains(where: \.isHidden))
        XCTAssertEqual(d.hiddenCount, 3)
        let text = d.text(as: .text)
        XCTAssertTrue(text.contains("from Muroc with Roxanah Yancey"), "the unsure ones stay until they are switched on")
        XCTAssertEqual(d.detail(d.items[0]), "Person \u{B7} also Maria, Lopez \u{B7} 3 times")
        XCTAssertEqual(d.detail(d.items[1]), "Place \u{B7} once")
        XCTAssertEqual(d.detail(d.items[3]), "once")
    }

    /// A name typed by hand is hidden in every spelling, and nobody is listed twice.
    func testAddingANameByHand() {
        var d = draft()
        XCTAssertFalse(d.add("  "))
        XCTAssertFalse(d.add("Santos"), "not in the transcript")
        XCTAssertFalse(d.add("Hal"), "whole words only")
        XCTAssertEqual(d.items.count, 5)

        XCTAssertTrue(d.add("roxanah yancey"), "on the unsure list already: switched on, not listed again")
        XCTAssertEqual(d.items.count, 5)
        XCTAssertTrue(d.unsure[1].isHidden)

        d.items[0].isHidden = false
        XCTAssertTrue(d.add("maria lopez"), "found already: switched back on, and the spelling in capitals joins her")
        XCTAssertEqual(d.items.count, 5)
        XCTAssertTrue(d.items[0].isHidden)
        XCTAssertEqual(d.items[0].names, ["Maria Lopez", "Maria", "Lopez", "MARIA LOPEZ"])
        XCTAssertEqual(d.detail(d.items[0]), "Person \u{B7} also Maria, Lopez, MARIA LOPEZ \u{B7} 4 times")

        XCTAssertTrue(d.add(" dolores "), "missed by both nets: a new person, in both spellings")
        XCTAssertEqual(d.found.last?.names, ["Dolores", "dolores"])
        XCTAssertEqual(d.found.last?.standIn, "Person 2")
        XCTAssertEqual(d.found.last?.isHidden, true)
        XCTAssertEqual(d.detail(d.items[5]), "Person \u{B7} also dolores \u{B7} 2 times")
        XCTAssertEqual(Set(d.items.map(\.id)).count, d.items.count, "one row each")

        for format in Exporter.Format.allCases {
            let text = d.text(as: format).lowercased()
            for name in ["maria", "lopez", "halifax", "roxanah", "yancey", "dolores", "0142"] {
                XCTAssertFalse(text.contains(name), "\(name) in \(format.rawValue)")
            }
        }
        XCTAssertTrue(d.text(as: .text).contains("from Muroc with [Name 2]"))
    }

    /// What is read is what is saved, in every format, with each stand-in marked and no hidden name left behind.
    func testPreviewIsTheExport() {
        var d = draft()
        d.items[0].standIn = "  the nurse "
        d.items[1].standIn = ""
        let standIns: Set = ["[the nurse]", "[removed]", "[Contact 1]"]
        for format in Exporter.Format.allCases {
            let pieces = d.pieces(as: format), text = d.text(as: format)
            XCTAssertEqual(pieces.map(\.text).joined(), text, format.rawValue)
            XCTAssertTrue(Set(pieces.filter(\.isStandIn).map(\.text)).isSubset(of: standIns), format.rawValue)
            XCTAssertFalse(pieces.contains { piece in !piece.isStandIn && standIns.contains { piece.text.contains($0) } }, format.rawValue)
            for name in ["Maria", "Lopez", "Halifax", "0142"] { XCTAssertFalse(text.contains(name), "\(name) in \(format.rawValue)") }
            XCTAssertEqual(d.data(as: format), Exporter.data(d.hidden, as: format), format.rawValue)
        }
        XCTAssertEqual(Set(d.pieces(as: .text).filter(\.isStandIn).map(\.text)), standIns)
        XCTAssertTrue(d.text(as: .text).hasPrefix("I worked for [the nurse] in [removed]. [the nurse]'s shifts were long."))
        XCTAssertTrue(d.text(as: .subtitles).contains("Them: I worked for [the nurse] in [removed]."))
        XCTAssertTrue(d.text(as: .markdown).contains("[the nurse] ran the ward in [removed]."))
        XCTAssertTrue(d.text(as: .markdown).contains("- [ ] Call [the nurse]"))
        // Word is a stored zip, so its words can be read straight from the bytes.
        let word = String(decoding: d.data(as: .word), as: UTF8.self)
        XCTAssertTrue(word.contains("I worked for [the nurse] in [removed]."), "Word has the stand-ins")
        XCTAssertFalse(word.contains("Maria") || word.contains("Halifax"), "Word has no hidden name")
        XCTAssertEqual(d.entry.text, interview, "the transcript in History stays as it was")
    }

    /// The key says who each stand-in is, written the way the transcript writes them, and is never inside an export.
    func testKey() {
        var d = draft()
        d.items[1].standIn = " "
        d.items[2].isHidden = false
        XCTAssertEqual(d.key, "Key to the stand-ins. Keep it apart from the transcript.\n\n[Person 1] = Maria Lopez, Maria, Lopez\n[removed] = Halifax\n")
        XCTAssertTrue(d.text(as: .text).contains("for [Person 1] in [removed]."))
        XCTAssertTrue(d.text(as: .text).contains("902-555-0142"), "switched off, so it is kept and left out of the key")
        for format in Exporter.Format.allCases {
            XCTAssertFalse(String(decoding: d.data(as: format), as: UTF8.self).contains("Key to the stand-ins"), format.rawValue)
        }
        XCTAssertTrue(d.fileName(for: .word).hasPrefix("Echo ") && d.fileName(for: .word).hasSuffix(" names hidden.docx"), d.fileName(for: .word))
        XCTAssertTrue(d.keyFileName.hasPrefix("Echo ") && d.keyFileName.hasSuffix(" key.txt"), d.keyFileName)
        XCTAssertNotEqual(d.fileName(for: .text), d.keyFileName)
    }

    /// A title is typed by the person and can hold a name, and nothing looks for names in it. So it never leaves with
    /// a hidden transcript: not in the copy the exports are made from, and not in either file name.
    func testTitleStaysBehind() {
        var entry = TranscriptionEntry(text: interview, duration: 9, model: "tiny")
        entry.title = "Maria Lopez, second interview"
        XCTAssertEqual(Exporter.fileName(entry, as: .word), "Maria Lopez, second interview.docx", "the plain export is named by it")
        let found = HiddenNames.group([(.person, "Maria Lopez"), (.place, "Halifax"), (.contact, "902-555-0142")])
        let d = HiddenNames.Draft(entry, items: found)
        XCTAssertNil(d.hidden.title)
        XCTAssertEqual(d.entry.title, "Maria Lopez, second interview", "the transcript in History keeps its title")
        for name in [d.fileName(for: .word), d.keyFileName] {
            XCTAssertTrue(name.hasPrefix("Echo "), name)
            XCTAssertFalse(name.contains("Maria") || name.contains("Lopez") || name.contains("interview"), name)
        }
        for format in Exporter.Format.allCases {
            XCTAssertFalse(String(decoding: d.data(as: format), as: UTF8.self).contains("second interview"), format.rawValue)
        }
    }

    /// Stand-ins are found whole, the longer one first, and a transcript with none comes back in one piece.
    func testMarking() {
        let pieces = HiddenNames.marking(["[A]", "[A B]", "[A]"], in: "[A B] met [A].")
        XCTAssertEqual(pieces.map(\.text), ["[A B]", " met ", "[A]", "."])
        XCTAssertEqual(pieces.map(\.isStandIn), [true, false, true, false])
        XCTAssertEqual(HiddenNames.marking([], in: "No names.").map(\.text), ["No names."])
        XCTAssertEqual(HiddenNames.marking(["[A]"], in: "No names.").map(\.isStandIn), [false])
    }

    /// The made-up interview behind the picture of the screen has something for both lists, and it hides cleanly.
    func testSampleInterview() {
        let found = HiddenNames.group([(.person, "Maria Lopez"), (.organization, "Lakeside Clinic"), (.place, "Halifax"), (.person, "Maria"),
                                       (.person, "Priya Patel"), (.person, "Lopez"), (.contact, "902-555-0142"), (.contact, "ward4@example.com")])
        let hidden = HiddenNames.hide(found, in: HiddenNames.sample)
        XCTAssertEqual(hidden, "I worked nights for [Person 1] at [Organization 1] in [Place 1]. [Person 1] ran the ward and [Person 2] did the rota. "
            + "When my shifts changed, [Person 1] called me at [Contact 1] and wrote from [Contact 2]. "
            + "After work most of us went to Dolly's on Barrington Street.")
        XCTAssertEqual(HiddenNames.maybes(in: hidden).map(\.names), [["Dolly"], ["Barrington Street"]])
    }

    /// The real search, with Apple's model and data detectors. Which names the model knows is Apple's business and
    /// changes between systems, so only the fixed parts are held to: the phone number and the email are found and
    /// hidden, nothing merely suspected is hidden unasked, and no row is listed twice.
    func testSearchOnTheSample() {
        let items = HiddenNames.find(in: HiddenNames.sample)
        print("Hide Names found on this system:", items.map { "\($0.kind.rawValue) \($0.names) \($0.isHidden ? "hidden" : "offered")" })
        XCTAssertTrue(items.contains { $0.isHidden && $0.names.contains("902-555-0142") }, "\(items)")
        XCTAssertTrue(items.contains { $0.isHidden && $0.names.contains("ward4@example.com") }, "\(items)")
        XCTAssertFalse(items.contains { $0.kind == .maybe && $0.isHidden })
        XCTAssertEqual(Set(items.map(\.id)).count, items.count, "one row each")
        let hidden = HiddenNames.hide(items, in: HiddenNames.sample)
        XCTAssertFalse(hidden.contains("0142") || hidden.contains("ward4@"), hidden)
    }

    /// Copy Key puts the key on the clipboard it is given, marked to stay on this Mac.
    func testKeyCopy() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        LocalClipboard.copy("[Person 1] = Maria Lopez", to: board)
        XCTAssertEqual(board.string(forType: .string), "[Person 1] = Maria Lopez")
    }
}
