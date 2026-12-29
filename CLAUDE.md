# Echo (was Notate, was Voxprint, was Echo), CLAUDE.md

On-device Whisper transcription. iOS 17 + macOS 14, one unified ASC record (6782604262, Universal Purchase). WhisperKit via SPM. `docs/roadmap.md` is the queue. `docs/MONEY.md` is the price. Every other markdown file lives in `docs/`. `asc versions list --app 6782604262` is the truth on versions, never write them here.

## Frozen forever

Renamed Echo → Voxprint 2026-07-29, Voxprint → Notate 2026-09-21, Notate → Echo 2026-10-20 (back to the first name). The repo, site, display name and in-app strings say Echo. The store name is Echo Transcribe, set on the 3.2.0 draft (Joshua's choice; Apple had refused "Echo" and "Calliope" on 2026-11-01). The store and display names differ on purpose; do not "fix" the store name back. Xcode targets, schemes and the Pages project keep the name Voxprint, renaming them buys nothing. These keep old names on purpose. Renaming any of them orphans existing installs or saved settings:
`com.nulljosh.echo*` bundle IDs, `echo.*` UserDefaults keys, the `echo-models` model folder, `echo-history.json`, and the Notate-era keys `notate.customWords`, `notate.meetingMode`, `notate.startRecording`. The signing profiles are still named "Notate iOS App Store" and "Notate Watch App Store" on Apple's side. notate.jaybulb.com keeps serving the site.

## Money

Free with Echo Pro from 3.2: `Sources/Services/EchoPro.swift` is the one gate, `docs/MONEY.md` has the price and the release order. Ask `EchoPro.shared.allows()` before a Pro feature; never gate recording, history or export. Hide Names is Pro: More asks `allows()` before it opens, and the plain exports in Share stay free. Anyone from before 3.2 keeps everything (`hadEchoBefore`). The old IAP `com.nulljosh.echo.unlock` still exists in ASC, unused.

## Structure

```
Sources/
  iOS/ macOS/   VoxprintApp.swift, Info.plist, Assets.xcassets (WhatsNewSheet is iOS)
  Models/       TranscriptionEntry
  Services/     TranscriptionEngine (+Models, +Live, +Apple, +Files), AppleSpeech, AudioCapture, Account, SpeechManager,
                HiddenNames (+Draft)
  Views/        ContentView, RecordButton, TranscriptionView, WaveformBarsView,
                HistoryView, SettingsView, HideNamesView
Tests/          unit tests + ModelRecoveryTests (the end-to-end gate)
UITests/        fastlane snapshot screenshots
Keyboard/       the Echo keyboard extension (v3.0), see DictationBridge
watchos/        standalone voice memo recorder, own xcodegen project
docs/           landing (index.html + landing.css + tokens.css, Hermes-style, 1-bit ordered-dither art in docs/art) + web demo (app.html)
brand/          icon, tokens.css, BRAND.md
```

**TranscriptionEngine** owns everything, split by area into `TranscriptionEngine+Models/+Live/+Apple/+Files.swift` (stored state stays in the main file, so members are internal, not private): model load, 2s live batches (greedy, decodes only audio after the last committed segment and commits finished segments past 15 s, so the live text keeps everything said), file transcription, history (no cap). The word being heard is highlighted in the accent. Auto picks the model from device RAM.

**Apple first** (2026-10-20): on iOS 26 and macOS 26, Auto records through `AppleSpeech.Live` (SpeechAnalyzer) when Apple's model for the language is installed; `loadModel` asks the system to install it. The engine still fills `audioBuffer`; `pumpApple` drains it into Apple every 200 ms and `finishApple` takes the final text and timed lines. Mac meetings run on Apple too: it hears the mixed mic and call audio and `labelled` marks each line You or Them from the loudness frames, as Whisper does (`testAppleMeetingSpeakerLabels`). Whisper runs instead with custom words, on older systems, for other languages, or if the Apple session fails to start. Whisper still loads in the background so the fallback is instant. `testAppleLiveTranscribesRealSpeech` is the gate.

**Model loading, read before touching it.** WhisperKit downloads into a cache iOS can purge, so the engine copies the model to `Application Support/echo-models/<model>` (temp name, then move, so a kill mid-copy cannot leave half a model). `cachedFolder` checks that stable folder by name first, because the absolute path stored in UserDefaults dies on every app update. If a load throws, every local copy is wiped and it tries once more clean. 1.3.9 shipped without this and bricked phones.

Since 1.4.2 the app ships tiny and small inside (base stopped shipping in 2.5: small is more accurate, and it saved 143 MB) `BundledModels/` (fetched by `scripts/fetch-tiny-model.sh`, gitignored, Release builds fail without it), with their tokenizers (without tokenizer.json WhisperKit fetches it from the internet), so nothing downloads and first launch works offline. Tiny loads first on the GPU (ready in seconds, the Neural Engine compiles small for minutes on first launch), small swaps in from the bundle in the background. Record works before any model is ready; audio buffers and catches up. `loadModel` loads the chosen model straight from the bundle (`bundled(_:)`). Auto only ever picks a model that ships. Only one that does not (base or large turbo, picked under Model in Settings) uses a cached copy, or runs tiny while `upgrade(to:)` downloads it. A broken model falls back to bundled tiny. The new kit waits in `pending` and swaps in through `applyPendingUpgrade()` when nothing is recording. `blockingLoad` only runs when no model is bundled. Custom words (`customWords`, UserDefaults `notate.customWords`) become Whisper `promptTokens`. `Cleanup.swift` wraps Apple Foundation Models and is only shown where the system model is available.

**Keyboard** (v3.0): iOS keeps keyboards off the microphone, so `Keyboard/` never records. Its dictate key opens `com.nulljosh.echo://dictate`; ContentView starts recording with a `.playAndRecord` session and the `audio` background mode keeps it going while the person goes back. The keyboard posts stop through `DictationBridge` (Darwin notifications, with the state and text in the shared Keychain group `QMM486NPYC.com.nulljosh.echo.shared`, which needs no App Group: Apple refused the App Group on the Universal Purchase ID with a 409), `stopRecording` publishes the text, and the keyboard types it at the cursor. Space, delete, return and globe keep it a real keyboard without Full Access (guideline 4.4.1). Never link WhisperKit into the extension.

**Mac hot key** (3.1): `HotKey` in `Sources/macOS/VoxprintApp.swift` registers Control-Shift-Space with Carbon (sandbox-safe, no Accessibility prompt; not Control-Option-Space, macOS uses it for input sources). First press records (Tink), second stops and copies the text to the clipboard (Pop) through `copyToClipboard`. If nothing was heard the clipboard is left alone and there is no Pop. With the window closed nothing is listening (`HotKey.isLive` is false), so the press sets `IntentInbox.pendingStart` and relaunches Echo's own bundle, a reopen that brings a window back already recording. `testDictationHotKey` sends a real Carbon event with the recorder swapped out. Export also writes Word: `Exporter.docx` is a stored zip, no dependency.

**Hide Names** (Pro, not in the App Store app yet): for people who interview others and must take the names out before they share a transcript. `HiddenNames.find` runs Apple's name tagger and data detectors on the device and gives back people, places, organizations, phone numbers and emails, one stand-in per person (`[Person 1]`), plus a second list of words that are only written like names, which stay unless switched on. `HiddenNames.Draft` is what the screen holds: the switches, a name added by hand, the preview and the key. `HideNamesView` opens from More for the transcript on screen. Its preview is the export in the chosen format, so what is read is what Export saves, and `entry.hiding(items)` covers the text, the summary and the subtitle lines. The key (who each stand-in is) is its own copy and its own file, never inside an export, and Copy Key stays off Universal Clipboard. The transcript in History is never changed and nothing is sent anywhere. Echo can miss names and the screen says so: never write that a transcript is anonymous, never claim an ethics board or a privacy law approves it, and always say the person must read the result. `UITEST_HIDE_NAMES` opens the screen on `HiddenNames.sample` for a picture (`PaywallTests.testHideNamesScreen`).

**History** (Open and Rename are not in the App Store app yet): every transcript is kept, and the search reads the words, the title, the rough notes and the summary. Open, in an opened row or the context menu, puts a saved transcript back on screen through `engine.open`, so Share, every export, Clean Up, Summarize and Hide Names work on it like a fresh one. Nothing is copied and nothing is added to history. `currentID` says which entry the screen belongs to (`addEntry` and `open` set it), and `currentEntry` finds it by that id, because two entries can say the same words, so its timed lines, summary, notes and title come with it. `canOpen` is false while recording, during the last pass after Stop (`finishing`), while a file is transcribed and while Clean Up or Summarize run. Each of them writes to the screen when it ends, and an old transcript opened during a stop would be saved a second time as the new recording (`testNothingOpensUntilStopIsDone`). Rename gives an entry an optional `title`. It is free, like the rest of History. History saved before titles has no such field and has to keep decoding (`testOldHistoryStillDecodes`), so a new field on `TranscriptionEntry` is always optional. The title names the exported file (`Exporter.fileName`, cleaned of what a file name cannot hold). Hide Names never uses it and `hiding` drops it, because a title can hold a name. A file's subtitle lines come from `fileLines`, which never reads the loudness frames a Mac meeting leaves behind: they used to label an imported file's first lines You or Them. Under XCTest history is a file in the temp folder, as the settings are their own suite, so a test never rewrites the transcripts kept on the Mac.

**SettingsView**: one Form. Appearance, speak-back voice, language (own page on iOS, every Whisper language), custom words, model and its status. The model list sits one level down on purpose. Users should not need it.

**Account** (optional, 2026-10-20): `Services/Account.swift` talks to jaybulb-api (api.jaybulb.com) for sign up, sign in, forgot password, rename and delete; the refresh token is in the Keychain. Confirm and reset emails come from authmail with the Echo theme and land on `docs/account.html`. Transcripts never go to the server. Never make the account required: "works fully without one" is the pitch.

**ContentView**: the record button is part of the page, centred just above a native bottom bar (Joshua's call). iPhone: a `.bottomBar` toolbar with History, Share, More and Settings; the nav bar is only the title. Mac: `nativeBottomBar` (Apple's `safeAreaBar` on macOS 26) with Settings and the meeting toggle left, Share and More right; History is the sidebar, collapsed by default. No splash, no cards around the transcript, no mode switch: files come in through More, drag and drop on the Mac, or Open With.

Accent color is the asset catalog blue. The record button is tinted with `Color.accentColor`; icon buttons follow the system (primary in bars and glass). Type is the system font: every view uses `Font.echo(size, weight)`, which is SF Pro (Notate Sans was dropped 2026-10-20). Icon is a white voice wave that rings out, fades like an echo and settles into a written line, over a shorter line, on a #0074D9 gradient, built from `Echo.icon` (Icon Composer) by the brand skill. Always blue, never red. The Mac and iOS targets both use it (`ASSETCATALOG_COMPILER_APPICON_NAME: Echo`), there is no AppIcon.appiconset. Products are named Echo.app; only the Xcode target and module names still say Voxprint (`PRODUCT_MODULE_NAME: Voxprint_macOS`, the tests import it).

## Build, test, ship

```bash
xcodegen generate            # no checked-in truth but project.yml
xcodebuild build -scheme Voxprint-macOS -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
TEST_RUNNER_VOXPRINT_QA=1 xcodebuild test -scheme VoxprintTests -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
asc workflow run ship-ios VERSION:x.y.z     # then ship-mac
```

The QA tests plant a corrupt model (the engine must heal), break the chosen model (it must fall back to the bundled tiny one), check custom words never blank real `say` speech, transcribe real speech, and run on-device cleanup live when the Mac has Apple Intelligence. It is the first step of both ship workflows. Never remove it, never ship on "it builds".

Ship gotchas, all seen for real:
- The workflow's publish step fails on a new version: the build is still processing and the version record does not exist. Finish by hand: `asc versions create`, set whatsNew with `asc localizations update --id`, wait for the build to go VALID (`asc builds uploads list`), then `asc review submit --build-id`.
- App icon PNGs must have no alpha channel (error 90717). Flatten with `magick ... -background "#0074D9" -alpha remove -alpha off`.
- Versions live only in `project.yml`. `asc xcode version edit` bumps the generated xcodeproj, so never run `xcodegen generate` between the bump and the archive or the build number resets to project.yml's.
- The Watch app needs manual export: `signing/` holds the "Notate iOS App Store", "Notate Watch App Store" and "Echo Keyboard App Store" profiles (gitignored, regenerated 2026-10-20); export with an ExportOptions plist naming all three (com.nulljosh.echo.keyboard maps to "Echo Keyboard App Store"), then `asc builds upload --ipa`. A build with a Watch app needs an APP_WATCH_ULTRA screenshot or review refuses it. Info.plists use `$(...)`.
- Do not edit Sources while an archive is running.

## Promo

`launch/echo-promo.mp4` (15 s vertical) is cut from real footage: the `-ECHO_DEMO 1` launch flag plays `Documents/demo.wav` through the live engine in real time, so the screen shows Echo genuinely transcribing the voiceover (Joshua's ElevenLabs v3 clone). Record the Mac app for live scenes (Apple's engine; the simulator only has Whisper and lags). Demo runs never save to history. The music bed is original, synthesized in numpy (the ElevenLabs keys have no music permission). On macOS put `-ApplePersistenceIgnoreState YES` before `-ECHO_DEMO 1`, or the bare YES opens as a document and no window shows.

## Landing

`docs/` on Cloudflare Pages, project `voxprint`, domain echo.jaybulb.com. A push deploys nothing:

```bash
npx wrangler pages deploy docs/ --project-name=voxprint --branch=main
```

**Guide pages** (`/transcribe-audio`, `/voice-memo-to-text`, `/audio-to-srt`, `/meeting-transcript-without-a-bot`): one search question each, with a transcriber that really runs in the browser (`docs/transcribe.js`). Never use the iMac to run the model: `node web/e2e.mjs --pages` skips it, CI runs it. The engine and model versions are pinned in `transcribe-worker.js`, `transcribe.js` and `docs/_headers`; change all three together. A new page goes in `sitemap.xml`, the front page list and `web/e2e.mjs`.

## Notes

- `NSLock` guards `audioBuffer` (tap thread vs @MainActor)
- macOS drag-drop copies to temp (security scope). macOS has `app-sandbox`
- `PrivacyInfo.xcprivacy` in both targets, `ITSAppUsesNonExemptEncryption=false`
- DEVELOPMENT_TEAM: QMM486NPYC
- Icons: generate from `icon.svg`, never qlmanage

## The loop

docs/LOOP-HANDOFF.md holds Joshua's brief, the rules every tick follows, where things stand and the restart prompt. Read it before restarting the loop. docs/roadmap.md is versioned (v2.3, v2.4, v3.0) and its items have no leading numbers, so the issue sync gets real titles.
