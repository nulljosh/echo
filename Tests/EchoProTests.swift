import XCTest
@testable import Voxprint_macOS

final class EchoProTests: XCTestCase {
    /// Everyone who had Echo before 3.2 keeps everything, whichever device they got it on. Nobody after that does.
    func testWhoHadEchoBefore() {
        // build numbers from iPhone, version numbers from the Mac, all really shipped
        for v in ["1", "8", "202607100408", "202611151831", "1.3.9", "1.4.1", "2.0.0", "3.0.1", "3.1.0"] {
            XCTAssertTrue(EchoPro.hadEchoBefore(v), v)
        }
        for v in ["202612181300", "202701020000", "3.2.0", "3.10.0", "4.0"] { XCTAssertFalse(EchoPro.hadEchoBefore(v), v) }
    }

    /// The build in the project has to be one that counts as new, or every buyer would look like an old one.
    func testThisBuildSellsPro() throws {
        let info = Bundle(for: TranscriptionEngine.self).infoDictionary ?? [:]
        for key in ["CFBundleVersion", "CFBundleShortVersionString"] {
            let v = try XCTUnwrap(info[key] as? String)
            XCTAssertFalse(EchoPro.hadEchoBefore(v), "\(key) \(v)")
        }
    }
}
