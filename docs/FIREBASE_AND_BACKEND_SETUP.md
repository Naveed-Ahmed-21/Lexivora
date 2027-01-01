# Firebase Spark & Cloudflare Workers Setup — Lexivora (Zero-Budget ₹0 Guide)

This document explains how to configure Lexivora's optional **Firebase Spark** cloud sync and **Cloudflare Workers** AI backend foundation without activating any paid service.

---

## 1. Cost Guarantee (₹0 Setup)

- **Firebase Spark plan (Free):** Uses `firebase_core`, `firebase_auth` (Email/Password), and `cloud_firestore` only. **Firebase Cloud Functions are NOT used** because they require the paid Blaze billing plan.
- **Cloudflare Workers (Free tier):** Hosts the lightweight TypeScript AI backend gateway. No paid Workers, Durable Objects, R2, or KV bindings are configured.
- **OpenAI API (Disabled by default):** `AI_ENABLED=false` everywhere. Cloudflare Workers does **not** make OpenAI API calls free; live OpenAI usage requires a funded OpenAI API account.

---

## 2. Firebase Spark Setup

1. Go to the [Firebase Console](https://console.firebase.google.com/) and create a new project on the **Spark (Free)** plan.
2. In **Authentication → Sign-in method**, enable **Email/Password**.
3. In **Firestore Database**, create a **Standard** database in a region near your learners.
   - Choose **Start in production mode** (we deploy strict owner-only rules from `firestore.rules`).
4. Register your mobile apps:
   - **Android:** Package name `com.naveed.lexivora`. Download `google-services.json` and place it at:
     `android/app/google-services.json` *(gitignored — never commit!)*
   - **iOS:** Bundle identifier matching `ios/Runner.xcodeproj` (`com.naveed.lexivora`). Download `GoogleService-Info.plist` and place it at:
     `ios/Runner/GoogleService-Info.plist` *(gitignored — never commit!)*
5. Apply the Google Services Gradle plugin on Android **after** placing `google-services.json`:
   - In `android/settings.gradle.kts` `plugins { ... }`, add:
     `id("com.google.gms.google-services") version "4.4.4" apply false`
   - In `android/app/build.gradle.kts` `plugins { ... }`, add:
     `id("com.google.gms.google-services")`
6. Optional FlutterFire generation:
   - `dart pub global activate flutterfire_cli`
   - `flutterfire configure --project=<YOUR_PROJECT_ID>` (generates `lib/firebase_options.dart` — verify you do not commit private config unnecessarily).
7. Deploy Firestore rules and indexes (free Spark plan supports this):
   ```bash
   npx -y firebase-tools@latest deploy --only firestore:rules,firestore:indexes --project <YOUR_PROJECT_ID>
   ```

> **Behavior before configuration:** When real config files are absent, `FirebaseInitializer` returns `FirebaseInitState.missingConfig` and the app operates 100% in offline-first **guest mode**. No fake credentials are ever generated.

---

## 3. Firestore Data Structure

All private user data lives strictly under `users/{uid}/`:

```text
users/{uid}                                 # migrationState, updatedAt
users/{uid}/preferences/current             # onboarding, displayName, focus, level, accent, voice, meaningLang, updatedAt
users/{uid}/dailySessions/{dateKey}         # dateKey, wordIds[], completedWordIds[]
users/{uid}/wordProgress/{wordId}           # SM-2-style spaced-repetition record
users/{uid}/quizAttempts/{attemptId}        # MCQ, matching, sentence completion attempts
users/{uid}/speakingAttempts/{attemptId}    # transcripts & metrics (NO raw audio)
users/{uid}/exposure/{compositeKey}         # rotation exposure & latest outcome
users/{uid}/streak/current                  # currentStreak, bestStreak, qualifyingDateKeys[]
users/{uid}/challengeProgress/thirty_day    # 30-day challenge state
users/{uid}/challengeProgress/weekly        # weekly challenge state
users/{uid}/achievements/{achievementId}    # unlocked badges with earliest unlockedAt
users/{uid}/placementAssessments/{docId}    # latest + submissionId history
vocabulary/{wordId}                         # authenticated read-only catalog (client write denied)
```

---

## 4. Security Rules (`firestore.rules`)

- Default deny on every path.
- Strict owner-only access (`request.auth != null && request.auth.uid == uid`) across `users/{uid}` and all subcollections.
- Schema validation for keys, types, numeric bounds (e.g., `easeFactor` in `[1.3, 3.0]`, `wordMatchPercent` in `[0, 100]`), list sizes, and string lengths.
- No raw audio binary fields allowed in `speakingAttempts`.
- `vocabulary/{wordId}` is read-only for authenticated users; client writes are denied.
- Zero open (`allow read, write: if true`) rules.

---

## 5. Guest-to-Account Migration

Implemented in `lib/features/sync/`:

- **Preserves all 13 categories:** preferences, learning level, pronunciation accent, TTS voice, meaning language, daily sessions, review/flashcard records, quiz/matching/sentence attempts, speaking attempts, vocabulary exposure, streaks, achievements, 30-day & weekly challenges, and placement assessment results.
- **Checkpointed & Resumable:** Persists `cloud_migration_state_v1` after each `MigrationEntityGroup` completes. Retries skip already-completed groups for the same `uid`.
- **Idempotent & Duplicate-Free:** Deterministic Firestore document IDs (`dateKey`, `wordId`, `attemptId`, `achievementId`, `submissionId`, `compositeKey`) merged safely.
- **Non-Destructive:** Local guest data is **never deleted** after failed or completed uploads.
- **Conflict Resolution (`SyncConflictResolver`):**
  - Preferences: latest `updatedAt` wins; unset values never erase existing values.
  - Daily sessions: union of `wordIds` and `completedWordIds`.
  - Review records: higher `timesReviewed` wins (ties broken by latest `lastReviewedAt` / `nextReviewAt`).
  - Quiz & speaking attempts: append-only deduplicated union by `attemptId`.
  - Exposure: latest `lastExposedAt` / `lastOutcome`, max `recentExposureCount`.
  - Streaks: union of `qualifyingDateKeys`, recomputed with `max(bestStreak)`.
  - 30-day challenge: chronological deduplicated union capped at 30 days.
  - Weekly challenge: latest week; same week unions `countedEventIds` and earliest `completedAt`.
  - Achievements: permanent union preserving earliest `unlockedAt`.
  - Placement assessment: latest `completedAt`.

---

## 6. Cloudflare Workers AI Backend Setup (`workers/ai-backend/`)

1. Navigate to `workers/ai-backend/`:
   ```bash
   cd workers/ai-backend
   npm test
   ```
2. When ready to run or deploy manually:
   - Copy `wrangler.toml.example` to `wrangler.toml` (do not commit secrets).
   - Set `FIREBASE_PROJECT_ID` in `wrangler.toml`.
   - Keep `AI_ENABLED = "false"` until you fund OpenAI API usage.
   - Run locally with `npx wrangler dev` or deploy manually with `npx wrangler deploy`.

Endpoints prepared:
- `GET /health`
- `POST /evaluateSpeakingResponse`
- `POST /startRoleplaySession`
- `POST /continueRoleplaySession`
- `POST /completeRoleplaySession`

All AI endpoints enforce:
- Firebase Auth RS256 ID token verification via Google's public JWKS (`Web Crypto API`).
- Per-user sliding-window rate limiting (`InMemoryRateLimiter` per isolate).
- Strict runtime request validation and payload size limits.
- Explicit `503 AI_DISABLED` response when `AI_ENABLED=false` (zero external API calls, zero fake AI feedback).

---

## 7. Enabling OpenAI Later (When Budget Is Available)

1. Fund an OpenAI API account and configure monthly spend limits.
2. Store the secret key **only** in Cloudflare Worker secrets:
   ```bash
   cd workers/ai-backend
   npx wrangler secret put OPENAI_API_KEY
   ```
3. Implement the live Responses API HTTP call with strict JSON Schema output inside `workers/ai-backend/src/aiProvider.ts` (`OpenAIProvider`).
4. Replace `InMemoryRateLimiter` with a global quota store (e.g., free-tier distributed store) before public rollout.
5. Set `AI_ENABLED = "true"` in `wrangler.toml` and build the Flutter app with:
   ```bash
   flutter run --dart-define=AI_ENABLED=true --dart-define=LEXIVORA_AI_WORKER_URL=https://<your-worker>.workers.dev
   ```
6. **Never** store `OPENAI_API_KEY` in Flutter source code, `--dart-define`, or Git.

---

## 8. Free-Tier Limitations

- **Firebase Spark:** Daily Firestore read/write/delete quotas, finite storage, no Cloud Functions.
- **Cloudflare Workers Free:** Request/CPU-time limits per day/invocation; `InMemoryRateLimiter` is per edge isolate (not globally atomic).
- **OpenAI:** Not free; disabled until explicitly funded and enabled.
- **Speaking Evaluation Honesty:** Transcript-based evaluation covers grammar, vocabulary, sentence structure, relevance, clarity, and improved answers only. It does **not** perform phoneme-level pronunciation, accent, stress, or intonation scoring.

