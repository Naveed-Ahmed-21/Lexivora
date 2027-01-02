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

Firebase Spark (`firebase_core`, `firebase_auth`, `cloud_firestore`) handles optional email/password authentication and cloud synchronization. **Firebase Cloud Functions are intentionally not used** because they require the paid Blaze billing plan. Guest mode remains 100% functional offline without registration, and missing Firebase configuration files degrade gracefully via `FirebaseInitializer` and `GuestOnlyAuthRepository` (see `docs/FIREBASE_AND_BACKEND_SETUP.md`).

- **Optional auth (`lib/features/auth/`):** Riverpod 3 `authControllerProvider` managing `loading`, `unconfigured`, `guest`, and `authenticated` states behind `AuthRepository`.
- **Guest-to-account migration (`lib/features/sync/`):** `GuestMigrationService` transfers all 13 local categories to `users/{uid}/...` in checkpointed, idempotent, conflict-resolved Firestore batches without ever deleting local guest data.
- **Zero-budget AI backend foundation (`workers/ai-backend/` + `lib/features/ai_backend/`):** Lightweight TypeScript Cloudflare Workers backend with Firebase Auth RS256 JWT verification, basic rate limiting, strict request validation, typed request/response models for `evaluateSpeakingResponse`, `startRoleplaySession`, `continueRoleplaySession`, and `completeRoleplaySession`, and a vendor-agnostic `AIProvider` interface. Defaults strictly to `AI_ENABLED=false` (zero external OpenAI API calls, zero fake feedback).

For initial development, a clearly labelled local curated offline dataset (`kStarterVocabularyWords`, currently 1,000 unique entries: 400 Beginner, 350 Intermediate, 250 Advanced) powers local learning, typo-tolerant search (`VocabularySearch`), and tests. It must not be mistaken for a complete dictionary or production backend. Keep seed data deterministic, split by difficulty/expansion files under `lib/features/vocabulary/data/`, and replaceable behind `VocabularyRepository`.

## 6. Platform services

- Text-to-speech: wrap `FlutterTts` behind `TtsService` (`lib/core/services/tts_service.dart`). Detects available English voices/locales at runtime via `getLanguages`/`getVoices` for learner-selectable accent preferences (`en-IN`, `en-GB`, `en-US` via `EnglishAccent`) with deterministic fallback (`preferred` → `en-US` → `en-GB` → `en-IN` → system default). Changes persist under `preferred_accent_locale` (never silently overwritten when a voice is unavailable) and apply immediately across Today, Word Details, Flashcards, and Speaking via the shared `accentSelectionProvider`. TTS accent selection is strictly separate from Android speech-recognition language.
- Learning-level personalization: `learningLevelProvider` (`Beginner`, `Intermediate`, `Advanced`, persisted under `learner_level`) drives Today's daily 10-word session (stored per date+level while preserving completed records under `dateKey`), Vocabulary browse filter chips (reactive to preference changes), the flashcard `dueReviewQueueProvider` (prioritizing matching difficulty within `overdue` → `due` → `new` without deleting review records or mutating active session snapshots), MCQ, Matching, Sentence Completion, and Speaking exercise generators.
- Speech recognition: wrap `SpeechToText` (`speech_to_text` v7.5.0) behind `SpeechRecognitionService` (`lib/core/services/speech_recognition_service.dart`), with `DeviceSpeechRecognitionService` handling initialization, permission re-checks, partial/final results, stop/cancel, single-session locking, error mapping, and `MissingPluginException` / `PlatformException` recovery.
- Speaking feature (`lib/features/speaking/`):
  - `domain/`: `SpeakingExerciseType`, `StructuredSpeakingMode`, `SpeakingExercise`, `SpeakingAttempt`, `SpeakingStats`, `TranscriptionComparator`, `TranscriptComparison`, `WordFeedback`, `SpeakingPace`, `SpeakingFeedback`, `SpeakingFeedbackEvaluator`, `SpeakingExerciseGenerator`, `SpeakingRepository`.
  - `data/`: `kConversationPrompts` (10 curated prompts), `kAllStructuredSpeakingExercises` (65 curated offline prompts across Daily Conversation, Interview Practice, Meeting Practice, and One-Minute Speaking — not AI roleplays), and `LocalSpeakingRepository` (FIFO write-serialized `SharedPreferences` persistence under `speaking_attempts_v1`, skipping malformed sibling items, preserving corrupt root JSON without overwrite).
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

## 9. Task 11 Lifecycle & TTS Reliability Updates

