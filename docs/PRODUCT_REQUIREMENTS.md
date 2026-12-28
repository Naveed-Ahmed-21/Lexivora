# Product Requirements — Lexivora

## 1. Product summary

Lexivora helps English learners build practical vocabulary and speaking confidence in short daily sessions. Target audience: **everyone**, including students, job seekers, working professionals, and general English learners across **beginner to advanced** proficiency levels.

**Product promise:** Learn words. Find your voice.

**Design direction:** Premium, minimal, modern, accessible, and consistent across all screens.

**Learning approach:** Combined vocabulary development and speaking practice.

## 2. Core learning loop

1. Open the app and see today's learning goal.
2. Learn 10 words adapted to the learner's selected level, with definitions, learner-selectable pronunciation accent (where device voices are available), examples, synonyms, and antonyms where applicable.
3. Review words using interactive flashcards and spaced-repetition scheduling (planned).
4. Complete short, difficulty-aware practice exercises: multiple-choice quizzes, word-to-meaning matching, and sentence completion (planned).
5. Practise speaking with listening exercises, speech recording, sentence speaking, and speech-to-text transcripts (planned).
6. Save learning activity and update progress, review history, and streaks.

## 3. Functional requirements

### 3.1 Onboarding, account, and status tracking
- Explain the app's purpose and core learning loop.
- Collect optional display name, learning focus, and starting learning level (implemented: display name + focus stored locally; planned: learning level selection).
- Support Firebase email/password authentication if configured (planned).
- Validate input and show loading, success, and actionable error states.
- Do not block a local build on Firebase until Firebase setup is complete; clearly distinguish local mode from cloud-synced production mode.

### 3.2 Adaptive learning levels *(Planned — Task 03+)*
- Support **beginner**, **intermediate**, and **advanced** learner levels.
- Consider **CEFR A1–C2** as the proposed proficiency framework for future granular mapping.
- Allow learners to select or adjust their learning level during onboarding or settings.
- Adapt daily vocabulary, quizzes, and practice exercises to the selected level.
- Do not assume that every learner starts at beginner level.

### 3.3 Daily vocabulary *(Implemented locally in Task 02)*
- Present 10 words for the learner's local calendar day.
- Each word supports: word, part of speech, simple definition, phonetic spelling where available, device TTS pronunciation, example sentences, synonyms, antonyms, and difficulty.
- Search and browse the available vocabulary case-insensitively.
- Handle unavailable optional content without displaying fabricated values.
- Clearly disclose when a local starter dataset is used rather than a complete dictionary.
- Daily selection must be deterministic for a user/date and must not change on app refresh or restart.

### 3.4 Word detail, pronunciation, and accent selection *(Runtime accent selection implemented locally in Task 05; physical-device voice check pending)*
- Show word content in a readable hierarchy.
- Provide a play/stop control using device TTS or a licensed pronunciation audio source.
- Provide an English pronunciation accent preference setting targeting **Indian (`en-IN`)**, **British (`en-GB`)**, and **American (`en-US`)** English **where device voices are available**.
- Detect available device voices and locales at runtime.
- Never display unavailable voices as selectable options.
- Provide a deterministic fallback (`preferred` → `en-US` → `en-GB` → `en-IN` → system default) when a previously selected voice is unavailable.
- Persist the learner's accent preference locally under `preferred_accent_locale` (and apply changes immediately without app restart).
- Do not assume the learner's accent based on geographical location.
- Handle missing TTS voices, unsupported locales, and platform errors gracefully.
- Clearly distinguish synthesized device TTS from human-recorded dictionary audio.

### 3.5 Flashcards and spaced repetition *(Planned — Task 03)*
- Show a prompt first and reveal the answer on user action.
- Allow the learner to rate recall (e.g., again / hard / good / easy, or needs review / known).
- Schedule future reviews using an explicit, unit-tested spaced-repetition algorithm (e.g., SM-2-style interval scheduling).
- Persist review state, ease factor/interval, and next review timestamp.
- Do not claim spaced repetition is implemented until scheduling logic and tests exist.

### 3.6 Quizzes and practice exercises *(Planned — Task 03)*
- Support difficulty-aware exercises drawn from current/daily or due-review words:
  - Multiple-choice quizzes.
  - Word-to-meaning matching.
  - Sentence completion (fill-in-the-blank using verified example contexts).
- Validate answers and calculate scores from actual learner responses.
- Show session summary results and allow review of incorrect answers.
- Prevent duplicate submission from double taps.
- Persist session attempts, scores, and timestamps.

