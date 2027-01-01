# Task 20 — Articulation App Rebranding & Final Compliance Report

**Date:** January 1, 2027  
**New User-Facing Name:** `Articulation`  
**Subtitle:** `English Vocabulary & Speaking Practice`  
**Technical Identity (Preserved):** `com.naveed.lexivora` (internal package `lexivora`)  
**Repository:** `/home/naveed/Projects/Lexivora` (branch `main`, base commit `49f894c`)  
**Live AI Backend (Unchanged):** `https://lexivora-ai-backend.lexivora-ai.workers.dev` (Cloudflare Workers + Groq `openai/gpt-oss-20b`)  
**Physical Test Device:** Moto G54 5G (`ZD222F7VTZ`)

---

## 1. Branding Changes Applied

### Platform & App Metadata
| File | Change |
|---|---|
| `android/app/src/main/AndroidManifest.xml:6` | `android:label="Articulation"` |
| `ios/Runner/Info.plist:10,28,30` | `CFBundleDisplayName` → `Articulation`; `NSMicrophoneUsageDescription` & `NSSpeechRecognitionUsageDescription` updated to `Articulation` (`CFBundleName` remains `lexivora`) |
| `web/manifest.json:2,3,8` | `name` / `short_name` → `Articulation`; `description` → `English Vocabulary & Speaking Practice` |
| `web/index.html:21,26,32` | `description`, `apple-mobile-web-app-title`, and `<title>` updated to `Articulation` |
| `linux/runner/my_application.cc:48,52` | GTK header bar and window title → `Articulation` |
| `windows/runner/Runner.rc:93,98` | `FileDescription` & `ProductName` → `Articulation` (`InternalName`, `OriginalFilename`, `CompanyName` preserved) |
| `windows/runner/main.cpp:30` | Win32 window title → `Articulation` |
| `pubspec.yaml:2` | Description → `"Articulation — English Vocabulary & Speaking Practice."` (`name: lexivora` preserved) |

### Flutter UI, Domain & Prompts
| File | Change |
|---|---|
| `lib/app/app.dart:40` | `MaterialApp.router` `title: 'Articulation'` |
| `lib/features/settings/domain/app_info.dart:3-4` | `appName = 'Articulation'`, `tagline = 'English Vocabulary & Speaking Practice'` |
| `lib/core/widgets/lexivora_logo.dart:24` | Semantics label `'Articulation logo'` |
| `lib/features/splash/presentation/splash_screen.dart:80,88` | Splash title `'Articulation'`, subtitle `'English Vocabulary & Speaking Practice'` |
| `lib/features/auth/presentation/auth_entry_screen.dart:110,120` | Welcome wordmark `'ARTICULATION'`, subtitle `'English Vocabulary & Speaking Practice'` |
| `lib/features/settings/presentation/settings_screen.dart:232` | Row title `'About Articulation'` |
| `lib/features/settings/presentation/about_screen.dart:22,63` | Title `'About Articulation'`, mission copy updated to `Articulation` |
| `lib/features/settings/presentation/terms_screen.dart` | All user-facing `'Lexivora'` occurrences → `'Articulation'` |
| `lib/features/settings/presentation/privacy_policy_screen.dart` | All user-facing `'Lexivora'` occurrences → `'Articulation'` |
| `lib/features/speaking/presentation/accent_selection_screen.dart:288` | Default voice note updated to `Articulation` |
| `lib/core/services/tts_voice_option.dart:53` | TTS preview sentence updated to `"Hello! Welcome to Articulation. Let's practice English together."` |
| `lib/features/speaking/presentation/speaking_home_screen.dart:233-234` | `'Powered by Articulation AI — ...'` |
| `lib/features/ai_backend/domain/ai_models.dart:82` | `'Articulation AI is ready'` |
| `lib/features/ai_backend/presentation/ai_settings_screen.dart` | `'Articulation AI'` / `'Articulation'` copy |
| `lib/features/ai_backend/presentation/ai_roleplay_screen.dart:166` | `'Articulation AI'` copy |
| `lib/features/ai_backend/presentation/widgets/ai_feedback_section.dart:129` | `'Articulation AI'` copy |
| `lib/features/ai_backend/data/cloudflare_ai_backend_service.dart:100,167,192` | `'Articulation AI'` auth/expiry/network messages |
| `lib/features/ai_backend/data/groq_prompts.dart:42,145` | Coach persona `'You are Articulation, ...'` |
| `lib/features/auth/presentation/account_screen.dart:836` | `'Articulation AI is ready'` |

