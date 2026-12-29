import AVFoundation
import Foundation
import WhisperKit
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Files, clean up, summary and the history actions on screen.
@MainActor
extension TranscriptionEngine {
    func transcribeFile(url: URL) async {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        if selectedModel == AppleSpeech.modelID, let locale = await AppleSpeech.installedLocale(for: selectedLanguage) {
            await transcribeFileWithApple(url: url, locale: locale)
            return
        }
        guard let whisperKit, modelState == .ready else { return }

        isTranscribing = true
        transcribedText = ""
        fileProgress = 0
        defer { isTranscribing = false; fileProgress = 0 }

        let duration = (try? AVAudioFile(forReading: url))
            .map { Double($0.length) / $0.fileFormat.sampleRate } ?? 0

        do {
            let results = try await whisperKit.transcribe(
                audioPath: url.path,
                decodeOptions: decodingOptions(),
                callback: { [weak self] progress in
                    guard duration > 0 else { return true }
                    let elapsed = Double(progress.windowId + 1) * Double(Constants.defaultWindowSamples) / 16_000
                    Task { @MainActor in self?.fileProgress = min(0.98, elapsed / duration) }
                    return true
                }
            )
            let text = Glossary.apply(results.text(), words: customWords)
            transcribedText = text
            if !text.isEmpty {
                var entry = TranscriptionEntry(text: text, duration: duration, model: selectedModel)
                let lines = fileLines(results.flatMap(\.segments))
                entry.lines = lines.isEmpty ? nil : lines
                addEntry(entry)
            }
        } catch {
            transcribedText = "Transcription failed: \(error.localizedDescription)"
        }
    }

    func transcribeFileWithApple(url: URL, locale: Locale) async {
        isTranscribing = true
        transcribedText = ""
        defer { isTranscribing = false }
        let duration = (try? AVAudioFile(forReading: url)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 0
        do {
            let lines = try await AppleSpeech.transcribe(url: url, locale: locale)
            let text = lines.map(\.text).joined(separator: " ")
            transcribedText = text
            guard !text.isEmpty else { return }
            var entry = TranscriptionEntry(text: text, duration: duration, model: AppleSpeech.modelID)
            entry.lines = lines
            addEntry(entry)
        } catch {
            transcribedText = "Transcription failed: \(error.localizedDescription)"
        }
    }

    /// Tidies the current transcript on device and updates its history entry too.
    func cleanUp() async {
        let original = transcribedText
        guard !original.isEmpty, !isCleaning, !isRecording, !isTranscribing else { return }
        // Its entry by id, taken before the wait: history can grow meanwhile (a Watch recording lands at the top).
        let id = currentIndex.map { entries[$0].id }
        isCleaning = true
        defer { isCleaning = false }
        guard let cleaned = try? await Cleanup.clean(original), cleaned != original else { return }
        transcribedText = cleaned
        if let id, let i = entries.firstIndex(where: { $0.id == id }) {
            entries[i].text = cleaned  // same entry, same date
            saveHistory()
        }
    }

    /// Summary and action items for the transcript on screen, on device. Saved with its history entry.
    func summarize() async {
        let text = transcribedText
        guard !text.isEmpty, !isSummarizing, !isRecording, !isTranscribing else { return }
        let saved = currentIndex.map { entries[$0] }
        if let summary = saved?.summary { self.summary = summary; return }
        isSummarizing = true
        defer { isSummarizing = false }
        guard let result = try? await Summarizer.summarize(text, notes: saved?.notes) else { return }
        summary = result
        if let id = saved?.id, let i = entries.firstIndex(where: { $0.id == id }) {
            entries[i].summary = result
            saveHistory()
        }
    }

    func copyToClipboard() {
        #if os(iOS)
        UIPasteboard.general.string = transcribedText
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(transcribedText, forType: .string)
        #endif
    }

    // MARK: - History

    /// Puts a transcript from History back on screen, so it can be shared, exported, cleaned up, summarized or have its
    /// names hidden like a fresh one. Nothing is copied and nothing is added to history: the screen shows the saved
    /// entry, found again by its id, with its timed lines, summary, notes and title.
    /// False, and nothing changes, while `canOpen` is false or when the entry is no longer in history.
    @discardableResult
    func open(_ entry: TranscriptionEntry) -> Bool {
        guard canOpen, let saved = entries.first(where: { $0.id == entry.id }), !saved.text.isEmpty else { return false }
        transcribedText = saved.text
        currentID = saved.id
        // The language badge belongs to the last recording, not to this transcript.
        detectedLanguage = nil
        isUnusualLanguage = false
        return true
    }

    /// Gives a transcript in History a title, or takes it off when the title is blank. Free, like the rest of History.
    func rename(_ entry: TranscriptionEntry, to title: String) {
        guard let i = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        let kept = TranscriptionEntry.title(from: title)
        guard entries[i].title != kept else { return }
        entries[i].title = kept
        saveHistory()
    }

    func deleteEntry(_ entry: TranscriptionEntry) {
        entries.removeAll { $0.id == entry.id }
        saveHistory()
    }
}
