# Task 32 — Production Signing & Google Play Release Preparation Report

**Project:** Articulation (`com.naveed.lexivora`, internal repo `Lexivora`)  
**Path:** `/home/naveed/Projects/Lexivora`  
**Flutter / Dart:** Flutter `3.47.9` (stable) / Dart `3.13.7`  
**Date:** 2027-01-02  
**Status:** Signing infrastructure, Git hygiene, and backup hardening **VERIFIED**; production-signed APK & AAB **BLOCKED** pending local upload keystore creation by the owner (no passwords or DN details were invented or exposed).

---

## 1. Signing Configuration

- Updated `android/app/build.gradle.kts` to remove the debug-key fallback from `buildTypes.release` and separate debug vs production signing cleanly:
  - Reads `android/key.properties` (gitignored) first, with environment-variable fallback:
    - `storeFile` / `ANDROID_KEYSTORE_PATH`
    - `storePassword` / `ANDROID_KEYSTORE_PASSWORD`
    - `keyAlias` / `ANDROID_KEY_ALIAS`
    - `keyPassword` / `ANDROID_KEY_PASSWORD`
  - Resolves relative `storeFile` paths against `android/`.
  - Creates `signingConfigs.create("release")` **only** when all 4 values are present and the keystore file exists on disk.
  - Keeps `buildTypes.debug` pinned strictly to `signingConfigs.getByName("debug")`.
  - Fails fast with an explicit `GradleException` on `assembleRelease`, `bundleRelease`, `packageRelease`, `signReleaseBundle`, and `validateSigningRelease` when production signing credentials are missing (**never** prints credential values or file paths, and **never** falls back to debug signing).
- Added placeholder-only template `android/key.properties.example` (zero secrets).
- Hardened `.gitignore` and `android/.gitignore` to ignore `*.p12`, `*.pfx`, and `*.pepk` alongside `key.properties`, `android/key.properties`, `*.jks`, and `*.keystore`.
- Verified via `git check-ignore -v`: all 6 sensitive patterns are ignored, and `android/key.properties.example` remains trackable.

---

## 2. Keystore Status (No Secrets Exposed)

- Checked repo, `/home/naveed`, `~/.android`, `keystores`, `Keys`, `Documents`, `Downloads`, and signing environment variables: **no existing production upload keystore or `android/key.properties` was found.**
- Per task rules (*"Do not invent or expose credentials. If user input is required, ask before proceeding."*), no keystore password or certificate DN was fabricated.
- **How to create the production upload keystore securely on your machine** (passwords stay strictly local and never enter chat history or logs):

```bash
mkdir -p "$HOME/keystores" && chmod 700 "$HOME/keystores"
keytool -genkeypair -v \
  -keystore "$HOME/keystores/articulation-upload.jks" \
  -storetype PKCS12 \
  -keyalg RSA -keysize 4096 -validity 10000 \
  -alias upload
chmod 600 "$HOME/keystores/articulation-upload.jks"
cp android/key.properties.example android/key.properties
chmod 600 android/key.properties
```

Then edit `android/key.properties` locally with your chosen `storeFile`, `storePassword`, `keyAlias=upload`, and `keyPassword`. **Back up both the `.jks` file and its passwords in a secure offline password manager.**

---

## 3. Certificate Fingerprint

- **Production upload certificate:** **Not yet generated** (BLOCKED on local keystore creation above). After creating the keystore, inspect only public fingerprints with:
  ```bash
  keytool -list -v -keystore "$HOME/keystores/articulation-upload.jks" -alias upload | grep -E "Owner:|SHA1:|SHA256:"
  ```
- **Previous Task 31 debug-signed APK certificate (NOT for production):**
  - `CN=Android Debug`
  - SHA-256: `30a57273b93fce017f71feae7361b879239dfff25b9df90bca0439d901e79bd3`

---

## 4. APK Path and Size

- **Production-signed APK:** **BLOCKED** — not built yet because `android/key.properties` and the upload keystore do not exist yet.
- Verified that `./gradlew :app:bundleRelease --no-daemon` fails cleanly (`GUARD_EXIT=1`) with:
  `Production release signing is not configured. Missing: storeFile / ANDROID_KEYSTORE_PATH, storePassword / ANDROID_KEYSTORE_PASSWORD, keyAlias / ANDROID_KEY_ALIAS, keyPassword / ANDROID_KEY_PASSWORD... Debug signing is never used for release builds.`
- **Previous debug-signed APK from Task 31** (left on disk at `build/app/outputs/flutter-apk/app-release.apk`, `67,323,323` bytes, SHA-256 `a49a1424466e524ffc1c7c3aa0adbd07ff98370dac0a74fdeb2dfedb6129cf42`) must **not** be treated as a production release.
- Command to build once `android/key.properties` is configured:
  ```bash
  fvm flutter build apk --release \
    --dart-define=AI_ENABLED=true \
    --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev
  ```

---

## 5. AAB Path and Size

- **Production-signed AAB (`build/app/outputs/bundle/release/app-release.aab`):** **BLOCKED** — not built yet pending local upload keystore setup.
- Command to build once `android/key.properties` is configured:
  ```bash
  fvm flutter build appbundle --release \
    --dart-define=AI_ENABLED=true \
    --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev
  ```

---

## 6. Package Name, Version & Release Hardening