### Product Documentation
- `README.md`: Updated product heading (`# Articulation`), subtitle (`**English Vocabulary & Speaking Practice**`), intro, and limitations disclosure.
- `docs/PRODUCT_REQUIREMENTS.md`: Updated heading, summary, and subtitle to `Articulation`.
- `docs/DESIGN_SYSTEM.md`: Updated heading, name, and subtitle to `Articulation` (trailing whitespace removed).
- Historical task audit reports (`TASK_06L`–`TASK_19`) were intentionally left unchanged to preserve accurate project history.

---

## 2. Open Source & Repository Branding Audit

A repository-wide case-insensitive search (`open[- ]?source`, `source repo`, `public repo`, `free software`, `mit license`, `apache license`, `gpl`, `github\.com`) confirmed:

- **No files** in `lib/`, `README.md`, or `docs/` presented the app itself as an "open-source product" or "open-source project".
- **Removed from UI:** In `lib/features/settings/presentation/about_screen.dart:93-99`, renamed section `'Technology & repository'` → `'Technology'` and removed the `'Source repository: ${AppInfo.repositoryUrl}'` line.
- **Preserved intentionally (third-party notices):**
  - `lib/features/settings/presentation/settings_screen.dart:221` (`'Open-source licenses'` → Flutter `showLicensePage` with `'Third-party dependency licenses included in this build.'`)
  - `lib/features/settings/presentation/terms_screen.dart:85` (reference to third-party credits in the `'Open-source licenses screen.'`)
  - `assets/fonts/OFL.txt` (Inter font license notice)
- GitHub repository, visibility, and licensing files were **not** modified.

---

## 3. Privacy Policy Correction (Task 19 Defect D2 Fixed)

Updated `lib/features/settings/presentation/privacy_policy_screen.dart` Section 5:

- **Removed** stale text: `'Optional AI speaking evaluation is currently disabled by default (AI_ENABLED=false). No transcripts are sent to OpenAI.'`
- **Added** accurate disclosure:
  > `'For AI conversation practice and AI language feedback, text transcripts (spoken or typed) may be sent to Articulation’s authenticated backend (Cloudflare Workers) and Groq to generate responses and feedback. Raw audio is not uploaded by this AI workflow. Offline vocabulary, quizzes, flashcards, and scripted speaking modes remain available without using AI features.'`
- **Updated tests** in `test/features/settings/settings_and_profile_test.dart`:
  - Asserts `Cloudflare Workers`, `Groq`, and `Raw audio is not uploaded`.
  - Explicitly asserts `AI_ENABLED=false`, `OpenAI`, and `Source repository` do **not** appear.

---

## 4. Technical Identity Preserved

Verified unchanged after edits:
- Android `namespace` & `applicationId`: `com.naveed.lexivora` (`android/app/build.gradle.kts:14,24`)
- iOS `PRODUCT_BUNDLE_IDENTIFIER`: `com.naveed.lexivora` (`ios/Runner.xcodeproj/project.pbxproj`)
- Dart package name: `lexivora` (`pubspec.yaml:1`)
- Worker URL: `https://lexivora-ai-backend.lexivora-ai.workers.dev` (`kDefaultAiWorkerUrl`)
- Groq model: `openai/gpt-oss-20b` (`kDefaultGroqModel`)
- Live Cloudflare Worker: **not modified or redeployed**
- Firebase project config, auth/account namespaces, local SharedPreferences keys, schema, and Android debug signing config: **unchanged**

---

## 5. Automated Verification Results (Pinned SDK)

