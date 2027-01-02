# Task 27 — First-Launch Notification Permission & Automatic Reminder Activation Report

**Project:** Articulation (internal Flutter project: `Lexivora`)  
**Package / Bundle ID:** `com.naveed.lexivora`  
**Date:** 2027-01-02  
**APK Path:** `build/app/outputs/flutter-apk/app-release.apk`  
**APK Size:** `67,159,483 bytes` (`67.2 MB` decimal / `65M` MiB)

---

## 1. Objective & Summary

Implemented a reliable, one-time post-onboarding notification permission flow that:
1. Never prompts on the splash, auth, or onboarding screens.
2. Shows the existing rationale dialog once the learner finishes onboarding and enters the main application (`MainShell`).
3. Requests native OS notification permission only after the learner taps **Allow reminders**.
4. Automatically enables `masterEnabled = true` and schedules eligible reminders immediately using real learning progress when permission is granted (omitting review reminders when no reviews are due, respecting quiet hours and per-reminder preferences, and keeping optional reminders off by default).
5. Handles declines, denials, permanently denied states, pre-granted permissions, app upgrades, restarts, and account switching cleanly without ever re-prompting or overriding explicit opt-outs.

All automated checks (`dart format`, `flutter analyze`, `395 / 395` tests), release APK build, secret scan, and end-to-end physical-device testing on **Nothing `A015`** (`00119647H004794`, Android 16 / API 36) passed.

---

## 2. Modified & Added Files (Task 27)

- Modified: `lib/features/notifications/domain/notification_models.dart`
- Added: `lib/features/notifications/presentation/notification_rationale_dialog.dart`
- Modified: `lib/features/notifications/presentation/notification_settings_screen.dart`
- Modified: `lib/features/notifications/application/notification_providers.dart`
- Modified: `lib/app/main_shell.dart`
- Added: `test/features/notifications/task27_first_launch_permission_test.dart`
- Added: `docs/TASK_27_FIRST_LAUNCH_NOTIFICATION_PERMISSION_REPORT.md`

AI Practice, FCM backend architecture, Firebase configuration, launcher icons, splash screen, pronunciation data, and unrelated files (including `workers/ai-backend/src/auth.ts`) were not modified.

---

## 3. Architecture & Behaviour

### 3.1 Persistent first-launch marker & safe upgrade migration
- Added `hasShownFirstLaunchPrompt` (`bool`, default `false`) to `NotificationPreferences` in `lib/features/notifications/domain/notification_models.dart`.
- Persisted inside the existing identity-scoped `notification_preferences_v1` JSON (`SharedPreferencesService`), isolating Guest and each authenticated account independently.
- **Upgrade safety:** `NotificationPreferences.tryFromJson()` defaults `hasShownFirstLaunchPrompt` to `true` when decoding any pre-Task-27 saved preferences JSON that lacks the key. Existing users who previously enabled or explicitly disabled reminders keep their exact settings and are never re-prompted.

### 3.2 Reusable rationale dialog & blocked Snackbar
- Extracted `showNotificationRationaleDialog(BuildContext)` and `showNotificationBlockedSnackBar(BuildContext, {required VoidCallback onOpenSettings})` into `lib/features/notifications/presentation/notification_rationale_dialog.dart`.
- Both `NotificationSettingsScreen` and `MainShell` share this single implementation.

