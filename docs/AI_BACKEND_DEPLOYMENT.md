# Lexivora AI Backend Deployment Guide (Cloudflare Workers + Groq)

**Cost target:** Strictly ₹0 / $0 (no credit card required for either Cloudflare Workers Free Plan or Groq Free Plan).

> **Deployment status:** Not deployed yet. This repository prepares the Worker code, tests, security hardening, and Flutter client routing so you can deploy once you authenticate Cloudflare and add your `GROQ_API_KEY` secret.

## 1. Architecture Overview

```
Flutter App (Lexivora)
  │  Authorization: Bearer <Firebase Auth ID Token>
  │  HTTPS POST /evaluateSpeakingResponse
  │  HTTPS POST /startRoleplaySession
  │  HTTPS POST /continueRoleplaySession
  │  HTTPS POST /completeRoleplaySession
  ▼
Cloudflare Worker (workers/ai-backend)
  ├─ 1. Request method, Content-Type, 32 KB size limit & strict schema checks
  ├─ 2. Firebase RS256 JWT verification (Google public JWKS, cached 1 hr)
  ├─ 3. Per-isolate sliding-window rate limiting keyed by verified Firebase UID
  ├─ 4. GroqProvider reads GROQ_API_KEY from Worker Secret (never in client)
  └─ 5. Strict JSON validation & normalized safe error responses
  ▼
Groq Chat Completions API (https://api.groq.com/openai/v1/chat/completions)
```

### Provider Priority in Flutter (`RoutingAiBackendService`)
1. **Deployed Cloudflare Worker (default):** Active when built with `--dart-define=AI_ENABLED=true --dart-define=LEXIVORA_AI_WORKER_URL=https://...`. Normal users never configure an API key.
2. **Optional BYOK Groq key (advanced fallback):** Encrypted on-device (Android Keystore AES-256-GCM / iOS Keychain) and scoped per active identity (`AppIdentity`).
3. **Offline fallback (default when unconfigured or offline):** Zero network calls, zero fake AI responses; curated scripted roleplays (72 scenarios) and local transcript/pace comparison remain fully usable.

## 2. Environment Variables & Secrets

| Name | Where stored | Example / Default | Purpose |
|---|---|---|---|
| `AI_ENABLED` | `wrangler.toml` `[vars]` | `"false"` (set `"true"` after secret is added) | Master kill-switch for AI endpoints |
| `AI_PROVIDER` | `wrangler.toml` `[vars]` | `"groq"` | Selects server-side provider (`"groq"` or `"openai"`) |
| `FIREBASE_PROJECT_ID` | `wrangler.toml` `[vars]` | `"your-firebase-project-id"` | Verifies Firebase ID token `aud` and `iss` |
| `GROQ_MODEL` | `wrangler.toml` `[vars]` | `"llama-3.1-8b-instant"` | Default Groq model ID |
| `ALLOWED_ORIGINS` | `wrangler.toml` `[vars]` | `""` | Comma-separated CORS origins (leave empty for mobile-only) |
| `RATE_LIMIT_MAX_REQUESTS` | `wrangler.toml` `[vars]` | `"10"` | Max requests per window per verified UID (per isolate) |
| `RATE_LIMIT_WINDOW_SECONDS` | `wrangler.toml` `[vars]` | `"60"` | Rate-limit window length in seconds |
| `GROQ_API_KEY` | **Cloudflare Worker Secret only** | *(never in files or Git)* | Stored via `npx wrangler secret put GROQ_API_KEY` |

## 3. Exact Manual Deployment Steps (Requires Your Cloudflare Account)

1. **Create a free Groq API key** (no credit card required):
   - Visit https://console.groq.com → **API Keys** → create a key.
   - Check your exact free-tier quotas at https://console.groq.com/settings/limits.

2. **Prepare local Worker config** (gitignored so real project config stays local):
   ```bash
   cd workers/ai-backend
   cp wrangler.toml.example wrangler.toml
   ```
   Edit `wrangler.toml`:
   - Set `FIREBASE_PROJECT_ID` to your Firebase project ID.
   - Keep `AI_PROVIDER = "groq"`.
   - Set `GROQ_MODEL = "llama-3.1-8b-instant"`.
   - Set `AI_ENABLED = "true"` only after adding the secret below.

3. **Authenticate Cloudflare** (free account, no credit card required for `*.workers.dev`):
   ```bash
   npx wrangler login
   ```

4. **Store `GROQ_API_KEY` securely as a Worker Secret:**
   ```bash
   npx wrangler secret put GROQ_API_KEY
   ```
   Paste your key when prompted. Do not place it in `wrangler.toml`, source code, `.env`, or Git.

5. **Deploy the Worker:**
   ```bash
   npx wrangler deploy
   ```
   Note the deployed URL printed by Wrangler, e.g.:
   `https://lexivora-ai-backend.<your-subdomain>.workers.dev`

6. **Verify the health check:**
   ```bash
   curl -i https://lexivora-ai-backend.<your-subdomain>.workers.dev/health
   ```
   Expected response (`200 OK`):
   ```json
   {
     "status": "ok",
     "aiEnabled": true,
     "configured": true,
     "provider": "groq",
     "model": "llama-3.1-8b-instant",
     "authConfigured": true
   }
   ```
   *(If `GROQ_API_KEY` is missing, `/health` safely reports `"aiEnabled": false, "configured": false` without throwing or exposing secrets.)*

7. **Test an authenticated endpoint (replace `<FIREBASE_ID_TOKEN>` with a test user's token):**
   ```bash
   curl -i -X POST https://lexivora-ai-backend.<your-subdomain>.workers.dev/startRoleplaySession \
     -H "Content-Type: application/json" \
     -H "Authorization: Bearer <FIREBASE_ID_TOKEN>" \
     -d '{"scenario":"interview","level":"intermediate"}'
   ```

## 4. Flutter Production Build Configuration

Pass the deployed Worker URL and flag at build time (never commit real URLs if you prefer them private, or store locally in gitignored `dart_defines.local.json`):

```bash
/home/naveed/fvm/default/bin/flutter build apk --release \
  --dart-define=AI_ENABLED=true \
  --dart-define=LEXIVORA_AI_WORKER_URL=https://lexivora-ai-backend.<your-subdomain>.workers.dev
```

For HTTPS safety, `AiBackendConfig.isConfigured` accepts `https://` URLs only (plus `http://localhost` / `http://127.0.0.1` for local `wrangler dev`).

## 5. Privacy & Data Handling

- **No raw audio uploaded:** Only the text transcript recognized on-device (or typed text) is sent to the Worker and Groq for language feedback or roleplay turns.
- **No secret/token logging:** The Worker never logs `GROQ_API_KEY`, Firebase ID tokens, or learner transcripts.
- **No server-side conversation retention by Lexivora:** The Worker is stateless and does not persist transcripts or API keys in a database.
- **Rate limiting caveat:** `InMemoryRateLimiter` limits abuse per Cloudflare Worker isolate and is suitable for a free-tier demo/MVP. It is not a global billing firewall across edge locations; upgrade to Durable Objects or Cloudflare KV/Rate Limiting before funding a paid API plan.
- **Honest limitations:** AI analyzes text transcripts only and never claims phoneme-level pronunciation, accent, word stress, or intonation scoring.

