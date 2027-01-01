# Lexivora — Final Assignment Requirements Audit (Task 06D)

**Audit date:** December 30, 2026  
**Target deadline:** January 2, 2027 (3 days remaining)  
**Repository:** `/home/naveed/Projects/Lexivora`  
**Branch / HEAD:** `main` at `49f894c` (`feat: add speaking and pronunciation practice`) + uncommitted local work (TTS fixes, vocabulary search, Tasks 06A, 06A.1, 06B, 06C)  
**Assignment reference:** `/home/naveed/Downloads/Articulation App.pdf` (2 pages)  
**Audit scope:** Audit-only. No application code, tests, dependencies, vocabulary data, or UI were modified. No commit or push was performed.

---

## 1. Executive Summary

Lexivora has a strong, well-tested **local-first MVP core**: clean feature-first Flutter architecture, Riverpod 3, GoRouter, bundled offline Inter v4.1 typography, a curated **1,000-word** vocabulary library (`400` Beginner / `350` Intermediate / `250` Advanced), deterministic 10-word daily sessions, typo-tolerant search, Word Detail view, flashcards with SM-2-style spaced repetition, multiple-choice quizzes, word matching, sentence completion, progress dashboard with history/charts, runtime English TTS accent selection, and a hardened speech-to-text speaking module.

**Automated health (latest verified run prior to this audit-only doc, zero code changes since):**
- `dart format --output=none --set-exit-if-changed lib test` → exit `0` (`113 files, 0 changed`)
- `flutter analyze` → exit `0` (`No issues found!`)
- `flutter test` → exit `0` (`181/181` passed)
- `git diff --check` → exit `0`
- Android debug APK present (`build/app/outputs/flutter-apk/app-debug.apk`, `124M`, built Dec 30 12:40)

**However, against the full assignment PDF (`Articulation App.pdf`), critical gaps and verification blockers remain before the January 2, 2027 deadline:**
- **49 audited requirements:**
  - **IMPLEMENTED & VERIFIED:** `19` (`38.8%`)
  - **IMPLEMENTED** *(needs physical-device / live platform verification)*: `7` (`14.3%`)
  - **PARTIALLY IMPLEMENTED:** `6` (`12.2%`)
  - **NOT IMPLEMENTED:** `17` (`34.7%`)
  - **NOT APPLICABLE:** `0` (`0.0%`)
- **Primary P0 delivery blockers:**
  1. Unverified real-device Android smoke testing for **Tasks 06A/06A.1** (Word Pronunciation partial-transcript recovery, mic permissions, STT lifecycle) and **TTS** (voice enumeration, accent switching `en-IN`/`en-GB`/`en-US`, live audio playback).
  2. **Android release build is not signed or built** (`android/app/build.gradle.kts:33-35` still uses debug signing keys; no `android/key.properties`, no `app-release.apk`).
  3. Uncommitted local working tree spanning multiple tasks (TTS fixes, fuzzy search, 06A, 06A.1, 06B, 06C) needs clean review & commit before final release tagging.
- **Notable PDF gaps (P1):**
  - PDF p.2 explicitly lists **learning streaks** and a **30-day learning challenge** — both are **not implemented** yet and are realistically achievable locally before Jan 2.
  - PDF p.1 lists **Hindi or regional-language support**, **initial vocabulary/speaking placement test**, **AI role-plays** (interview/meeting/daily), **1-minute topic talks**, **pronunciation/stress/pace scoring**, **badges**, **weekly challenges**, **Firebase**, and **AI feedback**. Do **not** fake any of these — clearly disclose out-of-scope / future items in the submission report unless genuinely implemented and verified.

> **PDF Requirement Ambiguity (preserved from `docs/PRODUCT_REQUIREMENTS.md:154`):** Page 1 states "5 words daily" while page 2 states "10 new vocabulary words every day" and "learn 10 new words daily". Lexivora consistently implements **10 words daily**.

---

## 2. Complete Requirements Matrix

Status definitions (strictly applied):
- **IMPLEMENTED & VERIFIED**: Exists in source and verified by passing automated tests (or local build evidence) without pending hardware/release verification.
- **IMPLEMENTED**: Exists in source with passing unit/fake-service tests, **not yet verified on a physical device / live engine**.
- **PARTIALLY IMPLEMENTED**: Working implementation exists, but a material aspect of the PDF requirement is missing.
- **NOT IMPLEMENTED**: Absent from the codebase.
- **NOT APPLICABLE**: Outside applicability.

Priorities: **P0** = critical submission blocker · **P1** = important assignment requirement · **P2** = useful improvement, not essential for submission.

### A. Onboarding *(PDF p.1 §3)*

