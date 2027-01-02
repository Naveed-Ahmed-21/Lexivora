# Task 28 — Final Articulation Release Completion Report

**Project:** Articulation (internal Flutter project: `Lexivora`)  
**Package / Bundle ID:** `com.naveed.lexivora`  
**Firebase Project:** `lexivora-e492b`  
**AI Backend URL:** `https://lexivora-ai-backend.lexivora-ai.workers.dev`  
**Date:** 2027-01-02  
**Final APK Path:** `build/app/outputs/flutter-apk/app-release.apk`  
**Final APK Size:** `67,159,483 bytes` (`67.2 MB` decimal / `65M` MiB)  
**Final APK SHA-256:** `6d4774a2f68865f9c97f4a4e7de0f46fe0dc5d81af778ea8cd676e673419dc4c`

---

## 1. Status Summary

| Area | Status | Evidence |
| --- | --- | --- |
| Settings cleanup (remove **Speaking practice** row + prior cleanup) | **VERIFIED** | Removed from `SettingsScreen`; verified by automated widget tests and live `Nothing A015` screenshot (`task28_live/01_final_settings.png`). Neither `"AI practice settings"` nor `"Speaking practice"` appears in Settings. |
| Guest-account local reminder support & account-switch isolation | **VERIFIED** | Identity-scoped `SharedPreferencesService` works completely offline with zero Firebase/FCM dependency. Fixed race condition by serializing `clearToken()` + `cancelAllManaged()` + `_reconcileUnlocked()` inside `_reconcileChain`. Verified by new Task 28 unit tests and live guest alarms surviving APK upgrade (`-r`) and restart on `Nothing A015`. |
| All 6 local reminder types | **VERIFIED** | Unit-tested and wired to real progress providers (`dailySessionProvider`, `reviewRecordsProvider`, `speakingAttemptsProvider`, `learningStreakProvider`/`effectiveStreakProvider`, `weeklyChallengeProvider`, `thirtyDayChallengeProvider`). Live `AlarmManager` on `Nothing A015` confirmed 5 active guest alarms (Review cleanly omitted because `0 Due now` / `0 Scheduled`). |
| First-launch permission flow (Task 27 preserved) | **VERIFIED** | Rationale-before-OS-prompt, automatic `masterEnabled = true` on grant, no repeat prompt on restart, persistent disable, denial Snackbar, and permanently-denied Settings shortcut verified in Task 27 on `Nothing A015` and covered by 11 automated tests. |
| Local notification delivery & tap navigation | **VERIFIED** | Task 25 verified real OS shade display and overnight repeating-alarm rollover on Moto G54 (`ZD222F7VTZ`). Task 28 confirmed all 6 Android channels, allow-listed cold-start/background routes (`Today`, `Flashcards`, `Speaking`, `Progress`, `Challenge`), and live `AlarmManager` registrations on `Nothing A015`. |
| Android monochrome notification icon (`ic_stat_articulation.xml`) | **IMPLEMENTED** | Packaged (`@0x7f07007d`) and verified via `aapt2` and badge preview render (`0.82` safe-area scale, `#FFFFFF` on transparent background). Live notification shade screenshot of the updated vector icon awaits the next scheduled alarm fire (`17:30` IST on `Nothing A015`). |
| AI Practice & Speaking features preserved | **VERIFIED** | Practice tab → `Open speaking practice` → both `AI · Workplace meeting` and `AI · Everyday conversation` confirmed live on `Nothing A015`. Production Worker URL verified embedded in `libapp.so`. |
| FCM client lifecycle (`fcm_service.dart`) | **IMPLEMENTED** | Receivers, services, init provider, and `default_notification_*` metadata verified in installed APK; zero raw tokens logged. |
| FCM authenticated token persistence (Firestore) | **NOT IMPLEMENTED** | `firestore.rules` has no device-token collection rule and no deployment credentials (`FIREBASE_TOKEN`) are configured; left untouched to avoid insecure/untested rules. Guest local reminders do not require FCM. |
| FCM HTTP v1 backend delivery (`workers/ai-backend/`) | **BLOCKED** | Zero FCM sending code or service-account secret exists (`GOOGLE_APPLICATION_CREDENTIALS` unset, `FIREBASE_TOKEN` unset). Blaze Cloud Functions violate ₹0 budget. |
| iOS local & remote notifications / signed IPA | **BLOCKED** | Validated `GoogleService-Info.plist` and Codemagic workflow remain intact from Task 24, but macOS/Xcode, iOS device, and APNs credentials are unavailable. |

---

## 2. Settings Screen Changes

