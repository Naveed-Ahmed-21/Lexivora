# Architecture — Lexivora

## 1. Architectural approach

Use a feature-first Flutter architecture. Keep presentation, application logic, domain models, and data access separated where that separation reduces coupling. Do not create layers that add no value.

Suggested structure:

```text
lib/
  main.dart
  app/
    app.dart
    router.dart
    theme/
  core/
    errors/
    services/
    utils/
    widgets/
  features/
    onboarding/
      data/
      domain/
      application/
      presentation/
    authentication/
      data/
      domain/
      application/
      presentation/
    vocabulary/
      data/
      domain/
      application/
      presentation/
    flashcards/
    quiz/
    speaking/
    progress/
    challenge/
    profile/
  shared/
    models/
    providers/
```

Feature folders may start smaller and grow as needed. Do not create empty boilerplate directories for every layer.

## 2. Dependency direction

- Presentation depends on application providers/controllers and domain types.
- Application coordinates use cases and repositories.
- Data implements repository contracts and talks to Firebase/platform services.
- Domain must not depend on Flutter widgets or Firebase SDK types.
- Core contains genuinely shared primitives, not feature-specific logic.

## 3. State management

Use Riverpod 3. Prefer typed providers and Notifier/AsyncNotifier patterns appropriate to the installed version. Avoid mixing legacy and new APIs without a reason.

Represent async states explicitly. Do not manually duplicate state that can be derived.

## 4. Navigation

Use GoRouter. Keep route definitions centralized. Add redirects only when authentication state is genuinely configured. Avoid redirect loops and test route transitions.

## 5. Backend

Firebase Auth handles identity. Firestore stores user-owned learning data and curated vocabulary content. Repositories isolate Firestore queries and serialization.

For initial development, a small, clearly labelled local seed dataset may be used to unblock UI and tests. It must not be mistaken for a complete dictionary or production backend. Keep seed data deterministic and replaceable.

## 6. Platform services

- Text-to-speech: wrap `FlutterTts` behind `TtsService` (`lib/core/services/tts_service.dart`). Detects available English voices/locales at runtime via `getLanguages`/`getVoices` for learner-selectable accent preferences (`en-IN`, `en-GB`, `en-US` via `EnglishAccent`) with deterministic fallback (`preferred` → `en-US` → `en-GB` → `en-IN` → system default). Changes persist under `preferred_accent_locale` and apply on subsequent `speak()` calls without app restart.
- Speech recognition: wrap `SpeechToText` (`speech_to_text` v7.5.0) behind `SpeechRecognitionService` (`lib/core/services/speech_recognition_service.dart`), with `DeviceSpeechRecognitionService` handling initialization, permission re-checks, partial/final results, stop/cancel, single-session locking, error mapping, and `MissingPluginException` / `PlatformException` recovery.
- Speaking feature (`lib/features/speaking/`):
  - `domain/`: `SpeakingExerciseType`, `SpeakingExercise`, `SpeakingAttempt`, `SpeakingStats`, `TranscriptionComparator`, `SpeakingExerciseGenerator`, `SpeakingRepository`.
  - `data/`: `kConversationPrompts` (10 curated prompts) and `LocalSpeakingRepository` (FIFO write-serialized `SharedPreferences` persistence under `speaking_attempts_v1`, skipping malformed sibling items, preserving corrupt root JSON without overwrite).
  - `application/`: `SpeakingSessionController` (Riverpod 3 `Notifier`) managing explicit phases (`initial`, `ready`, `listening`, `processing`, `resultAvailable`, `permissionDenied`, `recognitionUnavailable`, `error`, `completed`), mutual exclusion with `TtsService`, generation guards against stale callbacks, and disposal cleanup.
  - `presentation/`: Speaking Home, Exercise Selection, Active Session (with Result and Completion views), and Speaking History screens.
- Progress integration: `ProgressAggregator` accepts `speakingAttempts` and surfaces `SpeakingStats` separately from flashcard reviews and quiz/matching/sentence accuracy.
- Handle platform capability differences and permissions in services.
- UI should not directly manage plugin lifecycle details.

## 7. Error handling and observability

Use typed domain/application failures where useful. Convert platform and Firebase exceptions into user-safe messages. Never expose raw stack traces or sensitive backend details to users. Log actionable diagnostic information without personal content or secrets.

## 8. Testing strategy

- Unit tests: models, date logic, quiz scoring, daily word selection, streak calculations.
- Repository tests: serialization and mocked data access.
- Widget tests: onboarding, vocabulary detail, quiz flow, error states.
- Integration/manual tests: Firebase auth, speech permissions, TTS, real devices, release builds.