| # | Requirement | Status | Source Paths & Lines | Test References | Remaining Work | Priority |
|---|---|---|---|---|---|---|
| A1 | Initial vocabulary assessment | **NOT IMPLEMENTED** | Absent in `lib/features/onboarding/` | None | Add short diagnostic quiz (if prioritized) or disclose as future work | P1 |
| A2 | Speaking assessment | **NOT IMPLEMENTED** | Absent in `lib/features/onboarding/` | None | Requires validated pronunciation assessment (not STT alone); disclose honestly | P2 |
| A3 | Automatic learning-level determination | **NOT IMPLEMENTED** | `lib/features/practice/domain/learning_level.dart:5-8` (neutral fallback `intermediate`, manual selection in `learning_level_screen.dart`) | `test/features/practice/learning_foundation_test.dart` | Map assessment score → level if A1 is added, else keep explicit manual picker | P1 |
| A4 | Learning goals selection | **PARTIALLY IMPLEMENTED** | `lib/features/onboarding/domain/onboarding_state.dart:2-20` (`LearningFocus`), `onboarding_screen.dart:339-393` | `test/features/onboarding_flow_test.dart` | Focus persists locally but does not yet adapt daily words or set a daily time target (`10–15 min`) | P1 |
| A5 | Persistent onboarding state | **IMPLEMENTED & VERIFIED** | `lib/features/onboarding/application/onboarding_controller.dart:54-62`, `lib/core/services/preferences_service.dart:19-22`, `lib/features/splash/presentation/splash_screen.dart:40-44` | `test/features/onboarding_flow_test.dart` (3 tests) | None for local mode | P0 |

### B. Vocabulary *(PDF p.1 §4, p.2)*

| # | Requirement | Status | Source Paths & Lines | Test References | Remaining Work | Priority |
|---|---|---|---|---|---|---|
| B1 | Commonly used English vocabulary | **PARTIALLY IMPLEMENTED** | `lib/features/vocabulary/data/local_vocabulary_seed.dart:6-11,472-481`, `seed_*_words*.dart` (1,000 entries total) | `test/features/vocabulary/vocabulary_library_quality_test.dart` (7 tests) | PDF p.2 asks for "all commonly used English words"; Lexivora provides a curated 1,000-word starter library (honestly disclosed as not a complete dictionary) | P1 |
| B2 | 10 new words daily | **IMPLEMENTED & VERIFIED** | `lib/features/vocabulary/domain/daily_session.dart`, `local_vocabulary_repository.dart:44-89`, `today_screen.dart:22-108` | `test/features/vocabulary/vocabulary_repository_test.dart` (6 tests), `vocabulary_library_quality_test.dart`, `preferences_personalization_test.dart` | None (note p.1 says 5 vs p.2 says 10; resolved to 10) | P0 |
| B3 | Simple definitions | **IMPLEMENTED & VERIFIED** | All 1,000 entries in `lib/features/vocabulary/data/*.dart` (1,000 unique non-empty definitions) | `vocabulary_library_quality_test.dart` | Optional external dictionary/editorial review of 700 new entries | P0 |
| B4 | Hindi or regional-language meanings | **NOT IMPLEMENTED** | `lib/features/vocabulary/domain/vocabulary_word.dart:21-48` (no regional field; 0/1,000 entries have Hindi/regional meanings) | None | Add optional field + reviewed translations if required by evaluator, or disclose as planned | P1 |
| B5 | Audio pronunciation | **IMPLEMENTED** | `lib/core/services/tts_service.dart:42-296`, `lib/core/services/english_accent.dart:5-60`, `lib/features/vocabulary/presentation/widgets/audio_playback_button.dart:10-100` | `test/core/services/speech_and_tts_reliability_test.dart` (17 tests), `tts_playback_test.dart` (5 tests), `accent_selection_test.dart` (6 tests) | Re-verify audible playback & accent switching (`en-IN`/`en-GB`/`en-US`) on physical Android device; note synthesized TTS vs human audio | P0 |
| B6 | Example sentences | **IMPLEMENTED & VERIFIED** | 1,000/1,000 entries have 1–2 examples (`{1: 970, 2: 30}`), each with >=1 unambiguous maskable example | `vocabulary_library_quality_test.dart` | None | P0 |
| B7 | Synonyms and antonyms | **PARTIALLY IMPLEMENTED** | Dataset audit: `904/1,000` have synonyms (`96` empty), `548/1,000` have antonyms (`452` empty); UI shows honest empty copy in `word_detail_screen.dart:204-214` | `vocabulary_library_quality_test.dart`, `vocabulary_screens_test.dart` | PDF p.2 says "for every word"; honest omission is linguistically right for concrete nouns without direct antonyms — explain in submission notes | P1 |
| B8 | Vocabulary search and browsing | **IMPLEMENTED & VERIFIED** | `lib/features/vocabulary/domain/vocabulary_search.dart:7-189`, `vocabulary_list_screen.dart:25-140` | `test/features/vocabulary/vocabulary_search_test.dart` (7 tests), `vocabulary_screens_test.dart` (4 tests), `vocabulary_library_quality_test.dart` | None | P0 |
| B9 | Difficulty classification | **IMPLEMENTED & VERIFIED** | `vocabulary_word.dart:2-18` (`400` Beginner / `350` Intermediate / `250` Advanced); wired into Today, Browse, Flashcards, Quiz, Matching, Sentences, Speaking | `vocabulary_library_quality_test.dart`, `preferences_personalization_test.dart` (9 tests) | None (future optional CEFR A1–C2 mapping) | P1 |
| B10 | Word detail screens | **IMPLEMENTED & VERIFIED** | `lib/features/vocabulary/presentation/word_detail_screen.dart:17-271` | `vocabulary_screens_test.dart` (4 tests) | Note: `phonetic` exists on `300/1,000` (`word_001`–`word_300`); omitted on `word_301`–`word_1000` to avoid unverified guides | P0 |

