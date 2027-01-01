import '../../practice/domain/learning_level.dart';

/// Default deployed Cloudflare Workers AI backend URL (public HTTPS endpoint;
/// contains zero secrets and requires verified Firebase Auth ID tokens).
const String kDefaultAiWorkerUrl =
    'https://lexivora-ai-backend.lexivora-ai.workers.dev';

/// Default Groq production model used on the free tier when the learner opts
/// into BYOK mode (`llama-3.1-8b-instant` was retired from standard tiers in
/// Aug 2026; `openai/gpt-oss-20b` is Groq's recommended replacement).
const String kDefaultGroqModel = 'openai/gpt-oss-20b';

/// Supported Groq chat models selectable by the learner.
enum GroqModelOption {
  gptOss20b(
    'openai/gpt-oss-20b',
    'GPT-OSS 20B',
    'Recommended — fast responses with free-tier quota.',
  ),
  gptOss120b(
    'openai/gpt-oss-120b',
    'GPT-OSS 120B',
    'Richer coaching feedback with lower free-tier daily limits.',
  );

  const GroqModelOption(this.id, this.label, this.description);

  final String id;
  final String label;
  final String description;

  static GroqModelOption fromId(String? id) {
    final normalized = id?.trim();
    return GroqModelOption.values
            .where((option) => option.id == normalized)
            .firstOrNull ??
        GroqModelOption.gptOss20b;
  }
}

/// Active AI routing mode without ever exposing secret API key contents.
enum AiConnectionMode {
  /// No backend URL and no user-supplied Groq API key configured.
  disabled,

  /// Learner explicitly supplied a Groq API key stored encrypted on-device.
  byokGroq,

  /// Optional Cloudflare Workers proxy enabled via compile-time flags.
  workerBackend,
}

/// User-safe status snapshot describing how optional AI features are configured.
class AiSettingsState {
  const AiSettingsState({
    this.mode = AiConnectionMode.disabled,
    this.selectedModel = GroqModelOption.gptOss20b,
    this.maskedKeySuffix,
    this.isLoaded = false,
    this.isBusy = false,
    this.errorMessage,
    this.infoMessage,
  });

  final AiConnectionMode mode;
  final GroqModelOption selectedModel;

  /// Only the last 4 characters (e.g. `••••a1b2`) are kept for UI display.
  final String? maskedKeySuffix;
  final bool isLoaded;
  final bool isBusy;
  final String? errorMessage;
  final String? infoMessage;

  bool get isAvailable => mode != AiConnectionMode.disabled;
  bool get hasUserKey =>
      mode == AiConnectionMode.byokGroq && maskedKeySuffix != null;

  String get statusLabel => switch (mode) {
    AiConnectionMode.disabled => 'AI unavailable (offline practice active)',
    AiConnectionMode.byokGroq => 'Connected with your optional Groq key',
    AiConnectionMode.workerBackend => 'Articulation AI is ready',
  };

  AiSettingsState copyWith({
    AiConnectionMode? mode,
    GroqModelOption? selectedModel,
    String? maskedKeySuffix,
    bool clearMaskedKey = false,
    bool? isLoaded,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
    String? infoMessage,
    bool clearInfo = false,
  }) {
    return AiSettingsState(
      mode: mode ?? this.mode,
      selectedModel: selectedModel ?? this.selectedModel,
      maskedKeySuffix: clearMaskedKey
          ? null
          : (maskedKeySuffix ?? this.maskedKeySuffix),
      isLoaded: isLoaded ?? this.isLoaded,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
    );
  }
}

/// Shared honesty notice required on every AI speaking feedback response.
const String kAiSpeakingLimitationsNotice =
    'AI feedback analyzes text transcripts only. It does not evaluate '
    'phoneme-level pronunciation, accent, word stress, or intonation.';

/// Message shown when `AI_ENABLED` is `false` (default zero-budget setting).
const String kAiDisabledUserMessage =
    'AI feedback is currently unavailable. Offline speaking practice remains '
    'fully available.';

