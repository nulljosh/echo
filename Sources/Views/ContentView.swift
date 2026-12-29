import AVFoundation
import StoreKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    private static let liveID = UUID()

    @StateObject private var engine = TranscriptionEngine()
    @StateObject private var speech = SpeechManager()
    @StateObject private var account = Account()
    @ObservedObject private var pro = EchoPro.shared
    @Environment(\.requestReview) private var requestReview
    @State private var showHistory = false
    @State private var showSettings = false
    @State private var showFilePicker = false
    @State private var importing = false
    @State private var isDropTargeted = false
    @State private var exportFormat: Exporter.Format?
    /// The transcript the Hide Names screen is open on.
    @State private var hidingNames: TranscriptionEntry?
    #if os(macOS)
    @State private var columns: NavigationSplitViewVisibility = .detailOnly // History starts tucked away; the toolbar button opens it
    #endif

    /// Third finished transcript in this version: let the result be read, then show Apple's rating sheet.
    private func askForRatingIfEarned() {
        let settings = TranscriptionEngine.settings
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard RatingPrompt.shouldAsk(
            transcripts: RatingPrompt.transcripts(in: engine.entries),
            askedVersion: settings.string(forKey: RatingPrompt.askedKey),
            version: version
        ) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            // not over a new recording, a sheet or the plans
            guard !engine.isRecording, !engine.isTranscribing, !showSettings, !pro.showingPlans, engine.summary == nil, hidingNames == nil else { return }
            settings.set(version, forKey: RatingPrompt.askedKey)
            requestReview()
        }
    }

    var body: some View {
        layout
            .fileImporter(isPresented: $showFilePicker, allowedContentTypes: Self.audioTypes, allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let url = urls.first { transcribe(url) }
            }
            .fileExporter(
                isPresented: Binding(get: { exportFormat != nil }, set: { if !$0 { exportFormat = nil } }),
                document: ExportFile(data: engine.currentEntry.map { Exporter.data($0, as: exportFormat ?? .text) } ?? Data()),
                contentType: (exportFormat ?? .text).contentType,
                defaultFilename: engine.currentEntry.map { Exporter.fileName($0, as: exportFormat ?? .text) } ?? "Echo"
            ) { _ in exportFormat = nil }
            .sheet(item: Binding(get: { engine.summary.map(SummaryBox.init) }, set: { if $0 == nil { engine.summary = nil } })) { box in
                SummaryView(summary: box.summary)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(
                    selectedModel: $engine.selectedModel,
                    selectedLanguage: $engine.selectedLanguage,
                    customWords: $engine.customWords,
                    models: engine.availableModels,
                    languages: engine.availableLanguages,
                    modelState: engine.modelState,
                    resolvedModel: engine.resolvedModel,
                    onReload: { await engine.reloadModel() },
                    account: account,
                    pro: pro
                )
            }
            .sheet(isPresented: $pro.showingPlans) { EchoProView(pro: pro) }
            .sheet(item: $hidingNames) { HideNamesView(entry: $0) }
            .alert("Echo", isPresented: Binding(get: { engine.notice != nil }, set: { if !$0 { engine.notice = nil } })) {
                Button("OK") {}
            } message: {
                Text(engine.notice ?? "")
            }
            .task {
                if CommandLine.arguments.contains("UITEST_PAYWALL") { pro.showingPlans = true } // the App Review image
                // The picture of Hide Names, on the made-up interview the engine starts with for this flag.
                if CommandLine.arguments.contains(where: { $0.hasSuffix("UITEST_HIDE_NAMES") }) { hidingNames = engine.currentEntry }
                #if os(iOS)
                WatchBridge.shared.engine = engine
                // A dictation the app never finished (it was killed while listening) must not leave the keyboard stuck.
                if !engine.isRecording { DictationBridge.state = .idle }
                #endif
                if IntentInbox.takePendingStart() { // launched by Shortcuts, the Action button or the Mac hot key
                    engine.startRecording()
                    #if os(macOS)
                    if engine.isRecording { NSSound(named: "Tink")?.play() } // the hot key with no window open lands here
                    #endif
                }
                await engine.loadModel()
                if CommandLine.arguments.contains("-ECHO_DEMO"), // promo footage, see TranscriptionEngine.runDemo
                   let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    try? await Task.sleep(for: .seconds(1.5))
                    await engine.runDemo(docs.appendingPathComponent("demo.wav"))
                }
            }
            .onChange(of: engine.entries.count) { before, now in
                guard now > before else { return } // a new transcript, not a deleted one
                askForRatingIfEarned()
            }
            .onReceive(NotificationCenter.default.publisher(for: IntentInbox.startRecording)) { _ in
                if IntentInbox.takePendingStart(), !engine.isRecording { engine.startRecording() }
            }
            #if os(macOS)
            .onAppear { HotKey.isLive = true }
            .onDisappear { HotKey.isLive = false }
            .onReceive(NotificationCenter.default.publisher(for: HotKey.pressed)) { _ in
                // Anywhere on the Mac: first press records, second stops and puts the text on the clipboard.
                // A sound each way, since Echo is usually behind the app being typed in.
                guard engine.isRecording else {
                    engine.startRecording()
                    if engine.isRecording { NSSound(named: "Tink")?.play() }
                    return
                }
                Task {
                    await engine.stopRecording()
                    // Nothing heard (silence, a double tap): leave the clipboard alone, and no Pop says so.
                    guard !engine.transcribedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    engine.copyToClipboard()
                    NSSound(named: "Pop")?.play()
                }
            }
            #endif
            .onOpenURL { url in
                #if os(iOS)
                if url == DictationBridge.url { dictateForKeyboard(); return }
                #endif
                transcribe(url)
            }
    }

    #if os(iOS)
    /// The Echo keyboard opened us to dictate: record now and keep recording in the background while the person goes
    /// back to their app. The keyboard's stop (or the record button here) ends it, and stopRecording hands the text back.
    private func dictateForKeyboard() {
        DictationBridge.observe(.stop) { [engine] in
            guard engine.isRecording, DictationBridge.state == .listening else { return }
            Task { await engine.stopRecording() }
        }
        guard !engine.isRecording else { DictationBridge.state = .listening; return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothHFP])
        try? session.setActive(true)
        engine.startRecording()
        DictationBridge.state = engine.isRecording ? .listening : .idle
    }
    #endif

    private func transcribe(_ url: URL) {
        Task {
            guard await pro.allows() else { return }
            importing = true
            await engine.transcribeFile(url: url)
            importing = false
        }
    }

    // MARK: - Layouts

    #if os(iOS)
    private var layout: some View {
        NavigationStack {
            transcript
                // Record lives in the page itself, centred above the bar; the bar holds everything else.
                .safeAreaInset(edge: .bottom) { recordButton.padding(.vertical, 12) }
                .navigationTitle("Echo")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { upgradeRing }
                    ToolbarItemGroup(placement: .bottomBar) {
                        // One group, no spacers: the four buttons share one connected bar.
                        Button { showHistory = true } label: { Label { Text("History") } icon: { BarIcon("clock") } }
                            .disabled(engine.entries.isEmpty)
                            .accessibilityIdentifier("history-button")
                        shareMenu
                        moreMenu
                        settingsButton
                    }
                }
        }
        .sheet(isPresented: $showHistory) {
            NavigationStack {
                // Opening closes the sheet, so the transcript is there to read. It stays up when the entry could not open.
                HistoryView(entries: engine.entries, canOpen: canOpen, onOpen: { if engine.open($0) { showHistory = false } },
                            onRename: { engine.rename($0, to: $1) }, onDelete: engine.deleteEntry, speech: speech)
                    .navigationTitle("History")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showHistory = false } } }
            }
            .presentationDetents([.medium, .large])
        }
    }
    #else
    private var layout: some View {
        NavigationSplitView(columnVisibility: $columns) {
            HistoryView(entries: engine.entries, canOpen: canOpen, onOpen: { _ = engine.open($0) },
                        onRename: { engine.rename($0, to: $1) }, onDelete: engine.deleteEntry, speech: speech)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
        } detail: {
            transcript
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 12) {
                        if engine.isRecording && engine.meetingMode && pro.isPro { notesField }
                        recordButton
                    }
                    .padding(.vertical, 12)
                }
                .nativeBottomBar { macBar }
                .overlay {
                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 20).stroke(Color.accentColor, lineWidth: 2).padding(8)
                    }
                }
                .onDrop(of: Self.audioTypes, isTargeted: $isDropTargeted) { handleDrop(providers: $0) }
                .toolbar { ToolbarItem(placement: .primaryAction) { upgradeRing } }
        }
    }

    /// Rough notes while a meeting records. Summarize builds the summary around them.
    private var notesField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Your notes").font(.echo(13, .semibold)).foregroundStyle(.secondary)
            TextEditor(text: $engine.roughNotes)
                .font(.echo(15))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 84)
                .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel("Your notes")
        }
        .frame(maxWidth: 680)
        .padding(.horizontal, 20)
    }

    /// The Mac's bottom bar: Settings and Meeting on the left, Share and More on the right. Record sits in the page above it.
    private var macBar: some View {
        // Apple's native bottom bar (nativeBottomBar), like the iPhone's .bottomBar toolbar.
        HStack(spacing: 20) {
            settingsButton
            // Meeting: also hear the call (what the Mac plays). No bot joins, nothing leaves the Mac.
            Toggle(isOn: Binding(get: { engine.meetingMode && pro.isPro }, set: { on in
                Task { if on, !(await pro.allows()) { return }; engine.meetingMode = on }
            })) { Label { Text("Meeting") } icon: { BarIcon("person.2.wave.2") } }
                .toggleStyle(.button)
                .disabled(engine.isRecording)
                .help(engine.meetingMode ? "Meeting on: hears your mic and the call" : "Meeting off: hears your mic only")
            shareMenu
            moreMenu
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .font(.echo(17))
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }
    #endif

    // MARK: - Shared

    private var transcript: some View {
        TranscriptionView(
            text: engine.transcribedText,
            modelState: engine.modelState,
            isRecording: engine.isRecording,
            audioLevel: engine.audioLevel,
            onRetry: { Task { await engine.reloadModel() } },
            unusualLanguage: engine.isUnusualLanguage ? engine.detectedLanguage : nil
        )
        .overlay {
            if importing && engine.transcribedText.isEmpty {
                VStack(spacing: 12) {
                    ProgressView(value: engine.fileProgress).frame(width: 160)
                    Text("Transcribing \(Int(engine.fileProgress * 100))%")
                        .font(.echo(13))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
    }

    /// Working on tiny while a more accurate model downloads. Never blocks recording.
    @ViewBuilder
    private var upgradeRing: some View {
        if let p = engine.upgradeProgress {
            ProgressView(value: p).progressViewStyle(.circular).controlSize(.small)
                .help("Getting a more accurate model in the background")
                .accessibilityLabel("Getting a more accurate model, \(Int(p * 100)) percent")
        }
    }

    /// The main thing on screen to press. Share and More live in the bar.
    private var recordButton: some View {
        RecordButton(isRecording: engine.isRecording, isTranscribing: engine.isTranscribing) {
            if engine.isRecording { Task { await engine.stopRecording() } }
            else { engine.startRecording() }
        }
        .disabled(engine.modelState.isError || importing) // never waits on a model
        #if os(macOS)
        .keyboardShortcut("r", modifiers: .command)
        #endif
    }

    private var busy: Bool { engine.isRecording || importing || engine.isCleaning || engine.isSummarizing }

    /// A transcript from History may take the screen only while nothing else is writing to it.
    private var canOpen: Bool { engine.canOpen && !importing }

    @ViewBuilder
    private var shareItems: some View {
        ShareLink("Share", item: engine.transcribedText)
        Divider()
        ForEach(Exporter.Format.allCases) { format in
            Button("Export \(format.rawValue)") { exportFormat = format }
        }
    }

    private var shareMenu: some View {
        Menu { shareItems } label: { Label { Text("Share") } icon: { BarIcon("square.and.arrow.up") } }
            .menuIndicator(.hidden)
            .disabled(engine.transcribedText.isEmpty)
    }

    @ViewBuilder
    private var moreItems: some View {
        let empty = engine.transcribedText.isEmpty
        if Cleanup.isAvailable {
            Button { Task { if await pro.allows() { await engine.cleanUp() } } } label: { Label("Clean Up", systemImage: "wand.and.stars") }
                .disabled(empty || busy)
            Button { Task { if await pro.allows() { await engine.summarize() } } } label: { Label("Summarize", systemImage: "list.bullet.rectangle") }
                .disabled(empty || busy)
        }
        Button {
            speech.toggle(id: Self.liveID, text: engine.transcribedText, languageCode: engine.isUnusualLanguage ? engine.detectedLanguage : nil)
        } label: {
            speech.speakingID == Self.liveID
                ? Label("Stop Reading", systemImage: "stop")
                : Label("Read Aloud", systemImage: "speaker.wave.2")
        }
        .disabled(empty)
        // Pro, like Clean Up. The plain exports in Share stay free.
        Button { Task { if await pro.allows() { hidingNames = engine.currentEntry } } } label: { Label("Hide Names", systemImage: "eye.slash") }
            .disabled(empty || busy)
        Divider()
        Button { showFilePicker = true } label: { Label("Transcribe a File", systemImage: "doc") }
            .disabled(engine.modelState != .ready || busy)
    }

    private var moreMenu: some View {
        Menu { moreItems } label: {
            if engine.isCleaning || engine.isSummarizing {
                ProgressView().controlSize(.small)
            } else {
                Label { Text("More") } icon: { BarIcon("ellipsis") }
            }
        }
        .menuIndicator(.hidden)
    }

    private var settingsButton: some View {
        Button { showSettings = true } label: { Label { Text("Settings") } icon: { BarIcon("gearshape") } }
            .accessibilityIdentifier("settings-button")
    }

    private static let audioTypes: [UTType] = [.audio, .mp3, .wav, .aiff, .mpeg4Audio].compactMap { $0 }

    #if os(macOS)
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadFileRepresentation(forTypeIdentifier: UTType.audio.identifier) { url, _ in
            guard let url else { return }
            // A fresh name each drop: a reused name would fail to copy and transcribe the older file.
            let local = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
            try? FileManager.default.copyItem(at: url, to: local)
            Task { @MainActor in transcribe(local) }
        }
        return true
    }
    #endif
}

/// Every bar icon at one weight in one square frame, so the bar's buttons read the same size and space evenly.
struct BarIcon: View {
    let symbol: String
    init(_ symbol: String) { self.symbol = symbol }
    var body: some View {
        Image(systemName: symbol).font(.echo(17, .medium)).frame(width: 28, height: 28)
    }
}