### 3.3 Race-free controller orchestration
Updated `NotificationController` in `lib/features/notifications/application/notification_providers.dart`:
- Memoized `initializeAndReconcile()` via `_initFuture` and tracked account-switch cleanup via `_identitySwitchFuture` so startup, onboarding, and `MainShell` never race or double-initialize.
- Guarded rationale presentation with `_firstLaunchPromptInFlight` so concurrent checks, rebuilds, or resumes cannot stack duplicate dialogs.
- `evaluateFirstLaunchPrompt()` checks, in order:
  1. `hasShownFirstLaunchPrompt == true` → `none`.
  2. `masterEnabled == true` or `hasAskedPermission == true` → silently persist marker, return `none`.
  3. `permissionState == unavailable` → `none` (prevents unexpected prompts on unsupported platforms / test hosts).
  4. `permissionState == permanentlyDenied` → silently persist marker, keep `masterEnabled = false`, return `none`.
  5. `permissionState == granted` (fresh user on pre-granted OS) → silently persist `masterEnabled = true`, `hasAskedPermission = true`, `hasShownFirstLaunchPrompt = true`, sync FCM under existing guard, reconcile eligible reminders, return `autoEnableSilent`.
  6. Otherwise (`notDetermined` / unasked `denied`) → hold in-flight lock and return `showRationale`.
- `finishFirstLaunchPrompt({required bool accepted})`:
  - **Declined / dismissed (`false`):** persists `hasShownFirstLaunchPrompt = true`, keeps `masterEnabled = false` and `hasAskedPermission = false` (so the user can still enable reminders later from Settings).
  - **Accepted (`true`):** delegates atomically to `setMasterEnabled(true, markFirstLaunchPromptShown: true)` which requests OS permission, persists `hasAskedPermission = true` and `hasShownFirstLaunchPrompt = true`, sets `masterEnabled = permission.isGranted`, preserves all per-reminder toggles/times, syncs FCM strictly under the existing `masterEnabled && permissionState.isGranted` guard (no separate push opt-in added or silently changed), and immediately reconciles eligible reminders.
- `setMasterEnabled(...)` also sets `hasShownFirstLaunchPrompt = true` so manual Settings interaction suppresses any later first-launch prompt.

### 3.4 Post-onboarding trigger host
- Converted `MainShell` (`lib/app/main_shell.dart`) to a `ConsumerStatefulWidget`.
- After the first frame inside `MainShell` (never on `/`, `/auth`, `/onboarding`, or `/onboarding/assessment`, and skipped when a cold-start notification tap route is pending), runs `_maybeShowFirstLaunchNotificationPrompt()`.
- When accepted and the OS denies or blocks permission, displays the non-blocking Snackbar with a **Settings** action opening system notification settings.

---

## 4. Automated Validation

| Check | Result |
| --- | --- |
| `dart format lib test` | **PASS** (`222 files`, 2 reformatted) |
| `flutter analyze` | **PASS** (`No issues found!`) |
| `flutter test` | **PASS** (`395 / 395` tests passed, including 11 new Task 27 tests) |
| Android release APK build | **PASS** (`build/app/outputs/flutter-apk/app-release.apk`, `67,159,483 bytes` / `67.2 MB`) |
| APK secret scan (`lib/arm64-v8a/libapp.so`) | **PASS** (`NO_SECRETS_OR_PRIVATE_KEYS_IN_APK`) |

New automated coverage in `test/features/notifications/task27_first_launch_permission_test.dart`:
- Pre-Task-27 upgrade migration (both enabled and explicitly disabled legacy JSON).
- Fresh default preference values (`hasShownFirstLaunchPrompt = false`).
- Duplicate-prompt prevention on concurrent evaluations.
- Silent auto-enable when OS permission is already granted on a fresh user.
- Preserving explicit opt-out without prompting or re-enabling.
- Permanently denied permission skips dialog and marks prompt shown.
- Account/identity isolation (`user_a` vs `user_b`).
- `MainShell` rationale-before-OS-prompt, automatic `masterEnabled = true` + eligible reminder scheduling (omitting reviews when 0 due).
- Declining rationale persists marker, leaves `hasAskedPermission = false`, and never re-prompts after restart.
- Denying OS permission shows **Settings** Snackbar and persists denial.
- Splash screen never triggers rationale or OS permission prompt.

---

## 5. Physical Device Verification (`Nothing A015`, Android 16 / API 36)

