import '../../practice/domain/learning_level.dart';
import '../domain/ai_models.dart';

/// Builds concise, level-aware JSON prompts for Groq Chat Completions.
///
/// Every prompt strictly instructs the model to analyze text transcripts only
/// and never fabricate phoneme, stress, or intonation scores.
abstract final class GroqPrompts {
  static String levelGuidance(LearningLevel level) => switch (level) {
    LearningLevel.beginner =>
      'Learner level: Beginner. Use very simple, encouraging language and '
          'short, everyday replacement sentences.',
    LearningLevel.intermediate =>
      'Learner level: Intermediate. Give clear, practical feedback using '
          'natural workplace and everyday English.',
    LearningLevel.advanced =>
      'Learner level: Advanced. Focus on precision, nuance, conciseness, '
          'tone, and natural phrasing.',
  };

  static String scenarioLabel(AiRoleplayScenario scenario) =>
      switch (scenario) {
        AiRoleplayScenario.everyday => 'an everyday social conversation',
        AiRoleplayScenario.interview => 'a realistic job interview',
        AiRoleplayScenario.meeting => 'a workplace team meeting',
      };

  static List<Map<String, Object?>> evaluateSpeakingMessages(
    EvaluateSpeakingRequest request,
  ) {
    final languageHint =
        request.meaningLanguage != null && request.meaningLanguage != 'en'
        ? 'You may add one brief clarifying note for a learner whose preferred '
              'meaning language code is "${request.meaningLanguage}", while '
              'keeping the improvedAnswer strictly in natural English.'
        : 'Keep all feedback and improvedAnswer in clear English.';

    return [
      {
        'role': 'system',
        'content':
            'You are Articulation, a supportive English communication coach. '
            '${levelGuidance(request.level)} $languageHint '
            'Analyze ONLY the text transcript provided by the learner. '
            'Never claim to evaluate phoneme pronunciation, accent, word '
            'stress, or intonation. Return ONLY a valid JSON object matching '
            'this exact schema: '
            '{"grammarNotes":["string"],"vocabularyNotes":["string"],'
            '"sentenceStructure":"string","relevance":"string",'
            '"clarity":"string","improvedAnswer":"string",'
            '"learningSuggestions":["string"]}.',
      },
      {
        'role': 'user',
        'content':
            'Exercise mode: ${request.mode}\n'
            'Prompt: ${request.promptText}\n'
            'Learner transcript: ${request.transcript}\n'
            'Give honest, actionable feedback based strictly on this text.',
      },
    ];
  }

  static List<Map<String, Object?>> startRoleplayMessages(
    StartRoleplayRequest request,
  ) {
    final goalText = (request.goal ?? '').trim();
    final contextText = (request.roleContext ?? '').trim();
    return [
      {
        'role': 'system',
        'content':
            'You are playing a friendly, realistic conversation partner in '
            '${scenarioLabel(request.scenario)} for an English learner. '
            '${levelGuidance(request.level)} '
            'Keep openingMessage natural and concise (1–2 sentences ending '
            'with a clear question). Return ONLY a valid JSON object matching '
            'this exact schema: '
            '{"openingMessage":"string","objective":"string",'
            '"suggestedPrompts":["string","string"]}.',
      },
      {
        'role': 'user',
        'content':
            'Start a short roleplay session.'
            '${goalText.isNotEmpty ? '\nLearner goal: $goalText' : ''}'
            '${contextText.isNotEmpty ? '\nScenario context: $contextText' : ''}',
      },
    ];
  }

  static List<Map<String, Object?>> continueRoleplayMessages(
    ContinueRoleplayRequest request,
  ) {
    final historyLines = request.history
        .map((turn) {
          final speaker = turn.role == 'assistant' ? 'Partner' : 'Learner';
          return '$speaker: ${turn.text}';
        })
        .join('\n');

    return [
      {
        'role': 'system',
        'content':
            'You are a realistic conversation partner in '
            '${scenarioLabel(request.scenario)} for an English learner. '
            '${levelGuidance(request.level)} '
            'Respond directly and contextually to what the learner just said, '
            'referencing their specific details. Keep assistantMessage natural '
            '(2–3 sentences) and end with ONE relevant follow-up question '
            '(unless this is the final turn, in which case wrap up warmly). '
            'Provide one brief, constructive quickTip focused on grammar, '
            'vocabulary, or clarity in the learner text (never claim phoneme, '
            'stress, or intonation analysis). Return ONLY a valid JSON object '
            'matching this exact schema: '
            '{"assistantMessage":"string","quickTip":"string"}.',
      },
      {
        'role': 'user',
        'content':
            'Conversation so far:\n'
            '${historyLines.isEmpty ? '(No prior turns)' : historyLines}\n'
            'Learner just said: ${request.userTranscript}\n'
            'Turn number: ${request.history.where((t) => t.role == 'user').length + 1} '
            'of ${request.maxTurns}.',
      },
    ];
  }

  static List<Map<String, Object?>> completeRoleplayMessages(
    CompleteRoleplayRequest request,
  ) {
    final transcript = request.history
        .map((turn) {
          final speaker = turn.role == 'assistant' ? 'Partner' : 'Learner';
          return '$speaker: ${turn.text}';
        })
        .join('\n');

    return [
      {
        'role': 'system',
        'content':
            'You are Articulation, summarizing a completed '
            '${scenarioLabel(request.scenario)} practice session. '
            '${levelGuidance(request.level)} '
            'Evaluate ONLY the learner messages in the text transcript. '
            'Never claim phoneme-level pronunciation, accent, stress, or '
            'intonation scoring. Return ONLY a valid JSON object matching '
            'this exact schema: '
            '{"summary":"string","strengths":["string"],'
            '"improvements":["string"],"grammarFocus":["string"],'
            '"vocabularySuggestions":["string"],'
            '"nextPracticeSuggestion":"string"}.',
      },
      {
        'role': 'user',
        'content':
            'Full session transcript:\n$transcript\n'
            'Provide an honest, encouraging summary with concrete next steps.',
      },
    ];
  }
}
