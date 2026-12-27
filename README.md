# Lexivora

**Learn words. Find your voice.**

Lexivora is a mobile English vocabulary and speaking-practice app for everyone — students, job seekers, working professionals, and general English learners from beginner to advanced levels. It combines daily vocabulary development with pronunciation and speaking practice in short, focused sessions.

## Implementation status

### Implemented (Tasks 01–02)
- Feature-first Flutter architecture, Riverpod 3, GoRouter, offline bundled Inter v4.1 typography, and Lexivora light design system.
- Splash screen and 3-step onboarding with local `SharedPreferences` persistence.
- 2-tab navigation shell (**Today** and **Vocabulary**).
- Deterministic 10-word daily session drawn from a curated 30-word starter dataset (clearly disclosed as a starter set, not a complete dictionary).
- Case-insensitive search, Word Detail view (handling absent antonyms honestly), and persistent daily learned toggle.
- Device TTS playback via `TtsService` (`flutter_tts`) with clear disclosure and safe error handling.

### Planned
- **Task 03 — Learning & Practice Engine:** adaptive beginner/intermediate/advanced levels, interactive flashcards, multiple-choice quizzes, word-to-meaning matching, sentence completion, spaced-repetition review scheduling, session results, and progress tracking.
- **Task 04 — Speaking & Pronunciation:** runtime English accent selection (`en-IN`, `en-GB`, `en-US` where device voices are available) with fallback, listening exercises, speech recording, speech-to-text transcription, sentence speaking exercises, and speaking progress history.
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
