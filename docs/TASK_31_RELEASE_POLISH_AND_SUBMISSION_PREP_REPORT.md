# Task 31 — Release Polish, Performance & Submission Preparation Report

**Project:** Articulation (`com.naveed.lexivora`, internal repo `Lexivora`)  
**Path:** `/home/naveed/Projects/Lexivora`  
**Flutter / Dart:** Flutter `3.47.9` (stable) / Dart `3.13.7`  
**Date:** 2027-01-02  
**Scope:** Audit performance, stability, UI consistency, accessibility, Android release configuration, regression tests, and release documentation without destabilizing Task 29's auth, speech recognition, or cloud sync changes.

---

## 1. Files Inspected

- **App shell, router & theme:** `lib/app/app.dart`, `lib/app/router.dart`, `lib/app/theme/app_colors.dart`, `lib/app/theme/app_typography.dart`, `lib/app/theme/app_theme.dart`, `test/app/theme_test.dart`.
- **Core services & shared widgets:** `lib/core/services/firebase_initializer.dart`, `lib/core/services/tts_service.dart`, `lib/core/widgets/lexivora_logo.dart`.
- **Feature screens & controllers:** `today_screen.dart`, `word_card.dart`, `audio_playback_button.dart`, `flashcard_session_screen.dart`, `quiz_session_screen.dart`, `ai_roleplay_screen.dart`, `speaking_session_screen.dart`, `speaking_listening_indicator.dart`, `speaking_session_controller.dart`, `ai_roleplay_controller.dart`, `progress_dashboard_screen.dart`, `settings_screen.dart`, `profile_screen.dart`, `privacy_policy_screen.dart`, `terms_screen.dart`, `about_screen.dart`, `app_info.dart`, `notification_models.dart`, `auto_sync_controller.dart`.
- **Repository-wide static sweeps (all 176 `lib/*.dart` files):** controller/subscription/timer disposal, `debugPrint`/`print` guards, dead callbacks (`() {}`), stale branding (`Lexivora`/`WordRise`), `TODO`/`FIXME`/placeholder UI strings, `IconButton` tooltips, `GestureDetector` semantics, reduced-motion checks, `Image.asset` usage, route constant cross-references, `ref.watch` inside `ListView` builders, and `Row` overflow checks around `CircularProgressIndicator`.
- **Android release & config:** `pubspec.yaml`, `android/app/build.gradle.kts`, `android/gradle.properties`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/debug/AndroidManifest.xml`, `android/app/src/profile/AndroidManifest.xml`, `android/app/src/main/res/values/{colors,styles}.xml`, `android/app/src/main/res/values-v31/styles.xml`, `assets/` inventory, and merged APK inspection via `aapt2`, `apksigner`, and `unzip`.
- **Documentation:** `docs/ARCHITECTURE.md`, `docs/PRODUCT_REQUIREMENTS.md`, `docs/DESIGN_SYSTEM.md`, `docs/TESTING_AND_RELEASE.md`.

---

## 2. Issues Discovered

| Severity | Area | Finding | Action Taken |
| --- | --- | --- | --- |
| **Critical (Play Store)** | Release signing | `android/app/build.gradle.kts:42` signs release builds with `signingConfigs.getByName("debug")` (`CN=Android Debug`). Google Play Store rejects debug-signed APKs. | Preserved (no release keystore exists); explicitly documented as a release blocker for Play Store. |
| **Medium (Accessibility)** | WCAG contrast | `AppColors.textMuted` (`#7B827A`, used by `bodySmall` 13px and `labelSmall` 12px plus 75 references) yields `3.65:1` on `#F7F6F0`, `3.95:1` on `#FFFFFF`, and `3.43:1` on `#F0EFE8` — below WCAG AA `4.5:1` for normal text. | **Not modified** because `docs/DESIGN_SYSTEM.md` and `test/app/theme_test.dart:24` lock `#7B827A`. Documented recommendation: adopt `#656B60` (`5.07:1` / `5.49:1` / `4.76:1`) with design approval. |
| **Medium (Performance)** | Root rebuilds | `lib/app/app.dart:124` called `ref.watch(autoSyncProvider)` inside `LexivoraApp.build`, rebuilding the entire root `MaterialApp.router` on every background sync status update (`isSyncing`, `hasPendingChanges`, `lastSyncedAt`, `lastError`). | **Fixed** using `ref.listen<AutoSyncState>(autoSyncProvider, (_, _) {})`. |
| **Low (Layout / a11y)** | Text scaling | `lib/features/vocabulary/presentation/today_screen.dart:139` placed `Text('Syncing cloud progress…')` inside a `Row` alongside a spinner without `Flexible`, risking horizontal `RenderFlex` overflow at large font scale on narrow phones. | **Fixed** by wrapping the `Text` in `Flexible`. |
| **Medium (Hardening)** | Android backup | `android:allowBackup` is omitted from `AndroidManifest.xml`, defaulting to `true` (Android Auto Backup may back up local `SharedPreferences` across reinstalls/devices). | Documented; left unchanged to avoid altering local-first backup behavior before Task 30 testing. |
| **Low (Size / Hardening)** | R8 / shrinking | `isMinifyEnabled` and `isShrinkResources` are not enabled for release builds in `android/app/build.gradle.kts`. | Documented; not turned on blindly before reflection/smoke testing. |
| **Medium (Docs)** | Stale docs | `docs/ARCHITECTURE.md`, `docs/PRODUCT_REQUIREMENTS.md`, and `docs/TESTING_AND_RELEASE.md` contained outdated pre-Task-27/29 notes (notification IDs `1001`–`1005`, "no FCM", "no release APK built", old speech timeouts). | **Fixed** across all three docs. |
| **Clean checks** | Quality / security | Zero `print(`, all 4 `debugPrint(` calls guarded by `kDebugMode`, zero dead `onPressed: () {}` / `onTap: () {}` callbacks, zero `TODO`/`FIXME`/`HACK` in `lib/`, zero stale `Lexivora`/`WordRise` UI labels, 32/32 `IconButton`s have `tooltip:`, 0 un-semantic `GestureDetector` taps, 31/31 `AppRoutes` referenced, all controllers/subscriptions/timers disposed/cancelled, all animated widgets check `MediaQuery.disableAnimationsOf(context)`, no cleartext `http://` endpoints. | Verified via static audit. |