### C. Articulation and Speaking *(PDF p.1 §6–7, p.2)*

> **Evaluation rule:** Speech-to-text transcription alone is **not** counted as pronunciation assessment.

| # | Requirement | Status | Source Paths & Lines | Test References | Remaining Work | Priority |
|---|---|---|---|---|---|---|
| C1 | Word pronunciation practice (STT transcript) | **IMPLEMENTED** | `lib/features/speaking/presentation/speaking_home_screen.dart:22-59,184-193`, `speaking_session_screen.dart`, `speaking_session_controller.dart:17-110+` | `speaking_controller_test.dart` (31 tests), `speaking_screens_test.dart` (8 tests), `speaking_domain_and_repository_test.dart` (17 tests) | Re-verify full real-device flow on Moto G54 after Task 06A/06A.1 changes | P0 |
| C2 | Microphone permissions | **IMPLEMENTED** | `android/app/src/main/AndroidManifest.xml:2-3,47-49`, `ios/Runner/Info.plist:27-30`, `lib/core/services/speech_recognition_service.dart:101-110+` | `test/core/services/speech_and_tts_reliability_test.dart` (17 tests) | Test runtime grant, deny, permanent deny, and revoke on physical Android device | P0 |
| C3 | Speech-recognition reliability | **IMPLEMENTED** | `speech_recognition_service.dart:44-110+` (`cancelOnError: false`), `speaking_session_controller.dart:29-35,48-50` (`25s/5s`, `600ms` grace window, partial fallback, generation guards, TTS mutual exclusion) | `speaking_controller_test.dart`, `speaking_screens_test.dart`, `speech_and_tts_reliability_test.dart` | Physical-device verification of `benefit`, `combine`, pauses, and explicit Stop (previous failures drove Tasks 06A/06A.1) | P0 |
| C4 | Expected vs recognized word comparison | **IMPLEMENTED & VERIFIED** *(enhanced Task 06J)* | `lib/features/speaking/domain/transcription_comparator.dart:7-87`, `lib/features/speaking/domain/speaking_feedback.dart` (Wagner–Fischer word alignment: matched/missing/substituted/extra + coverage %), `lib/features/speaking/presentation/widgets/speaking_result_view.dart` | `speaking_domain_and_repository_test.dart`, `speaking_feedback_test.dart` | Honest normalized word-sequence alignment & coverage, not phonetic scoring; physical-device check pending for new UI | P1 |
| C5 | Pronunciation accuracy feedback | **NOT IMPLEMENTED** | Explicitly disclaimed in `speech_recognition_service.dart:46-47`, `speaking_home_screen.dart:126`, `speaking_result_view.dart:11`, `progress_dashboard_screen.dart:435` | None | Requires validated speech-assessment SDK/API (e.g. Azure Pronunciation Assessment or dedicated ML model); do not fabricate scores | P1 |
| C6 | Word stress feedback | **NOT IMPLEMENTED** | No stress analysis engine in `lib/` | None | Requires acoustic/forced-alignment analysis; disclose as future scope | P2 |
| C7 | Speaking pace feedback | **PARTIALLY IMPLEMENTED** *(updated Task 06J)* | `lib/features/speaking/domain/speaking_feedback.dart` (`SpeakingPace`: WPM from active listening duration `>= 1.5s` and recognized word count; shown neutrally in `SpeakingResultView` & `SpeakingHistoryScreen`) | `test/features/speaking/speaking_feedback_test.dart` | Measures active listening duration (not raw audio/VAD speech time or pause-rate); physical-device verification pending | P2 |
| C8 | Recording and privacy behaviour | **IMPLEMENTED & VERIFIED** | `lib/features/speaking/data/local_speaking_repository.dart:16` (raw audio never saved; text transcripts only under `speaking_attempts_v1`) | `speaking_domain_and_repository_test.dart` | Optional: local audio clip self-playback if PDF p.1 "record themselves" expects replay (currently STT transcript only) | P1 |
| C9 | One-minute topic speaking | **IMPLEMENTED** *(Task 06K)* | `lib/features/speaking/data/structured_speaking_exercises.dart` (20 topics across 3 levels), `speaking_session_controller.dart` (`60s` active-listening timer supporting early/manual stop) | `test/features/speaking/structured_speaking_modes_test.dart` | Physical-device verification of 60s Android STT session (`listenFor: 65s`) pending | P1 |
| C10 | Interview role-play | **PARTIALLY IMPLEMENTED** *(Task 06K — curated self-practice, not AI)* | `lib/features/speaking/data/structured_speaking_exercises.dart` (15 question prompts with talking points, no memorized scripts) | `structured_speaking_modes_test.dart` | Static single-turn curated prompts (no multi-turn AI dialogue) | P1 |
| C11 | Meeting role-play | **PARTIALLY IMPLEMENTED** *(Task 06K — curated self-practice, not AI)* | `lib/features/speaking/data/structured_speaking_exercises.dart` (15 workplace scenarios with objectives & useful phrases) | `structured_speaking_modes_test.dart` | Static single-turn curated prompts (no multi-turn AI dialogue) | P1 |
| C12 | Daily conversation role-play | **PARTIALLY IMPLEMENTED** *(enhanced Task 06K)* | `conversation_prompts.dart` (10) + `structured_speaking_exercises.dart` (`15` scenario prompts with helpful phrases) | `speaking_domain_and_repository_test.dart`, `speaking_screens_test.dart`, `structured_speaking_modes_test.dart` | Static single-turn curated prompts (no multi-turn/AI dialogue) | P1 |

