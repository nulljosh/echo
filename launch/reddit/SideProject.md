Note: no karma gate posted in the sub rules, but check current standing before posting. Public launch, App Store link fine.

Title: I built a transcription app that never sends audio anywhere

Body:
Every dictation app I tried sent my audio to a server or wanted an account, for a model that could just run on the phone I already own. So I put Whisper on the device itself.

Echo runs WhisperKit locally on iPhone and Mac. It decodes live audio in two second windows so words show up while you're still talking, not after you stop. With Pro it also handles files: drop in a podcast, a lecture, a song, and it writes out the words, auto-detecting across every language Whisper knows. Nothing is uploaded, ever, and there's no sign-up.

Built with SwiftUI and WhisperKit (CoreML). Recording is free, with every language, history and export. Echo Pro adds audio files, both sides of a call on the Mac, clean up and summaries, and the most accurate model, for $1.99 a month or $14.99 a year with 3 days free.

Would love feedback, especially on accuracy across languages and where the live-decode latency still shows.

https://echo.jaybulb.com
