export type LearningLevel = 'beginner' | 'intermediate' | 'advanced';

export type SpeakingMode =
  | 'word_pronunciation'
  | 'sentence_speaking'
  | 'conversation'
  | 'daily_conversation'
  | 'interview_practice'
  | 'meeting_practice'
  | 'one_minute_speaking';

export type RoleplayScenario = 'interview' | 'meeting' | 'everyday';

export type MeaningLanguage = 'en' | 'hi' | 'ta';

export interface Env {
  AI_ENABLED?: string;
  AI_PROVIDER?: string;
  FIREBASE_PROJECT_ID?: string;
  ALLOWED_ORIGINS?: string;
  OPENAI_MODEL?: string;
  OPENAI_API_KEY?: string;
  GROQ_MODEL?: string;
  GROQ_API_KEY?: string;
  RATE_LIMIT_MAX_REQUESTS?: string;
  RATE_LIMIT_WINDOW_SECONDS?: string;
}

export interface AIConfig {
  aiEnabled: boolean;
  aiProvider: 'openai' | 'groq';
  firebaseProjectId: string;
  openaiModel: string;
  groqModel: string;
  hasOpenAiApiKey: boolean;
  hasGroqApiKey: boolean;
  rateLimitMaxRequests: number;
  rateLimitWindowSeconds: number;
  allowedOrigins: string[];
}

export function loadAIConfig(env: Env): AIConfig {
  const aiEnabled = (env.AI_ENABLED ?? 'false').trim().toLowerCase() === 'true';
  const rawProvider = (env.AI_PROVIDER ?? 'groq').trim().toLowerCase();
  const aiProvider: 'openai' | 'groq' = rawProvider === 'openai' ? 'openai' : 'groq';
  const firebaseProjectId = (env.FIREBASE_PROJECT_ID ?? '').trim();
  const openaiModel = (env.OPENAI_MODEL ?? 'gpt-4o-mini').trim() || 'gpt-4o-mini';
  const groqModel = (env.GROQ_MODEL ?? 'openai/gpt-oss-20b').trim() || 'openai/gpt-oss-20b';
  const hasOpenAiApiKey = Boolean(env.OPENAI_API_KEY && env.OPENAI_API_KEY.trim().length > 0);
  const hasGroqApiKey = Boolean(env.GROQ_API_KEY && env.GROQ_API_KEY.trim().length > 0);
  const rawMax = Number.parseInt(env.RATE_LIMIT_MAX_REQUESTS ?? '10', 10);
  const rawWindow = Number.parseInt(env.RATE_LIMIT_WINDOW_SECONDS ?? '60', 10);
  const allowedOrigins = (env.ALLOWED_ORIGINS ?? '')
    .split(',')
    .map((origin) => origin.trim())
    .filter((origin) => origin.length > 0);

  return {
    aiEnabled,
    aiProvider,
    firebaseProjectId,
    openaiModel,
    groqModel,
    hasOpenAiApiKey,
    hasGroqApiKey,
    rateLimitMaxRequests: Number.isFinite(rawMax) && rawMax > 0 ? Math.min(rawMax, 100) : 10,
    rateLimitWindowSeconds:
      Number.isFinite(rawWindow) && rawWindow > 0 ? Math.min(rawWindow, 3600) : 60,
    allowedOrigins,
  };
}

export interface VerifiedAuthUser {
  uid: string;
  email?: string;
  emailVerified: boolean;
}

export interface EvaluateSpeakingRequest {
  attemptId: string;
  mode: SpeakingMode;
  promptText: string;
  transcript: string;
  level: LearningLevel;
  meaningLanguage?: MeaningLanguage;
}

export interface EvaluateSpeakingResponse {
  attemptId: string;
  grammarNotes: string[];
  vocabularyNotes: string[];
  sentenceStructure: string;
  relevance: string;
  clarity: string;
  improvedAnswer: string;
  learningSuggestions: string[];
  limitationsNotice: string;
}

export interface StartRoleplayRequest {
  scenario: RoleplayScenario;
  level: LearningLevel;
  goal?: string;
  roleContext?: string;
}

export interface StartRoleplayResponse {
  sessionId: string;
  scenario: RoleplayScenario;
  openingMessage: string;
  objective: string;
  suggestedPrompts: string[];
  maxTurns: number;
}

export interface RoleplayTurn {
  role: 'user' | 'assistant';
  text: string;
}

export interface ContinueRoleplayRequest {
  sessionId: string;
  scenario: RoleplayScenario;
  level: LearningLevel;
  userTranscript: string;
  clientTurnId: string;
  history: RoleplayTurn[];
  maxTurns: number;
}

export interface ContinueRoleplayResponse {
  sessionId: string;
  assistantMessage: string;
  quickTip: string;
  turnIndex: number;
  isComplete: boolean;
  remainingTurns: number;
}

export interface CompleteRoleplayRequest {
  sessionId: string;
  scenario: RoleplayScenario;
  level: LearningLevel;
  history: RoleplayTurn[];
}

export interface CompleteRoleplayResponse {
  sessionId: string;
  summary: string;
  strengths: string[];
  improvements: string[];
  grammarFocus: string[];
  vocabularySuggestions: string[];
  nextPracticeSuggestion: string;
  limitationsNotice: string;
}

export type BackendErrorCode =
  | 'AI_DISABLED'
  | 'AI_NOT_CONFIGURED'
  | 'UNAUTHORIZED'
  | 'INVALID_REQUEST'
  | 'RATE_LIMITED'
  | 'NOT_FOUND'
  | 'METHOD_NOT_ALLOWED'
  | 'INTERNAL_ERROR';

export interface BackendErrorResponse {
  error: {
    code: BackendErrorCode;
    message: string;
  };
}

export class BackendError extends Error {
  readonly code: BackendErrorCode;
  readonly status: number;
  readonly retryAfterSeconds?: number;

  constructor(
    code: BackendErrorCode,
    message: string,
    status: number,
    retryAfterSeconds?: number,
  ) {
    super(message);
    this.name = 'BackendError';
    this.code = code;
    this.status = status;
    this.retryAfterSeconds = retryAfterSeconds;
  }
}

export const LIMITATIONS_NOTICE =
  'AI feedback analyzes text transcripts only. It does not evaluate ' +
  'phoneme-level pronunciation, accent, word stress, or intonation.';

/**
 * Provider abstraction keeping the backend decoupled from any specific AI vendor.
 */
export interface AIProvider {
  readonly name: string;
  readonly isEnabled: boolean;

  evaluateSpeakingResponse(
    request: EvaluateSpeakingRequest,
    user: VerifiedAuthUser,
  ): Promise<EvaluateSpeakingResponse>;

  startRoleplaySession(
    request: StartRoleplayRequest,
    user: VerifiedAuthUser,
  ): Promise<StartRoleplayResponse>;

  continueRoleplaySession(
    request: ContinueRoleplayRequest,
    user: VerifiedAuthUser,
  ): Promise<ContinueRoleplayResponse>;

  completeRoleplaySession(
    request: CompleteRoleplayRequest,
    user: VerifiedAuthUser,
  ): Promise<CompleteRoleplayResponse>;
}

