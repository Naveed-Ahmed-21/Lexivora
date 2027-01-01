import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/errors/app_failure.dart';
import '../domain/ai_backend_service.dart';
import '../domain/ai_models.dart';

/// HTTP client targeting the Lexivora Cloudflare Workers AI backend.
///
/// When [config.aiEnabled] is `false` (default zero-budget mode) or the worker
/// URL is unset, immediately throws [AiUnavailableFailure] without making any
/// external network call or fabricating feedback.
class CloudflareAiBackendService implements AiBackendService {
  CloudflareAiBackendService({
    required this.config,
    required this._getIdToken,
    http.Client? client,
    this.timeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client();

  final AiBackendConfig config;
  final Future<String?> Function({bool forceRefresh}) _getIdToken;
  final http.Client _client;
  final Duration timeout;

  @override
  bool get isEnabled => config.isAvailable;

  @override
  Future<EvaluateSpeakingResponse> evaluateSpeakingResponse(
    EvaluateSpeakingRequest request,
  ) async {
    final json = await _post('/evaluateSpeakingResponse', request.toJson());
    final parsed = EvaluateSpeakingResponse.tryFromJson(json);
    if (parsed == null) {
      throw const NetworkFailure(
        'Received an invalid response from the AI service.',
      );
    }
    return parsed;
  }

  @override
  Future<StartRoleplayResponse> startRoleplaySession(
    StartRoleplayRequest request,
  ) async {
    final json = await _post('/startRoleplaySession', request.toJson());
    final parsed = StartRoleplayResponse.tryFromJson(json);
    if (parsed == null) {
      throw const NetworkFailure(
        'Received an invalid response from the AI service.',
      );
    }
    return parsed;
  }

  @override
  Future<ContinueRoleplayResponse> continueRoleplaySession(
    ContinueRoleplayRequest request,
  ) async {
    final json = await _post('/continueRoleplaySession', request.toJson());
    final parsed = ContinueRoleplayResponse.tryFromJson(json);
    if (parsed == null) {
      throw const NetworkFailure(
        'Received an invalid response from the AI service.',
      );
    }
    return parsed;
  }

  @override
  Future<CompleteRoleplayResponse> completeRoleplaySession(
    CompleteRoleplayRequest request,
  ) async {
    final json = await _post('/completeRoleplaySession', request.toJson());
    final parsed = CompleteRoleplayResponse.tryFromJson(json);
    if (parsed == null) {
      throw const NetworkFailure(
        'Received an invalid response from the AI service.',
      );
    }
    return parsed;
  }

  Future<Object?> _post(String path, Map<String, Object?> payload) async {
    if (!config.aiEnabled) {
      throw const AiUnavailableFailure(kAiDisabledUserMessage);
    }
    if (!config.isConfigured) {
      throw const AiUnavailableFailure(
        'AI backend URL is not configured yet.',
        code: 'ai_unconfigured',
      );
    }

    var token = await _getIdToken(forceRefresh: false);
    if (token == null || token.trim().isEmpty) {
      throw const AuthFailure(
        'Sign in to use Articulation AI practice and feedback — no API key needed.',
      );
    }

    final base = config.workerBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base$path');

    http.Response response = await _sendAuthorizedPost(
      uri: uri,
      token: token.trim(),
      payload: payload,
    );

    // Retry once with a force-refreshed Firebase ID token if the token expired.
    if (response.statusCode == 401) {
      final refreshedToken = await _getIdToken(forceRefresh: true);
      if (refreshedToken != null &&
          refreshedToken.trim().isNotEmpty &&
          refreshedToken.trim() != token.trim()) {
        token = refreshedToken.trim();
        response = await _sendAuthorizedPost(
          uri: uri,
          token: token,
          payload: payload,
        );
      }
    }

    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final errorMap = decoded is Map ? decoded['error'] : null;
    final code = errorMap is Map && errorMap['code'] is String
        ? errorMap['code'] as String
        : null;
    final message = errorMap is Map && errorMap['message'] is String
        ? errorMap['message'] as String
        : 'AI service returned an error.';

    if (code == 'AI_DISABLED' ||
        code == 'AI_NOT_CONFIGURED' ||
        response.statusCode == 503) {
      throw AiUnavailableFailure(
        message,
        code: code?.toLowerCase() ?? 'ai_disabled',
      );
    }
    if (response.statusCode == 429) {
      final retryAfter = int.tryParse(response.headers['retry-after'] ?? '');
      throw RateLimitFailure(
        message.isNotEmpty
            ? message
            : 'Free-tier AI rate limit reached. Please wait a moment and try '
                  'again.',
        retryAfterSeconds: retryAfter,
      );
    }
    if (response.statusCode == 401) {
      throw const AuthFailure(
        'Your session expired. Sign in again to continue using Articulation AI.',
        code: 'unauthorized',
      );
    }
    throw NetworkFailure(message);
  }

  Future<http.Response> _sendAuthorizedPost({
    required Uri uri,
    required String token,
    required Map<String, Object?> payload,
  }) async {
    try {
      return await _client
          .post(
            uri,
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          )
          .timeout(timeout);
    } catch (_) {
      throw const NetworkFailure(
        'Could not reach Articulation AI right now. Check your internet '
        'connection or continue with offline practice.',
      );
    }
  }

  void dispose() {
    _client.close();
  }
}