/// Supported AI roleplay scenarios prepared for future backend activation.
enum AiRoleplayScenario {
  interview('interview', 'Job interview'),
  meeting('meeting', 'Workplace meeting'),
  everyday('everyday', 'Everyday conversation');

  const AiRoleplayScenario(this.key, this.label);

  final String key;
  final String label;
}

/// Configuration for the Cloudflare Workers AI backend.
///
/// Defaults to the deployed Lexivora Worker ([kDefaultAiWorkerUrl]) with
/// `aiEnabled = true`, and remains overridable via compile-time
/// `--dart-define=AI_ENABLED=...` and `--dart-define=LEXIVORA_AI_WORKER_URL=...`.
class AiBackendConfig {
  const AiBackendConfig({this.workerBaseUrl = '', this.aiEnabled = false});

  /// Read-only compile-time configuration. Never pass provider API keys here.
  factory AiBackendConfig.fromEnvironment() {
    return const AiBackendConfig(
      workerBaseUrl: String.fromEnvironment(
        'LEXIVORA_AI_WORKER_URL',
        defaultValue: kDefaultAiWorkerUrl,
      ),
      aiEnabled: bool.fromEnvironment('AI_ENABLED', defaultValue: true),
    );
  }

  final String workerBaseUrl;
  final bool aiEnabled;

  bool get isConfigured {
    final trimmed = workerBaseUrl.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return false;
    if (uri.scheme == 'https') return true;
    // Allow loopback HTTP only for local wrangler dev testing.
    return uri.scheme == 'http' &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1');
  }

  bool get isAvailable => aiEnabled && isConfigured;
}

/// Request payload for `POST /evaluateSpeakingResponse`.
class EvaluateSpeakingRequest {
  const EvaluateSpeakingRequest({
    required this.attemptId,
    required this.mode,
    required this.promptText,
    required this.transcript,
    required this.level,
    this.meaningLanguage,
  });

  final String attemptId;
  final String mode;
  final String promptText;
  final String transcript;
  final LearningLevel level;
  final String? meaningLanguage;

  Map<String, Object?> toJson() => {
    'attemptId': attemptId,
    'mode': mode,
    'promptText': promptText,
    'transcript': transcript,
    'level': level.name,
    if (meaningLanguage != null) 'meaningLanguage': meaningLanguage,
  };
}

/// Response payload for `POST /evaluateSpeakingResponse`.
class EvaluateSpeakingResponse {
  EvaluateSpeakingResponse({
    required this.attemptId,
    List<String> grammarNotes = const [],
    List<String> vocabularyNotes = const [],
    required this.sentenceStructure,
    required this.relevance,
    required this.clarity,
    required this.improvedAnswer,
    List<String> learningSuggestions = const [],
    this.limitationsNotice = kAiSpeakingLimitationsNotice,
  }) : grammarNotes = List<String>.unmodifiable(grammarNotes),
       vocabularyNotes = List<String>.unmodifiable(vocabularyNotes),
       learningSuggestions = List<String>.unmodifiable(learningSuggestions);

  final String attemptId;
  final List<String> grammarNotes;
  final List<String> vocabularyNotes;
  final String sentenceStructure;
  final String relevance;
  final String clarity;
  final String improvedAnswer;
  final List<String> learningSuggestions;
  final String limitationsNotice;

  static EvaluateSpeakingResponse? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final attemptId = _nonEmpty(raw['attemptId']);
    final sentenceStructure = _nonEmpty(raw['sentenceStructure']);
    final relevance = _nonEmpty(raw['relevance']);
    final clarity = _nonEmpty(raw['clarity']);
    final improvedAnswer = _nonEmpty(raw['improvedAnswer']);
    if (attemptId == null ||
        sentenceStructure == null ||
        relevance == null ||
        clarity == null ||
        improvedAnswer == null) {
      return null;
    }

