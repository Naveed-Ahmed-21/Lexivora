# Lexivora

**Learn words. Find your voice.**

Lexivora is a mobile English vocabulary and speaking-practice app for everyone — students, job seekers, working professionals, and general English learners from beginner to advanced levels. It combines daily vocabulary development with pronunciation and speaking practice in short, focused sessions.

## Implementation status

### Implemented (Tasks 01–05)
- Feature-first Flutter architecture, Riverpod 3, GoRouter, offline bundled Inter v4.1 typography, and Lexivora light design system.
- Splash screen and 3-step onboarding with local `SharedPreferences` persistence.
- 3-tab navigation shell (**Today**, **Vocabulary**, and **Practice**).
- Curated **300-word** offline vocabulary library (**100 Beginner**, **100 Intermediate**, **100 Advanced**) with deterministic 10-word daily sessions, case-insensitive search, Word Detail view, and persistent daily learned toggle.
- Device TTS playback via `TtsService` (`flutter_tts`) with clear disclosure and safe error handling.
- Learning & Practice engine: adaptive Beginner/Intermediate/Advanced levels, spaced-repetition flashcards, multiple-choice quizzes, word-to-meaning matching, sentence completion, progress dashboard, and persisted session history.
- **Speaking & Pronunciation Practice (Task 05):**
  - `SpeechRecognitionService` abstraction backed by `speech_to_text` (`^7.5.0`, already in `pubspec.yaml`; no new dependencies added), reusing `TtsService` for reference playback.
  - Speaking Practice Home, Exercise Selection (level filter + single/5-item session), Active Exercise, Honest Transcription Result, Session Completion, and Speaking History screens.
  - Word Pronunciation (from the 300-word library), Sentence Speaking (from verified examples), and 10 curated Everyday Conversation prompts (open-ended, never marked wrong).
  - Local `SharedPreferences` persistence (`speaking_attempts_v1`, no raw audio stored) with FIFO write serialization, duplicate ID prevention, and corrupt-data safety.
  - Progress Dashboard integration reporting speaking sessions, attempts, words practiced, and transcription match rate separately from quiz accuracy.
  - Android (`RECORD_AUDIO`, `INTERNET`, `RecognitionService` query) and iOS (`NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`) permissions declared.
  - Runtime English TTS accent selection (`en-IN`, `en-GB`, `en-US`) detecting installed device voices, disabling unavailable options, persisting under `preferred_accent_locale`, falling back deterministically (`preferred` → `en-US` → `en-GB` → `en-IN` → system default), and applying changes live without restart.
  - **Physical-device microphone & voice testing is pending** (no Android phone/SDK or iOS device in this environment).

### Planned
- Physical-device Android/iOS microphone, TTS accent voice, and Bluetooth headset smoke testing.
- **Future:** Firebase Auth & Cloud Firestore sync, streaks, 30-day challenge, proposed CEFR A1–C2 mapping, and profile/settings.

## Technology

- Flutter / Dart
- Riverpod 3
- GoRouter
- Firebase Authentication
- Cloud Firestore
- `flutter_tts`
- `speech_to_text`
- SharedPreferences for suitable local preferences

## Development

```bash
fvm flutter pub get
fvm dart format lib test
fvm flutter analyze
fvm flutter test
fvm flutter run
```

## Product and engineering documentation

- [Product requirements](docs/PRODUCT_REQUIREMENTS.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Data model](docs/DATA_MODEL.md)
- [Design system](docs/DESIGN_SYSTEM.md)
- [Testing and release](docs/TESTING_AND_RELEASE.md)
- [AI agent workflow](docs/AI_AGENT_WORKFLOW.md)
- [Definition of done](docs/DEFINITION_OF_DONE.md)

## Security

Never commit Firebase service-account files, private keys, Apple signing files, provisioning profiles, passwords, or API secrets. Configure platform credentials through secure local files or CI/CD secret storage. Do not place privileged credentials in the Flutter client.

## Scope note

A transcription result is not a pronunciation score. Do not claim phoneme-level pronunciation assessment, stress analysis, or speaking-quality scoring unless a dedicated and validated service is implemented.
