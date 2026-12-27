# Echo - App Store Connect submission package

Status lives in `asc versions list --app 6782604262`. As of 2026-10-20: iPhone and Watch 2.0 live, Mac 2.0 in review. The listing name still reads Notate; it changes to Echo on the next editable app info (docs/roadmap.md). If the optional account ships, the privacy answers below change in the same release.

- Privacy policy: https://echo.jaybulb.com/privacy.html
- Privacy manifest bundled, `ITSAppUsesNonExemptEncryption=false`.

---

## Listing metadata (copy-paste)

**App Name** (30 char max)
`Echo: On-Device Transcribe`

**Subtitle** (30 char max)
`Voice to text, nothing leaves`

**Category**: Primary Productivity, Secondary Utilities

**Promotional Text** (170 char, editable without resubmit)
`Turn speech into text entirely on your iPhone. No account, no cloud. Recording is free, as much as you like.`

**Keywords** (100 char max, comma-separated, no spaces)
`transcribe,voice to text,whisper,dictation,audio to text,speech,recorder,offline,private,notes,memo`

**Description**
```
Echo transcribes speech, music, and audio files entirely on your iPhone. No account and no cloud. Your audio never leaves the device.

Powered by an on-device Whisper model, Echo transcribes live from the microphone or from audio files you import. Whether it's your voice, song lyrics, podcasts, or lectures, everything runs locally, so it works on a plane, in a basement, anywhere, and nothing you say is ever uploaded.

FREE
- Unlimited live microphone transcription
- Every language Whisper knows, with auto-detect
- Full history, copy, share and export
- Dictate in any app with the Echo keyboard
- Speak back with system voice

ECHO PRO
- Transcribe audio files
- Hear both sides of a call on the Mac
- Clean up and summarize, on devices with Apple Intelligence
- The large model, the most accurate

WHY ECHO
- On device. Your voice stays yours.
- No account, no sign-up, no tracking.
- Had Echo before it had plans? You keep everything.

Echo is built for people who want their words, music, and audio transcribed without uploading to a server.

Echo Pro is $1.99 a month or $14.99 a year in US dollars, with 3 days free the first time. It renews until you cancel in your Apple account, at least a day before it ends.
Terms: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy: https://echo.jaybulb.com/privacy.html
```

**What's New** (version 1.4.0)
```
Fixed a model error that could stop the app from loading. Everything is unlocked for everyone, no in-app purchases. Every language Whisper knows is now in the picker. Cleaner settings.
```

**Support URL**: `https://heyitsmejosh.com`
**Marketing URL** (optional): `https://echo.jaybulb.com/`
**Privacy Policy URL**: `https://echo.jaybulb.com/privacy.html`

---

## App Review notes (paste into Review Information)
```
Echo transcribes speech entirely on-device using a Whisper model (WhisperKit). The app works fully without an account, so no demo credentials are needed. Audio and transcripts never leave the device.

The account in Settings > Account is optional and keeps a name and email on our server. To delete it, sign in, open Settings > Account and choose Delete Account.

Recording, history and export are free. Echo Pro (Settings, Get Echo Pro) adds audio files, Mac meetings, Clean Up, Summarize and the large model. Customers who had the app before 3.2 keep everything.

Test transcription:
1. Live microphone transcription: tap record and speak, text appears as you talk.
2. File import: drag or select an audio file, it transcribes the whole thing.
3. Any of the 99+ languages Whisper supports, with auto-detect.
4. Settings > Model lets you pick a model by hand, but Auto is recommended.

The models ship inside the app, so it works offline from the first launch. Microphone permission is requested only when the user taps record.
```

## Screenshots needed (iPhone 6.7" / 6.9", use the `screenshot` skill)
1. Live transcription with the waveform animating
2. A finished transcript with the share/copy bar
3. History list
4. Settings showing model + language pickers
5. Optional: file import in progress

## Privacy nutrition label answers (from the release that ships the optional account)
- Data used to track you: **None**
- Data linked to you: **Contact Info: Name, Email Address**, for App Functionality only, and only when someone creates the optional account.
- Data not linked to you: **None**
- Audio and transcripts: never collected, they stay on the device.
- Update the ASC privacy answers, `PrivacyInfo.xcprivacy` (NSPrivacyCollectedDataTypes: name, email, linked, app functionality) and review notes in that same submission. Account deletion is in Settings > Account (guideline 5.1.1(v)). Review notes need a demo account or a line that the app works fully without one.

---
