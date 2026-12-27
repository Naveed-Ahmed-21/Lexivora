# Product Requirements — Lexivora

## 1. Product summary

Lexivora helps non-native English speakers develop practical vocabulary and speaking confidence in short daily sessions. Primary audiences are students, job seekers, and working professionals.

**Product promise:** Learn words. Find your voice.

## 2. Core learning loop

1. Open the app and see today's learning goal.
2. Learn 10 words with definitions, pronunciation, examples, synonyms, and antonyms where applicable.
3. Review words using flashcards.
4. Complete a short quiz.
5. Practise speaking and optionally view the speech-recognition transcript.
6. Save learning activity and update progress/streaks.

## 3. Functional requirements

### 3.1 Onboarding and account
- Explain the app's purpose and core learning loop.
- Collect display name and learning goal where appropriate.
- Support Firebase email/password authentication if configured.
- Validate input and show loading, success, and actionable error states.
- Do not block a local demo build on Firebase until Firebase setup is complete; clearly distinguish demo mode from production mode.

### 3.2 Daily vocabulary
- Present 10 words for the learner's local calendar day.
- Each word should support: word, part of speech, simple definition, phonetic spelling where available, audio pronunciation, example sentences, synonyms, antonyms, and difficulty.
- Search and browse the available vocabulary.
- Handle unavailable optional content without displaying fabricated values.
- Daily selection must be deterministic for a user and date, and must not change on every app refresh.

### 3.3 Word detail and pronunciation
- Show word content in a readable hierarchy.
- Provide a play control using device TTS or a licensed pronunciation audio source.
- Handle missing TTS voices, unsupported locales, and platform errors.
- Do not imply that TTS audio is a human-recorded dictionary pronunciation.

### 3.4 Flashcards
- Show a prompt first and reveal the answer on user action.
- Allow the learner to mark a word as known or needs review.
- Persist review events.
- Do not claim spaced repetition is implemented until scheduling logic and tests exist.

### 3.5 Quiz
- Support a short daily quiz based on learned/current words.
- Validate answers and calculate score from actual responses.
- Show result and review incorrect answers.
- Persist attempt, score, and timestamp.
- Prevent duplicate submission from double taps.

### 3.6 Speaking practice
- Request microphone/speech permissions with an explanation.
- Let users start, stop, and cancel recording/listening.
- Display the transcript returned by the speech-recognition engine.
- Handle permission denied, no speech, network unavailable, unsupported locale, and service unavailable.
- Speech recognition transcript is not a pronunciation score. Any pronunciation scoring requires a separate validated service and must be explicitly scoped.

### 3.7 Progress and streaks
- Track completed words, quiz attempts, speaking sessions, and daily activity.
- Define a streak as consecutive local calendar days with at least one qualifying learning activity.
- Handle timezone and date-boundary changes consistently.
- Derive metrics from persisted events, not hard-coded counters.

### 3.8 30-day challenge
- Show day number, completion status, and progress.
- Define completion criteria clearly (for example, completing the daily learning goal).
- Persist progress and prevent accidental duplicate completion.
- Allow missed days without corrupting historical data.

### 3.9 Profile and settings
- Show account and learning preferences.
- Provide sign-out.
- Include privacy and permission information.
- Allow user data deletion only through a deliberate, confirmed flow if implemented.

## 4. Non-functional requirements
- Stable navigation and responsive layouts.
- Accessibility: text scaling, contrast, semantics, touch target sizes.
- Loading, empty, offline, and error states.
- No crashes in tested core journeys.
- Protect user data with authentication and Firestore rules.
- Avoid collecting unnecessary personal data.
- Keep the app usable on common Android and iOS phone sizes.

## 5. Scope prioritization

### P0 — Required MVP
- App foundation and navigation.
- Onboarding.
- Vocabulary list and detail.
- 10-word daily set.
- Pronunciation playback.
- Flashcards.
- Quiz with real scoring.
- Basic progress persistence.
- Speaking transcription if platform support is available.
- Android release build.

### P1 — Include if P0 is stable
- Firebase account sync.
- Streaks and 30-day challenge.
- More complete progress charts.
- Search and filters.
- iOS signed build, dependent on access to Apple signing and macOS build infrastructure.

### P2 — Do not promise within the short deadline
- AI role-play conversations.
- Phoneme-level pronunciation assessment.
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
