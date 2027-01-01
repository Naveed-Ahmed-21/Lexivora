# Task 15 — AI Integration & Final Assignment Audit

**Date:** January 1, 2027  
**Budget constraint:** Strictly ₹0 (no paid APIs, no billing enabled, no bundled shared API keys)  
**Assignment reference:** `Articulation App.pdf` (pages 1–2)

## 1. Zero-Cost AI Provider Decision

- **Selected provider:** Groq (`https://api.groq.com/openai/v1/chat/completions`, OpenAI-compatible Chat Completions JSON API)
- **Official documentation:**
  - Models: https://console.groq.com/docs/models
  - Rate limits: https://console.groq.com/docs/rate-limits
  - OpenAI compatibility: https://console.groq.com/docs/openai
- **Free plan billing requirement:** $0, **no credit card required**.
- **Supported selectable models:**
  - `llama-3.1-8b-instant` *(default — fastest, highest daily free quota)*
  - `llama-3.3-70b-versatile` *(higher reasoning depth, lower daily quota)*
  - `openai/gpt-oss-20b` *(balanced)*
- **Free-tier limits:** Enforced org-wide per model across RPM, RPD, TPM, and TPD (exact live quotas are displayed in Groq Console → Settings → Limits). When exceeded, HTTP `429` surfaces a friendly `RateLimitFailure` with retry guidance and offline fallback.
- **Optional server-side proxy:** `workers/ai-backend` now includes `GroqProvider` (selected when `AI_ENABLED="true"` and `AI_PROVIDER="groq"`, reading `GROQ_API_KEY` from a Cloudflare Worker secret). Cloudflare Workers Free Plan includes 100,000 requests/day at $0/month without requiring a credit card. `AI_ENABLED` remains `"false"` by default.

## 2. Security & Privacy Architecture

- **No bundled secrets:** Zero API keys appear in Dart source, assets, APK configuration, Firestore, or Git history.
- **Two routing modes (`RoutingAiBackendService`):**
  1. Optional Cloudflare Worker proxy (when `AI_ENABLED=true` and `LEXIVORA_AI_WORKER_URL` is provided at build time).
  2. Explicit user-supplied Groq API key (BYOK), stored encrypted on-device via a zero-dependency native platform channel (`com.naveed.lexivora/secure_storage`):
     - Android: `AndroidKeyStore` (`AES/GCM/NoPadding`, 256-bit key) in `SecureStorageChannel.kt`.
     - iOS: Keychain (`kSecClassGenericPassword`, `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) in `AppDelegate.swift`.
  3. Disabled mode (default): throws `AiUnavailableFailure` immediately with zero network calls.
- **Multi-user isolation (Task 12):** Saved BYOK keys and model selections are scoped to the active `AppIdentity` so one account's key is never shared with another account or guest.
- **No secret leakage:** UI displays only a masked suffix (e.g., `••••ABCD`). Error messages, logs, and exceptions never echo API key contents.

## 3. PDF Requirement Compliance Matrix

| # | Requirement (`Articulation App.pdf`) | Status | Notes |
|---|---|---|---|
| 1 | Onboarding vocabulary & speaking assessment | Implemented | Diagnostic placement assessment (`PlacementAssessmentScreen`) |
| 2 | Learner level & goal selection | Implemented | Beginner / Intermediate / Advanced + learning focus |
| 3 | 10 daily vocabulary words | Implemented | Deterministic per local day & level (p.1 says 5, p.2 says 10; preserved 10) |
| 4 | Simple word meanings | Implemented | 1,000/1,000 unique definitions |
| 5 | Hindi / regional-language support | Implemented | Hindi & Tamil meanings supported |
| 6 | Audio pronunciation | Implemented | Device TTS with English accent & voice picker (synthesized speech) |
| 7 | Example sentences | Implemented | 1,000/1,000 entries with natural examples |
| 8 | Synonyms & antonyms | Implemented (honest) | 905/1,000 synonyms, 557/1,000 antonyms; omitted where linguistically inapplicable |
| 9 | Spaced-repetition flashcards | Implemented | SM-2-style scheduler with persisted ratings |
| 10 | Daily quizzes & vocabulary tests | Implemented | MCQ quizzes & word-to-meaning matching |
| 11 | Sentence-making exercises | Implemented + AI | Fill-in-the-blank offline + AI feedback on spoken/typed responses when configured |
| 12 | Daily progress tracking | Implemented | Today + Progress Dashboard + Session Detail history |
| 13 | Learning streaks | Implemented | Derived from real persisted completed activity |
| 14 | Badges & achievements | Implemented | Real event-driven unlock evaluation |
| 15 | Progress charts | Implemented | Real activity & accuracy trend charts |
| 16 | Weekly challenges | Implemented | Persistent weekly goal tracking |
| 17 | 30-day learning challenge | Implemented | Persistent day-by-day challenge tracking |
| 18 | One-minute speaking topics | Implemented | 33 curated topics with 60s active-listening countdown |
| 19 | AI interview, meeting & daily conversation | Implemented (optional BYOK / Worker) | Multi-turn Groq roleplay (`AiRoleplayScreen`) with STT + typed fallback + AI summary; offline scripted roleplays remain fallback |
| 20 | AI language feedback | Implemented (optional BYOK / Worker) | Grammar, sentence construction, vocabulary, clarity, relevance, improved sentence, suggestions; clearly marked AI-generated |
| 21 | Phoneme-level pronunciation, stress & intonation scoring | **Not available within ₹0** | Device STT returns transcripts only. Disclosed honestly in UI & documentation; no fake scores |
| 22 | Complete unabridged English dictionary | **Not available within ₹0** | Curated 1,000-word starter library provided and disclosed honestly |
| 23 | Developer-funded unlimited shared AI quota | **Not available within ₹0** | Free BYOK / optional self-deployed Worker used instead of a paid shared key |

