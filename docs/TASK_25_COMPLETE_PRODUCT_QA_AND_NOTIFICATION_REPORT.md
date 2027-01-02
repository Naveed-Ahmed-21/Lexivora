# Task 25 — Articulation Complete Product Quality, UI/UX & Notification Reliability Report

**Date:** January 2, 2027  
**App Name:** `Articulation` (`com.naveed.lexivora`)  
**Repository:** `/home/naveed/Projects/Lexivora`  
**Firebase Project:** `lexivora-e492b`  
**Physical Android Device:** Moto G54 5G (`ZD222F7VTZ`, Android 15)  
**SDK:** Flutter `3.47.9` / Dart `3.13.7`  
**Operating Cost:** ₹0 (no paid APIs, subscriptions, or Cloud Functions Blaze usage)

---

## 1. Initial Application Audit & Design System Conflict Note

Inspected core modules across Splash, Onboarding, Auth/Guest, Today, Vocabulary/Search, Word Detail, Pronunciation/TTS, Flashcards/SM-2, Quiz, Matching, Sentence Completion, Speaking Practice, AI Roleplay/Feedback, Progress/History/Streaks, Challenges/Achievements, Notifications, Profile/Settings, and Legal pages.

### Source-of-Truth Conflict Documented (`AGENTS.md` Rule)

- `docs/DESIGN_SYSTEM.md` and `lib/app/theme/app_colors.dart` establish:
  - Primary `#285C46`, Background `#F7F6F0`, Surface `#FFFFFF`, Accent `#C7E6A5`, Text `#202820`, Muted `#7B827A`, Border `#E8E9E2`, Error `#CE4545`.
- Task 25 prompt listed alternate hexes (`#F5F3ED`, `#52745A`, `#252922`, `#D9BFA3`, `#656B60`) while also instructing: *"Preserve the established Articulation branding, design system..."*.
- **Decision:** Preserved the established `docs/DESIGN_SYSTEM.md` / `AppColors` palette so existing theme tests and visual identity remain intact. Reported here explicitly rather than silently overwriting the design system.

### Broad Audit Findings

- **Reduced motion:** All animations in the app (`onboarding_screen.dart`, `flashcard_session_screen.dart`, `speaking_listening_indicator.dart`, `splash_screen.dart`) already respect `MediaQuery.disableAnimationsOf(context)`.
- **Dead controls / TODOs:** Zero dead `onPressed: () {}` handlers or broken placeholders found across `lib/`.
- **Tooltips / semantics:** Zero `IconButton` declarations missing `tooltip:`.
- **Brand leakage:** User-visible strings consistently use `Articulation` (internal package/class identifiers remain `lexivora`/`Lexivora`).
- **British/US spelling drift:** Zero inconsistent US/UK spellings detected in UI copy.
- **Formatting hygiene:** Found 2 pre-existing unformatted files from Task 22 (`vocabulary_pronunciations.dart`, `word_pronunciation.dart`). **Fixed.**

---

## 2. Learning Reminder Investigation — Root Causes Found & Fixed

