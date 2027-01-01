import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../../core/errors/app_failure.dart';
import '../domain/ai_backend_service.dart';
import '../domain/ai_models.dart';
import 'groq_prompts.dart';

/// Real Groq Chat Completions client implementing [AiBackendService] using the
/// learner's own free-tier API key stored encrypted on-device.
///
/// Security guarantees:
/// - Never logs, throws, or echoes the API key in error messages or UI text.
/// - Sends requests directly to `https://api.groq.com/openai/v1/chat/completions`.
/// - Parses strict JSON responses and validates required fields before returning.
/// - Never fabricates responses when unconfigured, offline, or rate-limited.
class GroqAiBackendService implements AiBackendService {
  GroqAiBackendService({
    required this.readApiKey,
    required this.modelId,
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
    Random? random,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _random = random ?? Random();

  static const String endpointUrl =
      'https://api.groq.com/openai/v1/chat/completions';

  final Future<String?> Function() readApiKey;
  final String modelId;
  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;
  final Random _random;

  @override
  bool get isEnabled => true;

  /// Sends a minimal connectivity request to verify that a candidate or saved
  /// Groq API key works without saving or exposing the key.
  Future<void> verifyApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      throw const AuthFailure('Enter your Groq API key first.');
    }
    await _chatCompletionJson(
      apiKey: trimmed,
      messages: const [
        {
          'role': 'system',
          'content': 'Reply only with the JSON object {"status":"ok"}.',
        },
        {'role': 'user', 'content': 'Ping'},
      ],
      maxTokens: 24,
      temperature: 0.1,
    );
  }

  @override
  Future<EvaluateSpeakingResponse> evaluateSpeakingResponse(
    EvaluateSpeakingRequest request,
  ) async {
    final transcript = request.transcript.trim();
    if (transcript.isEmpty) {
      throw const NetworkFailure(
        'Speak or type a response first to get AI feedback.',
      );
    }
    final apiKey = await _requireApiKey();
    final json = await _chatCompletionJson(
      apiKey: apiKey,
      messages: GroqPrompts.evaluateSpeakingMessages(request),
      maxTokens: 700,
      temperature: 0.3,
    );
    final parsed = EvaluateSpeakingResponse.tryFromJson({
      ...json,
      'attemptId': request.attemptId,
      'limitationsNotice': kAiSpeakingLimitationsNotice,
    });
    if (parsed == null) {
      throw const NetworkFailure(
        'Received an incomplete response from the AI service. Please retry.',
      );
    }
    return parsed;
  }

  @override
  Future<StartRoleplayResponse> startRoleplaySession(
    StartRoleplayRequest request,
  ) async {
    final apiKey = await _requireApiKey();
    final json = await _chatCompletionJson(
      apiKey: apiKey,
      messages: GroqPrompts.startRoleplayMessages(request),
      maxTokens: 350,
      temperature: 0.6,
    );
    final sessionId =
        'groq_${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(1 << 20)}';
    final parsed = StartRoleplayResponse.tryFromJson({
      ...json,
      'sessionId': sessionId,
      'scenario': request.scenario.key,
      'maxTurns': 6,
    });
    if (parsed == null) {
      throw const NetworkFailure(
        'Could not start the AI conversation right now. Please retry.',
      );
    }
    return parsed;
  }

  @override
  Future<ContinueRoleplayResponse> continueRoleplaySession(
    ContinueRoleplayRequest request,
  ) async {
    final transcript = request.userTranscript.trim();
    if (transcript.isEmpty) {
      throw const NetworkFailure('Say or type a reply before sending.');
    }
    final apiKey = await _requireApiKey();
    final json = await _chatCompletionJson(
      apiKey: apiKey,
      messages: GroqPrompts.continueRoleplayMessages(request),
      maxTokens: 400,
      temperature: 0.6,
    );
    final userTurnsSoFar = request.history
        .where((turn) => turn.role == 'user')
        .length;
    final turnIndex = userTurnsSoFar + 1;
    final remaining = (request.maxTurns - turnIndex).clamp(0, request.maxTurns);
    final parsed = ContinueRoleplayResponse.tryFromJson({
      ...json,
      'sessionId': request.sessionId,
      'turnIndex': turnIndex,
      'isComplete': remaining == 0,
      'remainingTurns': remaining,
    });
    if (parsed == null) {
      throw const NetworkFailure(
        'Received an incomplete reply from the AI partner. Please retry.',
      );
    }
    return parsed;
  }