- **Auth generation & UID isolation:** `AuthController` guards every async auth operation with `_authOpGeneration` and `_signingOut` so stale sign-in, registration, password-reset, or display-name updates cannot overwrite guest or switched-account state after logout. `MigrationController` watches `currentAuthUserProvider`, resets to `MigrationCheckpoint.empty` on logout or UID mismatch, and drops stale migration completions using `_migrationGeneration` plus UID verification.
- **Account screen navigation & cleanup:** `AccountScreen` listens for external sign-out or UID changes to wipe form controllers, resets to sign-in mode on logout, and routes signed-out users to `AppRoutes.today` using `context.go(...)` (replacing the navigation stack). `SettingsScreen` sign-out also routes to `AppRoutes.today`.
- **TTS warm-up, caching & synchronization:** `FlutterTtsService` exposes an idempotent, non-throwing `warmUp()` invoked post-frame from `LexivoraApp`. Concurrent `warmUp()` and `speak()` calls share a single `_configureInFlight` future; `_applyResolvedVoice()` reuses `_cachedRawVoices` to avoid a redundant `getVoices` round-trip on first playback; native start/completion/cancel/error handlers synchronize `_isSpeaking`; and `_enqueueNativeStop()` serializes overlapping stops so earlier stops cannot interrupt newer speech.

## 10. Task 12 Multi-User Storage & Hydration Architecture

- `AppIdentity` / `AppIdentityStore` (`lib/core/identity/app_identity.dart`) manage non-email identity keys (`guest:<id>`, `user:<uid>`), active guest flag, one-time guest claims, and legacy migration backups.
- `LegacyDataMigrationService` runs once at startup, preserving a JSON backup (`lexivora_meta_legacy_backup_v1`), attributing legacy data with a known `targetUid` strictly to that UID, attributing local-only data to an unclaimed guest identity, and quarantining corrupt/ambiguous checkpoints.
- `preferencesServiceProvider` watches `activeIdentityProvider` so every repository and feature provider swaps namespace automatically when identity changes (`scope__none__` when logged out).
- `AccountHydrationController` manages explicit cloud restoration states (`idle`, `authLoading`, `dataLoading`, `ready`, `failed`) and verified one-time guest-to-account migration.
- `AuthEntryScreen` (`/auth`) is the entry point for unauthenticated/post-logout sessions and replaces the back stack on logout via `context.go(AppRoutes.authEntry)`.

## 11. Task 13 Speaking Feedback & Typed Roleplay Extensions

- `SpeakingPaceBand` (`lib/features/speaking/domain/speaking_feedback.dart`) classifies estimated WPM (`<90` slow, `90–155` steady, `156–185` brisk, `>185` very fast) without fabricating ratings for short (`<1.5s`) or single-word attempts.
- `SpeakingSessionController.submitTypedResponse` reuses the existing transcript evaluation, `SpeakingAttempt` persistence, completion summary, and Task 12 identity-scoped repository for typed replies on conversation/structured prompts (without inventing listening duration or WPM).
- `SpeakingStats` aggregates `totalDurationMs` and `totalRecognizedWordCount` across deduplicated completed attempts.

## AI Backend & Seamless Routing Architecture (Tasks 15–16)

- **Default server-side provider (`CloudflareAiBackendService`):** Targets the deployable Cloudflare Worker in `workers/ai-backend/` (`GET /health`, `POST /evaluateSpeakingResponse`, `/startRoleplaySession`, `/continueRoleplaySession`, `/completeRoleplaySession`). Enabled via compile-time `--dart-define=AI_ENABLED=true` and `--dart-define=LEXIVORA_AI_WORKER_URL=https://...` so end users never need API keys.
- **Server-side Groq execution (`GroqProvider`):** Reads `GROQ_API_KEY` solely from a Cloudflare Worker Secret (`wrangler secret put GROQ_API_KEY`), verifies Firebase RS256 ID tokens, enforces 32 KB request limits, strict enum/schema validation, `20s` upstream timeout, per-isolate rate limiting keyed by verified UID, and normalized safe errors (`Retry-After` forwarded on HTTP `429`).
- **Optional advanced BYOK fallback (`GroqAiBackendService`):** When no Worker URL is compiled into a build, learners may optionally supply their own free Groq API key stored encrypted on-device via the zero-dependency native channel `com.naveed.lexivora/secure_storage` (Android Keystore AES-256-GCM / iOS Keychain) and scoped to the active `AppIdentity`.
- **Offline fallback (`RoutingAiBackendService`):** When neither the Worker nor a user key is active (or while offline/rate-limited), zero fake AI replies are generated; all 72 curated scripted roleplays, 33 one-minute topics, and local transcript/pace feedback remain usable.
- See [AI_BACKEND_DEPLOYMENT.md](AI_BACKEND_DEPLOYMENT.md) for deployment commands and privacy details.

