# Product Requirements — Articulation

## 1. Product summary

Articulation helps English learners build practical vocabulary and speaking confidence in short daily sessions. Target audience: **everyone**, including students, job seekers, working professionals, and general English learners across **beginner to advanced** proficiency levels.

**Product subtitle:** English Vocabulary & Speaking Practice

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
- Include word pronunciation practice (reusing the curated 1,000-word vocabulary library), sentence speaking (using verified vocabulary example sentences), and 10 curated everyday open-ended conversation prompts.
- Request microphone/speech permissions with clear recovery states when denied or unavailable.
- Let users listen via existing device TTS (`TtsService`), start/stop/cancel recognition, view live partial transcripts, retry exercises, and review persisted speaking history.
- Compare recognized transcripts deterministically after normalizing capitalization, whitespace, quotes, and basic punctuation while preserving meaningful word differences.
- Never mark open-ended conversation answers incorrect for differing from an optional sample response.
- Handle permission denied, no speech, timeout, network unavailable, interrupted listening, unsupported platform, and repository failures gracefully.
- Persist speaking attempts locally via `SharedPreferences` without storing raw microphone audio.
- Integrate speaking metrics (sessions completed, attempts, words practiced, transcription match rate) into the Progress Dashboard **separately** from quiz accuracy.
- Clearly distinguish speech recognition (transcription) from genuine pronunciation assessment. Do not claim phoneme-level accuracy, accent accuracy, fluency scores, or pronunciation scoring.
- **Speaking feedback (Task 06J):** For word and sentence exercises, provide deterministic sequence-aligned transcript feedback (`matched`, `missing`, `substituted`, `extra` words) and recognized-word coverage (`correct / expected * 100`, thresholds: high `>= 85%`, partial `>= 50%`, low `< 50%`). Measure active listening duration and calculate approximate speaking pace (`WPM = recognizedWordCount / (durationMs / 60000.0)`) only for positive durations `>= 1.5s` on multi-word sentence/conversation exercises. Open-ended conversation exercises never run exact-match scoring. Clearly disclose that phoneme accuracy, word stress, intonation, and speaker confidence are **not** measured by device STT.
- **Structured speaking modes (Task 06K):** Curated offline self-practice prompts (**65 total**, **not** AI roleplays): **Daily Conversation** (`15`), **Interview Practice** (`15`, bulleted talking points without memorized scripts), **Meeting Practice** (`15`), and **One-Minute Speaking** (`20`, 60-second active-listening target timer supporting early or manual stop without claiming continuous speech). Difficulty filtering supports Beginner, Intermediate, and Advanced without altering the learner's global preference.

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

## 8. Authentication, Account Lifecycle & Content Quality (Task 11)

- **Registration (`AccountScreen`):** Requires Name, Email, Password, Re-enter Password, and an unchecked-by-default checkbox (`"I agree to the Terms and Conditions and Privacy Policy."`) with clickable legal links. Trims Name and Email only; never trims or modifies passwords. Both password fields start hidden with independent show/hide controls. Submit is disabled until terms are accepted and re-validated on submission.
- **Login (`AccountScreen`):** Email and Password with show/hide control (hidden by default), visible Forgot Password action, and clickable Terms and Conditions and Privacy Policy links. Does not force re-acceptance on every login.
- **Password reset:** Validates email format first, requests reset through the auth repository, handles network/rate-limit errors cleanly, and never reveals whether an email belongs to an existing account. Distinguishes between a *requested* reset email and verified end-to-end inbox delivery.
- **Logout & multi-account lifecycle:** Clears auth state, clears form controllers, resets registration mode/checkbox/visibility flags, resets account-scoped migration loading/status/errors, invalidates pending async operations, preserves all local learning records, and returns the user to the guest `Today` screen via stack replacement so Back cannot revisit a stale authenticated view.
- **Vocabulary synonyms & antonyms:** Only genuinely accurate, relevant relationships are included. Legitimately unavailable fields stay empty without invented entries, and `WordDetailScreen` omits empty `Synonyms`/`Antonyms` sections cleanly. See [TASK_11_VOCABULARY_CONTENT_AUDIT.md](TASK_11_VOCABULARY_CONTENT_AUDIT.md).

## 9. Multi-User Data Isolation, Auth Entry & Cloud Restoration (Task 12)

