# Task 26 — Notification UI Cleanup, Branding Fix & FCM Verification Report

**Project:** Articulation (internal Flutter project: `Lexivora`)  
**Package / Bundle ID:** `com.naveed.lexivora`  
**Firebase Project:** `lexivora-e492b`  
**Date:** 2027-01-02  
**APK Path:** `build/app/outputs/flutter-apk/app-release.apk`  
**APK Size:** `67,143,099 bytes` (`67.1 MB` decimal / `65M` MiB)

---

## 1. Status Summary

| Area | Status | Notes |
| --- | --- | --- |
| Android monochrome notification small icon (`ic_stat_articulation.xml`) | **IMPLEMENTED** | Vector drawable added, centered with `0.82` safe-area scale (`3.47–3.80dp` edge padding), verified inside release APK resources and rendered badge preview. Live shade appearance on a newly fired notification is pending natural alarm delivery (and Moto G54 was disconnected; Nothing `A015` connected). |
| Removal of "Send test notification" button & test trigger | **VERIFIED** | Removed from domain IDs, service interface/implementation, controller, and UI. Verified by automated tests and live UI dump/screenshots on Nothing `A015` (Android 16). |
| Removal of permission-status container | **VERIFIED** | Removed `_PermissionStatusCard` from `NotificationSettingsScreen`. All runtime permission checks, rationale dialog, permanently-denied handling, and system settings redirect preserved. Verified by automated tests and live Nothing `A015` screenshots. |
| Removal of "AI practice settings" row on Settings | **VERIFIED** | Removed row and unused import/watch from `SettingsScreen`. Verified by automated tests and live Nothing `A015` screenshot. |
| AI Practice feature preserved | **VERIFIED** | `AiSettingsScreen`, `aiSettingsProvider`, `AppRoutes.aiSettings`, roleplay cards, feedback, and Cloudflare Worker untouched. Live Nothing `A015` Speaking Practice screen confirms both AI roleplay cards remain present. |
| Local reminders (6 types) & Android 16 AlarmManager | **VERIFIED** | All 6 Android notification channels created; `POST_NOTIFICATIONS` granted via rationale + OS dialog on Nothing `A015`; `RTC_WAKEUP` alarm scheduled cleanly (`2027-01-03 09:00:00.000`). Overnight repeating-alarm rollover was previously verified on Moto G54 (`ZD222F7VTZ`) in Task 25. |
| Notification tap navigation | **VERIFIED** | Preserved existing `app.dart` deep-link handler (`config.last.matchedLocation`), allow-listed payload validation, cold-start/background/invalid-payload guards, and regression tests (384/384 passing). |
| FCM client lifecycle & manifest registration | **IMPLEMENTED** | `firebase_messaging` (`^17.2.0`) receivers, services, init provider, and `default_notification_*` meta-data verified in installed release APK on Nothing `A015`. No raw tokens logged. Release-mode runtime token persistence to Firestore is **NOT IMPLEMENTED** (pending backend sender & Firestore rules). |
| FCM HTTP v1 backend delivery | **BLOCKED** | Zero FCM sending code or service-account credentials exist in `workers/ai-backend/`. Cloud Functions scheduled triggers require paid Blaze plan (violates ₹0 rule). |
| iOS local & remote notifications | **BLOCKED** | Validated `GoogleService-Info.plist` and Codemagic restoration remain intact from Task 24, but macOS/Xcode, an iOS device, and APNs credentials are unavailable. |

---

## 2. Modified & Added Files (Task 26)

- Added: `android/app/src/main/res/drawable/ic_stat_articulation.xml`
- Modified: `android/app/src/main/res/values/colors.xml`
- Modified: `android/app/src/main/AndroidManifest.xml`
- Modified: `lib/features/notifications/domain/notification_models.dart`
- Modified: `lib/features/notifications/data/local_notification_service.dart`
- Modified: `lib/features/notifications/application/notification_providers.dart`
- Modified: `lib/features/notifications/presentation/notification_settings_screen.dart`
- Modified: `lib/features/settings/presentation/settings_screen.dart`
- Modified: `test/features/notifications/task24_notifications_test.dart`
- Modified: `test/features/settings/settings_and_profile_test.dart`
- Added: `docs/TASK_26_NOTIFICATION_UI_CLEANUP_AND_FCM_VERIFICATION_REPORT.md`

Unrelated uncommitted changes from Tasks 23–25 were preserved intact. Launcher icons, splash screen, branding assets, Firebase config, Worker deployment, vocabulary pronunciation records, and user progress were not modified.

---

## 3. UI Cleanup Changes

### 3.1 "Send test notification" removed
- Removed `testNotificationId = 1999` from `lib/features/notifications/domain/notification_models.dart`.
- Removed `showTestNotification()` from `NotificationService` interface and `FlutterLocalNotificationService`.
- Removed `sendTestNotification()` from `NotificationController`.
- Removed `_sendTestNotification()` and the `"Send test notification"` button from `NotificationSettingsScreen`.
- Production reminder logic and automated notification tests remain intact.

