# Articulation

**English Vocabulary & Speaking Practice**

Articulation is a local-first Flutter English vocabulary and speaking-practice application for students, job seekers, working professionals, and everyday learners from Beginner to Advanced levels. It pairs daily vocabulary building with active recall, structured speaking prompts, honest speech-to-text transcript feedback, and optional AI conversation practice.

## Current Features (Local-First MVP — Tasks 01–06L)

### Onboarding & Personalization
- **3-step onboarding** with display name, learning focus, and optional placement assessment.
- **Placement assessment** (9 vocabulary questions across Beginner, Intermediate, and Advanced + optional speaking readiness check) recommending a starting learning level.
- **Adaptive learning levels:** Beginner, Intermediate, and Advanced (user-selectable; changing levels updates upcoming sessions without resetting progress).
- **Pronunciation accent preference:** runtime device voice detection for `en-IN`, `en-GB`, and `en-US` with unavailable accents disabled, deterministic fallback (`preferred` → `en-US` → `en-GB` → `en-IN` → system default), and live switching without restarting the app.
- **Meaning language preference:** English (`en`), Hindi (`hi`), and Tamil (`ta`) word meanings across vocabulary browsing, daily sessions, word details, flashcards, quizzes, matching, and sentence completion.

### Vocabulary Library & Daily Workflow
- **1,000 curated offline English words** (`400` Beginner, `350` Intermediate, `250` Advanced), preserving original IDs `word_001`–`word_300` verbatim.
- **Clearly disclosed starter dataset** (not a complete dictionary). Optional phonetic respellings exist on `word_001`–`word_300` and are intentionally omitted on `word_301`–`word_1000`.
- **Hindi and Tamil meanings** (`1,000` entries each) are currently marked `needsEditorialReview` and fall back safely to canonical English definitions when needed.
- **Synonyms & antonyms** included where genuinely meaningful (`904/1,000` synonyms, `548/1,000` antonyms; honestly omitted where inapplicable).
- **10 stable daily words** per local calendar day, personalized by learning level with persistent learned toggles.
- **Typo-tolerant search** matching English words, definitions, synonyms, part of speech, Hindi/Tamil meanings, and Damerau-Levenshtein spelling suggestions for English queries.
- **Device TTS playback** via `flutter_tts` with explicit disclosure that speech is synthesized, not human-recorded audio.

### Retention, Practice & Motivation
- **Flashcards & SM-2-style spaced repetition** (`Again`, `Hard`, `Good`, `Easy`) with serialized persistence and corruption backup safety.
- **Multiple-choice quizzes (MCQ)** with 4 distinct options, deterministic distractors, instant explanations, and incorrect-answer review.
- **Word-to-meaning matching** and **sentence completion** (using verified example sentences only).
- **Centralized vocabulary exposure tracking & rotation** across daily sessions, quizzes, matching, sentence completion, and speaking exercises.
- **Progress dashboard & session history** with 7-day activity chart, accuracy trend, per-activity breakdown, session detail view, and speaking metrics tracked separately from quiz accuracy.
- **Learning streaks** (local calendar days, DST-safe) and a persistent **30-day learning challenge** (`10` learned words/day; missed days do not delete completed days).
- **17 local achievements/badges** with progress bars, idempotent unlocks preserving original timestamps, and an Achievement Detail screen.
- **Weekly challenges** on a local **Monday `00:00` → Sunday `23:59`** calendar week with duplicate-event protection and deterministic rollover.

### Speaking Practice & Feedback
- **Core speaking categories:**
  - **Word pronunciation** (from the 1,000-word library)
  - **Sentence speaking** (from verified example sentences)
  - **Everyday conversation** (`10` open-ended prompts)
- **Four structured speaking modes (`65` curated offline prompts — not AI roleplay):**
  - **Daily Conversation** (`15` scenario prompts across Beginner/Intermediate/Advanced)
  - **Interview Practice** (`15` question prompts with bulleted talking points; no memorized scripts)
  - **Meeting Practice** (`15` workplace communication scenarios with useful phrases)
  - **One-Minute Speaking** (`20` timed topic prompts with a 60-second active-listening target timer supporting early and manual stop)
- **Honest transcript feedback (Task 06J):**
  - Deterministic Wagner–Fischer (Levenshtein) word-sequence alignment showing `matched`, `missing`, `substituted`, and `extra` words plus recognized-word coverage (`%`) for word/sentence exercises.
  - Active listening duration and approximate speaking pace (`WPM`) calculated only when duration is valid (`>= 1.5s`) on multi-word exercises.
  - Open-ended modes never apply exact-match scoring.
  - Partial-transcript recovery preserves valid live transcripts when delayed Android recognition results omit `isFinal: true`, while keeping genuine errors distinct.