  @override
  Future<CompleteRoleplayResponse> completeRoleplaySession(
    CompleteRoleplayRequest request,
  ) async {
    if (request.history.every((turn) => turn.role != 'user')) {
      throw const NetworkFailure(
        'Send at least one response before generating a session summary.',
      );
    }
    final apiKey = await _requireApiKey();
    final json = await _chatCompletionJson(
      apiKey: apiKey,
      messages: GroqPrompts.completeRoleplayMessages(request),
      maxTokens: 700,
      temperature: 0.4,
    );
    final parsed = CompleteRoleplayResponse.tryFromJson({
      ...json,
      'sessionId': request.sessionId,
      'limitationsNotice': kAiSpeakingLimitationsNotice,
    });
    if (parsed == null) {
      throw const NetworkFailure(
        'Could not generate the session summary right now. Please retry.',
      );
    }
    return parsed;
  }

  Future<String> _requireApiKey() async {
    final key = (await readApiKey())?.trim();
    if (key == null || key.isEmpty) {
      throw const AiUnavailableFailure(
        'Add your free Groq API key in AI Settings to enable AI practice and '
        'feedback.',
        code: 'ai_unconfigured',
      );
    }
    return key;
  }

  Future<Map<String, Object?>> _chatCompletionJson({
    required String apiKey,
    required List<Map<String, Object?>> messages,
    required int maxTokens,
    required double temperature,
  }) async {
    final http.Response response;
    final isReasoningModel = modelId.startsWith('openai/gpt-oss');
    final requestBody = <String, Object?>{
      'model': modelId,
      'messages': messages,
      'temperature': temperature,
      'max_completion_tokens': isReasoningModel
          ? (maxTokens < 1024 ? 1024 : maxTokens)
          : maxTokens,
      'response_format': {'type': 'json_object'},
      if (isReasoningModel) 'reasoning_effort': 'low',
    };
    try {
      response = await _client
          .post(
            Uri.parse(endpointUrl),
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $apiKey',
            },
            body: jsonEncode(requestBody),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const NetworkFailure(
        'The AI service took too long to respond. Please retry or continue '
        'with offline practice.',
      );
    } catch (_) {
      throw const NetworkFailure(
        'Could not reach the AI service. Check your internet connection or '
        'continue with offline practice.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const AuthFailure(
        'Your Groq API key was rejected. Check or replace your key in AI '
        'Settings.',
        code: 'invalid_api_key',
      );
    }
    if (response.statusCode == 429) {
      final retryAfter = int.tryParse(response.headers['retry-after'] ?? '');
      final hint = retryAfter != null && retryAfter > 0
          ? ' Please wait about ${retryAfter}s and try again.'
          : ' Please wait a moment and try again.';
      throw RateLimitFailure(
        'Free-tier AI rate limit reached.$hint Offline practice remains '
        'available.',
        retryAfterSeconds: retryAfter,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const NetworkFailure(
        'The AI service is temporarily unavailable. Please retry shortly or '
        'continue with offline practice.',
      );
    }

    final Object? envelope;
    try {
      envelope = jsonDecode(response.body);
    } catch (_) {
      throw const NetworkFailure(
        'Received an invalid response from the AI service. Please retry.',
      );
    }

    final choices = envelope is Map ? envelope['choices'] : null;
    final first = choices is List && choices.isNotEmpty ? choices.first : null;
    final message = first is Map ? first['message'] : null;
    final rawContent = message is Map ? message['content'] : null;
    if (rawContent is! String || rawContent.trim().isEmpty) {
      throw const NetworkFailure(
        'Received an empty response from the AI service. Please retry.',
      );
    }

    final decodedContent = parseJsonObject(rawContent);
    if (decodedContent == null) {
      throw const NetworkFailure(
        'Received an unexpected format from the AI service. Please retry.',
      );
    }
    return decodedContent;
  }

  /// Safely extracts a JSON object from model content, stripping optional
  /// markdown code fences without ever leaking raw text into exceptions.
  static Map<String, Object?>? parseJsonObject(String raw) {
    var candidate = raw.trim();
    if (candidate.startsWith('```')) {
      final firstNewline = candidate.indexOf('\n');
      if (firstNewline != -1) {
        candidate = candidate.substring(firstNewline + 1);
      }
      if (candidate.endsWith('```')) {
        candidate = candidate.substring(0, candidate.length - 3);
      }
      candidate = candidate.trim();
    }
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