    return EvaluateSpeakingResponse(
      attemptId: attemptId,
      grammarNotes: _stringList(raw['grammarNotes']),
      vocabularyNotes: _stringList(raw['vocabularyNotes']),
      sentenceStructure: sentenceStructure,
      relevance: relevance,
      clarity: clarity,
      improvedAnswer: improvedAnswer,
      learningSuggestions: _stringList(raw['learningSuggestions']),
      limitationsNotice:
          _nonEmpty(raw['limitationsNotice']) ?? kAiSpeakingLimitationsNotice,
    );
  }
}

/// Request payload for `POST /startRoleplaySession`.
class StartRoleplayRequest {
  const StartRoleplayRequest({
    required this.scenario,
    required this.level,
    this.goal,
    this.roleContext,
  });

  final AiRoleplayScenario scenario;
  final LearningLevel level;
  final String? goal;
  final String? roleContext;

  Map<String, Object?> toJson() => {
    'scenario': scenario.key,
    'level': level.name,
    if (goal != null && goal!.trim().isNotEmpty) 'goal': goal!.trim(),
    if (roleContext != null && roleContext!.trim().isNotEmpty)
      'roleContext': roleContext!.trim(),
  };
}

/// Response payload for `POST /startRoleplaySession`.
class StartRoleplayResponse {
  StartRoleplayResponse({
    required this.sessionId,
    required this.scenario,
    required this.openingMessage,
    required this.objective,
    List<String> suggestedPrompts = const [],
    required this.maxTurns,
  }) : suggestedPrompts = List<String>.unmodifiable(suggestedPrompts);

  final String sessionId;
  final AiRoleplayScenario scenario;
  final String openingMessage;
  final String objective;
  final List<String> suggestedPrompts;
  final int maxTurns;

  static StartRoleplayResponse? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final sessionId = _nonEmpty(raw['sessionId']);
    final openingMessage = _nonEmpty(raw['openingMessage']);
    final objective = _nonEmpty(raw['objective']);
    final rawMaxTurns = raw['maxTurns'];
    final rawScenario = _nonEmpty(raw['scenario']);
    final scenario = AiRoleplayScenario.values
        .where((value) => value.key == rawScenario)
        .firstOrNull;
    if (sessionId == null ||
        openingMessage == null ||
        objective == null ||
        scenario == null ||
        rawMaxTurns is! int ||
        rawMaxTurns < 1) {
      return null;
    }

    return StartRoleplayResponse(
      sessionId: sessionId,
      scenario: scenario,
      openingMessage: openingMessage,
      objective: objective,
      suggestedPrompts: _stringList(raw['suggestedPrompts']),
      maxTurns: rawMaxTurns,
    );
  }
}

/// Single turn inside a roleplay conversation history.
class AiRoleplayTurn {
  const AiRoleplayTurn({required this.role, required this.text});

  /// `'user'` or `'assistant'`.
  final String role;
  final String text;

  Map<String, Object?> toJson() => {'role': role, 'text': text};
}

/// Request payload for `POST /continueRoleplaySession`.
class ContinueRoleplayRequest {
  ContinueRoleplayRequest({
    required this.sessionId,
    required this.scenario,
    required this.level,
    required this.userTranscript,
    required this.clientTurnId,
    List<AiRoleplayTurn> history = const [],
    this.maxTurns = 6,
  }) : history = List<AiRoleplayTurn>.unmodifiable(history);

  final String sessionId;
  final AiRoleplayScenario scenario;
  final LearningLevel level;
  final String userTranscript;
  final String clientTurnId;
  final List<AiRoleplayTurn> history;
  final int maxTurns;

  Map<String, Object?> toJson() => {
    'sessionId': sessionId,
    'scenario': scenario.key,
    'level': level.name,
    'userTranscript': userTranscript,
    'clientTurnId': clientTurnId,
    'history': history.map((turn) => turn.toJson()).toList(),
    'maxTurns': maxTurns,
  };
}