### 3.2 Permission-status container removed
- Removed `_PermissionStatusCard` (which displayed `Permission: Allowed`, scheduled reminder count, and `Push messaging unavailable offline`) from `NotificationSettingsScreen`.
- Removed the `"Remote push broadcasts require server-side sender configuration."` clause from the footer note.
- Preserved:
  - Runtime permission checks on open and app resume (`didChangeAppLifecycleState`).
  - Rationale dialog (`Stay consistent with gentle reminders`) before first OS prompt.
  - Permanently-denied handling via `_showPermissionBlockedSnackBar()` with a `"Settings"` `SnackBarAction` calling `controller.openSystemSettings()`.
  - Internal `permissionState` and `scheduledCount` state (used by `SettingsScreen` subtitle and scheduler).

### 3.3 "AI practice settings" removed from Settings
- Removed the `'AI practice settings'` `_SettingsRow`, divider, unused `ai_backend_providers.dart` import, and unused `aiSettings` watch from `lib/features/settings/presentation/settings_screen.dart`.
- Kept `AiSettingsScreen`, `aiSettingsProvider`, and `AppRoutes.aiSettings` intact because `speaking_home_screen.dart`, `ai_roleplay_screen.dart`, `ai_feedback_section.dart`, and `account_screen.dart` still reference them.
- Live verification on Nothing `A015` confirms both `AI · Workplace meeting` and `AI · Everyday conversation` remain available under **Speaking Practice**.

---

## 4. Android Notification Logo Fix & Verification

- Created `android/app/src/main/res/drawable/ic_stat_articulation.xml`: pure `#FFFFFF` monochrome vector drawable on transparent background based on the existing Articulation brand mark (stylized `A`, open book, and four sound-wave bars).
- Wrapped vector paths in a centered `<group>` (`pivotX="12"`, `pivotY="12"`, `scaleX="0.82"`, `scaleY="0.82"`) so all coordinates fit inside `[3.47..20.53, 3.72..20.20]` of the `24×24` viewport (`3.47–3.80dp` padding on every side).
- Added `<color name="notification_accent">#285C46</color>` in `android/app/src/main/res/values/colors.xml`.
- Updated `LocalNotificationService` (`AndroidInitializationSettings` and `AndroidNotificationDetails`) to use `'ic_stat_articulation'` with `color: AppColors.primary`.
- Added FCM defaults in `android/app/src/main/AndroidManifest.xml`:
  - `com.google.firebase.messaging.default_notification_icon` → `@drawable/ic_stat_articulation`
  - `com.google.firebase.messaging.default_notification_color` → `@color/notification_accent`
  - `com.google.firebase.messaging.default_notification_channel_id` → `articulation_daily_vocab`
- Verified via `aapt2` inside the built release APK:
  - `resource 0x7f07007d drawable/ic_stat_articulation`
  - `default_notification_icon` → `@0x7f07007d`
  - `default_notification_color` → `@0x7f050050`
  - `default_notification_channel_id` → `"articulation_daily_vocab"`
- Visual preview rendered via `rsvg-convert` (`ic_stat_preview_v2.png`) shows crisp white strokes centered inside a `#285C46` circle with generous edge padding and no clipping.
- **Verification caveat:** Because the test-notification button was intentionally removed and Android `inexactAllowWhileIdle` uses a `+1h` delivery window (`window=+1h0m0s0ms`), a brand-new live notification shade screenshot showing the updated vector icon was **not** captured during this turn (and Moto G54 `ZD222F7VTZ` was unplugged). Status is therefore **IMPLEMENTED** rather than **VERIFIED** until observed in the shade on a real scheduled fire.

---

## 5. Notification Navigation Verification

Existing deep-link navigation from Task 25 was preserved without rewrite:
- `NotificationCategory.safeRouteFromPayload` allow-lists valid destinations only.
- Invalid payloads are ignored safely.
- `app.dart` resolves `config.last.matchedLocation` and respects authentication/onboarding gates.
- Automated regression tests cover cold-start launch payloads, active-app taps, invalid payloads, and route handling (`384/384` tests passing).

---

## 6. FCM Client Registration Audit

Inspected `lib/features/notifications/data/fcm_service.dart` and `lib/features/notifications/application/notification_providers.dart`:
- Uses `firebase_messaging: ^17.2.0` non-deprecated `register()` / `unregister()` / `onRegistered` / `onUnregistered` APIs.
- Initializes background handler `@pragma('vm:entry-point') articulationFirebaseMessagingBackgroundHandler`, `getInitialMessage()`, `onMessage`, and `onMessageOpenedApp`.
- Deduplicates foreground message IDs (bounded set of 100) and relays through `NotificationService` using allow-listed channels/routes.
- Never prints or stores raw FCM registration tokens in logs or UI state (`pushTokenRegistered` is boolean only).
- Registers only when `masterEnabled == true && permissionState.isGranted`; calls `clearToken()` / `unregister()` on opt-out, logout, and account switch.
- **Android 16 package verification (Nothing `A015`):**
  - `FlutterFirebaseMessagingReceiver`, `FlutterFirebaseMessagingService`, `FirebaseMessagingService`, and `FlutterFirebaseMessagingInitProvider` are registered.
  - Google Play Services `26.49.34` present and LTE network `VALIDATED`.
  - Release-mode `logcat` emitted `0` FCM/token lines (expected because raw tokens are never logged).
