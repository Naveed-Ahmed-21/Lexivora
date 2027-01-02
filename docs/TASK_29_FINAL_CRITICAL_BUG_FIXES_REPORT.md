# Task 29 — Final Critical Bug Fixes Report

**Project:** Articulation (internal Flutter project: `Lexivora`)  
**Path:** `/home/naveed/Projects/Lexivora`  
**Package:** `com.naveed.lexivora`  
**Date:** 2027-01-02  
**APK Path:** `build/app/outputs/flutter-apk/app-release.apk`  
**APK Size:** `67,323,323 bytes` (`67.3 MB` decimal / `65M` MiB)  
**APK SHA-256:** `9d70792eda4f9949f933dde1f325a5c076e82e5e68982291354b7d62c696ada2`

---

## 1. Status Summary

| Item | Classification | Notes |
| --- | --- | --- |
| Priority 1 — Auth & login navigation fixes (automated) | **VERIFIED** | Root causes fixed in `account_screen.dart`, `auth_entry_screen.dart`, `auth_providers.dart`, and `settings_screen.dart`; `31 / 31` auth/identity tests pass (including new guest logout → existing account login, Back-after-login `PopScope`, and transient stream-error tests). |
| Priority 1 — Live physical-device sign-in/logout/switching | **IMPLEMENTED BUT NOT VERIFIED** | APK installed and running cleanly (`pid=29000`, `ZERO_CRASHES`), but test account credentials were not provided and `Nothing A015` screen was locked (`mDreamingLockscreen=true`) during post-install smoke check. |
| Priority 2 — Speaking microphone lifecycle (all 4 modes, automated) | **VERIFIED** | Extended timeouts + `EXTRA_SPEECH_INPUT_MINIMUM_LENGTH_MILLIS` + `android.speech.extra.DICTATION_MODE` + bounded segment auto-restart + `appendTranscriptSegment` implemented and verified across `163+` speaking/AI/speech-bridge tests including new `task29_continuous_listening_test.dart`. |
| Priority 2 — Live physical-device microphone test (all 4 modes) | **IMPLEMENTED BUT NOT VERIFIED** | Requires unlocked device + spoken audio across Sentence Speaking, Everyday Conversation, AI Conversation, and Structured Speaking. |
| Priority 3 — Automatic UID-scoped cloud sync & restoration (11 deployed Firestore groups, automated) | **VERIFIED** | New `AutoSyncController` + `AccountHydrationController` digest handoff verified in `task29_auto_sync_test.dart` (Phone A → cloud → fresh Phone B restore, guest exclusion, offline retry, diff-only writes). |
| Priority 3 — Live two-device cross-device sync | **IMPLEMENTED BUT NOT VERIFIED** | Only one Android device (`Nothing A015`, `00119647H004794`) was connected and no test account credentials were provided. |
| Priority 3 — Notification preferences & quiet hours cloud sync | **NOT IMPLEMENTED** | Deployed `firestore.rules` uses `hasOnlyAllowedFields` on `users/{uid}/preferences/current` without notification/quiet-hours fields; `firebase` CLI, `FIREBASE_TOKEN`, and `GOOGLE_APPLICATION_CREDENTIALS` are unavailable in this environment, so sending un-deployed fields would cause `permission-denied` and break preferences sync. |
| Release APK build & secret scan | **VERIFIED** | Built cleanly (`67,323,323 bytes`, SHA-256 `9d70792eda4f9949f933dde1f325a5c076e82e5e68982291354b7d62c696ada2`), `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK`. |

---

## 2. Root Causes Discovered

### Priority 1 — Authentication & Navigation
1. **Stale active-guest flag & ordering on sign-in / sign-out:** Active guest mode (`isGuestSessionActive`) was not deactivated upon successful account sign-in/registration, and on sign-out `AuthController.signOut()` transitioned to `AuthStatus.guest` *before* `deactivateGuestMode()` completed, momentarily flipping `activeIdentityProvider` back through `guest:<id>`.
2. **Back navigation from `AccountScreen` returning authenticated users to `/auth`:** `AuthEntryScreen` pushed `/account?mode=login` on top of `/auth`. Whenever an authenticated user remained on `AccountScreen` (e.g., unclaimed guest merge prompt or failed hydration retry), pressing Back popped straight back onto the Login screen (`AuthEntryScreen`), which had no authenticated redirect guard.
3. **Transient `authStateChanges()` errors downgrading active sessions:** `AuthController`'s `onError` listener unconditionally reset `state` to `AuthStatus.guest` and cleared `user`, even when the user was already signed in.

