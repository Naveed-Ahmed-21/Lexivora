# Task 24 — Firebase iOS Integration & Complete Notification System Report

**Date:** January 2, 2027  
**App Name:** `Articulation` (`com.naveed.lexivora`)  
**Repository:** `/home/naveed/Projects/Lexivora`  
**Firebase Project:** `lexivora-e492b`  
**Android Device Verified:** Moto G54 5G (`ZD222F7VTZ`, Android 15)  
**SDK:** Flutter `3.47.9` / Dart `3.13.7` (`/home/naveed/fvm/versions/3.47.9/bin`)  
**Operating Cost:** ₹0 (local notifications only — no FCM, no paid services)

---

## 1. Part A — Firebase iOS Configuration

### Plist Validation & Placement

- Located `/home/naveed/Downloads/GoogleService-Info.plist` (byte-for-byte identical to the uploaded copy).
- Validated without printing secret values:
  - `PROJECT_ID`: `lexivora-e492b` (**PASS**)
  - `BUNDLE_ID`: `com.naveed.lexivora` (**PASS**)
  - `PLIST_VERSION`: `1`
  - Required keys present: `API_KEY`, `GOOGLE_APP_ID`, `GCM_SENDER_ID`, `STORAGE_BUCKET`.
- Copied to `ios/Runner/GoogleService-Info.plist` with mode `0600`.
- Confirmed gitignored by `.gitignore` (`**/GoogleService-Info.plist`).

### Initialization & Xcode Project Integration

- **`lib/core/services/firebase_initializer.dart`**: Verified single initialization path (`if (Firebase.apps.isNotEmpty) return; await Firebase.initializeApp();`). Android uses `google-services.json`, iOS uses bundled `GoogleService-Info.plist`. No duplicate `FirebaseApp.configure()` call added to `AppDelegate.swift`. No `firebase_options.dart` required or added.
- **`ios/Runner.xcodeproj/project.pbxproj`**:
  - Added conditional `PBXShellScriptBuildPhase` `"Bundle GoogleService-Info.plist"` (`A24B00012F00000100ABCD01`) before `Embed Frameworks` in the `Runner` target.
  - Copies `${SRCROOT}/Runner/GoogleService-Info.plist` into `${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/GoogleService-Info.plist` when present; emits a non-fatal warning when absent so guest-mode CI builds without the secret still compile.
  - Syntax checked: balanced braces and parentheses, script ID referenced cleanly (`2` occurrences).
  - Note: `swift` CLI is not installed on this Linux host, so no SPM packages were manually edited (Flutter `3.47.9` manages Firebase iOS plugins through `FlutterGeneratedPluginSwiftPackage`).
- **`ios/Runner/AppDelegate.swift`**:
  - Added `import UserNotifications` and assigned `UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate` inside `application(_:didFinishLaunchingWithOptions:)` for foreground notification presentation and tap handling on iOS 10+.
- **Android Firebase config**: Preserved untouched (`android/app/google-services.json`, `com.google.gms.google-services` plugin, `applicationId = "com.naveed.lexivora"`).

### Codemagic Security Configuration (`codemagic.yaml`)

- Added safe `Restore optional GoogleService-Info.plist` / `Decode optional GoogleService-Info.plist` steps to **both** `ios-unsigned-archive` and `ios-signed-release`:
  - Uses `set +x` so base64 content is never echoed in build logs.
  - Decodes `GOOGLE_SERVICE_INFO_PLIST_BASE64` with `printf '%s'` and sets `chmod 600`.
  - Validates `PROJECT_ID == lexivora-e492b` and `BUNDLE_ID == com.naveed.lexivora` via `plutil -extract`; removes the plist and fails immediately on mismatch.
  - Falls back cleanly to guest-mode compilation if the env var is not configured.
- Validated YAML syntax with `yaml.safe_load` → `CODEMAGIC_YAML_VALID: True`.

#### Manual Codemagic Setup Still Required

1. Encode your local plist without committing it:
   ```bash
   base64 -w 0 ios/Runner/GoogleService-Info.plist
   ```