- **Privacy:** raw microphone audio is **never** saved — only text transcripts and optional timing/coverage metadata are stored locally.

## Technology Stack

- **Flutter / Dart** (pinned FVM SDK)
- **Riverpod 3** (`flutter_riverpod`) for state management and dependency injection
- **GoRouter** (`go_router`) for declarative navigation (3-tab shell: **Today**, **Vocabulary**, **Practice**)
- **SharedPreferences** (`shared_preferences`) for local persistence (8 corruption-safe repositories)
- **`flutter_tts`** for device text-to-speech
- **`speech_to_text`** for device speech recognition
- **`intl`** for locale-aware date formatting
- **Bundled Inter v4.1** typography (`assets/fonts/`, offline; no runtime font fetching)

*(Note: Unused `firebase_core`, `firebase_auth`, and `cloud_firestore` packages were removed in Task 06M because this local-first MVP contains zero Firebase calls or config. They can be re-added when a cloud sync milestone is approved.)*

## Architecture Overview

Feature-first structure under `lib/`:

- `lib/app/` — App root, theme (`Forest & Ivory` design tokens), Inter typography, GoRouter routes, bottom-navigation shell.
- `lib/core/` — Errors (`AppFailure`/`StorageFailure`), services (`PreferencesService`, `TtsService`, `SpeechRecognitionService`, `EnglishAccent`), date utilities, shared widgets.
- `lib/features/onboarding/` — Splash, 3-step onboarding, placement assessment.
- `lib/features/vocabulary/` — 1,000-word library, HI/TA translation registry, daily 10-word session, search, Word Detail, meaning language picker.
- `lib/features/practice/` — Learning levels, SM-2-style scheduler, flashcards, MCQ, matching, sentence completion, exposure rotation, streaks, 30-day challenge, achievements, weekly challenges, progress dashboard.
- `lib/features/speaking/` — Word/sentence/conversation exercises, 4 structured modes (`65` prompts), accent selection, session controller with TTS/mic mutual exclusion, transcript alignment & pace feedback, speaking history.
- `lib/shared/` — Shared providers (clock, preferences, TTS, speech recognition).

## Prerequisites & Setup (FVM)

1. Install [FVM](https://fvm.app/) and ensure the project's pinned stable Flutter SDK is available.
2. Fetch dependencies and verify the workspace:

```bash
fvm flutter pub get
fvm dart format --output=none --set-exit-if-changed lib test
fvm flutter analyze
fvm flutter test
fvm flutter run
```

All commands should be run from the repository root using `fvm` so the pinned SDK is used consistently.

## Documentation

- [Product Requirements](docs/PRODUCT_REQUIREMENTS.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Data Model](docs/DATA_MODEL.md)
- [Design System](docs/DESIGN_SYSTEM.md)
- [Testing and Release](docs/TESTING_AND_RELEASE.md)
- [Task 06L Integration & Compliance Audit](docs/TASK_06L_INTEGRATION_AUDIT.md)
- [Definition of Done](docs/DEFINITION_OF_DONE.md)
- [AI Agent Workflow](docs/AI_AGENT_WORKFLOW.md)

## Current Limitations & Unverified Items

- **Transcript comparison ≠ pronunciation assessment:** Speech-to-text compares recognized words only. Articulation does **not** measure phoneme accuracy, word stress, intonation, accent quality, fluency scores, or speaker confidence.
- **Curated prompts ≠ AI roleplay:** Daily Conversation, Interview Practice, Meeting Practice, and One-Minute Speaking use static offline prompts — there is no interactive multi-turn AI dialogue.
- **Hindi/Tamil translations:** All `2,000` regional meaning entries are marked `needsEditorialReview`, and Devanagari/Tamil rendering relies on device OS font fallback (Inter v4.1 is Latin-only).
- **Local-only persistence:** No Firebase Auth, Cloud Firestore sync, or backend backup is currently implemented.
- **Physical-device verification pending:** Automated tests (`236/236`) use fake TTS/speech services. Real Android hardware verification (Moto G54) is pending for live STT recovery, 60-second `One-Minute Speaking` (`listenFor: 65s`), audible TTS accent switching, and Hindi/Tamil glyph fallback.
- **Release builds:** Android release signing is not yet configured (`android/app/build.gradle.kts` currently uses debug signing) and `app-release.apk` has not been built yet. iOS IPA builds require macOS/Xcode and Apple signing credentials (not available in this Linux environment).

## Security

Never commit signing keys (`*.jks`, `*.keystore`), `android/key.properties`, Firebase service configs (`google-services.json`, `GoogleService-Info.plist`), `.env` files, or API secrets. Do not place privileged credentials inside the Flutter client.
