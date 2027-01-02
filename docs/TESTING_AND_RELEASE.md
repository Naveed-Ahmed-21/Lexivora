# Testing and Release — Lexivora

## 1. Local verification

Run from the project root:

```bash
fvm flutter pub get
fvm dart format lib test
fvm flutter analyze
fvm flutter test
```

Do not report a command as passed unless it was actually run and its exit status was successful.

## 2. Core smoke-test journeys

### Onboarding and account
- Fresh install opens onboarding.
- Navigation does not create loops.
- Authentication success and failure states are correct.
- Sign-out returns to the expected unauthenticated route.

### Vocabulary
- Daily list contains 10 stable words.
- Word details display all available fields.
- Missing synonyms/antonyms are handled cleanly.
- Search works and empty results are shown.
- TTS starts, stops, and handles unavailable voices.

### Learning
- Flashcard reveal and self-rating work.
- Quiz validates answers and calculates score.
- Repeated taps do not duplicate submissions.
- Progress survives app restart and account changes correctly.

### Speaking
- Automated tests cover runtime English TTS accent detection (`en-IN`, `en-GB`, `en-US`), deterministic fallback (`preferred` → `en-US` → `en-GB` → `en-IN` → system default), preference persistence, live locale switching without app restart, and disabled unavailable options on compact screens.
- Automated tests cover text normalization (including edge single-quotes vs contractions), exact vs differing vs empty vs open-ended comparison, `SpeakingAttempt` validation, repository persistence/deduplication/concurrency/corruption safety, `SpeakingSessionController` lifecycle (listening, partial/final, stop with bounded processing timeout, cancel, retry, permission denied, unavailable, timeout, `noSpeech`, TTS mutual exclusion, save failure recovery), progress aggregation separation, and widget flows including `360x640` / `1.3x` text scale.
- Post-Android-testing reliability coverage verifies: (a) `flutter_tts` `result == 0` interruption/stop semantics on Android never trigger a false missing-voice warning, voice enumeration failures fall back cleanly, and `TtsPlaybackNotifier` ignores stale errors when switching words; (b) speaking exercise transitions and finalized results invalidate `_listenGeneration`/`_exerciseGeneration` and native plugin callbacks so late `onResults`/`onStatus` events cannot leak transcripts or falsely match against a stale exercise target; (c) local Damerau-Levenshtein typo suggestions (`VocabularySearch`) and results-above-definition layout in `VocabularyListScreen`.
- Task 06A (Word Pronunciation Android reliability): `DeviceSpeechRecognitionService` sets `cancelOnError: false` so Android `ERROR_NO_MATCH`/`ERROR_SPEECH_TIMEOUT`/`ERROR_CLIENT` do not abort delayed results; Word Pronunciation uses `listenFor: 25s` and `pauseFor: 5s` (Sentence Speaking `15s/3s` and Conversation `30s/4s` unchanged); `stopListening()` waits in `processing` (bounded 5s timeout) instead of immediately finalizing from `partialTranscription` when Android flips `isListening = false` synchronously; and `notListening` transitions Word Pronunciation to `processing` while awaiting the final callback.
- Task 06A.1 (partial-transcript recovery): when Android ends a recognition session (explicit Stop, `done`, `noSpeech`, or empty `isFinal`) without a non-empty final transcript, `SpeakingSessionController` preserves the latest non-empty partial transcript from the **same** active generation (allowing a 600ms grace window after `done` for late `isFinal: true` results), tracks `receivedFinalResult`, `usedPartialFallback`, and `completionReason` explicitly, never overwrites a non-empty live transcript with an empty partial, and never turns genuine errors (`permissionDenied`, `unavailable`, `network`, `timeout`, `interrupted`, `unexpected`) into partial recovery.
- Task 06J (speaking feedback & articulation assessment): automated tests cover deterministic Levenshtein word-sequence alignment (`matched`, `missing`, `substituted`, `extra`, repeated words, case/punctuation/Unicode normalization, empty transcripts), speaking pace WPM formula and guards (`duration >= 1500ms`, excludes zero/negative/empty/single-word exercises), configurable evaluator thresholds (`high >= 85%`, `partial >= 50%`, `low < 50%`, `noSpeech`, `openEnded`), backward-compatible `SpeakingAttempt` persistence rejecting malformed feedback fields, retry clearing prior transcript/duration/feedback without duplicate attempts, and `SpeakingResultView` widget rendering at `360x640` / `1.3x` text scale. Does **not** measure phoneme-level accuracy, word stress, intonation, or speaker confidence.
- Task 06K (structured speaking modes): automated tests cover the 65-exercise catalog (`15` Daily Conversation, `15` Interview Practice without memorized scripts, `15` Meeting Practice, `20` One-Minute Speaking topics), unique IDs, Beginner/Intermediate/Advanced coverage, exposure-based rotation, difficulty filtering without altering global learning level, one-minute active-listening target timer (early stop, target reached, retry reset, single completion persistence), backward-compatible `SpeakingAttempt` serialization rejecting malformed structured fields, and compact-screen UI rendering at `360x640` / `1.3x` text scale. Physical-device testing remains pending.
- Task 29 (continuous listening & multi-segment restarts): `AndroidSpeechRecognizerChannel.kt`, `DeviceSpeechRecognitionService`, `SpeakingSessionController`, and `AiRoleplayController` replace single-shot cutoffs with bounded multi-segment restarts preserving partial/final transcripts across restarts and disposing cleanly on exit/error. Current budgets: Word Pronunciation `25s` / `5s` pause, Sentence Speaking `45s` / `5s` pause (total cap `45s`), Conversation & AI Roleplay `60s` / `6s` pause (total cap `90s`), One-Minute Speaking `75s` / `6s` pause.
- Note on Flutter frame-time warning (`platform_configuration.cc(475): Reported frame time is older than the last one; clamping.`): observed both during TTS utterance playback (`Utterance ID has started/completed`) and speaking sessions. Originates in the Flutter engine / Android Choreographer VSync timestamp handling (commonly on variable-refresh displays such as 120Hz or during system overlay transitions). Not suppressed and no evidence links it to recognition failure.
- All automated tests use `FakeSpeechRecognitionService` and `FakeTtsService` so no microphone hardware is required.
- Required platform permissions configured:
  - Android (`AndroidManifest.xml`): `RECORD_AUDIO`, `INTERNET`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, and `<queries>` intents for `PROCESS_TEXT` and `android.speech.RecognitionService`.
  - iOS (`Info.plist`): `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription`.
