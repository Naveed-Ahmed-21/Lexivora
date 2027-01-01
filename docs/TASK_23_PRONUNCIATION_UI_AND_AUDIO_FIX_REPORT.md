# Task 23 — Simplify Pronunciation UI & Fix Speaking Audio Control Bug Report

**Date:** January 2, 2027  
**App Name:** `Articulation` (`com.naveed.lexivora`)  
**Repository:** `/home/naveed/Projects/Lexivora`  
**Physical Test Device:** Moto G54 5G (`ZD222F7VTZ`, Android 15)  
**SDK:** Flutter `3.47.9` / Dart `3.13.7` (`/home/naveed/fvm/versions/3.47.9/bin`)  
**Operating Cost:** ₹0 (no paid APIs or dependencies added)

---

## 1. Summary

Two focused fixes were implemented without redesigning unrelated screens or modifying pronunciation source data, Firebase config, AI Worker, or branding:

1. **Removed IPA notation and locale tags from all user-facing pronunciation displays**, keeping only the learner-friendly phonetic respelling (for example `abate → uh-BAYT`, `aberration → ab-uh-RAY-shun`, `altruistic → al-troo-IS-tik`, `acerbic → uh-SER-bik`, `zealous → ZEL-us`).
2. **Fixed Speaking Practice independent audio playback controls** by replacing the shared boolean `isTtsPlaying` with a single active playback identity (`SpeakingPlaybackSource.sentence` vs `SpeakingPlaybackSource.targetWord`), enforcing stop-before-start switching on the shared `TtsService`, protecting against stale asynchronous completion/error callbacks with generation IDs, and safely stopping/clearing playback on screen disposal.

---

## 2. IPA UI Removal (Data Preserved)

### UI & Presentation Changes

- **`lib/features/vocabulary/presentation/widgets/pronunciation_display.dart`**
  - Simplified `build()` to render **only** `learnerFriendly` (never `ipa`, `ipaAlternative`, `locale`, or `'Alt: ...'`).
  - Kept the optional `ipa`, `ipaAlternative`, `locale`, and `showAlternative` constructor parameters for source compatibility, ignored during rendering.
  - Updated `PronunciationDisplay.fromPronunciation()` to extract only `pronunciation?.learnerFriendly` (falling back to `fallbackPhonetic`).
  - Preserved `'Pronunciation pending review'` fallback when `showMissingFallback: true` and no learner-friendly respelling is present.
  - Used consistent typography (`titleSmall` / `w500` in expanded views, `bodySmall` / `w400` in compact views, `AppColors.textSecondary`).
  - No IPA is exposed in tooltips, semantics, or screen-reader labels.
- **`lib/features/vocabulary/presentation/widgets/word_card.dart`**
  - Guarded pronunciation spacing with `word.displayPhonetic != null` so entries without learner-friendly respelling do not render blank spacing.
- **`lib/features/vocabulary/presentation/word_detail_screen.dart`**
  - Removed `showAlternative: true` from `PronunciationDisplay.fromPronunciation(...)`.
- **`lib/features/practice/presentation/flashcard_session_screen.dart`**
  - Updated the flashcard back face to use `PronunciationDisplay.fromPronunciation(...)` guarded by `word.displayPhonetic != null`, so extended words (`word_301`–`word_1000`) also show their learner-friendly respelling consistently on both front and back.
- **`lib/features/speaking/presentation/speaking_session_screen.dart`**
  - Removed `ipa`, `ipaAlternative`, `locale`, and `showAlternative` arguments from both `PronunciationDisplay(...)` calls (word pronunciation and sentence speaking).

### Preserved Data & Attribution

- `lib/features/vocabulary/data/pronunciations/en_us_pronunciations.dart` — **untouched** (all 998 verified IPA records and 2 `needsReview` flags: `compendious`, `facetiousness`).
- `lib/features/vocabulary/data/pronunciations/vocabulary_pronunciations.dart` — **untouched** (300 original curated phonetic respellings preserved verbatim).
- `lib/features/vocabulary/domain/word_pronunciation.dart` and `lib/features/vocabulary/domain/vocabulary_word.dart` — **untouched**.
- `lib/features/speaking/domain/speaking_models.dart` and `speaking_exercise_generator.dart` — **untouched**.
- Settings → **Legal notices** (`open-dict-data/ipa-dict`, Wiktionary / Free Dictionary API attribution) — **untouched**.

---

## 3. Speaking Practice Audio Playback Architecture

### Root Cause

Previously, `SpeakingSessionState` stored a single boolean `isTtsPlaying` without identifying whether the full sentence or the target word owned playback:

- Pressing **Target Word Listen** (`overrideText: exercise.title`) set `isTtsPlaying = true`, which switched the **Sentence** button to `Stop speech` while the **Target Word** button stayed in its idle state.
- Tapping the other audio button while audio was active simply hit `if (state.isTtsPlaying) { await stopReferenceTts(); return; }` and never started the newly requested audio.
- Leaving `SpeakingSessionScreen` called `_ttsService.stop()` directly without clearing controller state on the non-`autoDispose` `speakingSessionProvider`.

