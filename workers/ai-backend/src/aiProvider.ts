import {
  BackendError,
  LIMITATIONS_NOTICE,
  type AIConfig,
  type AIProvider,
  type CompleteRoleplayRequest,
  type CompleteRoleplayResponse,
  type ContinueRoleplayRequest,
  type ContinueRoleplayResponse,
  type EvaluateSpeakingRequest,
  type EvaluateSpeakingResponse,
  type StartRoleplayRequest,
  type StartRoleplayResponse,
  type VerifiedAuthUser,
} from './types.ts';

export const AI_DISABLED_MESSAGE =
  'AI feedback and roleplay are currently disabled. Offline speaking practice ' +
  'remains fully available.';

/**
 * Default zero-budget provider returned whenever `AI_ENABLED !== "true"`.
 * Never makes external network requests and never fabricates AI feedback.
 */
export class DisabledAIProvider implements AIProvider {
  readonly name = 'disabled';
  readonly isEnabled = false;

  async evaluateSpeakingResponse(): Promise<EvaluateSpeakingResponse> {
    throw new BackendError('AI_DISABLED', AI_DISABLED_MESSAGE, 503);
  }

  async startRoleplaySession(): Promise<StartRoleplayResponse> {
    throw new BackendError('AI_DISABLED', AI_DISABLED_MESSAGE, 503);
  }

  async continueRoleplaySession(): Promise<ContinueRoleplayResponse> {
    throw new BackendError('AI_DISABLED', AI_DISABLED_MESSAGE, 503);
  }

  async completeRoleplaySession(): Promise<CompleteRoleplayResponse> {
    throw new BackendError('AI_DISABLED', AI_DISABLED_MESSAGE, 503);
  }
}

/**
 * Future OpenAI Responses API adapter.
 *
 * IMPORTANT: Never instantiated or invoked while `AI_ENABLED` is `false`.
 * Keeps the API key strictly server-side in Cloudflare Worker secrets
 * (`wrangler secret put OPENAI_API_KEY`).
 */
export class OpenAIProvider implements AIProvider {
  readonly name = 'openai';
  readonly isEnabled = true;

  private readonly config: AIConfig;
  private readonly apiKey: string;

  constructor(config: AIConfig, apiKey: string) {
    if (!config.aiEnabled) {
      throw new BackendError('AI_DISABLED', AI_DISABLED_MESSAGE, 503);
    }
    if (!apiKey || apiKey.trim().length === 0) {
      throw new BackendError(
        'AI_NOT_CONFIGURED',
        'AI provider credentials are not configured on the backend.',
        503,
      );
    }
    this.config = config;
    this.apiKey = apiKey.trim();
  }

  async evaluateSpeakingResponse(
    _request: EvaluateSpeakingRequest,
    _user: VerifiedAuthUser,
  ): Promise<EvaluateSpeakingResponse> {
    void this.config;
    void this.apiKey;
    void LIMITATIONS_NOTICE;
    throw new BackendError(
      'AI_NOT_CONFIGURED',
      'OpenAI Responses API execution is intentionally deferred until funded ' +
        'API usage is enabled.',
      503,
    );
  }

  async startRoleplaySession(
    _request: StartRoleplayRequest,
    _user: VerifiedAuthUser,
  ): Promise<StartRoleplayResponse> {
    throw new BackendError(
      'AI_NOT_CONFIGURED',
      'OpenAI roleplay execution is intentionally deferred until funded API ' +
        'usage is enabled.',
      503,
    );
  }

  async continueRoleplaySession(
    _request: ContinueRoleplayRequest,
    _user: VerifiedAuthUser,
  ): Promise<ContinueRoleplayResponse> {
    throw new BackendError(
      'AI_NOT_CONFIGURED',
      'OpenAI roleplay execution is intentionally deferred until funded API ' +
        'usage is enabled.',
      503,
    );
  }

  async completeRoleplaySession(
    _request: CompleteRoleplayRequest,
    _user: VerifiedAuthUser,
  ): Promise<CompleteRoleplayResponse> {
    throw new BackendError(
      'AI_NOT_CONFIGURED',
      'OpenAI roleplay execution is intentionally deferred until funded API ' +
        'usage is enabled.',
      503,
    );
  }
}

/**
 * Server-side Groq Chat Completions adapter keeping `GROQ_API_KEY` strictly in
 * Cloudflare Worker secrets (`wrangler secret put GROQ_API_KEY`).
 *
 * Only instantiated when `AI_ENABLED === "true"` and `AI_PROVIDER === "groq"`.
 * Never logs or exposes API keys, tokens, transcripts, or raw upstream errors.
 */