### D. Learning and Motivation *(PDF p.1 §5 & §8, p.2)*

| # | Requirement | Status | Source Paths & Lines | Test References | Remaining Work | Priority |
|---|---|---|---|---|---|---|
| D1 | Daily quizzes (MCQ) | **IMPLEMENTED & VERIFIED** | `lib/features/practice/domain/quiz_generator.dart`, `quiz_models.dart`, `presentation/quiz_session_screen.dart`, `data/local_quiz_attempt_repository.dart` | `test/features/practice/quiz_test.dart` (15 tests) | None | P0 |
| D2 | Vocabulary tests (word matching) | **IMPLEMENTED & VERIFIED** | `lib/features/practice/domain/matching_generator.dart`, `presentation/matching_session_screen.dart` | `test/features/practice/matching_and_sentences_test.dart` (8 tests) | None | P1 |
| D3 | Flashcards | **IMPLEMENTED & VERIFIED** | `lib/features/practice/presentation/flashcard_session_screen.dart`, `application/flashcard_session_controller.dart`, `widgets/flashcard_completion_view.dart` | `test/features/practice/flashcards_test.dart` (6 tests) | None | P0 |
| D4 | Spaced repetition | **IMPLEMENTED & VERIFIED** | `lib/features/practice/domain/spaced_repetition_scheduler.dart:24-199`, `data/local_practice_repository.dart:20-102` | `test/features/practice/learning_foundation_test.dart` (14 tests) | None (documented SM-2-style scheduler with serialized writes & corruption backup) | P0 |
| D5 | Sentence-making exercises | **PARTIALLY IMPLEMENTED** | `lib/features/practice/domain/sentence_completion_generator.dart`, `presentation/sentence_completion_screen.dart` (fill-in-the-blank only; no free-form sentence writing) | `matching_and_sentences_test.dart` (8 tests) | Free-form sentence composition with feedback is not implemented | P1 |
| D6 | Daily progress | **IMPLEMENTED & VERIFIED** | `today_screen.dart:111-140+`, `progress_dashboard_screen.dart:29-240`, `progress_aggregator.dart:96-120+` | `test/features/practice/progress_test.dart` (7 tests) | None (speaking metrics separated from quiz accuracy) | P0 |
| D7 | Learning history | **IMPLEMENTED & VERIFIED** | `progress_dashboard_screen.dart:146-173`, `session_detail_screen.dart`, `speaking_history_screen.dart` | `progress_test.dart`, `speaking_screens_test.dart` | None | P1 |
| D8 | Learning streaks | **NOT IMPLEMENTED** | Absent across `lib/` (grep for `streak` returned 0 code matches) | None | **High-value quick win before Jan 2** — compute consecutive local calendar days from real persisted activity | P1 |
| D9 | Badges | **NOT IMPLEMENTED** | Absent across `lib/` | None | Future / optional gamification (derive only from real events if added) | P2 |
| D10 | Weekly challenges | **NOT IMPLEMENTED** | Absent across `lib/` | None | Future / optional | P2 |
| D11 | 30-day learning challenge | **NOT IMPLEMENTED** | Absent across `lib/` | None | **Listed explicitly on PDF p.2** — achievable local feature if prioritized on Dec 31 | P1 |