## Local notifications (`lib/features/notifications/`)

- **Local-first scheduling (guest & authenticated):** Uses `flutter_local_notifications`, `timezone`, and `flutter_timezone` so all 6 reminder types work offline without requiring sign-in or remote push.
- **FCM client scaffold (`data/fcm_service.dart`):** Client-side Firebase Cloud Messaging integration is present; however, remote scheduled push delivery is **not** active because the ₹0 Cloudflare Worker backend has no FCM HTTP v1 sender or service-account secret, and iOS APNs credentials are not configured.
- **Separation of concerns:**
  - `domain/notification_models.dart`: Stable notification IDs (`1001`–`1006` covering daily vocabulary, due SM-2 reviews, speaking practice, streak, weekly challenge, and 30-day challenge), Android channels, iOS category IDs, validated deep-link routes, `QuietHours`, `NotificationPreferences`, `NotificationContextSnapshot`, and `PlannedNotification`.
  - `domain/notification_scheduler.dart`: Pure Dart scheduling/deduplication engine reading real daily session, SM-2 review, speaking attempt, streak, weekly challenge, and 30-day challenge state.
  - `data/local_notification_repository.dart`: Identity-scoped persistence backed by `PreferencesService` (`notification_preferences_v1`).
  - `data/local_notification_service.dart`: `NotificationService` abstraction and `FlutterLocalNotificationService` implementation (Android `inexactAllowWhileIdle`, monochrome icon `@drawable/ic_stat_articulation`, iOS `UNUserNotificationCenter` categories).
  - `application/notification_providers.dart`: `NotificationController`, `notificationContextProvider`, and `pendingNotificationRouteProvider` with automatic reconciliation on launch, app resume, preference updates, account switching, and learning progress changes.
  - `presentation/notification_settings_screen.dart`: Settings UI with benefit rationale dialog before requesting OS permission, individual toggles/times, quiet hours, and system settings fallback (no test-notification trigger or permission-status debug card).
  - First-launch permission rationale runs post-onboarding inside `MainShell` (never on the splash screen), guarded by a persistent marker so denied/opted-out users are never re-prompted.

## Firebase iOS configuration

- `ios/Runner/GoogleService-Info.plist` is kept gitignored (`.gitignore`) and restored on Codemagic from `GOOGLE_SERVICE_INFO_PLIST_BASE64` with `PROJECT_ID` and `BUNDLE_ID` validation (no secrets echoed).
- `ios/Runner.xcodeproj/project.pbxproj` bundles `GoogleService-Info.plist` into `Runner.app` via a safe conditional shell build phase so builds without the gitignored plist still compile in guest-mode fallback.
- `FirebaseInitializer.initialize()` in `lib/main.dart` remains the single initialization point for both Android and iOS (no duplicate `FirebaseApp.configure()` in `AppDelegate.swift`).

## Task 29–31 Auth, Continuous Listening & Auto-Sync Updates

- **Authentication navigation (`auth_providers.dart`, `account_screen.dart`, `auth_entry_screen.dart`, `settings_screen.dart`):** Cleans up guest/session flags deterministically on logout and routes verified sign-in directly to `MainShell` (`/today`), preventing stale guest state from bouncing users back to `/auth`.
- **Continuous speaking recognition (`AndroidSpeechRecognizerChannel.kt`, `android_speech_recognizer_client.dart`, `speech_recognition_service.dart`, `speaking_session_controller.dart`, `ai_roleplay_controller.dart`):** Replaces single-shot early cutoffs with bounded multi-segment listening, safe automatic restarts preserving partial/final transcripts across segments, and strict teardown on dispose/errors.
  - Segment budgets: Word Pronunciation `25s` / `5s` pause, Sentence Speaking `45s` / `5s` pause (total cap `45s`), Conversation & AI Roleplay `60s` / `6s` pause (total cap `90s`), One-Minute Speaking `75s` / `6s` pause.
- **Automatic UID-scoped cloud sync (`AutoSyncController`, `AccountHydrationController`):** Authenticated users automatically hydrate from and debounced-sync (`3s`) to Firestore Spark across the 11 deployed Firestore data groups (`SyncConflictResolver.merge`). Guest accounts remain strictly local-only and are never auto-merged into another account.
- **Root rebuild optimization (`lib/app/app.dart`):** Uses `ref.listen<AutoSyncState>(autoSyncProvider, (_, _) {})` so `AutoSyncController` stays alive without rebuilding `MaterialApp.router` on background sync status updates.