/// Response payload for `POST /continueRoleplaySession`.
class ContinueRoleplayResponse {
  const ContinueRoleplayResponse({
    required this.sessionId,
    required this.assistantMessage,
    required this.quickTip,
    required this.turnIndex,
    required this.isComplete,
    required this.remainingTurns,
  });

  final String sessionId;
  final String assistantMessage;
  final String quickTip;
  final int turnIndex;
  final bool isComplete;
  final int remainingTurns;

  static ContinueRoleplayResponse? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final sessionId = _nonEmpty(raw['sessionId']);
    final assistantMessage = _nonEmpty(raw['assistantMessage']);
    final quickTip = _nonEmpty(raw['quickTip']);
    final turnIndex = raw['turnIndex'];
    final isComplete = raw['isComplete'];
    final remainingTurns = raw['remainingTurns'];
    if (sessionId == null ||
        assistantMessage == null ||
        quickTip == null ||
        turnIndex is! int ||
        isComplete is! bool ||
        remainingTurns is! int) {
      return null;
    }

    return ContinueRoleplayResponse(
      sessionId: sessionId,
      assistantMessage: assistantMessage,
      quickTip: quickTip,
      turnIndex: turnIndex,
      isComplete: isComplete,
      remainingTurns: remainingTurns,
    );
  }
}

/// Request payload for `POST /completeRoleplaySession`.
class CompleteRoleplayRequest {
  CompleteRoleplayRequest({
    required this.sessionId,
    required this.scenario,
    required this.level,
    required List<AiRoleplayTurn> history,
  }) : history = List<AiRoleplayTurn>.unmodifiable(history);

  final String sessionId;
  final AiRoleplayScenario scenario;
  final LearningLevel level;
  final List<AiRoleplayTurn> history;

  Map<String, Object?> toJson() => {
    'sessionId': sessionId,
    'scenario': scenario.key,
    'level': level.name,
    'history': history.map((turn) => turn.toJson()).toList(),
  };
}

/// Response payload for `POST /completeRoleplaySession`.
class CompleteRoleplayResponse {
  CompleteRoleplayResponse({
    required this.sessionId,
    required this.summary,
    List<String> strengths = const [],
    List<String> improvements = const [],
    List<String> grammarFocus = const [],
    List<String> vocabularySuggestions = const [],
    required this.nextPracticeSuggestion,
    this.limitationsNotice = kAiSpeakingLimitationsNotice,
  }) : strengths = List<String>.unmodifiable(strengths),
       improvements = List<String>.unmodifiable(improvements),
       grammarFocus = List<String>.unmodifiable(grammarFocus),
       vocabularySuggestions = List<String>.unmodifiable(vocabularySuggestions);

  final String sessionId;
  final String summary;
  final List<String> strengths;
  final List<String> improvements;
  final List<String> grammarFocus;
  final List<String> vocabularySuggestions;
  final String nextPracticeSuggestion;
  final String limitationsNotice;

  static CompleteRoleplayResponse? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final sessionId = _nonEmpty(raw['sessionId']);
    final summary = _nonEmpty(raw['summary']);
    final nextSuggestion = _nonEmpty(raw['nextPracticeSuggestion']);
    if (sessionId == null || summary == null || nextSuggestion == null) {
      return null;
    }

    return CompleteRoleplayResponse(
      sessionId: sessionId,
      summary: summary,
      strengths: _stringList(raw['strengths']),
      improvements: _stringList(raw['improvements']),
      grammarFocus: _stringList(raw['grammarFocus']),
      vocabularySuggestions: _stringList(raw['vocabularySuggestions']),
      nextPracticeSuggestion: nextSuggestion,
      limitationsNotice:
          _nonEmpty(raw['limitationsNotice']) ?? kAiSpeakingLimitationsNotice,
    );
  }
}

String? _nonEmpty(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<String>()
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toList();
}