- **Identity isolation:** Guest (`guest:<id>`), Account A (`user:<uidA>`), and Account B (`user:<uidB>`) store all learning records, history, streaks, achievements, preferences, and recommendation dismissals in strictly isolated namespaces.
- **Authentication entry screen (`/auth`):** Shown on first launch with no active session, after logout, and when leaving guest mode. Offers **Continue as Guest**, **Log In**, **Create Account**, and legal links.
- **Logout destination:** Successful logout clears active user state, keeps cloud backup intact, and replaces the navigation stack to `/auth`.
- **One-time guest claim:** Guest progress is never merged automatically on sign-in. Merging requires explicit user confirmation and verified upload, retires the guest session, and prevents any second account from claiming the same guest ID.
- **Cloud restoration:** Returning accounts hydrate their own UID-scoped cloud records before rendering `Today`, distinguishing `authLoading`, `dataLoading`, `ready`, and `failed`.
- **Forgot password UX:** Displays `"If an account matches that email address, a password reset link has been requested. Please check your inbox and spam/junk folder."`
- **Publisher/contact details:** Terms and Conditions lists `Naveed Ahmed K` and clickable `naveedahmedk06@gmail.com`. See [TASK_12_MULTI_USER_DATA_ISOLATION_AUDIT.md](TASK_12_MULTI_USER_DATA_ISOLATION_AUDIT.md).

## 10. Speaking Pace Bands, Typed Roleplay & One-Minute Topics (Task 13)

- **One-Minute Speaking:** 33 curated topics across Beginner, Intermediate, and Advanced with a 60-second active listening countdown, early stop, permission/unavailable handling, transcript view, and completion summary.
- **Estimated speaking pace & delivery:** Shows listening duration, words heard, approximate WPM (only for multi-word exercises `>= 1.5s`), qualitative pace band (`Slow / deliberate`, `Steady pace`, `Brisk pace`, `Very fast`), and honest guidance. Phoneme accuracy, word stress, and intonation remain explicitly unmeasured.
- **Structured offline roleplay:** 72 scripted scenarios across Daily Conversation, Interview Practice, and Meeting Practice supporting **both speech recognition and typed responses**, clearly disclosed as scripted self-practice (not AI-powered). See [TASK_13_ARTICULATION_AND_SPEAKING_AUDIT.md](TASK_13_ARTICULATION_AND_SPEAKING_AUDIT.md).

## 11. Deployable AI Backend & Seamless AI Practice (Tasks 15–16)

- **No API key required for standard users:** When configured with the deployed Cloudflare Worker (`AI_ENABLED=true` + HTTPS `LEXIVORA_AI_WORKER_URL`), AI roleplay (Daily Conversation, Interview Practice, Meeting Practice) and AI language feedback route automatically through the Worker using the server-side `GROQ_API_KEY` secret. Signed-in learners can use AI immediately without visiting AI Settings.
- **Guest sign-in prompt:** When the Worker is enabled and a learner is in guest mode, the UI clearly asks them to sign in (never requesting an API key) or continue with offline scripted practice.
- **Optional advanced BYOK & offline fallback:** When a build has no Worker URL configured, learners can still use all offline features immediately, or optionally supply their own free Groq API key encrypted on-device.
- **Honest AI disclosure:** AI feedback analyzes text transcripts only (grammar, sentence structure, vocabulary, clarity, relevance, improved phrasing). Phoneme-level pronunciation scoring, stress detection, and intonation analysis remain explicitly unavailable within a ₹0 budget. See [AI_BACKEND_DEPLOYMENT.md](AI_BACKEND_DEPLOYMENT.md).

## Local notification reminders (Tasks 24–28)

- Articulation provides **local, user-configurable reminders** under **Settings → Notifications** for both guest and authenticated accounts (no remote push dependency, ₹0 cost).
- **First-launch permission flow:** After onboarding completes and the learner enters the main shell for the first time (never on the splash screen), an in-app rationale explains the benefit before requesting OS permission. If granted, `masterEnabled` activates automatically and eligible reminders schedule immediately; if declined, onboarding completes normally and the learner is not re-prompted. Existing users' explicit opt-outs are preserved.
- **Six reminder categories (`1001`–`1006`):** Daily vocabulary (`09:00`), due SM-2 reviews (`14:00`), speaking practice (`18:30`), evening streak reminder (`20:30`), weekly challenge, and 30-day challenge (`11:00`).
- Reminders skip completed goals automatically, respect configurable quiet hours (default `22:00`–`07:30`), use the device local timezone with DST-safe calendar scheduling, and open the matching in-app screen when tapped.
- Client-side FCM scaffolding exists (`fcm_service.dart`), but remote push delivery backend sending and iOS APNs remain unconfigured under the ₹0 budget.