export class GroqProvider implements AIProvider {
  readonly name = 'groq';
  readonly isEnabled = true;

  private static readonly endpointUrl = 'https://api.groq.com/openai/v1/chat/completions';
  private static readonly timeoutMs = 20_000;
  private readonly model: string;
  private readonly apiKey: string;
  private readonly fetchImpl?: typeof fetch;

  constructor(config: AIConfig, apiKey: string, fetchImpl?: typeof fetch) {
    if (!config.aiEnabled) {
      throw new BackendError('AI_DISABLED', AI_DISABLED_MESSAGE, 503);
    }
    if (!apiKey || apiKey.trim().length === 0) {
      throw new BackendError(
        'AI_NOT_CONFIGURED',
        'AI service credentials are not configured on the backend.',
        503,
      );
    }
    this.model = config.groqModel;
    this.apiKey = apiKey.trim();
    this.fetchImpl = fetchImpl;
  }

  private static nonEmptyString(value: unknown): string | null {
    if (typeof value !== 'string') return null;
    const trimmed = value.trim();
    return trimmed.length > 0 ? trimmed : null;
  }

  private static stringList(value: unknown): string[] {
    if (!Array.isArray(value)) return [];
    return value
      .filter((item): item is string => typeof item === 'string')
      .map((item) => item.trim())
      .filter((item) => item.length > 0)
      .slice(0, 8);
  }

