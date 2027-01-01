# Task 22 — Complete Vocabulary Pronunciation, Speaking Audio & Settings Cleanup Report

**Date:** January 2, 2027  
**App Name:** `Articulation` (`com.naveed.lexivora`)  
**Repository:** `/home/naveed/Projects/Lexivora` (branch `main`, base commit `49f894c`)  
**Physical Test Device:** Moto G54 5G (`ZD222F7VTZ`, Android 15 / API 35)  
**Operating Cost:** Strictly ₹0 (zero paid APIs or dependencies added)

---

## 1. Vocabulary Pronunciation Coverage Audit

### Before Task 22
- Total published vocabulary entries audited: **1,000** (`word_001`–`word_1000`)
- Entries with learner-friendly `phonetic` respelling: **300** (`word_001`–`word_300`)
- Entries missing pronunciation data: **700** (`word_301`–`word_1000`)
- Entries with structured IPA: **0**

### After Task 22
- Total vocabulary entries audited: **1,000**
- **Verified IPA entries:** **`998 / 1,000`** (`99.8%`)
  - `989` from `open-dict-data/ipa-dict` `en_US.txt` (**MIT License**, `cmudict-ipa` + `syllabify`)
  - `9` missing from `en_US.txt`, verified via Wiktionary / Free Dictionary API (**CC BY-SA 3.0**): `avaricious`, `diffident`, `diffidence`, `dilettante`, `discomfit`, `expatiate`, `cybersecurity`, `abjure`, `enervate`
- **Learner-friendly phonetic respelling entries:** **`998 / 1,000`** (`99.8%`)
  - `300` existing hand-reviewed respellings (`word_001`–`word_300`) **preserved verbatim** (`respellingNeedsReview: false`)
  - `698` deterministically mapped from **verified IPA phonemes** (never guessed from English spelling), explicitly tagged `respellingNeedsReview: true` for future editorial polish
- **Flagged for manual review (unverified — NOT fabricated):** **`2 / 1,000`**
  - `word_879` — `compendious` (`needsReview: true`)
  - `word_943` — `facetiousness` (`needsReview: true`)

### Licensing & Attribution
- **Bundled:** `open-dict-data/ipa-dict` `en_US.txt` (**MIT License**, `Copyright (c) 2016 dohliam`; CMUdict-IPA upstream MIT) + 9 Wiktionary / Free Dictionary API entries (**CC BY-SA 3.0**).
- **Intentionally NOT bundled:** `open-dict-data/ipa-dict` `en_UK.txt` is derived from `ipacards` (**GPL-3.0**) and was excluded to avoid GPL obligations in the app binary.
- **Honest accent coverage:** Standard IPA records are labeled `locale: 'en-US'` with optional `ipaAlternative` where multiple forms exist (e.g., `dilettante`, `enervate`). Standalone MIT-licensed `en-GB` and `en-IN` IPA dictionaries were not bundled; device TTS continues to use the learner's selected `en-IN`, `en-GB`, or `en-US` system voice when available.
- Attribution is preserved inside Settings → **Legal notices** (`showLicensePage`).

---

## 2. Data Model & Architecture Changes

- **`lib/features/vocabulary/domain/word_pronunciation.dart`** *(new)*:
  - `WordPronunciation` with nullable `ipa`, `ipaAlternative`, `learnerFriendly`, `locale`, `source`, `needsReview`, and `respellingNeedsReview`, plus safe `tryFromMap()` / `toMap()`.
- **`lib/features/vocabulary/domain/vocabulary_word.dart`**:
  - Added backward-compatible nullable `final WordPronunciation? pronunciation;` (older maps without `pronunciation` parse cleanly!).
  - Added `ipa` and `displayPhonetic` getters (prefers structured `learnerFriendly`, falls back to legacy `phonetic`).
  - Updated `copyWith()`, `fromMap()`, and `toMap()`.
- **`lib/features/vocabulary/data/pronunciations/en_us_pronunciations.dart`** *(new)*:
  - Clean registry of all `1,000` entries (`998` verified IPA + `2` honestly marked `needsReview: true`).