- **Gap identified:**
  - `fcm_service.dart` does **not** persist or associate the FCM token under `users/{uid}` in Firestore because no backend sender or Firestore token schema rule exists (and `firestore.rules` was left untouched per Task 26 scope).
  - Live client-to-server token registration verification cannot be marked `VERIFIED` until a backend endpoint stores/validates tokens and receives a real remote push.

---

## 7. FCM Backend Delivery Audit

Inspected `workers/ai-backend/` (`aiProvider.ts`, `auth.ts`, `index.ts`, `rateLimit.ts`, `service.ts`, `types.ts`, `validation.ts`):
- Existing Cloudflare Worker handles AI coaching/roleplay only; it contains **zero** FCM HTTP v1 / `messages:send` / `firebase-admin` / service-account code.
- `GOOGLE_APPLICATION_CREDENTIALS` is unset in the build environment.
- Firebase Cloud Functions scheduled triggers require the paid **Blaze** plan, which violates the strict ₹0 budget constraint.
- **Missing components to enable ₹0 remote push delivery:**
  1. Firebase service-account JSON stored securely as a Cloudflare Worker secret (`wrangler secret put` — never in Flutter or Git).
  2. Cloudflare Worker Cron Trigger + OAuth 2.0 JWT assertion exchange calling `https://fcm.googleapis.com/v1/projects/lexivora-e492b/messages:send`.
  3. Firestore schema & security rule update to store per-user device tokens and notification opt-in flags, plus invalid-token (`UNREGISTERED`) pruning.
  4. Real end-to-end foreground, background, and terminated-app delivery test on a physical Android device.

Status: **BLOCKED** (missing backend service-account secret and sender infrastructure).

---

## 8. Physical Device Verification

- **Moto G54 (`ZD222F7VTZ`):** Not connected (`adb devices -l` did not list it during Task 26). Task 25 previously verified all 6 channels, real OS shade display, and overnight repeating-alarm rollover on Moto G54.
- **Nothing `A015` (`00119647H004794`, Android 16 / API 36):** Connected and tested with fresh release APK install (`adb install -r`):
  - Fresh install succeeded; app launched in `+394ms` with zero crashes.
  - All 6 Android notification channels created (`articulation_daily_vocab`, `articulation_review`, `articulation_speaking`, `articulation_streak`, `articulation_challenge`, `articulation_thirty_day_challenge`).
  - `SettingsScreen` visually confirmed: warm ivory/forest green theme, **no** `"AI practice settings"` row.
  - `NotificationSettingsScreen` visually confirmed (top & bottom scroll): **no** permission-status container, **no** `"Send test notification"` button, all 6 reminders + Quiet hours intact.
  - Rationale dialog (`Stay consistent with gentle reminders`) displayed and granted `POST_NOTIFICATIONS` (`granted=true`, `USER_SET`).
  - `AlarmManager` verified active `RTC_WAKEUP` alarm for `2027-01-03 09:00:00.000` (`window=+1h0m0s0ms`, `ScheduledNotificationReceiver`).
  - `Review reminder` correctly stayed silent/unscheduled with 0 due reviews; opt-in reminders (`Speaking`, `Streak`, `Weekly`, `30-day`) remained off by default.
  - `Speaking Practice` visually confirmed both `AI · Workplace meeting` and `AI · Everyday conversation` remain intact.

Evidence screenshots saved locally (outside repo) under conversation scratch directory `task26_live/` and `ic_stat_preview_v2.png`.

---

## 9. Automated Validation & Build Results

| Command | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** — `220 files (0 changed)` |
| `flutter analyze` | **PASS** — `No issues found!` |
| `flutter test` | **PASS** — `384 / 384` tests passed |
| `npm --prefix workers/ai-backend test` | **PASS** — `10 / 10` tests passed |
| `git diff --check` | **PASS** — exit code `0` |
| `flutter build apk --release --dart-define=AI_ENABLED=true --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev` | **PASS** — `build/app/outputs/flutter-apk/app-release.apk` (`67,143,099 bytes` / `67.1 MB`) |
| APK secret scan (`lib/arm64-v8a/libapp.so`) | **PASS** — `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK` |

*Pre-existing non-fatal warnings:* `flutter_tts` Kotlin Gradle Plugin (KGP) deprecation warning and SDK XML version 4 warning.

---

## 10. Remaining Blockers

1. **Live notification shade visual of `ic_stat_articulation.xml`:** Confirm visually when the next scheduled alarm fires on-device (Moto G54 `ZD222F7VTZ` was disconnected during Task 26).
2. **FCM backend delivery:** Requires user-provided Firebase service-account JSON secret configured in Cloudflare Worker + Worker Cron HTTP v1 sender + Firestore token registration rules.
3. **iOS local & remote push verification:** Requires macOS/Xcode, physical iOS device, Apple Developer Program membership, and APNs key/certificate.

