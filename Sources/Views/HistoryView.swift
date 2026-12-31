import SwiftUI

struct HistoryView: View {
    let entries: [TranscriptionEntry]
    /// False while a recording, a file or other work holds the screen. Open is greyed out until it is done.
    let canOpen: Bool
    /// Puts the entry back on screen as the transcript, where Share, Export and More work on it.
    let onOpen: (TranscriptionEntry) -> Void
    /// Gives the entry a title. A blank one takes the title off.
    let onRename: (TranscriptionEntry, String) -> Void
    let onDelete: (TranscriptionEntry) -> Void
    @ObservedObject var speech: SpeechManager
    @State private var query = ""
    /// The entry being renamed, and the title typed for it so far.
    @State private var renaming: TranscriptionEntry? = nil
    @State private var typedTitle = ""

    /// Every word of the search must appear in the transcript, its title, its rough notes or its summary. Case and accents don't matter.
    static func matches(_ entry: TranscriptionEntry, _ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let summary = entry.summary.map { $0.summary + " " + $0.actionItems.joined(separator: " ") }
        let parts: [String?] = [entry.title, entry.text, entry.notes, summary]
        let haystack = parts.compactMap { $0 }.joined(separator: " ")
        return words.allSatisfy { haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    private var shown: [TranscriptionEntry] { entries.filter { Self.matches($0, query) } }

    #if os(macOS)
    private let searchPlacement = SearchFieldPlacement.sidebar
    #else
    private let searchPlacement = SearchFieldPlacement.automatic
    #endif

    var body: some View {
        List {
            ForEach(shown) { entry in
                HistoryRow(
                    entry: entry,
                    speech: speech,
                    canOpen: canOpen,
                    onOpen: { onOpen(entry) },
                    onRename: {
                        typedTitle = entry.title ?? ""
                        renaming = entry
                    },
                    onDelete: { onDelete(entry) }
                )
            }
            .onDelete { indexSet in
                let rows = shown
                indexSet.map { rows[$0] }.forEach(onDelete)
            }
        }
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView("No Transcriptions", systemImage: "waveform", description: Text("Everything you record shows up here."))
            } else if shown.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .searchable(text: $query, placement: searchPlacement, prompt: "Search everything said")
        // One alert for the whole list: one on each row would be lost when the list reuses the row.
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { entry in
            TextField("Title", text: $typedTitle)
            Button("Save") { onRename(entry, typedTitle) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The title shows in History and names the file when you export. Leave it blank to take it off.")
        }
    }
}

struct HistoryRow: View {
    let entry: TranscriptionEntry
    @ObservedObject var speech: SpeechManager
    let canOpen: Bool
    let onOpen: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .font(.echo(13, .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(entry.formattedDuration)
                    .font(.echo(13))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
            if let title = entry.title {
                Text(title)
                    .font(.echo(15, .semibold))
                    .lineLimit(expanded ? nil : 1)
            }
            Text(entry.text)
                .font(.echo(15))
                .lineLimit(expanded ? nil : 2)
            if expanded, let notes = entry.notes {
                Text("Your notes").font(.echo(13, .semibold)).foregroundStyle(.secondary).padding(.top, 4)
                Text(notes).font(.echo(15)).foregroundStyle(.secondary)
            }
            if expanded {
                // A style of their own: in a list row a plain button takes every tap on the row.
                HStack(spacing: 8) {
                    Button("Open", action: onOpen)
                        .disabled(!canOpen)
                        .accessibilityIdentifier("history-open")
                    Button("Rename", action: onRename)
                        .accessibilityIdentifier("history-rename")
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() } }
        .contextMenu {
            Button(action: onOpen) { Label("Open", systemImage: "doc.text") }
                .disabled(!canOpen)
            Button(action: onRename) { Label("Rename", systemImage: "pencil") }
            Divider()
            Button {
                speech.toggle(id: entry.id, text: entry.text, languageCode: nil)
            } label: {
                speech.speakingID == entry.id
                    ? Label("Stop Reading", systemImage: "stop")
                    : Label("Read Aloud", systemImage: "speaker.wave.2")
            }
            ShareLink("Share", item: entry.text)
            Divider()
            Button(role: .destructive, action: onDelete) { Label("Delete", systemImage: "trash") }
        }
    }
}