- **`lib/features/vocabulary/data/pronunciations/vocabulary_pronunciations.dart`** *(new)*:
  - `attachPronunciations()` mirrors the existing `attachLocalizedMeanings()` registry pattern and preserves all `300` existing curated respellings verbatim.
- **`lib/features/vocabulary/data/local_vocabulary_repository.dart`**:
  - Calls `attachPronunciations(...)` alongside `attachLocalizedMeanings(...)` on load (zero duplication of seed files, zero schema breakage for saved user progress).

---

## 3. UI & Speaking Audio Updates

- **`lib/features/vocabulary/presentation/widgets/pronunciation_display.dart`** *(new)*:
  - Shared widget displaying IPA (with optional locale & alternative IPA) and learner-friendly respelling without duplicating pronunciation lines.
  - Shows subtle `'Pronunciation pending review'` fallback in expanded views when verified data is unavailable.
- **Screens updated:**
  - `lib/features/vocabulary/presentation/widgets/word_card.dart` (**Today → Daily Words** & **Vocabulary list** cards)
  - `lib/features/vocabulary/presentation/word_detail_screen.dart` (IPA, locale, optional alt IPA, respelling, fallback, existing `AudioPlaybackCard`)
  - `lib/features/practice/presentation/flashcard_session_screen.dart` (front card IPA + respelling + `AudioIconButton`)
  - `lib/features/practice/presentation/quiz_session_screen.dart` (target word IPA + respelling + `AudioIconButton`)
  - `lib/features/speaking/domain/speaking_models.dart` & `lib/features/speaking/domain/speaking_exercise_generator.dart` (attached optional `ipa`, `ipaAlternative`, `pronunciationLocale`, `phonetic` for word & sentence exercises)
  - `lib/features/speaking/application/speaking_session_controller.dart` (`toggleReferenceTts({String? overrideText})` reusing existing TTS/mic mutual exclusion and stop-serialization queue)
  - `lib/features/speaking/presentation/speaking_session_screen.dart` (word pronunciation displays IPA + locale + respelling + TTS button; sentence speaking displays target word pronunciation + `Listen to “<word>”` button alongside full-sentence `Listen (device TTS)`)

*TTS implementation details:* All speaker buttons speak the actual target word (never the respelling), respect the user's persisted accent preference (`en-IN` / `en-GB` / `en-US` with fallback), serialize stops so rapid taps do not overlap, and show active speaking state. Honest disclosures remain: TTS is synthesized device speech, and STT compares text transcripts only (not phoneme/pronunciation scoring).

---

## 4. Settings Cleanup (Open Source Section Removed)

- **`lib/features/settings/presentation/settings_screen.dart:219-231`**:
  - Replaced `'Open-source licenses'` with **`'Legal notices'`** (`subtitle: 'Third-party software and dictionary credits'`).
  - Kept `showLicensePage(...)` functional with honest attribution for third-party dependencies, Inter OFL, `open-dict-data/ipa-dict` (`en_US`, MIT / CMUdict-IPA), and Wiktionary / Free Dictionary API (CC BY-SA 3.0).
- **`lib/features/settings/presentation/terms_screen.dart:85`**: Updated wording `'Open-source licenses screen.'` → `'Legal notices screen.'`.
- **Preserved:** About Articulation, Privacy Policy, Terms and Conditions, all repository license files, font license (`assets/fonts/OFL.txt`), and GitHub repository visibility.

---

## 5. Automated Verification Results (Pinned SDK)

| Check | Command | Result |
|---|---|---|
| Dart format | `dart format --output=none --set-exit-if-changed lib test` | **PASS** — 210 files (0 changed) |
| Flutter analyze | `flutter analyze` | **PASS** — No issues found (4.9s) |
| Full Flutter test suite | `flutter test --reporter compact` | **PASS** — **361 / 361 passed** |
| Diff hygiene | `git diff --check` | **PASS** — clean |
| Compiled APK secret scan | `unzip -p app-release.apk lib/arm64-v8a/libapp.so \| strings \| grep gsk_/sk-` | **PASS** — `NO_GROQ_OR_OPENAI_KEYS_IN_APK` |

