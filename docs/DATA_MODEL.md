# Data Model — Lexivora

This is a proposed Firestore model. Confirm fields and security rules before production use. Local persistence in Tasks 01–02 uses `SharedPreferences` via `PreferencesService`.

## 1. Collections

Implemented for Firebase Spark sync (`lib/features/sync/` + `firestore.rules`). Local persistence continues to use `SharedPreferences` via `PreferencesService` as the offline-first source of truth.

```text
users/{uid}                                 # migrationState, updatedAt
users/{uid}/preferences/current             # onboarding, displayName, focus, level, accent, voice, meaningLang, updatedAt
users/{uid}/dailySessions/{dateKey}
users/{uid}/wordProgress/{wordId}
users/{uid}/quizAttempts/{attemptId}
users/{uid}/speakingAttempts/{attemptId}
users/{uid}/exposure/{compositeKey}
users/{uid}/streak/current
users/{uid}/challengeProgress/thirty_day
users/{uid}/challengeProgress/weekly
users/{uid}/achievements/{achievementId}
users/{uid}/placementAssessments/{docId}

vocabulary/{wordId}                         # authenticated read-only
```

See [FIREBASE_AND_BACKEND_SETUP.md](FIREBASE_AND_BACKEND_SETUP.md) for migration checkpoints, conflict resolution rules, and zero-budget setup instructions.

## 2. User document

```json
{
  "displayName": "Learner",
  "email": "learner@example.com",
  "preferredLocale": "en",
  "preferredAccentLocale": null,
  "learningLevel": "intermediate",
  "cefrLevel": null,
  "createdAt": "server timestamp",
  "updatedAt": "server timestamp"
}
```

- `learningLevel`: `beginner`, `intermediate`, or `advanced` (planned — Task 03).
- `cefrLevel`: proposed future mapping (`A1`–`C2`, nullable until implemented).
- `preferredAccentLocale`: learner-selected voice locale (`en-IN`, `en-GB`, or `en-US`) when available on device; stored locally in `SharedPreferences` under `preferred_accent_locale` (implemented in Task 05). Never inferred from geographic location.
- Do not store passwords or authentication tokens in Firestore.

## 3. Vocabulary document

```json
{
  "word": "articulate",
  "normalizedWord": "articulate",
  "partOfSpeech": "verb",
  "definition": "To express an idea clearly and effectively.",
  "phonetic": "ar-TIK-yuh-layt",
  "examples": [
    "She can articulate her ideas clearly."
  ],
  "synonyms": ["express", "communicate"],
  "antonyms": [],
  "difficulty": "intermediate",
  "cefrLevel": null,
  "audioUrl": null,
  "isPublished": true
}
```

Content must be reviewed. Empty arrays mean no supplied entries; do not invent antonyms or pronunciation respellings. The current local curated library (`kStarterVocabularyWords`) contains **1,000** unique entries (`400` Beginner, `350` Intermediate, `250` Advanced), preserving `word_001`–`word_300` verbatim (including their existing `phonetic` fields) and adding `word_301`–`word_1000` with optional `phonetic` omitted. Every entry carries a unique ID, unique normalized word, unique definition, valid part of speech (`noun`, `verb`, `adjective`, `adverb`), and at least one example sentence verified for unambiguous whole-word masking. `cefrLevel` (`A1`–`C2`) is a proposed future proficiency tag.

## 4. Daily session

```json
{
  "dateKey": "2026-12-27",
  "wordIds": ["word_001", "word_002"],
  "completedWordIds": [],
  "quizCompleted": false,
  "speakingCompleted": false,
  "createdAt": "server timestamp",
  "updatedAt": "server timestamp"
}
```

The production session should contain 10 word IDs. Use a stable date key and define timezone behaviour.

## 5. Word progress *(Planned — Task 03)*

```json
{
  "wordId": "word_001",
  "status": "learning",
  "timesReviewed": 1,
  "intervalDays": 1,
  "easeFactor": 2.5,
  "lastReviewedAt": "server timestamp",
  "nextReviewAt": "server timestamp"
}
```

Only activate spaced-repetition scheduling once the algorithm is implemented and unit-tested.

## 6. Quiz attempt

```json
{
  "quizId": "daily_2026_12_27",
  "answers": [
    {
      "questionId": "q1",
      "selectedOptionId": "b",
      "isCorrect": true
    }
  ],
  "score": 1,
  "totalQuestions": 1,
  "completedAt": "server timestamp"
}
```

## 7. Local speaking attempt *(Implemented in Task 05 — `SharedPreferences` key `speaking_attempts_v1`)*

Raw microphone audio is **never** stored. Each persisted entry is validated strictly by `SpeakingAttempt.tryFromMap` (rejecting non-finite counts, empty IDs, conversation entries with boolean match flags, and empty transcripts with boolean match flags). Corrupted root JSON raises `StorageFailure` without overwriting stored data.