---

## 3. Fixes Implemented

1. `lib/app/app.dart` — Changed `ref.watch(autoSyncProvider);` to `ref.listen<AutoSyncState>(autoSyncProvider, (_, _) {});` to keep `AutoSyncController` alive without rebuilding `MaterialApp.router` on background sync updates.
2. `lib/features/vocabulary/presentation/today_screen.dart` — Wrapped `Text('Syncing cloud progress…')` in `Flexible` to prevent horizontal overflow under large text scaling on narrow displays.
3. `docs/ARCHITECTURE.md` — Updated local notification IDs (`1001`–`1006`), FCM client scaffold status, first-launch `MainShell` rationale flow, Task 29 auth/continuous-listening/auto-sync architecture, and Task 31 root rebuild fix.
4. `docs/PRODUCT_REQUIREMENTS.md` — Updated notification section to match Tasks 24–28 (guest + authenticated support, first-launch permission flow, 6 reminder categories, unconfigured remote push backend).
5. `docs/TESTING_AND_RELEASE.md` — Added Task 29 continuous-listening budgets, updated permissions, added Task 31 release APK metadata, and documented release risks and pending Task 30 physical-device checks.

All Task 29 auth, speech recognition, and cloud sync logic remained completely untouched. `workers/ai-backend/src/auth.ts` (pre-existing trailing whitespace) remained untouched.

---

## 4. Performance Improvements