New/updated test files:
- `test/features/vocabulary/pronunciation_coverage_test.dart` (dataset audit: 1,000 total, 998 IPA, 998 respelling, 2 flagged `needsReview`, backward compatibility, invalid record rejection, TTS overlap prevention, `WordCard` at `360x640 / 1.3x`, missing fallback)
- `test/features/settings/settings_and_profile_test.dart` (asserts `Open-source licenses` is absent and `Legal notices` opens `LicensePage`)

---

## 6. Android Release APK & Moto G54 Verification

- **Build command:**
  ```bash
  /home/naveed/fvm/default/bin/flutter build apk --release \
    --dart-define=AI_ENABLED=true \
    --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.lexivora-ai.workers.dev
  ```
- **Artifact:** `build/app/outputs/flutter-apk/app-release.apk` (`64,001,670 bytes` / `64.0 MB` Gradle report)
- **Signing:** Debug-signed demo build (`signingConfigs.getByName("debug")`; no `android/key.properties`). Pre-existing `flutter_tts` KGP warning only.
- **Install:** `adb -s ZD222F7VTZ install -r build/app/outputs/flutter-apk/app-release.apk` → `Success` (existing user data preserved).
- **Screenshots verified on Moto G54 5G (`scratch/task22_live/`):**
  - `today_words.png` — Daily word cards show word + IPA + learner-friendly respelling + speaker button (`streamline`, `milestone`, `moderate`, `insightful`).
  - `vocab_list.png` — Vocabulary cards show consistent IPA + respelling (`abate`, `aberration`, `abjure`).
  - `word_detail.png` — `abate` shows `/əˈbeɪt/ en-US`, `uh-BAYT`, `Listen (device TTS)`, honest TTS disclosure, definition, examples, synonyms, antonyms.
  - `settings_legal.png` — Shows `Legal notices` (`Third-party software and dictionary credits`), `About Articulation`, `Privacy Policy`, `Terms and Conditions`, and **no** `Open-source licenses` entry.
  - `speaking_word.png` — `Word pronunciation` (`abruptly`) displays `/əˈbɹəptɫi/ en-US`, `uh-BRUHP-tlee`, definition, example, `Listen (device TTS)`, `Speak`, and honest STT disclosure.
- **Logs (`logcat -d -s AndroidRuntime:E flutter:E`):** Zero crashes; only the pre-existing benign Moto G54 frame-time clamp warning (`platform_configuration.cc(475)`).

---

## 7. Remaining Limitations

1. **2 entries pending verified IPA:** `word_879` (`compendious`) and `word_943` (`facetiousness`) are honestly flagged `needsReview: true` with no fabricated IPA.
2. **698 derived respellings pending editorial polish:** Generated deterministically from verified IPA (not spelling) and tagged `respellingNeedsReview: true`.
3. **Single IPA locale (`en-US`):** No standalone MIT-licensed `en-GB` or `en-IN` IPA dictionary was bundled (avoided GPL-3.0 `en_UK.txt`). Device TTS still switches cleanly between available `en-IN`, `en-GB`, and `en-US` voices.
4. **Homograph / POS stress nuance:** A few words from CMUdict (`en_US.txt`) list one canonical pronunciation (e.g., `moderate` as verb `/ˈmɑdɝˌeɪt/` while adjective usage is `/ˈmɑdɝɪt/`). Future editorial review can add POS-specific variants.
5. **IPA font fallback:** Inter v4.1 is Latin-only, so Android falls back to system Roboto/Noto for IPA extensions (`ɫ`, `ɹ`, `ˌ`, `ˈ`, `ɝ`, `ɪ`), causing slightly tight kerning on some glyphs.
6. **Audible human listening check:** Speaker audio playback and live accent switching were verified via automated tests and UI inspection; manual listening confirmation on the Moto G54 speaker is recommended.
7. **Release signing & iOS IPA:** Android release APK remains debug-signed (`android/key.properties` absent); iOS IPA still requires macOS/Codemagic + Apple signing credentials (`codemagic.yaml` ready).
8. **Git state:** No commits, pushes, resets, stashes, or live Worker modifications were performed.

