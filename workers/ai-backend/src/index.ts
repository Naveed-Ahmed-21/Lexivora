import { createAIProvider } from './aiProvider.ts';
import { FirebaseJwtVerifier } from './auth.ts';
import { InMemoryRateLimiter } from './rateLimit.ts';
import { AIBackendService } from './service.ts';
import { BackendError, loadAIConfig, type Env } from './types.ts';

function securityHeaders(
  origin: string | null,
  allowedOrigins: string[],
  retryAfterSeconds?: number,
): HeadersInit {
  const headers: Record<string, string> = {
    'content-type': 'application/json; charset=utf-8',
    'x-content-type-options': 'nosniff',
    'referrer-policy': 'no-referrer',
    'cache-control': 'no-store',
  };
  if (retryAfterSeconds !== undefined && retryAfterSeconds > 0) {
    headers['retry-after'] = String(retryAfterSeconds);
  }
  if (origin && allowedOrigins.includes(origin)) {
    headers['access-control-allow-origin'] = origin;
    headers['access-control-allow-headers'] = 'authorization, content-type';
    headers['access-control-allow-methods'] = 'GET, POST, OPTIONS';
  }
  return headers;
}

function jsonResponse(
  status: number,
  body: unknown,
  origin: string | null,
  allowedOrigins: string[],
  retryAfterSeconds?: number,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: securityHeaders(origin, allowedOrigins, retryAfterSeconds),
  });
}

async function parseJsonBody(request: Request): Promise<unknown> {
  const contentType = request.headers.get('content-type') ?? '';
  if (!contentType.toLowerCase().includes('application/json')) {
    throw new BackendError('INVALID_REQUEST', 'Content-Type must be application/json.', 415);
  }
  const declaredLength = request.headers.get('content-length');
  if (declaredLength !== null) {
    const parsedLength = Number.parseInt(declaredLength, 10);
    if (Number.isFinite(parsedLength) && parsedLength > 32768) {
      throw new BackendError('INVALID_REQUEST', 'Request payload exceeds maximum size.', 413);
    }
  }
  const text = await request.text();
  if (text.length > 32768) {
    throw new BackendError('INVALID_REQUEST', 'Request payload exceeds maximum size.', 413);
  }
  try {
    return JSON.parse(text);
  } catch {
    throw new BackendError('INVALID_REQUEST', 'Request body contains invalid JSON.', 400);
  }
}

let cachedRateLimiter: InMemoryRateLimiter | null = null;
let cachedLimiterKey = '';

function getRateLimiter(maxRequests: number, windowSeconds: number): InMemoryRateLimiter {
  const key = `${maxRequests}:${windowSeconds}`;
  if (!cachedRateLimiter || cachedLimiterKey !== key) {
    cachedRateLimiter = new InMemoryRateLimiter({ maxRequests, windowSeconds });
    cachedLimiterKey = key;
  }
  return cachedRateLimiter;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const config = loadAIConfig(env);
    const origin = request.headers.get('origin');
    const url = new URL(request.url);

    if (request.method === 'OPTIONS') {
      return new Response(null, {
        status: 204,
        headers: securityHeaders(origin, config.allowedOrigins),
      });
    }

    try {
      if (url.pathname === '/health') {
        if (request.method !== 'GET') {
          throw new BackendError('METHOD_NOT_ALLOWED', 'Use GET for /health.', 405);
        }
        const hasKey =
          config.aiProvider === 'groq' ? config.hasGroqApiKey : config.hasOpenAiApiKey;
        const active = config.aiEnabled && hasKey;
        return jsonResponse(
          200,
          {
            status: 'ok',
            aiEnabled: active,
            configured: config.aiEnabled && hasKey,
            provider: active ? config.aiProvider : 'disabled',
            model: config.aiProvider === 'groq' ? config.groqModel : config.openaiModel,
            authConfigured: config.firebaseProjectId.length > 0,
          },
          origin,
          config.allowedOrigins,
        );
      }

      if (request.method !== 'POST') {
        throw new BackendError('METHOD_NOT_ALLOWED', 'Use POST for AI endpoints.', 405);
      }

      const verifier = new FirebaseJwtVerifier({ projectId: config.firebaseProjectId });
      const rateLimiter = getRateLimiter(
        config.rateLimitMaxRequests,
        config.rateLimitWindowSeconds,
      );
      const provider = createAIProvider(config, {
        openAiApiKey: env.OPENAI_API_KEY,
        groqApiKey: env.GROQ_API_KEY,
      });
      const service = new AIBackendService({ verifier, rateLimiter, provider });

      const authHeader = request.headers.get('authorization');
      const body = await parseJsonBody(request);

      switch (url.pathname) {
        case '/evaluateSpeakingResponse':
          return jsonResponse(
            200,
            await service.handleEvaluateSpeakingResponse(authHeader, body),
            origin,
            config.allowedOrigins,
          );
        case '/startRoleplaySession':
          return jsonResponse(
            200,
            await service.handleStartRoleplaySession(authHeader, body),
            origin,
            config.allowedOrigins,
          );
        case '/continueRoleplaySession':
          return jsonResponse(
            200,
            await service.handleContinueRoleplaySession(authHeader, body),
            origin,
            config.allowedOrigins,
          );
        case '/completeRoleplaySession':
          return jsonResponse(
            200,
            await service.handleCompleteRoleplaySession(authHeader, body),
            origin,
            config.allowedOrigins,
          );
        default:
          throw new BackendError('NOT_FOUND', 'Endpoint not found.', 404);
      }
    } catch (error) {
      const normalized = AIBackendService.normalizeError(error);
      return jsonResponse(
        normalized.status,
        normalized.body,
        origin,
        config.allowedOrigins,
        normalized.retryAfterSeconds,
      );
    }
  },
};