### Priority 2 — Speaking Microphone Stopping Early
1. **Aggressive timeouts & missing Android intent hints:** `sentenceSpeaking` used `listenFor=15s / pauseFor=3s`, `conversation` / Structured Speaking / AI Roleplay used `30s / 4s`, and `AndroidSpeechRecognizerChannel.kt` omitted `EXTRA_SPEECH_INPUT_MINIMUM_LENGTH_MILLIS` and `android.speech.extra.DICTATION_MODE`.
2. **No bounded continuous segment restart:** On Android 14–16, `SpeechRecognizer` routinely terminates segments after a brief pause or ~10–15s of speech via `onResults(isFinal=true)`, `done`, or `no_match`/`speech_timeout`. Both `SpeakingSessionController` and `AiRoleplayController` immediately finalized (and in AI Roleplay, auto-submitted half-finished speech to the AI).

### Priority 3 — Missing Account Data Across Devices
1. **No automatic upload path:** `AccountHydrationController` only *pulled* from Firestore on login/startup and never pushed newly earned progress or changed settings back up. `writeBatch()` was only called from the manual `"Sync guest progress"` button on `AccountScreen`.
2. **Offline delta gap:** When local data had unsynced offline progress merged during background hydration, nothing uploaded those local-only records to Firestore afterward.
3. **Notification preferences schema gap (blocked on rule deployment):** `firestore.rules` restricts `users/{uid}/preferences/current` to 9 fields and does not include notification settings or quiet hours.

---

## 3. Files Modified & Added (Task 29)

### Priority 1 — Auth & Navigation
- Modified: `lib/features/auth/application/auth_providers.dart` (do not downgrade active signed-in session on transient `authStateChanges()` stream errors)
- Modified: `lib/features/auth/presentation/account_screen.dart` (deactivate active-guest flag on login without deleting unclaimed guest progress; deactivate guest + reset sync/migration controllers before `signOut()`; `PopScope` redirecting signed-in Back presses away from `/auth` to `/today`)
- Modified: `lib/features/auth/presentation/auth_entry_screen.dart` (single-shot redirect to `/today` if an authenticated user ever lands on `/auth`)
- Modified: `lib/features/settings/presentation/settings_screen.dart` (deactivate guest + reset sync/migration controllers before `signOut()`)
- Modified: `test/features/auth/login_navigation_test.dart` (added guest logout → existing account login, Back-to-`Today` after merge prompt, and transient stream-error tests)

### Priority 2 — Speaking Microphone Lifecycle
- Modified: `android/app/src/main/kotlin/com/naveed/lexivora/AndroidSpeechRecognizerChannel.kt` (added `EXTRA_SPEECH_INPUT_MINIMUM_LENGTH_MILLIS` and optional `android.speech.extra.DICTATION_MODE`)
- Modified: `lib/core/services/android_speech_recognizer_client.dart` (pass `useDictationMode` over method channel)
- Modified: `lib/core/services/speech_recognition_service.dart` (added shared `appendTranscriptSegment()` helper; forwarded `useDictationMode` to Android bridge)
- Modified: `lib/features/speaking/application/speaking_session_controller.dart` (extended timeouts: sentence `45s/5s`, conversation/structured `60s/6s`, 1-minute `75s/6s`, word unchanged `25s/5s`; bounded segment auto-restart preserving transcript across Android cuts; only restarts after speech starts or in timed 1-minute mode; stops cleanly on `maxRestarts`, `maxConsecutiveEmptyRestarts=2`, `maxTotalDuration`, user Stop, cancel, dispose, or fatal errors; preserves only already-committed segments on hard errors)
- Modified: `lib/features/ai_backend/application/ai_roleplay_controller.dart` (extended timeouts `60s/6s`; bounded segment auto-restart up to `8` restarts / `90s` / `2` empty retries; prevents premature auto-submission of half-finished turns; cleans up restart timer in `stopListening`, `cancelListening`, `startSession`, `finishSession`, `stopMedia`, and `onDispose`)
- Modified: `test/features/speaking/speaking_controller_test.dart` (updated sentence timeout assertion `15s/3s → 45s/5s`)
- Modified: `test/features/speaking/speaking_screens_test.dart` (taps `Stop listening` to finish multi-segment conversation)
- Added: `test/features/speaking/task29_continuous_listening_test.dart` (4 tests covering `appendTranscriptSegment`, conversation/structured multi-segment restart, empty-segment loop guard on sentence speaking, and AI Roleplay multi-segment preservation)