### Fix Implemented

- **`lib/features/speaking/application/speaking_session_controller.dart`**
  - Added `enum SpeakingPlaybackSource { sentence, targetWord }`.
  - Replaced stored `isTtsPlaying` field on `SpeakingSessionState` with `final SpeakingPlaybackSource? activePlayback;` (`null` = idle).
  - Exposed derived getters:
    - `isTtsPlaying => activePlayback != null` (backward compatible)
    - `isSentenceTtsPlaying => activePlayback == SpeakingPlaybackSource.sentence`
    - `isTargetWordTtsPlaying => activePlayback == SpeakingPlaybackSource.targetWord`
  - Updated `toggleReferenceTts({SpeakingPlaybackSource? source, String? overrideText})`:
    - Resolves `effectiveSource` explicitly (`source` when provided, `targetWord` for `overrideText` or word exercises, `sentence` for sentence/conversation exercises).
    - If tapping the **currently active** control (`state.activePlayback == effectiveSource`), calls `stopReferenceTts()` and returns both controls to idle.
    - If switching to the **other** control while one is active, increments `_ttsGeneration` (invalidating stale callbacks), updates `activePlayback` to the new source, awaits `_enqueueTtsStop(ttsService)` to stop the prior utterance on the single shared `TtsService`, and then starts the new utterance.
    - Guards completion and error updates with `ref.mounted && sessionGen == _sessionGeneration && gen == _ttsGeneration` so stale callbacks never clear or overwrite a newer playback request.
  - Added `handleScreenDisposed(TtsService ttsService)`:
    - Immediately increments `_ttsGeneration` and enqueues `ttsService.stop()` on the serialized FIFO stop queue.
    - Clears `activePlayback` on a microtask if still mounted and no newer playback has started (avoiding synchronous Riverpod mutations during widget unmount).
  - Updated `retryCurrent()`, `cleanupActiveMedia()`, and `_advanceOrComplete()` to clear `activePlayback`.
- **`lib/features/speaking/presentation/speaking_session_screen.dart`**
  - Added reusable `_SpeakingAudioButton` widget using the existing Articulation design system (`OutlinedButton.icon` when idle with `Icons.volume_up_outlined`; solid `AppColors.primary` fill with `Icons.stop_rounded` when active — matching `AudioPlaybackCard` and `AudioIconButton`).
  - Wired Sentence Listen to `SpeakingPlaybackSource.sentence` and Target Word Listen to `SpeakingPlaybackSource.targetWord`.
  - Added explicit accessible `Semantics` labels for each exact action (e.g., `'Listen to sentence'` / `'Stop sentence audio'`, `'Listen to target word altruistic'` / `'Stop pronunciation for altruistic'`).
  - Cached `_sessionController` in `initState()` and invoked `_sessionController.handleScreenDisposed(_ttsService)` in `dispose()`.
- **`lib/core/services/tts_service.dart`**
  - Cleared `_lastSpeakError = null;` immediately before `await _tts.speak(trimmed)` so an error callback fired during the prior utterance's stop cannot falsely fail the new utterance.
  - Kept the single shared `FlutterTts` engine (no dual engines).

---

## 4. Automated Verification Results

| Check | Command | Result |
|---|---|---|
| Format (Task 23 files) | `dart format --output=none --set-exit-if-changed <modified files>` | **PASS** — 0 changes |
| Format (full repo) | `dart format --output=none --set-exit-if-changed lib test` | **NOTE** — 2 pre-existing untouched Task 22 files flagged (`vocabulary_pronunciations.dart`, `word_pronunciation.dart`); not modified to keep diff minimal |
| Static analysis | `flutter analyze` | **PASS** — No issues found (25.2s) |
| Full test suite | `flutter test` | **PASS** — **372 / 372 passed** |
| Diff hygiene | `git diff --check` | **PASS** — exit code 0 |
| APK secret scan | `unzip -p app-release.apk lib/arm64-v8a/libapp.so \| strings \| grep -E "gsk_...\|sk-..."` | **PASS** — `NO_GROQ_OR_OPENAI_KEYS_IN_APK` |

### Tests Added / Updated

- **`test/features/speaking/task23_pronunciation_and_audio_test.dart`** *(new)*:
  - `WordDetailScreen` hides IPA/locale and displays learner-friendly respelling.
  - `FlashcardSessionScreen` hides IPA/locale on front and back.
  - `QuizSessionScreen` hides IPA/locale and shows `PronunciationDisplay`.
  - `PronunciationDisplay.fromPronunciation` ignores IPA/alternatives/locale even when present.
  - `SpeakingSessionController` single-active-playback switching (sentence → target word → sentence), stop-before-start ordering, stale completion/error ignoring, manual stop, playback error recovery, and `handleScreenDisposed` cleanup.
  - `SpeakingSessionScreen` widget tests for Scenarios 1–5 (independent Stop states, never Stop on both controls simultaneously, reverse switching, manual stop, Back navigation stops active playback, word exercise hides IPA).
