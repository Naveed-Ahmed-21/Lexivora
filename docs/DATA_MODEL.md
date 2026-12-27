# Data Model — Lexivora

This is a proposed Firestore model. Confirm fields and security rules before production use.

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
  "createdAt": "server timestamp",
  "updatedAt": "server timestamp"
}
```

Do not store passwords or authentication tokens in Firestore.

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
  "audioUrl": null,
  "isPublished": true
}
```

Content must be reviewed. Empty arrays mean no supplied entries; do not invent antonyms.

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

## 5. Word progress

```json
{
  "wordId": "word_001",
  "status": "learning",
  "timesReviewed": 1,
  "lastReviewedAt": "server timestamp",
  "nextReviewAt": null
}
```

Only add a real spaced-repetition schedule after its algorithm is implemented and tested.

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

## 7. Security requirements

- Users can read/update only their own user document and subcollections.
- Public published vocabulary can be read by signed-in or public users according to product policy.
- Client writes must not be allowed to modify privileged vocabulary fields.
- Validate ownership and field constraints in Firestore rules.
- Never use open rules such as `allow read, write: if true` in production.
- Add emulator tests for rules before release.
