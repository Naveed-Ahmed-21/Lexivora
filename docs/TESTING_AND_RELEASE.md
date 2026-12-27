# Testing and Release — Lexivora

## 1. Local verification

Run from the project root:

```bash
fvm flutter pub get
fvm dart format lib test
fvm flutter analyze
fvm flutter test
```

Do not report a command as passed unless it was actually run and its exit status was successful.

## 2. Core smoke-test journeys

### Onboarding and account
- Fresh install opens onboarding.
- Navigation does not create loops.
- Authentication success and failure states are correct.
- Sign-out returns to the expected unauthenticated route.

### Vocabulary
- Daily list contains 10 stable words.
- Word details display all available fields.
- Missing synonyms/antonyms are handled cleanly.
- Search works and empty results are shown.
- TTS starts, stops, and handles unavailable voices.

### Learning
- Flashcard reveal and self-rating work.
- Quiz validates answers and calculates score.
- Repeated taps do not duplicate submissions.
- Progress survives app restart and account changes correctly.

### Speaking
- Permission prompt is clear.
- Start, stop, cancel, and error paths work.
- Transcript is displayed accurately as returned by the platform.
- Unsupported service/network conditions are handled.

### Progress
- Streaks use the defined local-day policy.
- Date/timezone boundaries are tested.
- Challenge completion is not duplicated.

## 3. Android release

```bash
fvm flutter build apk --release
```

Expected default output:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Install and test the actual release APK. Debug testing is not a substitute for release smoke testing.

## 4. iOS release

Linux cannot run Xcode or produce a native iOS archive locally. Use a macOS build runner (for example, a properly configured Codemagic workflow or a Mac) with:
- Apple Developer team access as required.
- Bundle identifier.
- Distribution certificate/signing identity.
- Provisioning profile appropriate to the intended distribution.
- Required entitlements and capabilities.

An IPA's installability depends on its signing and provisioning. Confirm whether the recipient expects Ad Hoc, enterprise, or TestFlight/App Store distribution. Do not request or use another person's credentials insecurely.

## 5. Release evidence

Record:
- Git commit.
- App version and build number.
- Build command and result.
- Device model and OS version.
- Test scenarios and pass/fail results.
- Known limitations.
- Signing/distribution method for iOS.

Never claim the app is bug-free. State that the app passed the listed tests and disclose known issues.
