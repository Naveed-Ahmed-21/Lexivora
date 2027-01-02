# Task 33 — Final Direct-Install APK Build Report

> **WARNING — DEBUG-SIGNED / DIRECT INSTALLATION ONLY**  
> This APK is signed with the Android debug certificate (`CN=Android Debug`). It is intended solely for direct sideload installation, evaluation, and submission — **not** Google Play Store production distribution.

**Project:** Articulation (`com.naveed.lexivora`, internal repo `Lexivora`)  
**Path:** `/home/naveed/Projects/Lexivora`  
**Flutter / Dart:** Flutter `3.47.9` (stable) / Dart `3.13.7`  
**Date:** 2027-01-02

---

## 1. Build Configuration Used

Added a separate, explicit `directInstall` build type in `android/app/build.gradle.kts` while keeping `release` strictly protected by the Task 32 fail-closed production signing guard:

```kotlin
create("directInstall") {
    initWith(getByName("release"))
    isDebuggable = false
    isMinifyEnabled = false
    isShrinkResources = false
    signingConfig = signingConfigs.getByName("debug")
    matchingFallbacks += listOf("release")
}
```

- Because `isDebuggable = false` (and name ≠ `profile`), Flutter's Gradle plugin (`FlutterPluginUtils.buildModeFor`) compiles **AOT release Dart code** while stripping dev-only dependencies.
- `buildTypes.release` still requires `android/key.properties` or `ANDROID_KEYSTORE_*` environment variables and fails closed (**verified**: `./gradlew :app:assembleRelease :app:bundleRelease --no-daemon` exited with `RELEASE_GUARD_EXIT=1`).
- Built via:
  ```bash
  DEFINES=$(python3 -c 'import base64; print(",".join(base64.b64encode(s.encode()).decode() for s in ["AI_ENABLED=true", "LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev"]))')
  (cd android && ./gradlew :app:assembleDirectInstall \
    -Ptarget-platform=android-arm,android-arm64,android-x64 \
    -Ptree-shake-icons=true \
    -Pdart-defines="$DEFINES" \
    --no-daemon)
  ```
- Result: `BUILD SUCCESSFUL in 4m 7s` (`444 actionable tasks: 417 executed, 27 up-to-date`).
- Preserved all Task 29 (auth, continuous speech recognition, cloud sync), Task 31 (rebuild & overflow polish), and Task 32 (fail-closed release guard, `.gitignore`, `allowBackup="false"`, `backup_rules.xml`, `data_extraction_rules.xml`) changes.

---

## 2. APK Path

- **Canonical output:** `build/app/outputs/apk/directInstall/app-directInstall.apk`
- Note: Flutter's Gradle plugin automatically copies any `buildMode == "release"` APK to `build/app/outputs/flutter-apk/app-release.apk` (identical SHA-256 confirmed below). Both files are **DEBUG-SIGNED / DIRECT INSTALLATION ONLY**.

---

## 3. APK Size

- **Exact size:** `74,796,836` bytes (`71.3 MiB` / `74.8 MB`)
- **ABIs bundled:** `arm64-v8a` (`21.3 MB` compressed), `armeabi-v7a` (`19.1 MB` compressed), `x86_64` (`22.9 MB` compressed)
- **Why `+7.47 MB` larger than Task 31's `67,323,323`-byte APK:** Task 32 explicitly set `isMinifyEnabled = false` and `isShrinkResources = false` (overriding Flutter's default release R8/resource shrinking), leaving unshrunk DEX (`classes.dex`, `classes3.dex`, `classes4.dex`, `classes5.dex`) and `resources.arsc` (`470 KB` vs `249 KB`).

---

## 4. SHA-256 Checksum

- `build/app/outputs/apk/directInstall/app-directInstall.apk`:
  `34172fc17e3ba7d21ed99ecb082cd5f2bd549f24836839f5acbfe7837b860fe8`