### E. Technology and Delivery *(PDF p.1 §9–10)*

| # | Requirement | Status | Source Paths & Lines | Test References | Remaining Work | Priority |
|---|---|---|---|---|---|---|
| E1 | Flutter implementation & architecture | **IMPLEMENTED & VERIFIED** | `lib/` feature-first layout, `pubspec.yaml:30-45`, `lib/app/router.dart`, `lib/app/main_shell.dart` | Full suite: `181/181` tests (`test/`) | Clean up legacy `wordrise.iml` / `android/wordrise_android.iml` (non-blocking) | P0 |
| E2 | Firebase integration status | **NOT IMPLEMENTED** | `pubspec.yaml:39-41` declares `firebase_core`, `firebase_auth`, `cloud_firestore`; **0 imports/calls in `lib/`**; no `google-services.json` or `GoogleService-Info.plist` | None | Either configure Firebase Auth/Firestore + security rules (time-intensive) or clearly document local-first MVP status & keep unused plugins out of claims | P1 |
| E3 | Speech recognition integration | **IMPLEMENTED** | `pubspec.yaml:43` (`speech_to_text: ^7.5.0`), `lib/core/services/speech_recognition_service.dart` | `speech_and_tts_reliability_test.dart`, `speaking_controller_test.dart` | Physical Android device verification (Moto G54) pending | P0 |
| E4 | Text-to-speech integration | **IMPLEMENTED** | `pubspec.yaml:42` (`flutter_tts: ^4.2.5`), `lib/core/services/tts_service.dart` | `speech_and_tts_reliability_test.dart`, `tts_playback_test.dart`, `accent_selection_test.dart` | Physical Android device verification pending (note KGP future Flutter warning for `flutter_tts`) | P0 |
| E5 | AI feedback | **NOT IMPLEMENTED** | Zero AI SDK/API references in `pubspec.yaml` or `lib/` | None | Out of scope without approved API/backend & key security; never fabricate AI claims | P1 |
| E6 | Backend and cloud persistence | **NOT IMPLEMENTED** | `lib/main.dart:20-30` initializes `SharedPreferences` only; all repositories are local | Repository unit tests | Same as E2 | P1 |
| E7 | Android build configuration | **IMPLEMENTED & VERIFIED** | `android/app/build.gradle.kts:8,18` (`com.naveed.lexivora`), `android/app/src/main/kotlin/com/naveed/lexivora/MainActivity.kt`, `app-debug.apk` (`124M`) | Local debug build succeeded Dec 30 12:40 | Address `flutter_tts` KGP warning in future upgrade cycle | P0 |
| E8 | Release build readiness | **PARTIALLY IMPLEMENTED** | `android/app/build.gradle.kts:31-37` (`// TODO: Add your own signing config`, uses `debug` keys); no `android/key.properties`; no `app-release.apk`; iOS IPA requires macOS/Xcode/Apple signing | None for release APK | Configure release signing (or clearly label debug-signed release APK for evaluation), run `flutter build apk --release`, install & smoke-test on Moto G54 | P0 |
| E9 | Permissions configuration | **IMPLEMENTED** | `android/app/src/main/AndroidManifest.xml:2-3,47-49`, `ios/Runner/Info.plist:27-30` | Unit/service tests | Verify live Android permission dialog & denied recovery on device; note Bluetooth headset permissions not yet declared | P0 |
| E10 | Offline functionality | **IMPLEMENTED & VERIFIED** | Bundled Inter fonts (`pubspec.yaml:69-79`), local 1,000-word dataset, local `SharedPreferences` persistence | `theme_test.dart`, `vocabulary_repository_test.dart`, `vocabulary_library_quality_test.dart` | Note: offline STT/TTS depends on installed device speech packs | P0 |
| E11 | Error handling | **IMPLEMENTED & VERIFIED** | `lib/core/errors/app_failure.dart`, FIFO write serialization & corruption backup in `local_practice_repository.dart`, `local_quiz_attempt_repository.dart`, `local_speaking_repository.dart`, explicit UI states | `learning_foundation_test.dart`, `quiz_test.dart`, `speaking_domain_and_repository_test.dart`, `speech_and_tts_reliability_test.dart` | None | P0 |

---

