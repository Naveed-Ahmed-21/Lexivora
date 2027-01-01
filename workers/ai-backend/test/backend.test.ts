import assert from 'node:assert/strict';
import test from 'node:test';

import {
  AI_DISABLED_MESSAGE,
  DisabledAIProvider,
  GroqProvider,
  OpenAIProvider,
  createAIProvider,
} from '../src/aiProvider.ts';
import { FirebaseJwtVerifier, type FirebaseJwk } from '../src/auth.ts';
import worker from '../src/index.ts';
import { InMemoryRateLimiter } from '../src/rateLimit.ts';
import { AIBackendService } from '../src/service.ts';
import { BackendError, loadAIConfig } from '../src/types.ts';
import {
  validateCompleteRoleplayRequest,
  validateContinueRoleplayRequest,
  validateEvaluateSpeakingRequest,
  validateStartRoleplayRequest,
} from '../src/validation.ts';

function toBase64Url(bytes: Uint8Array): string {
  let binary = '';
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function createSignedTestJwt(options: {
  projectId: string;
  uid: string;
  nowSeconds: number;
  expiresInSeconds?: number;
  kid?: string;
}): Promise<{ token: string; jwk: FirebaseJwk }> {
  const kid = options.kid ?? 'test-key-1';
  const keyPair = await crypto.subtle.generateKey(
    {
      name: 'RSASSA-PKCS1-v1_5',
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: 'SHA-256',
    },
    true,
    ['sign', 'verify'],
  );
  const publicJwk = (await crypto.subtle.exportKey('jwk', keyPair.publicKey)) as FirebaseJwk;
  publicJwk.kid = kid;

  const header = toBase64Url(new TextEncoder().encode(JSON.stringify({ alg: 'RS256', kid })));
  const payload = toBase64Url(
    new TextEncoder().encode(
      JSON.stringify({
        aud: options.projectId,
        iss: `https://securetoken.google.com/${options.projectId}`,
        sub: options.uid,
        email: 'learner@example.com',
        email_verified: true,
        iat: options.nowSeconds - 10,
        exp: options.nowSeconds + (options.expiresInSeconds ?? 3600),
      }),
    ),
  );
  const signingInput = new TextEncoder().encode(`${header}.${payload}`);
  const signature = new Uint8Array(
    await crypto.subtle.sign('RSASSA-PKCS1-v1_5', keyPair.privateKey, signingInput),
  );
  return {
    token: `${header}.${payload}.${toBase64Url(signature)}`,
    jwk: publicJwk,
  };
}

test('loadAIConfig defaults strictly to AI_ENABLED=false', () => {
  const config = loadAIConfig({});
  assert.equal(config.aiEnabled, false);
  assert.equal(config.hasOpenAiApiKey, false);
  assert.equal(config.rateLimitMaxRequests, 10);
  assert.equal(config.rateLimitWindowSeconds, 60);
});

test('request validators accept valid payloads and reject malformed payloads', () => {
  const evalReq = validateEvaluateSpeakingRequest({
    attemptId: 'sa_1',
    mode: 'conversation',
    promptText: 'Describe your goals.',
    transcript: 'I want to communicate clearly at work.',
    level: 'intermediate',
    meaningLanguage: 'ta',
  });
  assert.equal(evalReq.level, 'intermediate');
  assert.equal(evalReq.meaningLanguage, 'ta');

  assert.throws(
    () =>
      validateEvaluateSpeakingRequest({
        attemptId: '',
        mode: 'conversation',
        promptText: 'Hi',
        transcript: 'Hello',
        level: 'intermediate',
      }),
    BackendError,
  );
  assert.throws(
    () =>
      validateEvaluateSpeakingRequest({
        attemptId: 'sa_2',
        mode: 'unsupported_mode',
        promptText: 'Hi',
        transcript: 'Hello',
        level: 'intermediate',
      }),
    BackendError,
  );

  const startReq = validateStartRoleplayRequest({
    scenario: 'interview',
    level: 'advanced',
  });
  assert.equal(startReq.scenario, 'interview');

  const continueReq = validateContinueRoleplayRequest({
    sessionId: 'rp_1',
    scenario: 'meeting',
    level: 'intermediate',
    userTranscript: 'Let us review the timeline.',
    clientTurnId: 't_1',
    history: [{ role: 'assistant', text: 'What is our first agenda item?' }],
    maxTurns: 6,
  });
  assert.equal(continueReq.history.length, 1);

  assert.throws(
    () =>
      validateCompleteRoleplayRequest({
        sessionId: 'rp_1',
        scenario: 'everyday',
        level: 'beginner',
        history: [{ role: 'system', text: 'hack' }],
      }),
    BackendError,
  );
});

test('InMemoryRateLimiter blocks requests over quota and resets after window', () => {
  let now = 10_000;
  const limiter = new InMemoryRateLimiter({
    maxRequests: 2,
    windowSeconds: 10,
    nowMs: () => now,
  });

  limiter.assertAllowed('uid_1');
  limiter.assertAllowed('uid_1');
  assert.throws(() => limiter.assertAllowed('uid_1'), (error: unknown) => {
    return error instanceof BackendError && error.code === 'RATE_LIMITED';
  });

  now += 10_001;
  limiter.assertAllowed('uid_1');
});

test('FirebaseJwtVerifier verifies valid RS256 token and rejects expired/wrong audience', async () => {
  const nowSeconds = 1_800_000_000;
  const { token, jwk } = await createSignedTestJwt({
    projectId: 'lexivora-test',
    uid: 'user_123',
    nowSeconds,
  });

  const verifier = new FirebaseJwtVerifier({
    projectId: 'lexivora-test',
    fetchJwks: async () => [jwk],
    nowSeconds: () => nowSeconds,
  });

  const user = await verifier.verifyBearerToken(`Bearer ${token}`);
  assert.equal(user.uid, 'user_123');
  assert.equal(user.emailVerified, true);

  const wrongProjectVerifier = new FirebaseJwtVerifier({
    projectId: 'other-project',
    fetchJwks: async () => [jwk],
    nowSeconds: () => nowSeconds,
  });
  await assert.rejects(
    () => wrongProjectVerifier.verifyBearerToken(`Bearer ${token}`),
    BackendError,
  );

  const expiredVerifier = new FirebaseJwtVerifier({
    projectId: 'lexivora-test',
    fetchJwks: async () => [jwk],
    nowSeconds: () => nowSeconds + 7200,
  });
  await assert.rejects(
    () => expiredVerifier.verifyBearerToken(`Bearer ${token}`),
    BackendError,
  );
});

test('DisabledAIProvider returns AI_DISABLED without fake feedback on all 4 endpoints', async () => {
  const nowSeconds = 1_800_000_000;
  const { token, jwk } = await createSignedTestJwt({
    projectId: 'lexivora-test',
    uid: 'user_123',
    nowSeconds,
  });

  const service = new AIBackendService({
    verifier: new FirebaseJwtVerifier({
      projectId: 'lexivora-test',
      fetchJwks: async () => [jwk],
      nowSeconds: () => nowSeconds,
    }),
    rateLimiter: new InMemoryRateLimiter({ maxRequests: 10, windowSeconds: 60 }),
    provider: new DisabledAIProvider(),
  });

  const auth = `Bearer ${token}`;

  for (const call of [
    () =>
      service.handleEvaluateSpeakingResponse(auth, {
        attemptId: 'sa_1',
        mode: 'conversation',
        promptText: 'Say hello.',
        transcript: 'Hello everyone.',
        level: 'beginner',
      }),
    () =>
      service.handleStartRoleplaySession(auth, {
        scenario: 'everyday',
        level: 'beginner',
      }),
    () =>
      service.handleContinueRoleplaySession(auth, {
        sessionId: 'rp_1',
        scenario: 'everyday',
        level: 'beginner',
        userTranscript: 'Hi!',
        clientTurnId: 't_1',
      }),
    () =>
      service.handleCompleteRoleplaySession(auth, {
        sessionId: 'rp_1',
        scenario: 'everyday',
        level: 'beginner',
        history: [{ role: 'user', text: 'Hi!' }],
      }),
  ]) {
    await assert.rejects(call, (error: unknown) => {
      return (
        error instanceof BackendError &&
        error.code === 'AI_DISABLED' &&
        error.status === 503 &&
        error.message === AI_DISABLED_MESSAGE
      );
    });
  }
});

test('OpenAIProvider refuses activation when AI_ENABLED is false or key missing', () => {
  assert.equal(createAIProvider(loadAIConfig({ AI_ENABLED: 'false' })).name, 'disabled');
  assert.throws(
    () => new OpenAIProvider(loadAIConfig({ AI_ENABLED: 'false' }), 'sk-fake'),
    BackendError,
  );
  assert.throws(
    () => new OpenAIProvider(loadAIConfig({ AI_ENABLED: 'true' }), ''),
    BackendError,
  );
});

test('Worker health endpoint reports AI disabled and rejects invalid methods/routes', async () => {
  const health = await worker.fetch(
    new Request('https://example.workers.dev/health', { method: 'GET' }),
    { AI_ENABLED: 'false' },
  );
  assert.equal(health.status, 200);
  const body = (await health.json()) as { status: string; aiEnabled: boolean; provider: string };
  assert.equal(body.status, 'ok');
  assert.equal(body.aiEnabled, false);
  assert.equal(body.provider, 'disabled');

  const notFound = await worker.fetch(
    new Request('https://example.workers.dev/unknown', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: '{}',
    }),
    { AI_ENABLED: 'false' },
  );
  assert.equal(notFound.status, 404);

  const wrongMethod = await worker.fetch(
    new Request('https://example.workers.dev/evaluateSpeakingResponse', { method: 'GET' }),
    { AI_ENABLED: 'false' },
  );
  assert.equal(wrongMethod.status, 405);
});