- **`test/features/vocabulary/pronunciation_coverage_test.dart`** *(updated)*:
  - Kept the 1,000-word dataset integrity test unchanged (`998` IPA, `998` respelling, `2` `needsReview`: `compendious`, `facetiousness`).
  - Updated `WordCard` test to assert IPA and locale are hidden while `ar-TIK-yuh-layt` remains visible on `360x640 / 1.3x`.
  - Added tests confirming `PronunciationDisplay` hides IPA/locale/alt even when passed directly, and falls back honestly to `'Pronunciation pending review'` when only IPA exists without a respelling.

---

## 5. Android Release APK Build & Moto G54 Verification

- **Build command:**
  ```bash
  export PATH="/home/naveed/fvm/versions/3.47.9/bin:$PATH"
  flutter build apk --release \
    --dart-define=AI_ENABLED=true \
    --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev
  ```
- **Artifact:** `build/app/outputs/flutter-apk/app-release.apk`
- **Exact size:** `64,001,670 bytes` (`64.0MB` Gradle report / `62M` `ls -lh`)
- **Install:** `adb -s ZD222F7VTZ install -r build/app/outputs/flutter-apk/app-release.apk` → **`Success`** (existing user progress preserved: `10 of 10 learned`, `2-day streak`, `5` speaking sessions / `25` attempts / `2m 04s` speaking time).
- **Build warning:** Pre-existing `flutter_tts` Kotlin Gradle Plugin (KGP) warning only.

### Live Verification on Moto G54 5G (`ZD222F7VTZ`)

Screenshots captured under conversation scratch directory `task23_live/`:

| Screenshot | Screen / Action | Verified Observation |
|---|---|---|
| `02_today_words.png` | Today → Daily words | Shows `nuance / NOO-ahns`, `idiosyncrasy / i-dee-oh-SIN-kruh-see`, `abjure / ab-JOOR`, `abrogate / AB-ruh-gayt` with speaker icons; **no IPA or `en-US`** in UI or `content-desc` |
| `03_word_detail.png` | Word Detail (`abjure`) | Shows `abjure`, `ab-JOOR`, `Listen (device TTS)`; **no IPA or `en-US`** |
| `04_vocab_list.png` | Vocabulary list | Shows `abate / uh-BAYT`, `aberration / ab-uh-RAY-shun`, `abjure / ab-JOOR`; **no IPA or `en-US`** |
| `05_flashcards.png` & `05b_flashcard_back.png` | Flashcards (front & back, `acerbic`) | Shows `acerbic / uh-SER-bik` on **both** front and back; **no IPA or `en-US`** |
| `06_quiz.png` | Multiple-choice quiz (`zealous`) | Shows `zealous / ZEL-us` with speaker button; **no IPA or `en-US`** |
| `07_sentence_idle.png` | Sentence speaking (`altruistic`, idle) | Shows `al-troo-IS-tik` (**no IPA/locale**); both buttons idle (`Listen (device TTS)`, `Listen to “altruistic”`) |
| `08_sentence_playing.png` | Scenario 1: tapped Sentence Listen | Only Sentence button switched to solid **`Stop speech`**; Target Word stayed **`Listen to “altruistic”`** |
| `09_word_switched.png` | Scenario 2: tapped Target Word Listen mid-sentence | Sentence returned to **`Listen (device TTS)`**; Target Word switched to solid **`Stop “altruistic”`** |
| `10_after_completion.png` | Natural completion | Both buttons returned cleanly to idle with no error banner |
| `11_switched_back_to_sentence.png` | Scenario 3: tapped Sentence Listen mid-word | Target Word returned to **`Listen to “altruistic”`**; Sentence switched to solid **`Stop speech`** |
| `12_manual_stop.png` | Scenario 4: tapped active Stop button | Both buttons returned cleanly to idle |
| Back navigation while playing | Scenario 5: tapped Back during playback | Returned cleanly to Exercise selection with no crashes |

- **Logcat (`AndroidRuntime:E`, `flutter:E`, `TextToSpeech:E`):** **Zero errors**.

---

## 6. Known Limitations & Remaining Items

- **Acoustic verification over ADB:** While UI state transitions, control exclusivity, stop-before-start sequencing, completion reset, and clean `TextToSpeech:E` logcat were verified directly on the physical Moto G54, automated ADB inspection cannot listen to the device speaker output directly. Please perform a quick audible check on the handset to confirm spoken sentence vs. target-word audio with zero audible overlap.
- **Pre-existing formatting outside Task 23 scope:** `lib/features/vocabulary/data/pronunciations/vocabulary_pronunciations.dart` and `lib/features/vocabulary/domain/word_pronunciation.dart` were not reformatted to keep the diff strictly scoped to Task 23.
- **Pre-existing Gradle/KGP warning:** `flutter_tts` still logs Flutter's future KGP deprecation warning during release build.
- **Git state:** No commits, pushes, resets, stashes, or cleans were performed.

112