## 3. Implemented and Verified Features (`19`)

- **A5** Persistent onboarding state
- **B2** 10 new words daily (deterministic per local calendar day + level)
- **B3** Simple definitions (1,000/1,000 unique)
- **B6** Example sentences (1,000/1,000, every entry unambiguously maskable)
- **B8** Vocabulary search and browsing (case-insensitive + fuzzy Damerau-Levenshtein suggestions + reactive level filter)
- **B9** Difficulty classification (400 Beginner / 350 Intermediate / 250 Advanced)
- **B10** Word detail screens (with honest empty states & daily toggle)
- **C4** Expected vs recognized word comparison (normalized exact comparison)
- **C8** Recording and privacy behaviour (no raw audio persisted)
- **D1** Daily quizzes (MCQ with deterministic distractors, duplicate guard, review)
- **D2** Vocabulary tests (word-to-meaning matching)
- **D3** Flashcards (flip/reveal + 4 ratings + completion summary)
- **D4** Spaced repetition (SM-2-style scheduler, serialized persistence, corrupt backup)
- **D6** Daily progress (Today + Progress Dashboard with real charts)
- **D7** Learning history (`SessionDetailScreen`, `SpeakingHistoryScreen`)
- **E1** Flutter implementation & architecture (`181/181` tests, clean analyzer/format)
- **E7** Android build configuration (`com.naveed.lexivora`, debug APK built)
- **E10** Offline functionality (fonts, dataset, persistence)
- **E11** Error handling (typed failures, write serialization, corruption safety)

---

## 4. Implemented but Unverified Features (`7`)

All pass automated unit/fake-service/widget tests, **but require physical-device verification on Moto G54 (Android)** before final submission:

- **B5** Audio pronunciation (TTS playback + accent detection/fallback `en-IN`/`en-GB`/`en-US`)
- **C1** Word pronunciation practice (end-to-end flow)
- **C2** Microphone permissions (OS prompt, allow, deny, permanent deny, revoke)
- **C3** Speech-recognition reliability (Task 06A/06A.1 partial-transcript recovery on `benefit`, `combine`, pauses, explicit Stop)
- **E3** Speech recognition integration (`speech_to_text ^7.5.0` live plugin)
- **E4** Text-to-speech integration (`flutter_tts ^4.2.5` live plugin)
- **E9** Permissions configuration (live Android behavior)

---

## 5. Partially Implemented Features (`6`)

- **A4** Learning goals selection (`LearningFocus` stored, no daily time target or focus-driven curation)
- **B1** Commonly used English vocabulary (1,000 curated words, not a complete dictionary)
- **B7** Synonyms and antonyms (904/1,000 synonyms, 548/1,000 antonyms; honest omission where inapplicable)
- **C12** Daily conversation role-play (10 static single-turn prompts, no multi-turn/AI dialogue)
- **D5** Sentence-making exercises (fill-in-the-blank sentence completion, no free-form composition)
- **E8** Release build readiness (debug APK built; release signing config still `TODO`, no `app-release.apk`, no iOS IPA)

---

## 6. Missing Features (`17`)

- **P1 (important assignment items):**
  - **A1** Initial vocabulary assessment
  - **A3** Automatic learning-level determination
  - **B4** Hindi or regional-language meanings
  - **C5** Pronunciation accuracy feedback *(requires real speech-assessment SDK)*
  - **C9** One-minute topic speaking
  - **C10** Interview role-play
  - **C11** Meeting role-play
  - **D8** Learning streaks *(high-value quick win)*
  - **D11** 30-day learning challenge *(high-value quick win — PDF p.2)*
  - **E2** Firebase integration *(Auth/Firestore packages unused in `lib/`)*
  - **E5** AI feedback *(requires backend/API + key security)*
  - **E6** Backend and cloud persistence
- **P2 (nice-to-have / future scope):**
  - **A2** Speaking assessment
  - **C6** Word stress feedback
  - **C7** Speaking pace feedback
  - **D9** Badges
  - **D10** Weekly challenges

---

## 7. Technical and Architectural Risks

