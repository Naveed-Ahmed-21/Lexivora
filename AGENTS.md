# Lexivora — Repository Instructions for AI Agents

You are working in the Lexivora Flutter application. Read this file and the relevant documents in `docs/` before making changes.

## Mission

Build a reliable, polished English vocabulary and articulation learning app. Prioritize correct, testable functionality over decorative screens or speculative features.

## Source of truth

1. `docs/PRODUCT_REQUIREMENTS.md` defines product scope.
2. `docs/ARCHITECTURE.md` defines technical boundaries.
3. `docs/DATA_MODEL.md` defines data contracts.
4. `docs/DESIGN_SYSTEM.md` defines visual standards.
5. `docs/TESTING_AND_RELEASE.md` defines verification and delivery.
6. If documents conflict, stop and report the conflict rather than silently inventing a resolution.

## Stack

- Flutter and Dart using the repository's pinned FVM version.
- Riverpod 3 for state management.
- GoRouter for navigation.
- Firebase Auth and Cloud Firestore for backend services.
- `flutter_tts` for device text-to-speech.
- `speech_to_text` for speech recognition where supported.
- SharedPreferences only for small non-sensitive local preferences.

Do not upgrade dependencies, change SDK constraints, or replace libraries without explaining the need and getting approval.

## Architecture rules

- Keep a feature-first structure under `lib/features/`.
- Separate UI from business logic and data access.
- Use repositories for data access; UI must not call Firestore directly.
- Use Riverpod providers for dependency injection and state.
- Keep widgets focused and reusable.
- Model loading, success, empty, and error states explicitly.
- Use typed models and validate data at boundaries.
- Avoid giant files, duplicate logic, hidden global state, and premature abstractions.
- Preserve existing useful code. Inspect before editing.

## Product rules

- The daily learning target is 10 words. The initial concept document also mentions 5 words; use 10 for this assignment's detailed deliverable and record the discrepancy in project notes if needed.
- Word content must include a clear definition, pronunciation text/audio capability, examples, synonyms, and antonyms where available.
- Do not invent dictionary facts or claim a source is authoritative without evidence.
- Handle words with no meaningful antonyms or synonyms honestly.
- A quiz must calculate and persist real results.
- Progress and streaks must derive from actual completed learning events, not hard-coded demo values.
- Speech-to-text provides a transcript; it does not by itself measure pronunciation quality.
- Do not label a feature AI-powered unless a real AI service is integrated and tested.
- Do not leave dead buttons or placeholder interactions in a feature marked complete.

## UI rules

- Follow `docs/DESIGN_SYSTEM.md`.
- Support small and large phone layouts, safe areas, text scaling, and accessible contrast.
- Use consistent spacing, typography, component states, and navigation.
- Avoid excessive gradients, decorative animation, and inconsistent card styles.
- Provide semantics and meaningful labels for controls.

## Firebase and security

- Never commit secrets, service-account JSON, private keys, or signing credentials.
- Do not put privileged API keys in the mobile app.
- Require authentication for private user data.
- Design Firestore rules so users can access only their own private records.
- Validate authorization on the server side; UI checks are not security.
- Do not weaken Firestore rules to make a test pass.
- Document required Firebase indexes and configuration.
- Do not use real personal data in fixtures or screenshots.

## Required workflow for every task

1. Inspect the existing implementation and relevant docs.
2. State a short implementation plan and list files likely to change.
3. Implement one coherent feature or task at a time.
4. Add or update tests for business logic and important UI behaviour.
5. Run:
   ```bash
   fvm dart format lib test
   fvm flutter analyze
   fvm flutter test
   ```
   If a directory does not exist, adapt the command and report what ran.
6. Fix issues introduced by the change. Do not hide warnings or skip tests without explanation.
7. Summarize files changed, behaviour implemented, commands run, results, and remaining risks.
8. Do not start the next milestone until the current milestone's acceptance criteria are met.

## Git discipline

- Do not run destructive Git commands.
- Do not reset, force-push, rewrite history, or discard user changes.
- Do not commit unless asked.
- Keep changes small and reviewable.
- Never include secrets in commits.

## Release discipline

- Android release APK must be built and installed on a real or emulated Android device for smoke testing.
- iOS builds require macOS/Xcode and valid Apple signing/provisioning. Do not claim an IPA is installable until signing and installation/distribution have been verified.
- Never promise "bug-free". Report tested scenarios and known limitations.
