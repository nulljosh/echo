import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// One-tap tidy-up of a transcript with Apple's on-device model. Nothing leaves the device.
/// Only offered where the system model exists and is ready (Apple Intelligence on, iOS or macOS 26+).
enum Cleanup {
    static let instructions = """
        You tidy dictated text. Fix punctuation, capitalization and grammar, and remove filler words \
        like um, uh, and you know. Keep the speaker's own words, meaning and language. Do not add, \
        summarize or answer anything. Reply with only the cleaned text.
        """

    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    static func clean(_ text: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            guard isAvailable else { return text }
            let session = LanguageModelSession(instructions: instructions)
            let reply = try await session.respond(to: text)
            let cleaned = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
            // A blank or runaway answer is worse than the original. Keep what was said.
            guard !cleaned.isEmpty, cleaned.count < text.count * 2 + 40 else { return text }
            return cleaned
        }
        #endif
        return text
    }
}

/// A short summary and the action items of a transcript.
struct TranscriptSummary: Codable, Equatable {
    var summary: String
    var actionItems: [String]
}

#if canImport(FoundationModels)
@available(iOS 26.0, macOS 26.0, *)
@Generable
private struct GeneratedNotes {
    @Guide(description: "Two or three plain sentences saying what was discussed or said. No preamble.")
    var summary: String
    @Guide(description: "Every task anyone commits to or is asked to do, e.g. 'I will email the budget tomorrow' or 'can you send me the report by Friday'. One short line each, starting with who if known. Empty only when nobody commits to or asks for anything.")
    var actionItems: [String]
}
#endif

/// Summary and action items with Apple's on-device model. Nothing leaves the device. Same availability as Cleanup.
enum Summarizer {
    static let instructions = """
        You read transcripts of speech and meetings. Summarize only what is in the transcript, in its language. \
        Never invent tasks, names or dates. Lines may start with You: or Them: to say who spoke. \
        Whenever someone says they will do something, or asks someone else to, that is an action item.
        """
    // ponytail: chars per chunk keeps each request well inside the on-device context window
    static let chunkChars = 6_000
    /// Rough notes go in with every chunk, so they are capped too. History keeps them whole.
    static let notesChars = 1_500

    /// What the model reads: the transcript, after the person's own rough notes when there are any.
    static func prompt(_ text: String, notes: String?) -> String {
        guard let notes, !notes.isEmpty else { return "Transcript:\n" + text }
        return """
            Rough notes the listener typed. They show what matters most, so build the summary around them and \
            use the transcript for the details:
            \(notes.prefix(notesChars))

            Transcript:
            \(text)
            """
    }

    static func summarize(_ text: String, notes: String? = nil) async throws -> TranscriptSummary? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            guard Cleanup.isAvailable, !text.isEmpty else { return nil }
            // Long transcripts: notes per chunk first, then one pass over the notes.
            var source = text
            if text.count > chunkChars {
                var parts: [String] = []
                var rest = Substring(text)
                while !rest.isEmpty {
                    let piece = rest.prefix(chunkChars)
                    rest = rest.dropFirst(piece.count)
                    let part = try await notesFor(String(piece), notes: notes)
                    parts.append(part.summary + (part.actionItems.isEmpty ? "" : " Tasks: " + part.actionItems.joined(separator: "; ")))
                }
                source = parts.joined(separator: "\n")
            }
            let final = try await notesFor(source, notes: notes)
            return TranscriptSummary(summary: final.summary.trimmingCharacters(in: .whitespacesAndNewlines),
                                     actionItems: final.actionItems.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
        }
        #endif
        return nil
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, macOS 26.0, *)
    private static func notesFor(_ text: String, notes: String?) async throws -> GeneratedNotes {
        let session = LanguageModelSession(instructions: instructions)
        // Temperature 0: the same transcript gives the same notes.
        return try await session.respond(to: prompt(text, notes: notes), generating: GeneratedNotes.self, options: GenerationOptions(temperature: 0)).content
    }
    #endif
}