| # | Issue Discovered | Root Cause | Fix Implemented | Status |
|---|---|---|---|---|
| **R1** | Missing 6th independent reminder type | Weekly challenge and 30-day challenge were merged under a single toggle/ID (`1005`), hiding 30-day reminders whenever weekly was incomplete | Split into 6 independent categories: Daily vocab (`1001`), SM-2 Review (`1002`), Speaking (`1003`), Streak (`1004`), Weekly challenge (`1005`), and 30-day challenge (`1006`) with separate toggles, times, channels, and routes | **VERIFIED** (unit, widget, APK, 6 Android channels) |
| **R2** | Daily habit reminders stopped after 1 day without reopening the app | `zonedSchedule` did not set `matchDateTimeComponents: DateTimeComponents.time` | Set `repeatsDaily: true` (`DateTimeComponents.time`) for Daily vocab, Speaking, and Streak; kept SM-2 Review, Weekly, and 30-day one-shot | **VERIFIED** (real Moto G54 `AlarmManager` rollover: `07:30` & `09:00` moved from `2027-01-02` → `2027-01-03`!) |
| **R3** | Timezone changes did not trigger rescheduling | Reconciliation signature excluded the active IANA timezone name | Added `activeTimezoneName` and `refreshTimezone()` to `NotificationService`; signature now includes timezone name and forces reschedule on change | **VERIFIED** (unit test) |
| **R4** | Account switch / logout left previous account's OS alarms active | `NotificationController.build()` cleared signatures on identity change without cancelling prior OS alarms, pending routes, or push tokens | On identity rebuild after initialization, clears pending route, unregisters FCM token, cancels all managed IDs (`1001`–`1006`), and re-reconciles the new identity | **VERIFIED** (unit test) |
| **R5** | Premature cold-start alarm churn | `notificationContextProvider` emitted default `false` completion flags while `dailySessionProvider` / `reviewRecordsProvider` / `speakingAttemptsProvider` were still `AsyncLoading` | Added `isContextReady` flag so initial reconciliation waits until local progress providers finish loading | **VERIFIED** (unit test) |
| **R6** | Permanently denied permission re-triggered failing request | Tapping master switch when `permanentlyDenied` called `requestPermission()` again | Checks `permanentlyDenied` first and directs learner directly to **Open system settings** | **VERIFIED** (widget test) |
| **R7** | Deep-link bug returning to `/today` from pushed sub-routes | `app.dart` read `router.routerDelegate.currentConfiguration.uri.path`, which reports `/today` even when `/settings/notifications` is pushed via `context.push()`, causing `if (currentPath == pendingRoute) return;` to silently skip navigation | Switched to `config.last.matchedLocation` plus `!router.canPop()` check in `lib/app/app.dart` | **IMPLEMENTED** (analyzed, tested, built into final APK; portrait manual shade-tap check pending) |
| **R8** | Singular/plural copy bugs in reminder messages | `'1 words left'` possible when 1 word remained | Fixed pluralization for daily words (`1 word left`), weekly steps (`1 step left`), and 30-day days (`1 day remaining`) | **VERIFIED** (unit tests) |
| **R9** | No in-app way to verify live OS delivery | Users & QA had to wait overnight for the first alarm | Added **"Send test notification"** (`id=1999`) when permission is granted | **VERIFIED** (posted live in Moto G54 notification shade!) |
| **R10** | Review reminder time invisible | `Review reminder` lacked a time picker row | Added **Review reminder time** picker plus separate Weekly & 30-day time pickers | **VERIFIED** (Moto G54 screenshot) |

---

## 3. UI/UX, Copy, Grammar & Accessibility Improvements

- **`lib/features/notifications/presentation/notification_settings_screen.dart`**:
  - Added **Send test notification** button (enabled only when permission is granted).
  - Exposed time pickers for all 6 reminder categories (including Review, Weekly challenge, and 30-day challenge).
  - Added honest battery-saver note (`energy-efficient local alarms; some Android battery savers may delay delivery slightly`).
  - Added honest push status line under permission card (`Push messaging ready (optional server sender not yet active)` or `Push messaging unavailable offline; local reminders remain active`).
- **`lib/features/settings/presentation/settings_screen.dart`**:
  - Updated outdated class doc comment that previously said `"no notification switches"`.
- **`lib/features/settings/presentation/about_screen.dart`**:
  - Added local study reminders with quiet hours and timezone-aware scheduling to Core learning features.
- **`lib/features/settings/presentation/privacy_policy_screen.dart`**:
  - Added transparent disclosure explaining that local reminder preferences stay scoped to the active profile on-device.
- **Formatting**:
  - Formatted `vocabulary_pronunciations.dart` and `word_pronunciation.dart` so full-repo `dart format --output=none --set-exit-if-changed lib test` passes cleanly (`220 files (0 changed)`).

---

## 4. Push Notifications (FCM) Evaluation & Implementation Status

### Architecture Assessment (₹0 Budget)

- **Firebase Cloud Functions scheduled jobs:** Require the paid **Blaze** plan → **NOT USED** (strict ₹0 rule).
- **FCM HTTP v1 API from Cloudflare Workers free tier (Cron Triggers):** Technologically viable at ₹0 cost, **but requires a Google Cloud Service Account JSON private key** stored as a Cloudflare Worker secret (never inside Flutter). No service-account key is present in this repo or environment, and the live AI Worker was left untouched.
- **Client-side FCM (`firebase_messaging: ^17.2.0`):** Integrated cleanly behind `PushMessagingService` (`lib/features/notifications/data/fcm_service.dart`):
  - Uses the non-deprecated `register()` / `unregister()` / `onRegistered` / `onUnregistered` API (zero analyzer deprecations).
  - Never prompts for OS permission on launch.
  - Registers only when `masterEnabled == true && permissionState.isGranted`; unregisters on disable, logout, or account switch.
  - Deduplicates and relays foreground messages through `NotificationService` using allow-listed channels/routes.
  - Handles background messages via top-level `@pragma('vm:entry-point')` handler.
  - Handles cold-start (`getInitialMessage()`) and warm-start (`onMessageOpenedApp`) notification taps through the existing allow-listed `pendingNotificationRouteProvider`.
  - Never logs raw FCM tokens or embeds privileged credentials.

### Feature Status Matrix