| Check | Command | Result |
|---|---|---|
| Remaining user-facing `Lexivora` strings in `lib/` | `grep -rniI` excluding imports, internal class/key names, debug logs, env keys | **CLEAN** |
| Dart format | `/home/naveed/fvm/default/bin/dart format --output=none --set-exit-if-changed lib test` | **PASS** — 204 files (0 changed) |
| Flutter analyze | `/home/naveed/fvm/default/bin/flutter analyze` | **PASS** — No issues found (6.3s) |
| Full Flutter test suite | `/home/naveed/fvm/default/bin/flutter test --reporter compact` | **PASS** — **353 / 353 passed** |
| Whitespace/diff hygiene | `git diff --check` | **PASS** — clean |
| Compiled APK secret scan | `unzip -p app-release.apk lib/arm64-v8a/libapp.so \| strings \| grep gsk_/sk-` | **PASS** — `NO_GROQ_OR_OPENAI_KEYS_IN_APK` |
| Compiled APK manifest label | Python UTF-16LE inspection of APK `AndroidManifest.xml` | `Articulation`: **True**, `Lexivora`: **False**, `com.naveed.lexivora`: **True** |

Updated test files:
- `test/widget_test.dart`
- `test/features/onboarding_flow_test.dart`
- `test/core/identity/multi_user_isolation_test.dart`
- `test/features/ai_backend/groq_ai_test.dart`
- `test/features/settings/settings_and_profile_test.dart`

---

## 6. Android Release APK & Moto G54 Verification

- **Build command:**
  `/home/naveed/fvm/default/bin/flutter build apk --release --dart-define=AI_ENABLED=true --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev`
- **Output:** `build/app/outputs/flutter-apk/app-release.apk` (`63.2 MB`, only pre-existing `flutter_tts` KGP warning).
- **Install:** `adb -s ZD222F7VTZ install -r build/app/outputs/flutter-apk/app-release.apk` → `Success` (in-place upgrade preserving all user data).
- **Screenshots captured on Moto G54 5G (`scratch/task20/`):**
  - `launcher.png` — App drawer displays **`Articulati...`** (Motorola 4-column launcher ellipsis of `Articulation`).
  - `splash.png` — Displays **`Articulation`** / **`English Vocabulary & Speaking Practice`**.
  - `today.png` — Preserved existing user data (`Today for Naveed Ahmed K`, `10 of 10 learned`, `1-day streak`, `Day 1 of 30`) with non-blocking `Syncing cloud progress…`.
  - `settings.png` — Shows `AI practice settings — Articulation AI is ready`, `About Articulation`, and `Articulation • English Vocabulary & Speaking Practice` (with third-party `Open-source licenses` preserved).
  - `about.png` — Shows `About Articulation`, `Technology` (no repository URL), and `Publisher: Naveed Ahmed K`.
  - `privacy_ai.png` — Shows accurate Cloudflare Workers / Groq text-transcript disclosure (`Raw audio is not uploaded by this AI workflow`).
  - `speaking.png` — Shows `Powered by Articulation AI — no API key needed`.
  - `ai_live.png` — Live `AI · Job interview` opened cleanly with a real Groq `openai/gpt-oss-20b` objective and greeting (`0/6`).
- **Crash logs (`logcat -s AndroidRuntime:E flutter:E`):** **zero** errors observed.

---

## 7. Remaining Limitations

1. **Launcher icon & splash glyph:** The Android app launcher icon (`mipmap/ic_launcher`) is still the default Flutter icon, and the in-app splash mark (`LexivoraMark`) still draws a stylized `"L"` + dot glyph. Custom Articulation icon/logo artwork was outside Task 20 scope.
2. **Android release signing (Task 19 Defect D1):** `android/app/build.gradle.kts:38-42` still uses `signingConfigs.getByName("debug")` (no `android/key.properties`). Required before Google Play publishing.
3. **iOS unverified:** `ios/Runner/Info.plist` display name and usage descriptions were updated, but iOS builds/device checks require macOS, Xcode, and Apple signing.
4. **Honest capability scope:** Transcript-based speaking feedback only; no phoneme-level pronunciation, stress, or intonation scoring is claimed or implemented.
5. **Pre-existing low items:** `flutter_tts: ^4.2.5` KGP warning; per-isolate `InMemoryRateLimiter` in `workers/ai-backend/src/rateLimit.ts`.
6. **Git state:** No commits, pushes, resets, stashes, or cleanups were performed. All local changes are preserved on top of `49f894c`.