1. **Unverified real-device STT/TTS regressions (HIGH):** Real Android testing previously exposed false `"No compatible English voice"` errors and lost partial transcripts (`combine`). Fixes exist locally in Tasks 06A/06A.1, **but have not yet been smoke-tested on the Moto G54**.
2. **Unused Firebase dependencies inflating APK & build surface (MEDIUM):** `firebase_core`, `firebase_auth`, and `cloud_firestore` are registered in `GeneratedPluginRegistrant.java` and caused a transient `:cloud_firestore:generateDebugRFile` build failure earlier, yet `lib/` makes zero Firebase calls.
3. **Android release signing & ProGuard untested (HIGH):** `android/app/build.gradle.kts:33-35` signs `release` with debug keys; `app-release.apk` has never been built or run on device (R8/minification or missing keep rules could break `flutter_tts` or `speech_to_text` only in release mode).
4. **No phonetics on `word_301`–`word_1000` (LOW):** Intentional to prevent fabricated guides, though visually inconsistent compared to `word_001`–`word_300`.
5. **Uncommitted multi-task working tree (MEDIUM):** 32 modified files and 6 untracked files span TTS fixes, search, 06A, 06A.1, 06B, and 06C without incremental commits.
6. **Future Flutter Kotlin Gradle Plugin breaking change (LOW):** `flutter_tts` triggers a KGP warning during Android build (non-fatal today).
7. **Legacy IDE metadata filenames (LOW):** `wordrise.iml` and `android/wordrise_android.iml` remain at root/android (active app identifiers are all `com.naveed.lexivora` / `Lexivora`).
8. **Non-failing test warning (LOW):** `test/features/practice/preferences_personalization_test.dart:332:22` emits a Flutter hit-test warning during `tap()` (test passes).
9. **Observed Flutter engine VSync log on device (LOW):** `platform_configuration.cc(475): Reported frame time is older than the last one; clamping.` — appears engine/Choreographer-level during TTS/overlays; unconfirmed as harmless until re-checked in release APK.
10. **iOS release unavailable on Linux (MEDIUM):** Cannot produce or sign a native IPA without macOS/Xcode and Apple signing/provisioning.

---

## 8. Physical-Device Verification Checklist (Moto G54 — Android)

Run against **both** debug and **release** APK (`app-release.apk`):

- [ ] **Fresh install & onboarding:** Launch → Splash → Onboarding 3 steps → Skip/Back/Focus/Name → Get started → Today (`10` words). Force-close & relaunch → lands on Today directly.
- [ ] **Level switching:** Change `Beginner` ↔ `Intermediate` ↔ `Advanced` from Today chip and Practice → verify Today words, Vocabulary filter chips, Flashcards, Quiz, Matching, Sentences, and Speaking update immediately while keeping prior completed progress.
- [ ] **Vocabulary search & detail:** Search exact (`backpack`, `abstruse`), misspelled (`achive`, `methd`, `bckpack`, `algorthm`), empty state, verify results sit above bottom detail panel, verify Word Detail renders definition, examples, honest empty antonyms, and learned toggle.
- [ ] **TTS & Accent Selection:** Open Accent Selection → confirm only genuinely installed voices (`en-IN`/`en-GB`/`en-US`) are selectable → switch accents → confirm audible speech on Today, Word Detail, Flashcards, and Speaking without false `"No compatible English voice"` warning. Test stop mid-utterance.
- [ ] **Microphone permission flows:** Allow, deny once, deny permanently (verify clear recovery message), revoke in Android App Settings while app is backgrounded, return and tap mic.
- [ ] **Word Pronunciation (Task 06A/06A.1):**
  - [ ] Speak `benefit` clearly → verify recognized transcript displayed (no false `Speech not recognized`).
  - [ ] Speak `combine`, verify live transcript shows `combine`, tap **Stop listening** → verify transcript is recovered (not wiped).
  - [ ] Pause naturally 2–3 seconds mid-exercise → verify mic stays open (`25s/5s`).
  - [ ] Advance to next exercise → verify previous transcript does NOT carry over.
  - [ ] Tap Retry and Save → verify no duplicate history records.
- [ ] **Sentence Speaking & Conversation:** Complete 1 sentence exercise (matched/differs honest feedback) and 1 open-ended prompt (never marked wrong). Verify TTS and microphone never run simultaneously.
- [ ] **Offline mode:** Enable Airplane Mode → verify Today, Vocabulary search, Word Detail, Flashcards, Quiz, Matching, Sentence Completion, Progress Dashboard, and local history all work cleanly without crashes.
- [ ] **Release APK smoke test:** Uninstall debug APK, install `app-release.apk`, repeat core launch/TTS/STT/quiz/persistence flows (verify force-close persistence).

---

## 9. Prioritized Remaining Work