Device: `00119647H004794` (`Nothing A015`, Android 16 / API 36).

| Scenario | Result | Observed Evidence |
| --- | --- | --- |
| 1. Fresh install (`uninstall` + `install`) | **VERIFIED** | Clean install succeeded; launched onto Auth Entry with zero dialog on Splash or Auth Entry. |
| 2. Onboarding screen | **VERIFIED** | Tapped Continue as Guest → Onboarding step 1 of 3; zero permission dialog on Onboarding. |
| 3. Post-onboarding rationale dialog | **VERIFIED** | Immediately after finishing onboarding onto `Today`, rationale dialog (`Stay consistent with gentle reminders`) appeared (`task27_live/05_first_launch_rationale.png`). |
| 4. Native OS permission dialog | **VERIFIED** | Tapping **Allow reminders** opened Android 16 dialog `Allow Articulation to send you notifications?` (`task27_live/06_os_permission_dialog.png`). |
| 5. Grant permission → automatic activation | **VERIFIED** | After granting permission, `POST_NOTIFICATIONS: granted=true (USER_SET)`. |
| 6. Master toggle & defaults enabled | **VERIFIED** | Settings showed `Notifications, On — 2 reminders scheduled`; `NotificationSettingsScreen` showed `Enable reminders`, `Daily vocabulary reminder`, `Review reminder`, and `Streak reminder` ON, while optional reminders (`Speaking`, `Weekly`, `30-day`) remained OFF (`task27_live/03_notifications_auto_enabled.png`). |
| 7. Eligible reminders scheduled | **VERIFIED** | `AlarmManager` scheduled `2027-01-02 20:30:00.000` (Streak) and `2027-01-03 09:00:00.000` (Daily vocab), and omitted Review reminder (0 due reviews). |
| 8–9. Close & reopen (no repeat prompt) | **VERIFIED** | `am force-stop` + relaunch landed straight on `Today` with zero repeated permission dialog. |
| 10. Disable in Settings persists across restart | **VERIFIED** | Toggling **Enable reminders** OFF cleared all alarms (`NO_ACTIVE_ALARMS`); after `am force-stop` + relaunch, Settings remained `Off — local reminders disabled`, `NO_ACTIVE_ALARMS`, and zero prompt appeared. |
| 11. Denial path (`pm clear` + **Don't allow**) | **VERIFIED** | Fresh reset → onboarding → **Allow reminders** → **Don't allow** → Snackbar `Notifications are blocked in system settings...` with **Settings** action (`task27_live/07_after_deny_snackbar.png`), `POST_NOTIFICATIONS: granted=false`, `NO_ACTIVE_ALARMS`; after force-stop + relaunch, `DIALOG_REAPPEARED = False`. |
| 12. Permanently denied path in Settings | **VERIFIED** | Toggling **Enable reminders** ON in Settings after prior denial skipped the rationale dialog and directly displayed the blocked Snackbar with **Settings** action. |

---

## 6. Remaining Limitations & Notes

1. **Moto G54 (`ZD222F7VTZ`):** Not connected during Task 27; physical verification ran on `Nothing A015` (Android 16 / API 36).
2. **iOS runtime verification:** Not performed (requires macOS/Xcode and a physical iOS device). The permission API path uses `DarwinInitializationSettings(requestAlertPermission: false, ...)` and explicit `requestPermissions(...)` only after the rationale dialog.
3. **Pre-existing unrelated diff hygiene:** `git diff --check` flagged one trailing whitespace line in the unrelated open file `workers/ai-backend/src/auth.ts:18`; left untouched to respect Task 27 scope.
4. **Pre-existing non-fatal Gradle warning:** `flutter_tts` Kotlin Gradle Plugin (KGP) deprecation warning and SDK XML version 4 warning.
5. **FCM backend delivery:** Unchanged by Task 27 (remains blocked on backend service-account secret & Worker sender as documented in Task 26).