2. In Codemagic UI → **Team / App Settings → Environment variables**, create secret variable `GOOGLE_SERVICE_INFO_PLIST_BASE64` (marked **Secure**), attach its group (e.g. `ios_firebase`) to `ios-unsigned-archive` and/or `ios-signed-release`.
3. For installable `.ipa` builds (`ios-signed-release`), configure Apple Developer signing certificates / provisioning profile or App Store Connect integration inside Codemagic.

---

## 2. Part B & C — Local Notification System Architecture

### Dependencies Added (`pubspec.yaml`)

- `flutter_local_notifications: ^23.2.0` (Android & iOS local notification scheduling, channels, permissions, system settings deep link)
- `timezone: ^0.11.2` (IANA timezone database for DST-safe `TZDateTime` scheduling)
- `flutter_timezone: ^5.1.1` (detects the device's active local IANA timezone)

No FCM, no paid services, no external servers added.

### Platform Configuration

- **Android:**
  - `android/app/src/main/AndroidManifest.xml`: Added `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `ScheduledNotificationReceiver`, and `ScheduledNotificationBootReceiver` (boot, package replace, quickboot).
  - `android/app/build.gradle.kts`: Enabled `isCoreLibraryDesugaringEnabled = true` and added `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")`. Raised `compileSdk = 37` (required by `flutter_local_notifications 23.2.0` / `androidx.core:core:1.19.0`; `android-37.0` SDK was already installed locally). Left `minSdk`, `targetSdk`, and `applicationId` unchanged.
  - `android/settings.gradle.kts`: Bumped AGP `9.1.0` → `9.1.1` (minimum recommended by `flutter_local_notifications 23.2.0`).
  - Scheduling uses `AndroidScheduleMode.inexactAllowWhileIdle` (no `SCHEDULE_EXACT_ALARM` / `USE_EXACT_ALARM` permissions required).
- **iOS:**
  - `DarwinInitializationSettings` explicitly sets `requestAlertPermission: false`, `requestSoundPermission: false`, `requestBadgePermission: false` so iOS **never** prompts on first launch.
  - Registers all 5 `DarwinNotificationCategory` identifiers (`daily_vocab`, `review_due`, `speaking_practice`, `streak_reminder`, `weekly_challenge`).
  - `AppDelegate.swift` sets `UNUserNotificationCenter.current().delegate`.

### Feature-First Module (`lib/features/notifications/`)

| File | Responsibility |
|---|---|
| `domain/notification_models.dart` | `NotificationCategory` (stable IDs `1001`–`1005`, channels, iOS categories, allow-listed routes), `NotificationPermissionState`, `NotificationTimeOfDay`, `QuietHours`, `NotificationPreferences`, `NotificationContextSnapshot`, `PlannedNotification` |
| `domain/notification_repository.dart` | Abstract persistence contract |
| `domain/notification_scheduler.dart` | Pure Dart, DST-safe scheduler computing at most one notification per category, skipping completed goals, shifting reminders outside quiet hours, and guarding against duplicates |
| `data/local_notification_repository.dart` | Identity-scoped persistence backed by `PreferencesService` (`notification_preferences_v1`) |
| `data/local_notification_service.dart` | `NotificationService` interface & `FlutterLocalNotificationService` implementation (Android channels, iOS categories, permission checks/requests, system settings redirect, `zonedSchedule` with device IANA timezone) |
| `application/notification_providers.dart` | Riverpod providers, `notificationContextProvider` (reads real daily session, SM-2 review queue, speaking attempts, streak, weekly challenge, and 30-day challenge state), `pendingNotificationRouteProvider`, and serialized `NotificationController` |
| `presentation/notification_settings_screen.dart` | Settings screen matching the Articulation design system |

### Notification Categories & Anti-Spam Rules

| Category | ID | Default | Default Time | Android Channel | Tap Route | Suppression Rule |
|---|---|---|---|---|---|---|
| Daily vocabulary | `1001` | ON (once master enabled) | `09:00` | `articulation_daily_vocab` | `/today` | Skips today once 10-word daily session is complete |
| Spaced-repetition review | `1002` | ON (once master enabled) | `14:00` | `articulation_review` | `/practice/flashcards` | Scheduled only when SM-2 reviews are due now or upcoming; cancels when none exist |
| Speaking practice | `1003` | OFF (opt-in) | `18:30` | `articulation_speaking` | `/speaking` | Skips today once a speaking exercise is completed |
| Streak reminder | `1004` | ON (once master enabled) | `20:30` | `articulation_streak` | `/today` | Skips today once daily vocab or streak qualifying activity is complete |
| Weekly & 30-day challenge | `1005` | OFF (opt-in) | `11:00` | `articulation_challenge` | `/practice/challenge` | Scheduled only when weekly or 30-day challenge is incomplete; skips today if today's challenge day is done |

- **Master switch default:** `false` (never prompts on first launch).
- **Quiet hours default:** Enabled, `22:00`–`07:30` (supports overnight and same-day ranges; delays reminders inside the window to the end of quiet hours).
- **Lifecycle & reconciliation:**
  - `lib/app/app.dart` initializes and reconciles after the first frame (without prompting) and re-checks permissions/timezone on `AppLifecycleState.resumed`.
  - `NotificationController` listens to `notificationContextProvider` so completing vocabulary, SM-2 reviews, speaking, streak, weekly, or challenge activities immediately recalculates reminders.
  - Content/schedule signatures per ID prevent redundant rescheduling; removed IDs are explicitly cancelled.
  - Cold-start and warm-start tap payloads are validated against an allow-list of internal routes before navigation; cold-start navigation waits until splash/auth/onboarding completes.

### Settings Integration

- Added `AppRoutes.notifications = '/settings/notifications'` in [router.dart](file:///home/naveed/Projects/Lexivora/lib/app/router.dart).
- Added **Notifications** row in [settings_screen.dart](file:///home/naveed/Projects/Lexivora/lib/features/settings/presentation/settings_screen.dart) showing live status (`Off — local reminders disabled`, `On — N reminders scheduled`, or `Permission blocked — open to fix`).
- `NotificationSettingsScreen` provides:
  - Permission status card with **Open system settings** button when denied/blocked.
  - In-app rationale dialog explaining benefits **before** requesting OS permission.
  - Master enable/disable switch.
  - Individual toggles and time pickers for Daily vocabulary, Speaking, and Streak; toggles for SM-2 Review and Weekly/30-day challenge.
  - Quiet hours toggle plus start/end time pickers.

---

## 3. Automated Testing & Validation Results

| Check | Command | Result |
|---|---|---|
| Static analysis | `flutter analyze` | **PASS** — No issues found (6.4s) |
| Full test suite | `flutter test` | **PASS** — **381 / 381 passed** |
| Diff hygiene | `git diff --check` | **PASS** — clean |
| Codemagic YAML | `yaml.safe_load('codemagic.yaml')` | **PASS** — valid |
| Xcode pbxproj check | Brace/paren balance + script ID check | **PASS** |
| APK secret scan | `unzip -p app-release.apk lib/arm64-v8a/libapp.so \| strings \| grep gsk_/sk-` | **PASS** — `NO_GROQ_OR_OPENAI_KEYS_IN_APK` |

### New Tests (`test/features/notifications/task24_notifications_test.dart`)

Covers all 13 required areas:
1. Preference persistence & corrupt JSON recovery.
2. Master enable/disable & permission-denied suppression.
3. Scheduling & cancellation of obsolete IDs.
4. Duplicate prevention (stable IDs & signature deduplication).
5. Overnight (`22:00`–`07:30`) and same-day (`13:00`–`15:00`) quiet hours.
6. Completed daily vocabulary session skips today.
7. Completed speaking practice skips today.
8. SM-2 due & upcoming review scheduling (and cancellation when none exist).
9. Streak reminder suppression after qualifying activity.
10. Local wall-clock time preservation across calendar/DST boundaries.
11. Permission-denied guidance & `Open system settings` button.
12. Safe notification tap payload validation (rejects external URLs) & cold-start queuing.
13. App restart reconciliation from persisted preferences.

---

## 4. Android Release APK & Moto G54 Verification

- **Build command:**
  ```bash
  export PATH="/home/naveed/fvm/versions/3.47.9/bin:$PATH"
  flutter build apk --release \
    --dart-define=AI_ENABLED=true \
    --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev
  ```
- **Build issue encountered & resolved:**
  1. Initial build failed on `compileSdk 36` vs `flutter_local_notifications 23.2.0` (`compileSdk 37`). Fixed by setting `compileSdk = 37` and AGP `9.1.1`.
  2. Next build hit transient `OutOfMemoryError: Metaspace` in R8 from a stale daemon. Fixed by stopping Gradle daemons (`./gradlew --stop`) and rerunning cleanly.
- **Artifact:** `build/app/outputs/flutter-apk/app-release.apk` — **`66,857,981 bytes`** (`66.9MB` Gradle report / `64M` `ls -lh`).
- **Pre-existing warning:** `flutter_tts` KGP deprecation warning (unchanged).
- **Install:** `adb -s ZD222F7VTZ install -r build/app/outputs/flutter-apk/app-release.apk` → **`Success`** (existing user data preserved: `10 of 10 learned`, `2-day streak`, `Day 2 of 30`).

### Live Verification on Moto G54 5G (`ZD222F7VTZ`)

- **No first-launch prompt:** App launched directly to Today without any OS permission dialog.
- **Settings integration:** `Settings → Notifications` showed `Off — local reminders disabled`.
- **Rationale dialog:** Tapping **Enable reminders** displayed `Stay consistent with gentle reminders` with `Not now` and `Allow reminders` before requesting OS permission (`04_rationale_dialog.png`).
- **Permission granted & live toggles:** After allowing, status updated to **`Permission: Allowed`** and **`4 reminders scheduled.`** (`05_os_permission_dialog.png`, `06_quiet_hours.png`).
- **Verified in Android `dumpsys notification`:** All 5 channels registered (`articulation_daily_vocab`, `articulation_review`, `articulation_speaking`, `articulation_streak`, `articulation_challenge`, `mImportance=3`).
- **Verified in Android `dumpsys alarm`:** All 4 active alarms scheduled with `ScheduledNotificationReceiver` for **tomorrow (`2027-01-03`)** in local time (correctly skipping today since today's 10-word goal was already completed!):
  - `2027-01-03 09:00:00.000` (Daily vocabulary)
  - `2027-01-03 11:00:00.000` (Weekly / 30-day challenge)
  - `2027-01-03 18:30:00.000` (Speaking practice)
  - `2027-01-03 20:30:00.000` (Streak reminder)
- **Logcat (`AndroidRuntime:E`, `flutter:E`):** Zero crashes; only the pre-existing benign Moto G54 frame-time clamp log (`platform_configuration.cc(475)`).

---

## 5. Known Limitations & Remaining Manual Steps

- **iOS runtime not verified locally:** This host is Linux without macOS/Xcode or an iOS simulator/device. iOS project files (`GoogleService-Info.plist`, conditional bundling script, `AppDelegate.swift` notification delegate, `codemagic.yaml`) are configured and statically validated, but actual iOS compilation, signing, Firebase Auth/Firestore runtime, and iOS notification delivery **must be verified via Codemagic and an iOS device/simulator**.
- **Codemagic secret setup:** Add `GOOGLE_SERVICE_INFO_PLIST_BASE64` as a Secure environment variable in Codemagic UI before running `ios-signed-release` (and attach Apple Developer signing credentials for installable `.ipa` output).
- **Android timed delivery observation:** OS alarms for `2027-01-03` were verified registered in `AlarmManager`, and all 5 channels were verified in `dumpsys notification`, but waiting overnight for live alarm wake-up and tapping the delivered shade notification on-device was not performed within this session.
- **No Worker changes:** `workers/ai-backend/` was not modified; Worker tests were not rerun.
- **Git discipline:** No commits, pushes, resets, stashes, or cleans were performed.

