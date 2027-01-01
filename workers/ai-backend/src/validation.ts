import {
  BackendError,
  type CompleteRoleplayRequest,
  type ContinueRoleplayRequest,
  type EvaluateSpeakingRequest,
  type LearningLevel,
  type MeaningLanguage,
  type RoleplayScenario,
  type RoleplayTurn,
  type SpeakingMode,
  type StartRoleplayRequest,
} from './types.ts';

const VALID_LEVELS = new Set<LearningLevel>(['beginner', 'intermediate', 'advanced']);
const VALID_SCENARIOS = new Set<RoleplayScenario>(['interview', 'meeting', 'everyday']);
const VALID_MEANING_LANGUAGES = new Set<MeaningLanguage>(['en', 'hi', 'ta']);
const VALID_SPEAKING_MODES = new Set<SpeakingMode>([
  'word_pronunciation',
  'sentence_speaking',
  'conversation',
  'daily_conversation',
  'interview_practice',
  'meeting_practice',
  'one_minute_speaking',
]);

function assertObject(raw: unknown): Record<string, unknown> {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) {
    throw new BackendError('INVALID_REQUEST', 'Request body must be a JSON object.', 400);
  }
  return raw as Record<string, unknown>;
}

function requireString(
  obj: Record<string, unknown>,
  field: string,
  maxLength: number,
  allowEmpty = false,
): string {
  const value = obj[field];
  if (typeof value !== 'string') {
    throw new BackendError('INVALID_REQUEST', `Field "${field}" must be a string.`, 400);
  }
  const trimmed = value.trim();
  if (!allowEmpty && trimmed.length === 0) {
    throw new BackendError('INVALID_REQUEST', `Field "${field}" cannot be empty.`, 400);
  }
  if (trimmed.length > maxLength) {
    throw new BackendError(
      'INVALID_REQUEST',
      `Field "${field}" exceeds maximum length of ${maxLength} characters.`,
      400,
    );
  }
  return trimmed;
}

function optionalString(
  obj: Record<string, unknown>,
  field: string,
  maxLength: number,
): string | undefined {
  const value = obj[field];
  if (value === undefined || value === null) return undefined;
  if (typeof value !== 'string') {
    throw new BackendError('INVALID_REQUEST', `Field "${field}" must be a string.`, 400);
  }
  const trimmed = value.trim();
  if (trimmed.length === 0) return undefined;
  if (trimmed.length > maxLength) {
    throw new BackendError(
      'INVALID_REQUEST',
      `Field "${field}" exceeds maximum length of ${maxLength} characters.`,
      400,
    );
  }
  return trimmed;
}

function requireEnum<T extends string>(
  obj: Record<string, unknown>,
  field: string,
  allowed: Set<T>,
): T {
  const raw = requireString(obj, field, 64).toLowerCase() as T;
  if (!allowed.has(raw)) {
    throw new BackendError(
      'INVALID_REQUEST',
      `Field "${field}" has an unsupported value.`,
      400,
    );
  }
  return raw;
}

function parseHistory(raw: unknown, maxItems = 20): RoleplayTurn[] {
  if (!Array.isArray(raw)) {
    throw new BackendError('INVALID_REQUEST', 'Field "history" must be an array.', 400);
  }
  if (raw.length > maxItems) {
    throw new BackendError(
      'INVALID_REQUEST',
      `Field "history" exceeds maximum of ${maxItems} turns.`,
      400,
    );
  }
  const turns: RoleplayTurn[] = [];
  for (const item of raw) {
    const obj = assertObject(item);
    const role = obj['role'];
    if (role !== 'user' && role !== 'assistant') {
      throw new BackendError('INVALID_REQUEST', 'Each turn role must be "user" or "assistant".', 400);
    }
    turns.push({
      role,
      text: requireString(obj, 'text', 2000),
    });
  }
  return turns;
}

export function validateEvaluateSpeakingRequest(raw: unknown): EvaluateSpeakingRequest {
  const obj = assertObject(raw);
  const meaningRaw = optionalString(obj, 'meaningLanguage', 8)?.toLowerCase();
  let meaningLanguage: MeaningLanguage | undefined;
  if (meaningRaw !== undefined) {
    if (!VALID_MEANING_LANGUAGES.has(meaningRaw as MeaningLanguage)) {
      throw new BackendError(
        'INVALID_REQUEST',
        'Field "meaningLanguage" must be "en", "hi", or "ta".',
        400,
      );
    }
    meaningLanguage = meaningRaw as MeaningLanguage;
  }

  return {
    attemptId: requireString(obj, 'attemptId', 128),
    mode: requireEnum(obj, 'mode', VALID_SPEAKING_MODES),
    promptText: requireString(obj, 'promptText', 1000),
    transcript: requireString(obj, 'transcript', 4000),
    level: requireEnum(obj, 'level', VALID_LEVELS),
    meaningLanguage,
  };
}

export function validateStartRoleplayRequest(raw: unknown): StartRoleplayRequest {
  const obj = assertObject(raw);
  return {
    scenario: requireEnum(obj, 'scenario', VALID_SCENARIOS),
    level: requireEnum(obj, 'level', VALID_LEVELS),
    goal: optionalString(obj, 'goal', 300),
    roleContext: optionalString(obj, 'roleContext', 500),
  };
}

export function validateContinueRoleplayRequest(raw: unknown): ContinueRoleplayRequest {
  const obj = assertObject(raw);
  const rawMaxTurns = obj['maxTurns'] ?? 6;
  if (typeof rawMaxTurns !== 'number' || !Number.isInteger(rawMaxTurns) || rawMaxTurns < 1 || rawMaxTurns > 12) {
    throw new BackendError('INVALID_REQUEST', 'Field "maxTurns" must be an integer between 1 and 12.', 400);
  }

  return {
    sessionId: requireString(obj, 'sessionId', 128),
    scenario: requireEnum(obj, 'scenario', VALID_SCENARIOS),
    level: requireEnum(obj, 'level', VALID_LEVELS),
    userTranscript: requireString(obj, 'userTranscript', 3000),
    clientTurnId: requireString(obj, 'clientTurnId', 128),
    history: obj['history'] === undefined ? [] : parseHistory(obj['history']),
    maxTurns: rawMaxTurns,
  };
}

export function validateCompleteRoleplayRequest(raw: unknown): CompleteRoleplayRequest {
  const obj = assertObject(raw);
  const history = parseHistory(obj['history']);
  if (!history.some((turn) => turn.role === 'user')) {
    throw new BackendError(
      'INVALID_REQUEST',
      'At least one learner turn is required to summarize a session.',
      400,
    );
  }
  return {
    sessionId: requireString(obj, 'sessionId', 128),
    scenario: requireEnum(obj, 'scenario', VALID_SCENARIOS),
    level: requireEnum(obj, 'level', VALID_LEVELS),
    history,
  };
}

