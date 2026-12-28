# Data Model — Lexivora

This is a proposed Firestore model. Confirm fields and security rules before production use. Local persistence in Tasks 01–02 uses `SharedPreferences` via `PreferencesService`.

## 1. Collections

```text
users/{uid}
users/{uid}/dailySessions/{yyyyMMdd}
users/{uid}/wordProgress/{wordId}
users/{uid}/quizAttempts/{attemptId}
users/{uid}/speakingSessions/{sessionId}
users/{uid}/challengeProgress/{challengeId}

vocabulary/{wordId}
```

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

Content must be reviewed. Empty arrays mean no supplied entries; do not invent antonyms. `cefrLevel` (`A1`–`C2`) is a proposed future proficiency tag.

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
  "retryCount": 0
}
```

- `exerciseType`: `word_pronunciation`, `sentence_speaking`, or `conversation`.
- `transcriptionMatched`: `true` (exact normalized word match), `false` (differs), or `null` (empty speech or open-ended `conversation`).
- `sessionId`: links attempts completed in the same speaking session so completed sessions and total attempts are counted distinctly.

## 8. Security requirements

- Users can read/update only their own user document and subcollections.
- Public published vocabulary can be read by signed-in or public users according to product policy.
- Client writes must not be allowed to modify privileged vocabulary fields.
- Validate ownership and field constraints in Firestore rules.
- Never use open rules such as `allow read, write: if true` in production.
- Add emulator tests for rules before release.
