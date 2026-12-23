import XCTest
@testable import Voxprint_macOS

final class HiddenNamesTests: XCTestCase {
    private let interview = "I worked for Maria Lopez in Halifax. Maria's shifts were long, and annual leave was short. "
        + "Lopez called me at 902-555-0142, then wrote from nurse@example.com."

    private var heard: [HiddenNames.Item] {
        HiddenNames.group([(.person, "Maria Lopez"), (.place, "Halifax"), (.person, "Maria"), (.contact, "902-555-0142"), (.contact, "nurse@example.com")])
    }

    /// One person keeps one stand-in, however they are named, and nothing hidden is left behind.
    func testOnePersonOneStandIn() {
        XCTAssertEqual(HiddenNames.hide(heard, in: interview), "I worked for [Person 1] in [Place 1]. [Person 1]'s shifts were long, and annual leave was short. "
            + "[Person 1] called me at [Contact 1], then wrote from [Contact 2].")
        let two = HiddenNames.group([(.person, "Maria"), (.person, "Maria Lopez"), (.person, "Maria Santos"), (.person, "Dr. Santos")])
        XCTAssertEqual(two.map(\.names), [["Maria Lopez", "Maria", "Lopez"], ["Maria Santos", "Santos"]])
    }

    /// Whole words only, a switched off name stays, and a stand-in is never swapped again.
    func testHidesOnlyWhatItShould() {
        var items = HiddenNames.group([(.person, "Ann"), (.person, "Person")])
        XCTAssertEqual(HiddenNames.hide(items, in: "Ann read the Annual to Person."), "[Person 1] read the Annual to [Person 2].")
        items[0].isHidden = false
        XCTAssertEqual(HiddenNames.hide(items, in: "Ann read the Annual to Person."), "Ann read the Annual to [Person 2].")
        XCTAssertEqual(HiddenNames.hide([], in: "Ann"), "Ann")
    }

    /// Capitals the model said nothing about are offered, not hidden.
    func testSecondNet() {
        let maybes = HiddenNames.maybes(in: "We flew from Muroc on Monday with Roxanah Yancey.")
        XCTAssertEqual(maybes.map(\.names), [["Muroc"], ["Roxanah Yancey"]])
        XCTAssertFalse(maybes.contains(where: \.isHidden))
        XCTAssertEqual(HiddenNames.item(for: "muroc", in: "Muroc was dry.", after: [])?.names, ["Muroc"])
        XCTAssertNil(HiddenNames.item(for: "Halifax", in: "Muroc was dry.", after: []))
    }

    /// Summaries and subtitles carry names too, so every part of an export is covered.
    func testEveryPartOfAnExport() {
        var entry = TranscriptionEntry(text: interview, duration: 9, model: "tiny")
        entry.summary = TranscriptSummary(summary: "Maria ran the ward.", actionItems: ["Call Lopez"])
        entry.lines = [TimedLine(start: 0, end: 2, text: "I worked for Maria Lopez", speaker: "Them")]
        let hidden = entry.hiding(heard)
        for format in Exporter.Format.allCases {
            let text = Exporter.render(hidden, as: format)
            for name in ["Maria", "Lopez", "Halifax", "0142", "nurse@"] { XCTAssertFalse(text.contains(name), "\(name) in \(format.rawValue)") }
        }
        XCTAssertEqual(entry.text, interview, "the transcript in History stays as it was")
    }
}
