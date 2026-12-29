import Foundation

/// When Echo asks for an App Store rating: after it has worked a few times, once per version, never during work.
/// Apple shows its own sheet at most three times a year and people can switch it off in Settings.
enum RatingPrompt {
    /// Finished transcripts before the first ask. One could be a try-out; three means it is being used.
    static let wins = 3
    static let askedKey = "echo.ratingAskedVersion"

    static func shouldAsk(transcripts: Int, askedVersion: String?, version: String, arguments: [String] = CommandLine.arguments) -> Bool {
        guard transcripts >= wins, askedVersion != version else { return false }
        // never in tests, screenshots or promo footage
        return !arguments.contains { $0.hasPrefix("UITEST_") || $0.hasPrefix("-UITEST_") || $0 == "-ECHO_DEMO" }
    }

    /// Counts only transcripts with words in them, so three empty recordings never earn an ask.
    static func transcripts(in entries: [TranscriptionEntry]) -> Int {
        entries.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }
}
