# Lexivora

**Learn words. Find your voice.**

Lexivora is a mobile English vocabulary and articulation learning app for students, job seekers, and working professionals. It helps learners build vocabulary and speak more confidently through short daily learning sessions.

## Product goals

- Teach 10 useful English words per day.
- Explain each word with a simple definition, examples, synonyms, and antonyms.
- Provide spoken pronunciation.
- Support active recall through flashcards and quizzes.
- Let learners record and transcribe speaking practice.
- Track learning progress, streaks, and a 30-day challenge.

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
