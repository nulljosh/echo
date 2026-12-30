# Echo roadmap

History lives in git log. This file only holds what is still open. Repo versions follow shipped batches; the App Store follows when Joshua says ship.

## Store name

The store name goes to Echo Transcribe on 3.2.1 (Joshua's choice; Apple had refused "Echo" and "Calliope" on 2026-11-01). On 2026-12-30 the live listing said Echo: Offline Transcription, and the name was locked while Mac 3.2.0 was in review. The in-app and brand name stays Echo.

- [ ] When Mac 3.2.0 clears review: `asc apps rename --app 6782604262 --app-info <editable id> --locale en-US --name "Echo Transcribe"`, read it back 3 times.
- [ ] Build and send iPhone 3.2.1 (new icon, pictures and banner are on the draft). Then Mac 3.2.1 with new Mac pictures, and a Watch picture that says Echo, not Notate.

## v2.5: Apple first, part 2

- Custom words stay on Whisper. Tested 2026-10-20 with made-up names: SpeechTranscriber ignores contextual strings (heard "J. Balvin" for Jaybulb with or without them), DictationTranscriber got one of two. Whisper's prompt gets both. Retest each new OS.
- Custom words also correct the transcript afterwards (`Glossary.swift`): a heard word one edit from a custom word, or two words run together, becomes the word. It is edit distance on single words, so a name that sounds right but spells far off ("J. Balvin" for Jaybulb) still slips through. Phonetic matching would fix that and could let Apple's engine handle custom words too.
- Base stopped shipping (2.5, 143 MB saved). Small stays: Whisper still runs on iOS and macOS before 26, with custom words and for languages Apple lacks.

## v3.0: dictate into any app

- The Echo keyboard is built (`Keyboard/`, `DictationBridge`). Keyboards cannot use the mic, so the dictate key opens Echo, which records in the background (audio background mode) while you go back; stop comes from the keyboard and the text is typed at the cursor. Opening Echo from a keyboard walks the responder chain, the route every dictation keyboard takes, with some review risk.
- [ ] Walk it on a real iPhone: add the keyboard, allow Full Access, dictate into Messages, stop from the keyboard. A simulator UI test could not get through iOS 27 Settings to add the keyboard (2026-10-20), so the device walk is the check.
- [ ] Next: keep the session warm for a few minutes after a dictation so the next one starts without opening Echo.

## v3.1: Word export and the Mac hot key

- Built and tested in the repo (2026-11-15), not on the App Store yet. Echo Pro replaced the $0.99 price in 3.2 (Joshua, 2026-12-17). People who had paid keep everything.
- [ ] Press Control-Shift-Space for real in another app: Tink, speak, press again, Pop, paste. The test only sends the Carbon event.

## Store and account (needs Joshua or Apple)

- [ ] App Store video header. The still banner is on 3.2.1 (2026-12-30). A video could replace it: cut launch/echo-promo.mp4 to 3840x1646, 5 to 30 seconds.

- [ ] 3.0.0 on iPhone, Watch and Mac, waiting for review (submitted 2026-10-26). Mac 2.0 and iPhone 2.0 are live. If Apple rejects, read the reason in Resolution Center and fix it.
- [ ] Before the next submission (`PrivacyInfo.xcprivacy` and the review notes in docs/APPSTORE.md are ready): set the privacy answers in App Store Connect per docs/APPSTORE.md, paste in the review notes, and run one real sign up, confirm, sign in, rename and delete with an inbox Joshua owns.
- [ ] Sign in with Apple: Joshua said yes and the app code is in, with the button hidden (`Account.appleReady`). Account steps left, in order:
  1. In the Apple developer account, enable Sign in with Apple on com.nulljosh.echo.
  2. Regenerate the iOS and Watch profiles, and the Mac one, which shares the bundle ID.
  3. Add `com.apple.developer.applesignin` with the value `Default` (an array of one) to `Sources/iOS/Echo.entitlements` and `Sources/macOS/voxprint-mac.entitlements`. Doing this before step 2 breaks signing.
  4. On jaybulb-api, add com.nulljosh.echo to APPLE_AUDIENCES (the id_token grant already exists). Check it takes `provider` and `id_token` as the app sends them, with no nonce, and that deleting an account also revokes its Apple sign in, which Apple requires.
  5. Add Sign in with Apple to `docs/privacy.html`, set `Account.appleReady` to true, then sign in, sign out and delete once on a real iPhone and Mac.
- [ ] One real call in meeting mode on the Mac (the screen audio permission prompt needs a person).
- [ ] ElevenLabs playback (Joshua's note). It would send transcript text to a cloud service, so it breaks "nothing leaves the device" unless it is opt-in. His call.

## Later

- [ ] Native (KMP) port. Sibling apps have one, this one does not.
- Granola (https://www.granola.ai/, Joshua's link, compared 2026-12-22 from general knowledge, the site was not opened): like Echo's Mac meetings, it hears the call with no bot and writes up notes and next steps. Granola does its work in the cloud, Echo does it on the device. The idea worth taking, rough notes typed during the call that the summary is built around, is now in Echo's Mac meetings.
- [ ] Try rough notes in one real Mac meeting: type a few lines while recording, stop, Summarize, and check the summary follows them.
- Skip: required accounts, SOC 2. Transcription never touches a server. That is the pitch.