- Modified `lib/features/settings/presentation/settings_screen.dart` to remove the redundant **Speaking practice** row and divider.
- Confirmed remaining rows are unique and functional:
  - **Account:** Profile, Account & cloud sync, Sign in / Sign out
  - **Learning preferences:** Learning level, Daily vocabulary goal (10/day fixed), Preferred meaning language, Pronunciation accent, Text-to-speech voice, Notifications
  - **App & accessibility:** Appearance (light theme honesty note), Text size & accessibility
  - **Support & information:** Privacy Policy, Terms and Conditions, Legal notices, About Articulation, Version
- Preserved Speaking Practice fully via the **Practice** tab (`Open speaking practice`), including word, sentence, structured speaking modes, and AI roleplay.
- Added assertion `expect(find.text('Speaking practice'), findsNothing);` to `test/features/settings/settings_and_profile_test.dart`.

---

## 3. Guest-Account Support & Account-Switch Race Fix

- Confirmed `preferencesServiceProvider` scopes every key by `activeIdentityProvider` (`guest:<id>`, `user:<uid>`, or empty `scope__none__` when signed out), allowing guest local reminders to work completely offline without Firebase Auth, Firestore, or FCM.
- **Bug fixed in `lib/features/notifications/application/notification_providers.dart`:** Previously, on identity switch, `cancelAllManaged()` ran outside `_reconcileChain`, creating a window where a concurrent `notificationContextProvider` update could schedule alarms for the new identity and then have them wiped out. Fixed by:
  - Adding `_switchingIdentity` guard on `ref.listen<NotificationContextSnapshot>(...)`.
  - Serializing `clearToken()`, `cancelAllManaged()`, permission/timezone refresh, `_syncPushToken()`, and `_reconcileUnlocked(forceReschedule: true)` inside a single `_reconcileChain` link.
- Verified in `test/features/notifications/task28_guest_and_reminders_test.dart` (`guest -> auth -> logout -> guest` round-trip and offline-only guest scheduling with FCM unavailable).

---

## 4. All Six Learning Reminder Types

| # | Category | Stable ID | Destination Route | Behavior Verified | Live Guest Status (`Nothing A015`) |
| --- | --- | --- | --- | --- | --- |
| 1 | Daily vocabulary | `1001` | `/today` (`AppRoutes.today`) | Repeats daily; uses dynamic remaining word count; skips today when completed. | Scheduled `2027-01-03 09:00:00.000` |
| 2 | Spaced-repetition review | `1002` | `/practice/flashcards` (`AppRoutes.flashcards`) | One-shot; reads real SM-2 queue; uses real due count; omitted when 0 due and none scheduled. | Omitted (`0 Due now`, `0 Scheduled`) |
| 3 | Speaking practice | `1003` | `/speaking` (`AppRoutes.speaking`) | Repeats daily; skips today when speaking attempt completed; works for guest. | Scheduled `2027-01-02 18:30:00.000` |
| 4 | Learning streak | `1004` | `/today` (`AppRoutes.today`) | Repeats daily; skips today when qualified; avoids false claims when `currentStreak == 0` (`Keep your daily learning habit alive`). | Scheduled `2027-01-02 20:30:00.000` |
| 5 | Weekly challenge | `1005` | `/practice/progress` (`AppRoutes.progress`) | One-shot; updated in Task 28 to use real `weeklyChallengeTitle` when available; omitted when complete. | Scheduled `2027-01-03 11:00:00.000` |
| 6 | 30-day challenge | `1006` | `/practice/challenge` (`AppRoutes.challenge`) | One-shot; shows exact `Day N` and remaining days; skips today if completed; omitted when complete. | Scheduled `2027-01-02 17:30:00.000` |

Defaults for fresh installations: `Daily vocabulary`, `Review`, and `Streak` ON; `Speaking`, `Weekly challenge`, and `30-day challenge` opt-in (OFF); `Quiet hours` ON (`22:00 → 07:30`). Existing users and explicit opt-outs are never overwritten.

*(All 5 active guest alarms use energy-efficient `AndroidScheduleMode.inexactAllowWhileIdle`, `window=+1h0m0s0ms`, `flags=0x20`.)*

---

## 5. FCM Audit (Client & Backend)