- **Eliminated spurious root widget rebuilds:** `LexivoraApp` no longer rebuilds `MaterialApp.router` whenever `AutoSyncController` transitions `isSyncing` / `hasPendingChanges` / `lastSyncedAt` / `lastError`.
- **Verified asset footprint:** Only `assets/branding/articulation_logo.png` (`512x512`, `117,552` bytes) and the 4 `Inter` TTF weights are bundled inside the APK — none of the `1024px` source PNGs are bundled. `CupertinoIcons.ttf` tree-shook to `848` bytes (`99.7%` reduction) and `MaterialIcons-Regular.otf` to `15,416` bytes (`99.1%` reduction).
- **Verified `LexivoraMark` image caching:** Intentionally kept `Image.asset` without dynamic `cacheWidth`/`cacheHeight` so Flutter's `ImageCache` shares a single decoded bitmap (~1 MB) rather than caching duplicate resized copies per widget size.
- **Verified resource lifecycles:** Every `TextEditingController`, `AnimationController`, `ScrollController`, `TapGestureRecognizer`, `StreamSubscription`, and `Timer` in `lib/` has matching `.dispose()` or `.cancel()`.
- **Verified provider reads:** No `ref.watch` calls inside `ListView`/`itemBuilder` loops; `clockProvider` is non-ticking (`DateTime Function()`).

---

## 5. Accessibility Improvements

- **Responsive text scaling:** Fixed the `TodayScreen` cloud-sync banner `Row` (`Flexible` wrapper) so large system font scales wrap cleanly without overflowing.
- **Audited and confirmed existing controls:**
  - All 32 `IconButton` widgets include explicit `tooltip:` labels.
  - `AudioIconButton` provides contextual `Semantics(button: true, label: ...)` descriptions without exposing removed IPA notation.
  - All animated components (`onboarding_screen.dart`, `flashcard_session_screen.dart`, `speaking_listening_indicator.dart`, `splash_screen.dart`) check `MediaQuery.disableAnimationsOf(context)`.
  - Zero `GestureDetector` widgets with `onTap` lacked nearby `Semantics`.
  - Primary contrast pairs pass WCAG AA (`textPrimary` on `background` `14.00:1`, `textSecondary` on `background` `6.91:1`, `surface` on `primary` `7.75:1`, `textPrimary` on `accent` `11.03:1`).
- **Remaining contrast item (documented, not changed):** `AppColors.textMuted` (`#7B827A`) falls below `4.5:1` (`3.65:1` / `3.95:1` / `3.43:1`). Recommended next change (with design + test sign-off): update `textMuted` to `#656B60` (`5.07:1` / `5.49:1` / `4.76:1`).

---

## 6. Android Release Configuration

| Property | Value |
| --- | --- |
| Application ID | `com.naveed.lexivora` |
| App label | `Articulation` (verified across all locales via `aapt2`) |
| Version / Build | `1.0.0` (`versionCode = 1`) |
| `minSdkVersion` / `targetSdkVersion` / `compileSdkVersion` | `24` / `36` / `37` |
| Java / Kotlin / Desugaring | JVM 17, `desugar_jdk_libs:2.1.4` |
| `application-debuggable` | Absent (`false`) |
| `extractNativeLibs` | `false` |
| `usesCleartextTraffic` | Not enabled (blocked by default on API 28+) |
| App-declared permissions | `RECORD_AUDIO`, `INTERNET`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` |
| Merged plugin permissions | `WAKE_LOCK`, `ACCESS_NETWORK_STATE`, `VIBRATE`, `c2dm.permission.RECEIVE`, `READ_GSERVICES`, `com.naveed.lexivora.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` — zero location, camera, contacts, SMS, storage, or Bluetooth permissions |
| Exported components | 7 expected components (`MainActivity`, `FlutterFirebaseMessagingReceiver`, `GenericIdpActivity`, `RecaptchaActivity`, `FirebaseInstanceIdReceiver`, `RevocationBoundService`, `ProfileInstallReceiver`) |
| Notification icon / color / channel | `@drawable/ic_stat_articulation`, `@color/notification_accent` (`#285C46`), `articulation_daily_vocab` + `ScheduledNotificationBootReceiver` |
| Splash handoff | `launch_empty.xml` on API 31+ with `#F5F3ED` Warm Ivory background |
| Release signing | **Debug key (`CN=Android Debug`, V2 SHA-256 `30a57273b93fce017f71feae7361b879239dfff25b9df90bca0439d901e79bd3`)** — Play Store blocker |
| Secret scan | `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK` |
| Pre-existing build warnings | `flutter_tts` Kotlin Gradle Plugin (KGP) deprecation warning; SDK XML v4 warning (non-fatal) |