test('GroqProvider refuses activation when disabled or secret missing', () => {
  assert.throws(
    () => new GroqProvider(loadAIConfig({ AI_ENABLED: 'false', AI_PROVIDER: 'groq' }), 'gsk_fake'),
    BackendError,
  );
  assert.throws(
    () => new GroqProvider(loadAIConfig({ AI_ENABLED: 'true', AI_PROVIDER: 'groq' }), ''),
    BackendError,
  );
  assert.equal(
    createAIProvider(loadAIConfig({ AI_ENABLED: 'true', AI_PROVIDER: 'groq' }), {
      groqApiKey: 'gsk_fake_key_1234',
    }).name,
    'groq',
  );
});

test('GroqProvider handles mocked success, markdown fences, 429 retry-after, 401 secret safety, and network errors', async () => {
  const secretKey = 'gsk_worker_secret_never_leak_7777';
  const user = { uid: 'user_123', emailVerified: true };
  const config = loadAIConfig({ AI_ENABLED: 'true', AI_PROVIDER: 'groq' });

  const mockJson = (payload: unknown) =>
    new Response(
      JSON.stringify({
        choices: [{ message: { content: '```json\n' + JSON.stringify(payload) + '\n```' } }],
      }),
      { status: 200, headers: { 'content-type': 'application/json' } },
    );

  const evalProvider = new GroqProvider(config, secretKey, async () =>
    mockJson({
      grammarNotes: ['Use past tense consistently.'],
      vocabularyNotes: ['Good phrasing.'],
      sentenceStructure: 'Clear structure.',
      relevance: 'On topic.',
      clarity: 'Easy to follow.',
      improvedAnswer: 'I improved our app navigation.',
      learningSuggestions: ['Add one concrete metric.'],
    }),
  );
  const evalResult = await evalProvider.evaluateSpeakingResponse(
    {
      attemptId: 'att_1',
      mode: 'interview_practice',
      promptText: 'Describe a bug you fixed.',
      transcript: 'I fix navigation loop yesterday.',
      level: 'intermediate',
    },
    user,
  );
  assert.equal(evalResult.attemptId, 'att_1');
  assert.equal(evalResult.improvedAnswer, 'I improved our app navigation.');

  const rateProvider = new GroqProvider(
    config,
    secretKey,
    async () => new Response('', { status: 429, headers: { 'retry-after': '15' } }),
  );
  await assert.rejects(
    () =>
      rateProvider.startRoleplaySession(
        { scenario: 'meeting', level: 'intermediate' },
        user,
      ),
    (err: unknown) =>
      err instanceof BackendError &&
      err.code === 'RATE_LIMITED' &&
      err.status === 429 &&
      err.retryAfterSeconds === 15,
  );

  const authFailProvider = new GroqProvider(
    config,
    secretKey,
    async () =>
      new Response(JSON.stringify({ error: `Invalid key ${secretKey}` }), { status: 401 }),
  );
  await assert.rejects(
    () =>
      authFailProvider.startRoleplaySession(
        { scenario: 'everyday', level: 'beginner' },
        user,
      ),
    (err: unknown) =>
      err instanceof BackendError &&
      err.status === 503 &&
      !err.message.includes(secretKey),
  );

  const netFailProvider = new GroqProvider(config, secretKey, async () => {
    throw new Error(`fetch failed with ${secretKey}`);
  });
  await assert.rejects(
    () =>
      netFailProvider.startRoleplaySession(
        { scenario: 'interview', level: 'advanced' },
        user,
      ),
    (err: unknown) =>
      err instanceof BackendError &&
      err.status === 502 &&
      !err.message.includes(secretKey),
  );

  // Issue A regression: retired model error returns safe 503 message without secret.
  const decommProvider = new GroqProvider(
    loadAIConfig({ AI_ENABLED: 'true', AI_PROVIDER: 'groq', GROQ_MODEL: 'llama-3.1-8b-instant' }),
    secretKey,
    async () =>
      new Response(
        JSON.stringify({
          error: {
            code: 'model_decommissioned',
            type: 'invalid_request_error',
            message: `Model retired (${secretKey})`,
          },
        }),
        { status: 400 },
      ),
  );
  await assert.rejects(
    () =>
      decommProvider.startRoleplaySession(
        { scenario: 'interview', level: 'intermediate' },
        user,
      ),
    (err: unknown) =>
      err instanceof BackendError &&
      err.code === 'AI_NOT_CONFIGURED' &&
      err.status === 503 &&
      err.message.includes('model') &&
      !err.message.includes(secretKey),
  );

  // Issue A regression: gpt-oss reasoning model uses max_completion_tokens + reasoning_effort.
  let sentPayload: Record<string, unknown> | undefined;
  const reasoningProvider = new GroqProvider(
    loadAIConfig({ AI_ENABLED: 'true', AI_PROVIDER: 'groq', GROQ_MODEL: 'openai/gpt-oss-20b' }),
    secretKey,
    async (_input, init) => {
      sentPayload = JSON.parse(String(init?.body ?? '{}')) as Record<string, unknown>;
      return mockJson({
        openingMessage: 'Welcome! Tell me about your latest project.',
        objective: 'Practice clear interview answers.',
        suggestedPrompts: ['Describe your role.'],
      });
    },
  );
  await reasoningProvider.startRoleplaySession(
    { scenario: 'interview', level: 'intermediate' },
    user,
  );
  assert.equal(sentPayload?.model, 'openai/gpt-oss-20b');
  assert.equal(sentPayload?.reasoning_effort, 'low');
  assert.equal(typeof sentPayload?.max_completion_tokens, 'number');
  assert.ok((sentPayload?.max_completion_tokens as number) >= 1024);
  assert.equal(sentPayload?.max_tokens, undefined);
});

