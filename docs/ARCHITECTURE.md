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

- Text-to-speech: wrap `FlutterTts` behind `TtsService`. Detect available English voices/locales at runtime for learner-selectable accent preferences (`en-IN`, `en-GB`, `en-US` where available) with graceful fallback *(accent selection planned — Task 04)*.
- Speech recognition: wrap `SpeechToText` behind a service interface *(planned — Task 04)*.
- Handle platform capability differences and permissions in services.
- UI should not directly manage plugin lifecycle details.

## 7. Error handling and observability

Use typed domain/application failures where useful. Convert platform and Firebase exceptions into user-safe messages. Never expose raw stack traces or sensitive backend details to users. Log actionable diagnostic information without personal content or secrets.

## 8. Testing strategy

- Unit tests: models, date logic, quiz scoring, daily word selection, streak calculations.
- Repository tests: serialization and mocked data access.
- Widget tests: onboarding, vocabulary detail, quiz flow, error states.
- Integration/manual tests: Firebase auth, speech permissions, TTS, real devices, release builds.