- `build/app/outputs/flutter-apk/app-release.apk` (auto-copied by Flutter):
  `34172fc17e3ba7d21ed99ecb082cd5f2bd549f24836839f5acbfe7837b860fe8`

---

## 5. Signing Certificate Type

- **Classification:** **DEBUG-SIGNED / DIRECT INSTALLATION ONLY** (NOT Google Play production-ready)
- **Signer DN:** `C=US, O=Android, CN=Android Debug`
- **V2 Signer cert SHA-256:** `30a57273b93fce017f71feae7361b879239dfff25b9df90bca0439d901e79bd3`

---

## 6. Verification & Test Results

### Automated Checks
- `dart format --output=none --set-exit-if-changed lib test` → **PASS** (`Formatted 226 files (0 changed) in 3.23 seconds.`)
- `flutter analyze` → **PASS** (`No issues found! (ran in 5.3s)`)
- `flutter test` → **PASS** (`00:52 +407: All tests passed!`)
- Production signing guard (`:app:assembleRelease :app:bundleRelease`) → **PASS** (`RELEASE_GUARD_EXIT=1`)

### APK Inspection (`aapt2`, `apksigner`, Python scan)
- **Package ID:** `com.naveed.lexivora`
- **Application name:** `Articulation`
- **Version:** `versionName='1.0.0'`, `versionCode='1'`
- **SDKs:** `minSdkVersion='24'`, `targetSdkVersion='36'`, `compileSdkVersion='37'`
- **Debuggable flag:** Absent (`false`)
- **Backup hardening in merged manifest:** `allowBackup=false`, `fullBackupContent=@0x7f110000`, `dataExtractionRules=@0x7f110001`
- **AI backend URL in `libapp.so`:** `AI_WORKER_URL_IN_LIBAPP: True` (`https://lexivora-ai-backend.lexivora-ai.workers.dev`; `AI_ENABLED=true` passed in `-Pdart-defines`)
- **Secret scan:** `NO_SECRETS_OR_PRIVATE_KEYS_IN_APK`

---

## 7. Installation Verification

Tested on physical Android device **`Nothing A015`** (serial `00119647H004794`, Android 16):

- `adb install -r build/app/outputs/apk/directInstall/app-directInstall.apk` → **`Success`**
- `am start -W -n com.naveed.lexivora/.MainActivity` → `Status: ok`, `LaunchState: COLD`, `TotalTime: 2525` ms, `WaitTime: 2536` ms
- **Process alive after 4s:** `PID=13047`
- **Focused window:** `com.naveed.lexivora/com.naveed.lexivora.MainActivity`
- **Crash scan (`logcat`):** `ZERO_CRASHES` (no `FATAL EXCEPTION`, `AndroidRuntime`, `FlutterError`, or process death)

---

## 8. Remaining Limitations

1. **DEBUG-SIGNED / DIRECT INSTALLATION ONLY:** Cannot be uploaded to Google Play Store. Use the Task 32 local `keytool` + `android/key.properties` workflow to build a signed production `.aab` for Play Store.
2. **Interactive functional QA not executed in Task 33:** Cold-launch stability was verified with zero crashes; end-to-end interactive testing of guest/account logout-login, all 4 continuous-listening speaking modes, AI roleplay round-trips, notification delivery, and two-device cloud sync should still be checked interactively.
3. **Unshrunk release DEX/resources:** R8 minification (`isMinifyEnabled`) and resource shrinking (`isShrinkResources`) are disabled (`74.8 MB` universal APK).
4. **Known earlier gaps remain unchanged:** `AppColors.textMuted` contrast (`#7B827A`), `firestore.rules` missing notification/quiet-hours fields, no remote FCM HTTP v1 backend sender, iOS APNs/IPA pending macOS/Xcode + Apple signing, and pre-existing non-fatal AGP 9 / `flutter_tts` KGP / SDK XML v4 warnings.