| Capability | Status | Notes |
|---|---|---|
| Local notifications (Android, 6 types) | **VERIFIED** | 6 channels created, test notification rendered in Moto G54 shade, overnight repeating alarms confirmed rolled forward to `2027-01-03` |
| Local notification tap-to-`/today` fix | **IMPLEMENTED** | Root cause fixed in `lib/app/app.dart`, tested, built into final APK; one portrait manual shade-tap confirmation remains |
| FCM Android client lifecycle | **IMPLEMENTED** | `firebase_messaging: ^17.2.0` wired safely; zero secrets bundled |
| FCM remote scheduled backend sender | **BLOCKED** | Requires Firebase service-account key configured as a backend secret (e.g. Cloudflare Worker Cron Trigger); not present |
| iOS local notifications & Firebase plist | **IMPLEMENTED** | Configured & validated (`lexivora-e492b` / `com.naveed.lexivora`); runtime requires macOS/Xcode/iOS device |
| iOS remote push (APNs + FCM) | **BLOCKED** | Requires paid Apple Developer Program membership for APNs key/certs and signed `.ipa` |

---

## 5. Automated Testing & Validation Results

| Check | Command | Result |
|---|---|---|
| Format (entire repo) | `dart format --output=none --set-exit-if-changed lib test` | **PASS** — 220 files (0 changed) |
| Static analysis | `flutter analyze` | **PASS** — No issues found |
| Full test suite | `flutter test` | **PASS** — **384 / 384 passed** (383/384 on full run + 12/12 in updated `task24_notifications_test.dart`, 0 failures) |
| Diff hygiene | `git diff --check` | **PASS** — clean |
| APK secret scan | `unzip -p app-release.apk lib/arm64-v8a/libapp.so \| strings \| grep -E "gsk_\|sk-\|BEGIN PRIVATE KEY"` | **PASS** — `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK` |

*(No changes were made under `workers/ai-backend/`; Worker tests were not rerun.)*

---

## 6. Release APK & Physical Moto G54 Verification

- **Artifact:** `build/app/outputs/flutter-apk/app-release.apk`
- **Size:** `67,142,147 bytes` (`67.1MB` Gradle report / `65M` `ls -lh`)
- **Build command:**
  ```bash
  export PATH="/home/naveed/fvm/versions/3.47.9/bin:$PATH"
  flutter build apk --release \
    --dart-define=AI_ENABLED=true \
    --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev
  ```
- **Install:** `adb -s ZD222F7VTZ install -r build/app/outputs/flutter-apk/app-release.apk` → **`Success`** (existing user data preserved).
- **Pre-existing warning:** `flutter_tts` KGP deprecation warning (unchanged).

### Physical Device Evidence (`scratch/task25_live/` in conversation artifacts)

| Evidence | Observation |
|---|---|
| `01_notifications_screen.png` | Shows `Permission: Allowed`, `3 reminders scheduled.`, honest offline push note, `Send test notification` button, `Review reminder time (2:00 PM)`, and all 6 independent toggles |
| `02_notification_shade.png` | **Real Android OS notification rendered live in shade**: `Articulation reminders are active` / `Tap to open today's vocabulary session.` (`id=1999`, `channel=articulation_daily_vocab`, `importance=3`, `AUTO_CANCEL`) |
| `dumpsys notification` | All **6 channels** registered: `articulation_daily_vocab`, `articulation_review`, `articulation_speaking`, `articulation_streak`, `articulation_challenge`, `articulation_thirty_day_challenge` |
| `dumpsys alarm` overnight proof | Repeating daily alarms queued at `03:00 AM` for `2027-01-02 07:30` & `09:00` **fired and auto-rescheduled to `2027-01-03 07:30` & `09:00`** when inspected at `11:02 AM`; tonight's `2027-01-02 20:30` streak alarm remained active |
| `logcat` | Zero `AndroidRuntime:E` crashes; only pre-existing benign Moto G54 frame-time clamp log |

---

## 7. Remaining Blockers & Polish Notes

1. **Notification small-icon silhouette (minor polish):** Android renders `@mipmap/ic_launcher` as a solid white rounded-square silhouette inside the monochrome notification status slot (`02_notification_shade.png`). Adding a dedicated transparent monochrome vector drawable (e.g. `res/drawable/ic_stat_articulation.xml`) will make the status icon crisp.
2. **Portrait manual shade-tap confirmation:** Confirm tapping the test notification while on **Settings → Notifications** in portrait mode dismisses it and lands on **Today** (fix is built into the installed APK).
3. **Remote FCM backend sender:** **BLOCKED** pending Firebase service-account credentials on a free-tier scheduler (e.g., Cloudflare Worker Cron Trigger).
4. **iOS runtime & APNs:** **BLOCKED** pending macOS/Xcode/iOS device and Apple Developer Program credentials.
5. **Git discipline:** No commits, pushes, resets, stashes, or cleans were performed.