  private static parseJsonObject(raw: string): Record<string, unknown> | null {
    let candidate = raw.trim();
    if (candidate.startsWith('```')) {
      const firstNewline = candidate.indexOf('\n');
      if (firstNewline !== -1) {
        candidate = candidate.slice(firstNewline + 1);
      }
      if (candidate.endsWith('```')) {
        candidate = candidate.slice(0, -3);
      }
      candidate = candidate.trim();
    }
    try {
      const parsed = JSON.parse(candidate) as unknown;
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return null;
      }
      return parsed as Record<string, unknown>;
    } catch {
      return null;
    }
  }

  private async chatJson(
    messages: Array<{ role: 'system' | 'user'; content: string }>,
    maxTokens: number,
    temperature: number,
  ): Promise<Record<string, unknown>> {
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), GroqProvider.timeoutMs);
    let response: Response;
    const isReasoningModel = this.model.startsWith('openai/gpt-oss');
    const requestPayload: Record<string, unknown> = {
      model: this.model,
      messages,
      max_completion_tokens: isReasoningModel ? Math.max(maxTokens, 1024) : maxTokens,
      temperature,
      response_format: { type: 'json_object' },
      ...(isReasoningModel ? { reasoning_effort: 'low' } : {}),
    };
    try {
      const requestInit: RequestInit = {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          authorization: `Bearer ${this.apiKey}`,
        },
        body: JSON.stringify(requestPayload),
        signal: controller.signal,
      };
      const customFetch = this.fetchImpl;
      response = customFetch
        ? await customFetch(GroqProvider.endpointUrl, requestInit)
        : await fetch(GroqProvider.endpointUrl, requestInit);
    } catch (error) {
      const isAbort = error instanceof Error && error.name === 'AbortError';
      console.error(
        JSON.stringify({
          event: 'groq_fetch_error',
          model: this.model,
          aborted: isAbort,
          errorName: error instanceof Error ? error.name : 'unknown',
        }),
      );
      throw new BackendError(
        'INTERNAL_ERROR',
        isAbort
          ? 'The AI service took too long to respond. Please retry shortly.'
          : 'Could not reach the AI service right now. Please retry shortly.',
        502,
      );
    } finally {
      clearTimeout(timeoutId);
    }

    if (response.status === 429) {
      const rawRetry = response.headers.get('retry-after');
      const parsedRetry = rawRetry ? Number.parseInt(rawRetry, 10) : Number.NaN;
      const retryAfterSeconds =
        Number.isFinite(parsedRetry) && parsedRetry > 0 ? Math.min(parsedRetry, 120) : undefined;
      const waitHint = retryAfterSeconds ? ` Please wait about ${retryAfterSeconds}s and retry.` : '';
      throw new BackendError(
        'RATE_LIMITED',
        `AI usage limit reached for now.${waitHint} Offline practice remains available.`,
        429,
        retryAfterSeconds,
      );
    }
    if (response.status === 401 || response.status === 403) {
      console.error(
        JSON.stringify({
          event: 'groq_auth_error',
          status: response.status,
          model: this.model,
        }),
      );
      throw new BackendError(
        'AI_NOT_CONFIGURED',
        'AI service is temporarily unavailable. Offline practice remains available.',
        503,
      );
    }
    if (!response.ok) {
      let errorCode = 'unknown';
      let errorType = 'unknown';
      try {
        const errBody = (await response.json()) as {
          error?: { code?: unknown; type?: unknown };
        };
        if (typeof errBody?.error?.code === 'string') {
          errorCode = errBody.error.code.slice(0, 64);
        }
        if (typeof errBody?.error?.type === 'string') {
          errorType = errBody.error.type.slice(0, 64);
        }
      } catch {
        // Ignore unreadable error bodies; never log raw body or secrets.
      }
      console.error(
        JSON.stringify({
          event: 'groq_upstream_error',
          status: response.status,
          errorCode,
          errorType,
          model: this.model,
        }),
      );
      const isModelIssue =
        errorCode === 'model_decommissioned' ||
        errorCode === 'model_not_found' ||
        response.status === 404;
      throw new BackendError(
        isModelIssue ? 'AI_NOT_CONFIGURED' : 'INTERNAL_ERROR',
        isModelIssue
          ? 'The configured AI model is unavailable. Please update the backend model setting.'
          : 'The AI service could not complete the request. Please retry shortly.',
        isModelIssue ? 503 : 502,
      );
    }

    let envelope: { choices?: Array<{ message?: { content?: unknown } }> };
    try {
      envelope = (await response.json()) as {
        choices?: Array<{ message?: { content?: unknown } }>;
      };
    } catch {
      throw new BackendError(
        'INTERNAL_ERROR',
        'Received an invalid response from the AI service.',
        502,
      );
    }

    const content = envelope.choices?.[0]?.message?.content;
    if (typeof content !== 'string' || content.trim().length === 0) {
      throw new BackendError(
        'INTERNAL_ERROR',
        'Received an empty response from the AI service.',
        502,
      );
    }
    const parsed = GroqProvider.parseJsonObject(content);
    if (!parsed) {
      throw new BackendError(
        'INTERNAL_ERROR',
        'Received an unexpected format from the AI service.',
        502,
      );
    }
    return parsed;
  }

  async evaluateSpeakingResponse(
    request: EvaluateSpeakingRequest,
    _user: VerifiedAuthUser,
  ): Promise<EvaluateSpeakingResponse> {
    const data = await this.chatJson(
      [
        {
          role: 'system',
          content:
            'You are Lexivora, a supportive English communication coach. Analyze ONLY ' +
            'the text transcript. Never claim phoneme, accent, stress, or intonation ' +
            'scoring. Return ONLY JSON: {"grammarNotes":["string"],"vocabularyNotes":["string"],' +
            '"sentenceStructure":"string","relevance":"string","clarity":"string",' +
            '"improvedAnswer":"string","learningSuggestions":["string"]}.',
        },
        {
          role: 'user',
          content:
            `Level: ${request.level}\nMode: ${request.mode}\n` +
            `Prompt: ${request.promptText}\nTranscript: ${request.transcript}`,
        },
      ],
      700,
      0.3,
    );
    const sentenceStructure = GroqProvider.nonEmptyString(data.sentenceStructure);
    const relevance = GroqProvider.nonEmptyString(data.relevance);
    const clarity = GroqProvider.nonEmptyString(data.clarity);
    const improvedAnswer = GroqProvider.nonEmptyString(data.improvedAnswer);
    if (!sentenceStructure || !relevance || !clarity || !improvedAnswer) {
      throw new BackendError(
        'INTERNAL_ERROR',
        'Received incomplete AI feedback. Please retry.',
        502,
      );
    }
    return {
      attemptId: request.attemptId,
      grammarNotes: GroqProvider.stringList(data.grammarNotes),
      vocabularyNotes: GroqProvider.stringList(data.vocabularyNotes),
      sentenceStructure,
      relevance,
      clarity,
      improvedAnswer,
      learningSuggestions: GroqProvider.stringList(data.learningSuggestions),
      limitationsNotice: LIMITATIONS_NOTICE,
    };
  }

  async startRoleplaySession(
    request: StartRoleplayRequest,
    _user: VerifiedAuthUser,
  ): Promise<StartRoleplayResponse> {
    const data = await this.chatJson(
      [
        {
          role: 'system',
          content:
            'Start a realistic English roleplay conversation partner turn (1–2 sentences ending ' +
            'with a clear question). Return ONLY JSON: ' +
            '{"openingMessage":"string","objective":"string","suggestedPrompts":["string"]}.',
        },
        {
          role: 'user',
          content:
            `Scenario: ${request.scenario}\nLevel: ${request.level}` +
            `${request.goal ? `\nGoal: ${request.goal}` : ''}`,
        },
      ],
      350,
      0.6,
    );
    const openingMessage = GroqProvider.nonEmptyString(data.openingMessage);
    const objective = GroqProvider.nonEmptyString(data.objective);
    if (!openingMessage || !objective) {
      throw new BackendError(
        'INTERNAL_ERROR',
        'Could not start the AI conversation right now. Please retry.',
        502,
      );
    }
    return {
      sessionId: crypto.randomUUID(),
      scenario: request.scenario,
      openingMessage,
      objective,
      suggestedPrompts: GroqProvider.stringList(data.suggestedPrompts),
      maxTurns: 6,
    };
  }

  async continueRoleplaySession(
    request: ContinueRoleplayRequest,
    _user: VerifiedAuthUser,
  ): Promise<ContinueRoleplayResponse> {
    const historyText = request.history
      .map((turn) => `${turn.role === 'assistant' ? 'Partner' : 'Learner'}: ${turn.text}`)
      .join('\n');
    const data = await this.chatJson(
      [
        {
          role: 'system',
          content:
            'Reply contextually as the roleplay partner referencing the learner text, and give ' +
            'one short text-based quickTip (no phoneme, stress, or intonation claims). ' +
            'Return ONLY JSON: {"assistantMessage":"string","quickTip":"string"}.',
        },
        {
          role: 'user',
          content:
            `Scenario: ${request.scenario}\nLevel: ${request.level}\n` +
            `History:\n${historyText || '(No prior turns)'}\nLearner: ${request.userTranscript}`,
        },
      ],
      400,
      0.6,
    );
    const assistantMessage = GroqProvider.nonEmptyString(data.assistantMessage);
    const quickTip = GroqProvider.nonEmptyString(data.quickTip);
    if (!assistantMessage || !quickTip) {
      throw new BackendError(
        'INTERNAL_ERROR',
        'Received an incomplete reply from the AI partner. Please retry.',
        502,
      );
    }
    const turnIndex = request.history.filter((t) => t.role === 'user').length + 1;
    const remainingTurns = Math.max(0, request.maxTurns - turnIndex);
    return {
      sessionId: request.sessionId,
      assistantMessage,
      quickTip,
      turnIndex,
      isComplete: remainingTurns === 0,
      remainingTurns,
    };
  }

  async completeRoleplaySession(
    request: CompleteRoleplayRequest,
    _user: VerifiedAuthUser,
  ): Promise<CompleteRoleplayResponse> {
    const transcript = request.history
      .map((turn) => `${turn.role === 'assistant' ? 'Partner' : 'Learner'}: ${turn.text}`)
      .join('\n');
    const data = await this.chatJson(
      [
        {
          role: 'system',
          content:
            'Summarize this completed English roleplay using text transcripts only. ' +
            'Never claim phoneme/stress/intonation scoring. Return ONLY JSON: ' +
            '{"summary":"string","strengths":["string"],"improvements":["string"],' +
            '"grammarFocus":["string"],"vocabularySuggestions":["string"],' +
            '"nextPracticeSuggestion":"string"}.',
        },
        {
          role: 'user',
          content: `Scenario: ${request.scenario}\nLevel: ${request.level}\nTranscript:\n${transcript}`,
        },
      ],
      700,
      0.4,
    );
    const summary = GroqProvider.nonEmptyString(data.summary);
    const nextPracticeSuggestion = GroqProvider.nonEmptyString(data.nextPracticeSuggestion);
    if (!summary || !nextPracticeSuggestion) {
      throw new BackendError(
        'INTERNAL_ERROR',
        'Could not generate the session summary right now. Please retry.',
        502,
      );
    }
    return {
      sessionId: request.sessionId,
      summary,
      strengths: GroqProvider.stringList(data.strengths),
      improvements: GroqProvider.stringList(data.improvements),
      grammarFocus: GroqProvider.stringList(data.grammarFocus),
      vocabularySuggestions: GroqProvider.stringList(data.vocabularySuggestions),
      nextPracticeSuggestion,
      limitationsNotice: LIMITATIONS_NOTICE,
    };
  }
}

export function createAIProvider(
  config: AIConfig,
  apiKeys?: string | { openAiApiKey?: string; groqApiKey?: string },
): AIProvider {
  if (!config.aiEnabled) {
    return new DisabledAIProvider();
  }
  const openAiKey = typeof apiKeys === 'string' ? apiKeys : apiKeys?.openAiApiKey;
  const groqKey = typeof apiKeys === 'string' ? undefined : apiKeys?.groqApiKey;
  if (config.aiProvider === 'groq') {
    return new GroqProvider(config, groqKey ?? '');
  }
  return new OpenAIProvider(config, openAiKey ?? '');
}