test('Worker /health stays diagnostic when GROQ_API_KEY is missing and rejects empty summaries & oversized bodies', async () => {
  const health = await worker.fetch(
    new Request('https://example.workers.dev/health', { method: 'GET' }),
    { AI_ENABLED: 'true', AI_PROVIDER: 'groq', FIREBASE_PROJECT_ID: 'proj-1' },
  );
  assert.equal(health.status, 200);
  const body = (await health.json()) as {
    status: string;
    aiEnabled: boolean;
    configured: boolean;
    provider: string;
    authConfigured: boolean;
  };
  assert.equal(body.status, 'ok');
  assert.equal(body.aiEnabled, false);
  assert.equal(body.configured, false);
  assert.equal(body.provider, 'disabled');
  assert.equal(body.authConfigured, true);

  assert.throws(
    () =>
      validateCompleteRoleplayRequest({
        sessionId: 'rp_empty',
        scenario: 'everyday',
        level: 'beginner',
        history: [{ role: 'assistant', text: 'Hello!' }],
      }),
    BackendError,
  );

  const oversized = await worker.fetch(
    new Request('https://example.workers.dev/startRoleplaySession', {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'content-length': '99999',
      },
      body: '{}',
    }),
    { AI_ENABLED: 'false' },
  );
  assert.equal(oversized.status, 413);
});

