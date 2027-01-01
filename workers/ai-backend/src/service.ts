import { type TokenVerifier } from './auth.ts';
import { type RateLimiter } from './rateLimit.ts';
import {
  BackendError,
  type AIProvider,
  type CompleteRoleplayResponse,
  type ContinueRoleplayResponse,
  type EvaluateSpeakingResponse,
  type StartRoleplayResponse,
} from './types.ts';
import {
  validateCompleteRoleplayRequest,
  validateContinueRoleplayRequest,
  validateEvaluateSpeakingRequest,
  validateStartRoleplayRequest,
} from './validation.ts';

/**
 * Coordinates authentication, rate limiting, strict request validation, and
 * provider dispatch for all four planned AI endpoints.
 */
export class AIBackendService {
  private readonly verifier: TokenVerifier;
  private readonly rateLimiter: RateLimiter;
  private readonly provider: AIProvider;

  constructor(options: {
    verifier: TokenVerifier;
    rateLimiter: RateLimiter;
    provider: AIProvider;
  }) {
    this.verifier = options.verifier;
    this.rateLimiter = options.rateLimiter;
    this.provider = options.provider;
  }

  async handleEvaluateSpeakingResponse(
    authHeader: string | null,
    rawBody: unknown,
  ): Promise<EvaluateSpeakingResponse> {
    const user = await this.verifier.verifyBearerToken(authHeader);
    this.rateLimiter.assertAllowed(user.uid);
    const request = validateEvaluateSpeakingRequest(rawBody);
    return this.provider.evaluateSpeakingResponse(request, user);
  }

  async handleStartRoleplaySession(
    authHeader: string | null,
    rawBody: unknown,
  ): Promise<StartRoleplayResponse> {
    const user = await this.verifier.verifyBearerToken(authHeader);
    this.rateLimiter.assertAllowed(user.uid);
    const request = validateStartRoleplayRequest(rawBody);
    return this.provider.startRoleplaySession(request, user);
  }

  async handleContinueRoleplaySession(
    authHeader: string | null,
    rawBody: unknown,
  ): Promise<ContinueRoleplayResponse> {
    const user = await this.verifier.verifyBearerToken(authHeader);
    this.rateLimiter.assertAllowed(user.uid);
    const request = validateContinueRoleplayRequest(rawBody);
    return this.provider.continueRoleplaySession(request, user);
  }

  async handleCompleteRoleplaySession(
    authHeader: string | null,
    rawBody: unknown,
  ): Promise<CompleteRoleplayResponse> {
    const user = await this.verifier.verifyBearerToken(authHeader);
    this.rateLimiter.assertAllowed(user.uid);
    const request = validateCompleteRoleplayRequest(rawBody);
    return this.provider.completeRoleplaySession(request, user);
  }

  healthPayload() {
    return {
      status: 'ok',
      aiEnabled: this.provider.isEnabled,
      provider: this.provider.name,
    };
  }

  static normalizeError(error: unknown): {
    status: number;
    retryAfterSeconds?: number;
    body: { error: { code: string; message: string } };
  } {
    if (error instanceof BackendError) {
      return {
        status: error.status,
        retryAfterSeconds: error.retryAfterSeconds,
        body: {
          error: {
            code: error.code,
            message: error.message,
          },
        },
      };
    }

    return {
      status: 500,
      body: {
        error: {
          code: 'INTERNAL_ERROR',
          message: 'An unexpected backend error occurred.',
        },
      },
    };
  }
}