- **Environment check:** `GOOGLE_APPLICATION_CREDENTIALS` = **UNSET**, `FIREBASE_TOKEN` = **UNSET**.
- **Client (`lib/features/notifications/data/fcm_service.dart`):** Uses `firebase_messaging: ^17.2.0` (`register`/`unregister`/`onRegistered`/`onUnregistered`), zero raw token logging, background isolate entry point, foreground dedup relay, tap route validation, and logout/account-switch cleanup.
- **Backend (`workers/ai-backend/`):** AI coaching Worker contains zero FCM HTTP v1 sender code or service-account secret. No insecure endpoint was added and no credentials were fabricated.
- **Exact missing requirements for ₹0 remote push delivery:**
  1. Firebase service-account JSON stored securely as a Cloudflare Worker secret (`wrangler secret put`).
  2. Cloudflare Worker Cron Trigger exchanging an OAuth 2.0 JWT assertion and calling `https://fcm.googleapis.com/v1/projects/lexivora-e492b/messages:send`.
  3. Reviewed Firestore rule update (via `firestore-rules-author`) + deployed rule for per-user device token storage and `UNREGISTERED` token pruning.
  4. Real end-to-end foreground/background/terminated remote push delivery test on a physical Android device.

---

## 6. Automated Validation Results

| Check | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** — `223 files (0 changed)` |
| `flutter analyze` | **PASS** — `No issues found!` |
| `flutter test` | **PASS** — `398 / 398` tests passed (including 3 new Task 28 tests) |
| Worker tests (`workers/ai-backend/`) | Not re-run (Worker code untouched in Task 28; previously `10 / 10` passing in Task 26) |

---

## 7. Final Release APK Audit & Device Verification

### APK Details
- **Path:** `build/app/outputs/flutter-apk/app-release.apk`
- **Size:** `67,159,483 bytes` (`67.2 MB` decimal / `65M` MiB)
- **SHA-256:** `6d4774a2f68865f9c97f4a4e7de0f46fe0dc5d81af778ea8cd676e673419dc4c`
- **Package:** `com.naveed.lexivora` (`versionCode=1`, `versionName=1.0.0`, `compileSdk=37`, `targetSdk=36`)
- **Application Name:** `Articulation`
- **Launcher Icon:** `mipmap/ic_launcher` (`ic_launcher_foreground`, `ic_launcher_round`, `ic_launcher_background`)
- **Notification Icon:** `drawable/ic_stat_articulation` (`@0x7f07007d`)
- **Firebase Config:** `string/project_id` resource present (`0x7f0e0045`)
- **AI Backend URL:** `https://lexivora-ai-backend.lexivora-ai.workers.dev` confirmed in `lib/arm64-v8a/libapp.so`
- **Secret Scan (`lib/arm64-v8a/libapp.so`):** `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK`

### Physical Device Verification (`Nothing A015`, Android 16 / API 36)
- **Device:** `00119647H004794` (`Nothing A015`, Android 16 / API 36). *(Moto G54 `ZD222F7VTZ` was not connected during Tasks 26–28.)*
- **Upgrade install (`adb install -r`):** Succeeded, preserved all existing guest preferences and scheduled reminders.
- **Launch & logcat:** Resumed `MainActivity` cleanly; `ZERO_CRASHES`.
- **Settings UI:** Verified visually (`task28_live/01_final_settings.png`); `"Speaking practice"` and `"AI practice settings"` absent; `Notifications` displays `On — 5 reminders scheduled`.
- **AlarmManager:** Verified all 5 active guest `RTC_WAKEUP` alarms (`17:30`, `18:30`, `20:30`, `09:00`, `11:00`) with zero duplicates; Review alarm cleanly omitted with 0 due reviews.
- **Practice & AI Practice:** Verified visually (`task28_live/02_final_practice.png`) and via scroll dump; `Flashcards`, `Speaking practice`, `AI · Workplace meeting`, and `AI · Everyday conversation` remain intact.

---

## 8. Remaining Blockers & Honest Limitations

1. **FCM HTTP v1 backend delivery & Firestore token sync:** Blocked on Firebase service-account secret, Worker Cron HTTP v1 sender, and Firestore token rule deployment. Local reminders for both guest and authenticated users do **not** depend on FCM and work offline.
2. **Live notification shade visual for updated `ic_stat_articulation.xml`:** Packaged and preview-verified; live shade visual confirmation awaits the next scheduled alarm delivery (`17:30` IST on `Nothing A015`).
3. **Authenticated-account live device test:** Verified via automated unit/widget tests (including Guest → Auth → Logout → Guest isolation); no test account credentials were provided to run a live signed-in device pass during Task 28.
4. **iOS local/remote verification & signed IPA:** Blocked on macOS/Xcode, physical iOS device, Apple Developer membership, and APNs credentials.
5. **Pre-existing unrelated diff/warning notes:** `workers/ai-backend/src/auth.ts:18` retains pre-existing trailing whitespace (untouched). `flutter_tts` emits the standard non-fatal Kotlin Gradle Plugin (KGP) deprecation warning during Android build.

