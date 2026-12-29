import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Hide Names: what Echo found in one transcript, a switch and a stand-in for each, the result to read, and two things
/// to save apart: the transcript with the names hidden, and the key that says who each stand-in is.
/// It all happens on the device. Echo can miss names, so the screen says to read the result before sharing it.
@MainActor
struct HideNamesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HiddenNames.Draft
    @State private var looking = true
    /// False when Apple's model has no names for the transcript's language, so they are added by hand.
    @State private var knowsLanguage = true
    /// The format shown in the preview is the one Export saves: what is read is what leaves.
    @State private var format = Exporter.Format.text
    /// The preview as drawn. It follows the switches a moment after the last change, off the main thread: an hour
    /// of speech is slow to search and lay out on every keystroke.
    @State private var shown: AttributedString
    @State private var outgoing: Outgoing?
    @State private var copied = false
    #if os(iOS)
    @State private var reading = false // the Preview tab
    #endif

    init(entry: TranscriptionEntry) {
        _draft = State(initialValue: HiddenNames.Draft(entry))
        _shown = State(initialValue: AttributedString(entry.text))
    }

    var body: some View {
        #if os(iOS)
        NavigationStack {
            page
                .navigationTitle("Hide Names")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #else
        page.frame(width: 760, height: 600)
        #endif
    }

    private var page: some View {
        content
            .nativeBottomBar { bar }
            .task { await look() }
            .task(id: Shown(items: draft.items, format: format)) { await draw() }
            .fileExporter(
                isPresented: Binding(get: { outgoing != nil }, set: { if !$0 { outgoing = nil } }),
                document: ExportFile(data: outgoing?.data ?? Data()),
                contentType: outgoing?.type ?? .plainText,
                defaultFilename: outgoing?.name ?? "Echo"
            ) { _ in outgoing = nil }
    }

    /// Looks for names off the main thread: Apple's model takes a moment on a long transcript.
    private func look() async {
        guard looking else { return } // once: a second look would undo what the person switched
        let entry = draft.entry, form = format
        let (found, knows, text) = await Task.detached(priority: .userInitiated) {
            let found = HiddenNames.Draft(entry, items: HiddenNames.find(in: entry.allText))
            return (found, HiddenNames.canFind(in: entry.allText), Self.lit(found.pieces(as: form)))
        }.value
        draft = found
        knowsLanguage = knows
        shown = text // with the names already out, so the plain transcript never shows at full strength
        looking = false
    }

    /// Draws the preview again after a switch, a stand-in or the format changes.
    private func draw() async {
        try? await Task.sleep(for: .milliseconds(120)) // a new change cancels this one, so fast typing draws once
        guard !Task.isCancelled else { return }
        let now = draft, form = format
        let text = await Task.detached(priority: .userInitiated) { Self.lit(now.pieces(as: form)) }.value
        // Only if nothing changed meanwhile: an older drawing must never land on top of a newer one.
        guard !Task.isCancelled, now.items == draft.items, form == format else { return }
        shown = text
    }

    // MARK: - Layouts

    #if os(iOS)
    /// iPhone and iPad: one list, with the names and the preview a tap apart.
    private var content: some View {
        Form {
            Picker("Show", selection: $reading) {
                Text("Names").tag(false)
                Text("Preview").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            if reading {
                Section { preview }
            } else {
                names
            }
        }
        .formStyle(.grouped)
        .scrollDismissesKeyboard(.interactively)
    }
    #else
    /// Mac: the names on the left, the preview beside them.
    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Hide Names")
                .font(.echo(22, .bold))
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 4)
            HStack(spacing: 0) {
                Form { names }
                    .formStyle(.grouped)
                    .frame(width: 360)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Preview").font(.echo(13, .semibold)).foregroundStyle(.secondary)
                        preview
                    }
                    .padding(20)
                }
            }
        }
    }
    #endif

    // MARK: - Names

    @ViewBuilder
    private var names: some View {
        // First, so it is never under a long list.
        Section {
            AddName { draft.add($0) }
                .disabled(looking)
        } footer: {
            note("For a name Echo missed. It is hidden wherever it is written this way.")
        }

        Section {
            if looking {
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text("Looking for names…").foregroundStyle(.secondary)
                }
            } else if !knowsLanguage {
                Text("Echo does not know names in this language. It looked for phone numbers, emails and words written like names. Add the names yourself in the field above.")
                    .foregroundStyle(.secondary)
            } else if draft.found.isEmpty {
                Text("Echo found no names. That does not mean there are none. Read the preview, and add any you see in the field above.")
                    .foregroundStyle(.secondary)
            }
            ForEach($draft.items) { $item in
                if item.kind != .maybe { NameRow(item: $item, detail: draft.detail(item)) }
            }
        } header: {
            Text("Found in this transcript")
        } footer: {
            if !draft.found.isEmpty { note("On is hidden. Switch a name off to keep it, or change its stand-in.") }
        }

        if !draft.unsure.isEmpty {
            Section {
                ForEach($draft.items) { $item in
                    if item.kind == .maybe { NameRow(item: $item, detail: draft.detail(item)) }
                }
            } header: {
                Text("Not sure about these")
            } footer: {
                note("Written like names, but Echo could not tell. They stay as they are unless you switch them on.")
            }
        }
    }

    /// The line under a list. A grouped form on the Mac sets these to the right, so it is told to start at the left.
    private func note(_ text: String) -> some View {
        Text(text).frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Preview and export

    /// The export as it will be saved, each stand-in lit, so it can be read before it goes anywhere.
    private var preview: some View {
        Text(shown)
            .font(.echo(17))
            .lineSpacing(2)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(looking ? 0.4 : 1)
            .accessibilityIdentifier("hide-names-preview")
    }

    nonisolated private static func lit(_ pieces: [(text: String, isStandIn: Bool)]) -> AttributedString {
        var out = AttributedString()
        for piece in pieces {
            var part = AttributedString(piece.text)
            if piece.isStandIn {
                part.swiftUI.foregroundColor = Color.accentColor
                part.swiftUI.font = Font.echo(17, .semibold)
            }
            out.append(part)
        }
        return out
    }

    /// Always on screen, under any list: the two things to save, and the two rules next to them, where they are
    /// read at the moment of sharing.
    private var bar: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Echo can miss names. Read the result before you share it.")
                Text("The key says who each stand-in is. Keep it apart from the transcript.")
            }
            .font(.echo(13))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Picker("Format", selection: $format) {
                    ForEach(Exporter.Format.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                Spacer()
                // The key has its own copy and its own file. It is never part of the export beside it.
                Menu(copied ? "Copied" : "Key") {
                    Button {
                        LocalClipboard.copy(draft.key)
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            copied = false
                        }
                    } label: {
                        Label("Copy Key", systemImage: "doc.on.doc")
                    }
                    Button {
                        outgoing = Outgoing(data: Data(draft.key.utf8), type: .plainText, name: draft.keyFileName)
                    } label: {
                        Label("Export Key", systemImage: "square.and.arrow.down")
                    }
                }
                .fixedSize()
                .disabled(draft.hiddenCount == 0)
                .accessibilityIdentifier("hide-names-key")
                Button("Export") {
                    outgoing = Outgoing(data: draft.data(as: format), type: format.contentType, name: draft.fileName(for: format))
                }
                .buttonStyle(.borderedProminent)
                .disabled(looking) // not before the names are found, or the plain transcript would go out
                .accessibilityIdentifier("hide-names-export")
                #if os(macOS)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                #endif
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One name: a switch to hide it or keep it, and the stand-in written in its place.
private struct NameRow: View {
    @Binding var item: HiddenNames.Item
    let detail: String

    var body: some View {
        Toggle(isOn: $item.isHidden) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.names[0])
                if !detail.isEmpty {
                    Text(detail).font(.echo(12)).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityHint("On is hidden")
        if item.isHidden {
            LabeledContent("Stand-in") {
                TextField("Stand-in", text: $item.standIn, prompt: Text("removed")) // left blank, the transcript says [removed]
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
            }
        }
    }
}

/// The field for a name Echo missed. It keeps its own text, so typing here redraws nothing else.
private struct AddName: View {
    /// False when the name is not in the transcript.
    let add: (String) -> Bool
    @State private var typed = ""
    @State private var missing: String?

    var body: some View {
        HStack {
            TextField("Name", text: $typed, prompt: Text("A name Echo missed"))
                .labelsHidden()
                .autocorrectionDisabled()
                .onSubmit(submit)
                .accessibilityIdentifier("hide-names-add")
            Button("Hide", action: submit)
                .buttonStyle(.borderless) // in a list row a plain button takes every tap on the row
                .disabled(typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        if let missing {
            Text("\u{201C}\(missing)\u{201D} is not in this transcript as a whole word.")
                .font(.echo(13))
                .foregroundStyle(.secondary)
        }
    }

    private func submit() {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        if add(name) {
            typed = ""
            missing = nil
        } else {
            missing = name
        }
    }
}

/// What the preview is drawn from. When it changes, the preview is drawn again.
private struct Shown: Equatable {
    let items: [HiddenNames.Item]
    let format: Exporter.Format
}

/// A file on its way to the save panel: the hidden transcript, or the key.
private struct Outgoing {
    let data: Data
    let type: UTType
    let name: String
}

/// A copy that stays on this device: Universal Clipboard is told not to carry it to the person's other devices.
@MainActor
enum LocalClipboard {
    #if os(iOS)
    static func copy(_ text: String) {
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: text]], options: [.localOnly: true])
    }
    #else
    static func copy(_ text: String, to board: NSPasteboard? = nil) {
        let board = board ?? .general
        board.prepareForNewContents(with: .currentHostOnly)
        board.setString(text, forType: .string)
    }
    #endif
}