### 3.7 Speaking practice *(Implemented locally in Task 05; physical-device testing pending)*
- Include word pronunciation practice (reusing the 300-word vocabulary library), sentence speaking (using verified vocabulary example sentences), and 10 curated everyday open-ended conversation prompts.
- Request microphone/speech permissions with clear recovery states when denied or unavailable.
- Let users listen via existing device TTS (`TtsService`), start/stop/cancel recognition, view live partial transcripts, retry exercises, and review persisted speaking history.
- Compare recognized transcripts deterministically after normalizing capitalization, whitespace, quotes, and basic punctuation while preserving meaningful word differences.
- Never mark open-ended conversation answers incorrect for differing from an optional sample response.
- Handle permission denied, no speech, timeout, network unavailable, interrupted listening, unsupported platform, and repository failures gracefully.
- Persist speaking attempts locally via `SharedPreferences` without storing raw microphone audio.
- Integrate speaking metrics (sessions completed, attempts, words practiced, transcription match rate) into the Progress Dashboard **separately** from quiz accuracy.
- Clearly distinguish speech recognition (transcription) from genuine pronunciation assessment. Do not claim phoneme-level accuracy, accent accuracy, fluency scores, or pronunciation scoring.

### 3.8 Progress and streaks *(Daily learned count implemented locally; full history/streaks planned)*
- Track completed words, spaced-repetition reviews, quiz attempts, speaking sessions, and daily activity.
- Define a streak as consecutive local calendar days with at least one qualifying learning activity.
- Handle timezone and date-boundary changes consistently.
- Derive metrics from persisted events, not hard-coded counters.

### 3.9 30-day challenge *(Planned)*
- Show day number, completion status, and progress.
- Define completion criteria clearly (for example, completing the daily learning goal).
- Persist progress and prevent accidental duplicate completion.
- Allow missed days without corrupting historical data.

### 3.10 Profile and settings *(Planned)*
- Show account details, learning level, accent preference, and learning preferences.
- Provide sign-out when authentication is enabled.
- Include privacy and permission information.
- Allow user data deletion only through a deliberate, confirmed flow if implemented.

## 4. Non-functional requirements
- Stable navigation and responsive layouts across small and large phones.
- Accessibility: text scaling, WCAG AA contrast, semantics, and minimum touch target sizes.
- Loading, empty, offline, and error states.
- No crashes in tested core journeys.
- Protect user data with authentication and Firestore rules when backend sync is added.
- Avoid collecting unnecessary personal data.
- Maintain existing Lexivora design tokens, consistent typography/spacing/visual hierarchy, and avoid generic AI-generated interfaces.

## 5. Implementation status & scope prioritization

### Implemented (Tasks 01–02)
- Feature-first architecture, Riverpod 3, GoRouter, bundled offline Inter v4.1 typography, light design system.
- Splash screen and 3-step onboarding with local `SharedPreferences` persistence.
- 2-tab shell (**Today** and **Vocabulary**).
- Deterministic 10-word daily session from a 30-word curated starter dataset (clearly disclosed).
- Case-insensitive search, Word Detail view with honest empty `antonyms`, and persistent daily learned toggle.
- Device TTS abstraction (`flutter_tts`) with explicit disclosure and safe error handling.

### Planned — Near-term milestones
- **Task 03 — Learning & Practice Engine:** adaptive learning levels (beginner/intermediate/advanced), interactive flashcards, multiple-choice quizzes, word-to-meaning matching, sentence completion, spaced repetition scheduling, session results, and learning progress persistence.
- **Task 04 — Speaking & Pronunciation:** runtime English accent/voice detection (`en-IN`, `en-GB`, `en-US` where available), fallback and persisted preference, listening exercises, speech recording, speech-to-text transcription, sentence speaking exercises, and speaking progress history.

### P1 — After core learning & speaking loops are stable
- Firebase Authentication and Cloud Firestore sync.
- Streaks and 30-day challenge.
- CEFR A1–C2 granular proficiency mapping.
- Richer progress charts and profile/settings screen.
- iOS signed build (requires macOS/Xcode and Apple signing).

### P2 — Future / out of current scope (do not promise without validation)
- AI role-play conversations.
- Phoneme-level pronunciation accuracy assessment (requires a validated speech-assessment engine).
- Detailed stress, pace, and articulation scoring.
- Premium subscriptions and payments.
- Large-scale complete English dictionary.

## 6. Acceptance criteria

A feature is accepted only when:
- Its main user journey works end-to-end.
- Inputs and edge cases are handled.
- State persists where required.
- Loading, empty, and error states are present.
- Tests cover critical business logic.
- Analyzer has no new errors.
- The agent reports exact verification evidence and known limitations.

## 7. Requirement ambiguity

The supplied assignment's first page says 5 words daily while the second page says 10. For this project, implement 10 words daily because the detailed deliverable page and stated app goal specify 10. If the employer clarifies otherwise, update this document before changing implementation.