| Property | Value / Status |
| --- | --- |
| Application ID | `com.naveed.lexivora` (unchanged) |
| App name | `Articulation` |
| Version | `1.0.0` (`versionCode = 1`, from `pubspec.yaml` `1.0.0+1`) |
| `minSdkVersion` / `targetSdkVersion` / `compileSdkVersion` | `24` / `36` / `37` |
| Android backup hardening | **Hardened in Task 32:** `android:allowBackup="false"`, `android:fullBackupContent="@xml/backup_rules"`, `android:dataExtractionRules="@xml/data_extraction_rules"` blocking cloud backup & Android 12+ device-to-device transfer of `root`, `file`, `database`, `sharedpref`, and `external` (protects `FlutterSharedPreferences`, Firebase Auth cache, and `AndroidKeyStore`-wrapped `lexivora_secure_keystore_v1` without affecting on-device persistence or Firestore sync). |
| Launcher icon & splash | Unchanged (`@mipmap/ic_launcher`, `@mipmap/ic_launcher_round`, API 31+ `launch_empty.xml` `#F5F3ED` handoff) |
| Notification config | Unchanged (`@drawable/ic_stat_articulation`, `@color/notification_accent` `#285C46`, `articulation_daily_vocab`, `ScheduledNotificationBootReceiver`) |
| Firebase config | `android/app/google-services.json` (`project_id=lexivora-e492b`, `com.naveed.lexivora`, `oauth_clients=0` — email/password only, no Google Sign-In SHA requirement today) |
| R8 code & resource shrinking | `isMinifyEnabled = false`, `isShrinkResources = false` (intentionally deferred until unlocked physical-device smoke testing covers Firebase Auth/Firestore/Messaging, `flutter_local_notifications`, `flutter_tts`, and `speech_to_text` reflection) |
| Permissions | Minimal: `RECORD_AUDIO`, `INTERNET`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` (app-declared) |
| Build warnings (non-fatal) | AGP 9.x deprecations (`android.builtInKotlin=false`, `android.newDsl=false`, `org.jetbrains.kotlin.android` across plugins), `flutter_tts` KGP warning, SDK XML v4 warning |

---

## 7. Test & Verification Results

- `git check-ignore -v android/key.properties test.jks test.keystore test.p12 test.pfx test.pepk` → **PASS** (all ignored; `android/key.properties.example` eligible to track)
- `./gradlew :app:processReleaseMainManifest :app:processReleaseResources :app:compileReleaseKotlin --no-daemon` → **PASS** (`BUILD SUCCESSFUL in 2m 6s`, `173 actionable tasks: 19 executed, 154 up-to-date`) — validates `build.gradle.kts`, `AndroidManifest.xml`, `backup_rules.xml`, and `data_extraction_rules.xml`
- `./gradlew :app:bundleRelease --no-daemon` (without keystore) → **PASS (fail-closed guard verified, `GUARD_EXIT=1`)**
- `dart format --output=none --set-exit-if-changed lib test` → **PASS** (`Formatted 226 files (0 changed) in 3.02 seconds.`)
- `flutter analyze` → **PASS** (`No issues found! (ran in 5.0s)`)
- `flutter test` → **PASS** (`00:53 +407: All tests passed!`)

All Task 29 and Task 31 source files remain unchanged.

---

## 8. Secret Scan Results

- **No secrets created, printed, or committed** during Task 32 (`android/key.properties.example` contains placeholders only; `android/key.properties` does not exist).
- Previous Task 31 APK secret scan (`build/app/outputs/flutter-apk/app-release.apk`) reported `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK`. **Must be re-run** on both the production-signed APK and `.aab` once built.

---

## 9. Remaining Google Play Submission Requirements

1. **Create the local upload keystore & `android/key.properties`** using the command in Section 2, and back up the keystore + passwords securely offline.
2. **Build and verify production-signed artifacts:** Run `flutter build apk --release` and `flutter build appbundle --release` with the production `--dart-define` flags, verify `apksigner` / `jarsigner` fingerprints, confirm `debuggable` is absent, and re-run the secret scan on both APK and AAB.
3. **Unlocked physical-device smoke test (Task 30):** Install the production-signed APK and verify auth/guest logout-login, all 4 continuous-listening speaking modes, TTS, notifications, AI Practice, and two-device cloud sync.
4. **Google Play Console setup:**
   - Enroll in **Play App Signing** and upload the signed `.aab` (`versionCode=1`, `versionName=1.0.0`).
   - Register Play App Signing SHA-1/SHA-256 (and upload cert SHA-1/SHA-256) in Firebase Console if you later enable Google Sign-In, Phone Auth, or Play Integrity/App Check.
   - Complete store listing, feature graphic, screenshots, Privacy Policy public URL, Data Safety form, Content Rating questionnaire, Target Audience declaration, and App Access instructions (if reviewer account needed).
5. **Post-submission hardening backlog:**
   - Evaluate R8 `isMinifyEnabled = true` / `isShrinkResources = true` with reflection keep rules + device smoke test.
   - Update `firestore.rules` `hasOnlyAllowedFields` on `users/{uid}/preferences/current` to include notification/quiet-hours fields.
   - Upgrade `AppColors.textMuted` contrast (`#7B827A` → `#656B60` with design sign-off).
   - Migrate `android.builtInKotlin` / `android.newDsl` / `flutter_tts` KGP before AGP 10.
   - Re-evaluate `versionCode` increment for every subsequent Play Console upload.