```json
{
  "attemptId": "sa_word_pronunciation_...",
  "exerciseId": "speak_word_word_001",
  "exerciseType": "word_pronunciation",
  "learningLevel": "intermediate",
  "expectedText": "articulate",
  "recognizedText": "articulate",
  "timestamp": "2026-12-28T10:00:00.000",
  "transcriptionMatched": true,
  "completed": true,
  "sessionId": "ss_word_pronunciation_...",
  "wordId": "word_001",
  "retryCount": 0,
  "durationMs": 4200,
  "wordsPerMinute": 100,
  "wordMatchPercent": 100,
  "structuredMode": "one_minute_speaking",
  "exerciseTitle": "My favorite place to relax",
  "targetDurationSeconds": 60,
  "reachedTargetDuration": true
}
```

- `exerciseType`: `word_pronunciation`, `sentence_speaking`, or `conversation`.
- `transcriptionMatched`: `true` (exact normalized word match), `false` (differs), or `null` (empty speech or open-ended `conversation`).
- `sessionId`: links attempts completed in the same speaking session so completed sessions and total attempts are counted distinctly.
- **Optional feedback fields (Task 06J, backward-compatible):**
  - `durationMs`: positive active listening duration in milliseconds (omitted when unavailable/invalid; reflects listening session time, not raw audio clip length).
  - `wordsPerMinute`: positive rounded pace (`recognizedWordCount / (durationMs / 60000.0)`), recorded only when `durationMs >= 1500` on multi-word sentence or conversation exercises.
  - `wordMatchPercent`: `0..100` recognized-word coverage from deterministic Levenshtein sequence alignment for word/sentence exercises only (strictly `null`/rejected on `conversation` and empty transcripts; never a pronunciation score).
  - Legacy records missing these keys remain valid and load with `null` values (no historical feedback is fabricated).
- **Optional structured-mode fields (Task 06K, backward-compatible):**
  - `structuredMode`: `daily_conversation`, `interview_practice`, `meeting_practice`, or `one_minute_speaking`.
  - `exerciseTitle`: non-empty human-readable title captured at completion time.
  - `targetDurationSeconds`: positive integer target active listening duration (e.g., `60`).
  - `reachedTargetDuration`: boolean recording whether active listening duration reached `targetDurationSeconds` (does not prove continuous speech).

## 8. Security requirements

- Users can read/update only their own user document and subcollections.
- Public published vocabulary can be read by signed-in or public users according to product policy.
- Client writes must not be allowed to modify privileged vocabulary fields.
- Validate ownership and field constraints in Firestore rules.
- Never use open rules such as `allow read, write: if true` in production.
- Add emulator tests for rules before release.

## 9. Terms Acceptance Record & Vocabulary Validation (Task 11)

- **Local UID-scoped Terms acceptance (`legal_terms_acceptance_v1`):** Stored in `PreferencesService` as a JSON object keyed by authenticated user UID:
  - `version` (string, e.g., `2026-12-31.1` from `AppInfo.termsVersion`).
  - `acceptedAt` (UTC ISO-8601 timestamp recorded when registration succeeds).
  - Stored locally without modifying the `users/{uid}/preferences/current` cloud document schema so existing cloud validation rules remain intact. Cloud mirroring requires a synchronized rules update in a future task.
- **Vocabulary synonyms & antonyms contract:** Entries must contain non-empty trimmed strings only, no case-insensitive duplicates within an entry, no self-referencing values, and no contradictory synonym/antonym overlap. Empty lists are valid when no exact direct synonym or antonym exists and must be omitted from UI sections rather than displaying placeholders. See [TASK_11_VOCABULARY_CONTENT_AUDIT.md](TASK_11_VOCABULARY_CONTENT_AUDIT.md).

## 10. User-Scoped Local Storage & Claim Metadata (Task 12)

- **Identity-scoped key prefixes:** All user-specific local keys are prefixed with `scope__guest_<safeId>__` or `scope__user_<safeUid>__` (and `scope__none__` while logged out on `/auth`). No global user progress key is read after migration.
- **Device-level metadata keys (`lexivora_meta_*`):**
  - `lexivora_meta_active_guest_id_v1`: current unclaimed guest ID.
  - `lexivora_meta_guest_session_active_v1`: boolean active-guest indicator.
  - `lexivora_meta_guest_claims_v1`: map of `guestId → { claimedByUid, claimedAt, verified, recordCounts }` enforcing one-time guest claiming.
  - `lexivora_meta_legacy_migration_v1`: `{ status, attributedIdentityKey, backupKeyCount, migratedAt, note }`.
  - `lexivora_meta_legacy_backup_v1`: recoverable JSON snapshot of legacy unscoped keys.
- **Cloud ownership:** All authenticated records remain strictly under `users/{uid}/...`; `firestore.rules` enforces `request.auth.uid == uid` on every private read/write path. See [TASK_12_MULTI_USER_DATA_ISOLATION_AUDIT.md](TASK_12_MULTI_USER_DATA_ISOLATION_AUDIT.md).

## 11. Speaking Pace Metrics & Typed Responses (Task 13)

- Existing `SpeakingAttempt` schema is preserved verbatim without breaking compatibility.
- Typed roleplay/conversation responses save with `durationMs: null` and `wordsPerMinute: null` so speaking duration and WPM are never fabricated.
- `SpeakingStats` derives `totalDurationMs` and `totalRecognizedWordCount` at read time from deduplicated completed attempts under the active identity scope. See [TASK_13_ARTICULATION_AND_SPEAKING_AUDIT.md](TASK_13_ARTICULATION_AND_SPEAKING_AUDIT.md).
