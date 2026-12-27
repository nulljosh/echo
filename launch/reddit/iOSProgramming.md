Note: "Show and Tell" flair required. Weekly self-promo thread is the safer route than a standalone post, check it's pinned before posting this. Public launch, App Store link fine.

Title: Show and Tell: on-device Whisper transcription with WhisperKit, no cloud call

Body:
Wanted dictation I could trust with anything personal, and every option phoned home for a model that runs fine on-device. Built Echo around WhisperKit instead.

The interesting part for this sub: `TranscriptionEngine` batches live audio in 2-second windows and only re-decodes the trailing ~8s each tick instead of the full rolling 30s buffer, so decode time stays flat as a recording gets longer. Model is picked automatically from device RAM at launch, no picker. WhisperKit's default cache lives in the purgeable HuggingFace Caches dir, so after first download Echo copies the model into Application Support so iOS doesn't purge it and force a re-download.

SwiftUI, iOS 17+, WhisperKit via SPM. Recording is free, with every language, history and export. Echo Pro adds audio files, both sides of a call on the Mac, clean up and summaries, and the most accurate model, for $1.99 a month or $14.99 a year with 3 days free.

Happy to talk through the CoreML/decoding side if anyone's building something similar.

https://apps.apple.com/app/id6782604262