### Priority 3 — Account Data Restoration & Auto-Sync
- Added: `lib/features/sync/application/auto_sync_controller.dart` (debounced `3s` UID-scoped auto-sync watching all 15 progress/settings providers; skips initial `AsyncValue` loading→data transitions; diff-only `SyncDocumentWrite` uploads via `SyncConflictResolver.merge`; offline retry on resume/edit; zero guest access; full cleanup on sign-out)
- Modified: `lib/features/sync/application/account_hydration_controller.dart` (computes `hasUnsyncedLocalDelta` and `initialSyncedDigest` to prevent a redundant second Firestore read on login while immediately uploading true offline deltas)
- Modified: `lib/app/app.dart` (keeps `autoSyncProvider` alive across tabs; calls `flushPendingSync()` on pause/detach and `syncOnResume()` on resume)
- Added: `test/features/sync/task29_auto_sync_test.dart` (3 tests: Phone A upload → fresh Phone B full restore, guest exclusion + offline retry on resume, diff-only zero-write check)

*(Pre-existing unrelated file `workers/ai-backend/src/auth.ts` with 2 trailing spaces was left untouched.)*

---

## 4. Automated Validation & Build Results

| Command | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** — `226 files (0 changed)` |
| `flutter analyze` | **PASS** — `No issues found!` |
| `flutter test` | **PASS** — `407 / 407` tests passed (+9 new Task 29 tests across auth, speaking/AI, and sync) |
| `flutter build apk --release --dart-define=AI_ENABLED=true --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev` | **PASS** — `build/app/outputs/flutter-apk/app-release.apk` (`67,323,323 bytes` / `67.3 MB`, SHA-256 `9d70792eda4f9949f933dde1f325a5c076e82e5e68982291354b7d62c696ada2`) |
| APK secret scan (`lib/arm64-v8a/libapp.so`) | **PASS** — `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK` |

*Pre-existing non-fatal warnings:* `flutter_tts` Kotlin Gradle Plugin (KGP) deprecation warning and SDK XML version 4 warning.

---

## 5. Physical-Device Verification

- **Connected device:** `Nothing A015` (`00119647H004794`, Android 16 / API 36). Only one physical device was attached.
- **Upgrade install (`adb install -r`):** Succeeded; process started cleanly (`pid=29000`); `ZERO_CRASHES` in `logcat`.
- **Persistence across upgrade:** `AlarmManager` confirmed scheduled `RTC_WAKEUP` alarms (`2027-01-02 20:30:00.000` and `2027-01-03 09:00:00.000`) survived intact.
- **Lock-screen note:** Screen was locked (`mDreamingLockscreen=true`) after install, and no Firebase test account credentials were provided. Live interactive checks for login/switching, spoken audio across the 4 speaking modes, and two-device cross-device sync were therefore **not** executed interactively and are classified honestly as **IMPLEMENTED BUT NOT VERIFIED**.

---

## 6. Remaining Limitations

1. **Interactive device QA on unlocked phone(s):** Test guest logout → existing account login, Account A → B switch, spoken pauses across Sentence Speaking / Everyday Conversation / AI Conversation / Structured Speaking, and same-account login across two physical Android devices.
2. **Notification preferences & quiet hours cloud sync:** Blocked until updated `firestore.rules` (allowing notification preference fields or a dedicated `preferences/notifications` doc) are authored via `firestore-rules-author`, tested, and deployed with authenticated Firebase CLI credentials (`FIREBASE_TOKEN` / `GOOGLE_APPLICATION_CREDENTIALS`). All 11 existing Firestore groups (`preferences`, `dailySessions`, `wordProgress`, `quizAttempts`, `speakingAttempts`, `exposure`, `streak`, `thirtyDayChallenge`, `weeklyChallenge`, `achievements`, `placementAssessments`) are wired for automatic UID-scoped restore and sync today.
3. **FCM HTTP v1 remote push & iOS signed IPA:** Unchanged from Task 28 (blocked on backend service-account secret and macOS/Xcode + APNs credentials).