---

## 7. Test Results

All commands executed locally on Flutter `3.47.9` / Dart `3.13.7`:

- `dart format --output=none --set-exit-if-changed lib test` → **PASS** (`Formatted 226 files (0 changed) in 2.85 seconds.`)
- `flutter analyze` → **PASS** (`No issues found! (ran in 4.8s)`)
- `flutter test` → **PASS** (`00:41 +407: All tests passed!`)
- `flutter build apk --release --dart-define=AI_ENABLED=true --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev` → **PASS** (`103.5s`)
- APK secret scan (`libapp.so` + XML/JSON/text/plist/properties/env/keystore entries) → **PASS** (`NO_SECRETS_OR_PRIVATE_KEYS_IN_APK`)

**Not performed in Task 31:** Physical-device interactive QA (deferred to Task 30 on an unlocked phone), two-device cross-device cloud sync verification, and iOS build/APNs testing (requires macOS/Xcode + Apple Developer access).

---

## 8. Remaining Risks

1. **Debug-signed release APK:** `android/app/build.gradle.kts:42` uses debug signing. Acceptable for direct employer sideload evaluation, **not** accepted by Google Play Store.
2. **Task 30 physical-device verification pending:** Unlocked-device smoke testing of Task 29's auth/logout flow, all 4 continuous-listening speaking modes, Task 31's rebuilt APK, and two-device cloud sync has not been run yet.
3. **`AppColors.textMuted` contrast (`#7B827A`):** Below WCAG AA `4.5:1` for small text; pending design/test update to `#656B60`.
4. **`firestore.rules` notification fields gap:** `users/{uid}/preferences/current` `hasOnlyAllowedFields` does not yet include notification/quiet-hours fields (cannot deploy without Firebase CLI auth).
5. **FCM backend & iOS APNs:** Remote push delivery backend sender is not implemented on the ₹0 Cloudflare Worker backend, and iOS APNs/signing is unavailable on Linux.
6. **Android hardening defaults:** `android:allowBackup` defaults to `true`, and R8 shrinking/minification is off.
7. **Pre-existing `flutter_tts` KGP warning:** Non-fatal today, will need a plugin upgrade before future Flutter versions drop KGP support.

---

## 9. Whether a New APK Was Built

**Yes.** Because `lib/app/app.dart` and `lib/features/vocabulary/presentation/today_screen.dart` were updated, a fresh production release APK was rebuilt:

- **Path:** `build/app/outputs/flutter-apk/app-release.apk`
- **Size:** `67,323,323` bytes (`67.3MB`)
- **SHA-256:** `a49a1424466e524ffc1c7c3aa0adbd07ff98370dac0a74fdeb2dfedb6129cf42`
- **Secret scan:** `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK`

---

## 10. Whether the APK Is Safe to Use for Final Submission

- **For employer sideload / demo APK evaluation:** **Conditionally yes — after Task 30 unlocked-device verification passes.** Formatting, static analysis, all 407 automated tests, release build, manifest/permission audit, and APK secret scan all passed, with no crashes or secrets detected.
- **For Google Play Store production submission:** **No.** It is signed with the Android debug key (`CN=Android Debug`) and still requires a real release keystore outside Git, explicit `android:allowBackup` review, and unlocked physical-device QA (Task 30).