- **Platform, device & release limitations:**
  - `speech_to_text` does not support Linux desktop speech recognition, and Android/iOS Bluetooth headset permissions (`BLUETOOTH*`) are not declared.
  - **Android release signing & backup hardening (Task 32):** `android/app/build.gradle.kts` now loads production upload signing from gitignored `android/key.properties` or env vars (`ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`) and fails fast on `assembleRelease`/`bundleRelease` when absent — never falling back to debug signing. `AndroidManifest.xml` sets `android:allowBackup="false"` with `backup_rules.xml` and `data_extraction_rules.xml` blocking cloud backup and Android 12+ device transfer of local prefs/auth caches/encrypted BYOK storage. **Production-signed APK and `.aab` are currently blocked until the local upload keystore is created.** Previous Task 31 debug-signed APK (`67,323,323` bytes, SHA-256 `a49a1424466e524ffc1c7c3aa0adbd07ff98370dac0a74fdeb2dfedb6129cf42`, `CN=Android Debug`) is for local sideload testing only, **not** Play Store submission.
  - **Physical-device verification (Task 30 pending):** Task 29 APK installed on `Nothing A015` (Android 16) with zero startup crashes and surviving scheduled alarms, but interactive testing of auth/logout switching, all 4 continuous-listening speaking modes, cross-device sync (two devices), and Task 31/32 builds remains pending on an unlocked device.
  - **Release hardening considerations:** R8 minification (`isMinifyEnabled`) and resource shrinking (`isShrinkResources`) remain disabled pending reflection/smoke testing; `AppColors.textMuted` (`#7B827A`) yields `3.65:1` / `3.95:1` / `3.43:1` contrast on `#F7F6F0` / `#FFFFFF` / `#F0EFE8` (below WCAG AA `4.5:1` for small text; kept untouched to preserve `docs/DESIGN_SYSTEM.md` and `test/app/theme_test.dart` pending design approval).
  - **Backend / iOS gaps:** `firestore.rules` `hasOnlyAllowedFields` on `users/{uid}/preferences/current` does not yet include notification/quiet-hours fields; remote FCM HTTP v1 sending is not implemented on the ₹0 Cloudflare Worker backend; iOS IPA requires macOS/Xcode, Apple signing, and APNs credentials for remote push.
- Permission prompt is clear.
- Start, stop, cancel, and error paths work.
- Transcript is displayed accurately as returned by the platform.
- Unsupported service/network conditions are handled.

### Progress
- Streaks use the defined local-day policy.
- Date/timezone boundaries are tested.
- Challenge completion is not duplicated.

## 3. Android release

```bash
fvm flutter build apk --release \
  --dart-define=AI_ENABLED=true \
  --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev
```

Expected default output:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Latest Task 31 build metadata:
- Size: `67,323,323` bytes (`67.3MB`)
- SHA-256: `a49a1424466e524ffc1c7c3aa0adbd07ff98370dac0a74fdeb2dfedb6129cf42`
- Signing certificate: `CN=Android Debug` (V2 Signer SHA-256 `30a57273b93fce017f71feae7361b879239dfff25b9df90bca0439d901e79bd3`) — **not** Play Store signed
- Secret scan: `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK`

Install and test the actual release APK on an unlocked physical device before final submission. Debug testing is not a substitute for release smoke testing.

## 4. iOS release

Linux cannot run Xcode or produce a native iOS archive locally. Use a macOS build runner (for example, a properly configured Codemagic workflow or a Mac) with:
- Apple Developer team access as required.
- Bundle identifier.
- Distribution certificate/signing identity.
- Provisioning profile appropriate to the intended distribution.
- Required entitlements and capabilities.

An IPA's installability depends on its signing and provisioning. Confirm whether the recipient expects Ad Hoc, enterprise, or TestFlight/App Store distribution. Do not request or use another person's credentials insecurely.

## 5. Release evidence

Record:
- Git commit.
- App version and build number.
- Build command and result.
- Device model and OS version.
- Test scenarios and pass/fail results.
- Known limitations.
- Signing/distribution method for iOS.

Never claim the app is bug-free. State that the app passed the listed tests and disclose known issues.