| Priority | Item | Effort | Value for Jan 2 Deadline |
|---|---|---|---|
| **P0** | Commit verified uncommitted changes in clean logical groups (or checkpoint commit) | Low | Protects working tree before final changes |
| **P0** | Run physical-device Moto G54 verification checklist (TTS, accent, mic, Task 06A/06A.1 STT) | Low–Med | Proves core app actually works on real hardware |
| **P0** | Build Android release APK (`flutter build apk --release`), resolve any signing/R8 issues, and smoke-test on Moto G54 | Low–Med | Mandatory release deliverable |
| **P1** | Implement real **Learning Streaks** (computed from persisted daily/practice/speaking dates) | Low | Directly on PDF p.1 §8 & p.2 |
| **P1** | Implement **30-day Learning Challenge** (persisted local tracker derived from real daily goals) | Med | Explicitly on PDF p.2 |
| **P1** | Add **One-Minute Topic Speaking** timer mode (local, reuses existing STT + honest disclaimer) | Low–Med | Directly on PDF p.1 §7 without needing AI |
| **P1** | Honest submission summary documenting local-first MVP status, PDF gaps (Firebase, AI role-play, Hindi meanings, phoneme scoring), and tested evidence | Low | Required for honest, credible delivery |
| **P2** | Clean up legacy `wordrise.iml`, fix non-failing hit-test warning in `preferences_personalization_test.dart:332` | Very low | Repo polish |
| **Out of scope for Jan 2** | Full Firebase Auth/Firestore sync, AI role-play API, Hindi translation of 1,000 words, phoneme/stress/pace acoustic scoring, iOS signed IPA (no macOS) | High | Do not rush untested or fabricate |

---

## 10. Execution Plan (Dec 30, 2026 – Jan 2, 2027)

### December 30 (Today — Remainder of Day)
1. Review this audit and confirm scope (recommend: **local-first polished MVP + streaks + 30-day challenge + release APK**, explicitly disclosing AI/Firebase/Hindi/phoneme scoring as future roadmap).
2. Run **physical-device Moto G54 verification** on the current debug build (TTS, accents, permissions, `benefit`/`combine` STT recovery, offline mode). Fix only real device bugs found.
3. Checkpoint-commit verified Tasks 06A/06A.1/06B/06C work locally.

### December 31
1. Implement **Learning Streaks** (derived strictly from real persisted local calendar-day learning events, timezone/midnight unit tests, shown on Today + Progress Dashboard).
2. Implement **30-day Learning Challenge** (persisted local milestone tracker tied to real completed daily goals, no duplicate completions, handles missed days cleanly).
3. Optional if time permits: add **1-minute Topic Speaking** (timer + prompt + existing STT transcript, honest disclaimer).
4. Run full `dart format`, `flutter analyze`, and `flutter test`.

### January 1
1. Configure Android release signing (or confirm documented evaluation signing), run `fvm flutter build apk --release`.
2. Clean-install `app-release.apk` on Moto G54 and execute the complete **§8 Physical-Device Verification Checklist**.
3. Fix any release-only or device-only defects, re-build, and re-test.
4. Capture genuine screenshots and record release evidence (commit hash, version, device model, OS version, pass/fail table, known limitations).

### January 2 (Submission Day)
1. Freeze code — no speculative feature edits.
2. Final verification pass (`dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, `flutter test`, `git diff --check`).
3. Verify deliverable package: release APK, source repo state, and honest README / submission notes detailing implemented features vs planned/out-of-scope PDF items (no fabricated claims).

---

## 11. Final Delivery Blockers

1. **No physical-device verification yet** for Task 06A/06A.1 Word Pronunciation fixes or TTS accent switching.
2. **No Android release APK built or smoke-tested yet** (`android/app/build.gradle.kts:33-35` still uses debug signing keys; `app-release.apk` does not exist).
3. **PDF p.2 core items missing:** Learning Streaks (`D8`) and 30-day Learning Challenge (`D11`).
4. **Evaluator clarification needed (if applicable):** Whether the Jan 2 submission accepts an **honestly scoped local-first MVP** (without live Firebase backend, AI feedback, Hindi meanings, or acoustic pronunciation scoring) or strictly expects any of those cloud/AI features.

---

## 12. Submission Readiness Assessment

**Current status: NOT READY for final submission today — ~70% ready for a strong local-first Android MVP, blocked primarily on device verification, release APK, and streaks/30-day challenge.**

- **What is strong:** Polished UI/design system, clean Riverpod 3/GoRouter architecture, zero analyzer errors, `181/181` passing automated tests, 1,000-word curated offline dataset, full vocabulary/flashcards/SM-2/MCQ/matching/sentence-completion/progress/speaking loop, honest UX disclosures (never fabricates pronunciation scores or AI claims), and robust local persistence/corruption safety.
- **What blocks submission right now:** Release APK signing/build/smoke test, real-device STT/TTS verification on Moto G54, and the two quick-win PDF p.2 deliverables (Streaks and 30-day Challenge).
- **Honest recommendation:** **Do NOT attempt Firebase, AI APIs, Hindi translation of 1,000 words, or phoneme scoring in 3 days** — they carry high regression and security risk. Finish device verification, build & smoke-test the release APK, add **Learning Streaks + 30-day Challenge** cleanly, and ship a reliable, honestly documented Android release.

