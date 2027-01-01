import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/ai_backend/data/cloudflare_ai_backend_service.dart';
import 'package:lexivora/features/ai_backend/domain/ai_models.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';

void main() {
  group('AiBackendConfig', () {
    test('defaults to deployed production Worker URL with AI enabled', () {
      final config = AiBackendConfig.fromEnvironment();
      expect(config.aiEnabled, isTrue);
      expect(config.workerBaseUrl, kDefaultAiWorkerUrl);
      expect(config.isConfigured, isTrue);
      expect(config.isAvailable, isTrue);
    });

    test('explicit disabled config stays inactive', () {
      const config = AiBackendConfig();
      expect(config.aiEnabled, isFalse);
      expect(config.isAvailable, isFalse);
    });
  });

  group('CloudflareAiBackendService', () {
    test(
      'makes zero network calls and throws AiUnavailableFailure when disabled',
      () async {
        var httpCalls = 0;
        final client = MockClient((_) async {
          httpCalls++;
          return http.Response('{}', 200);
        });
        final service = CloudflareAiBackendService(
          config: const AiBackendConfig(
            workerBaseUrl: 'https://example.workers.dev',
            aiEnabled: false,
          ),
          getIdToken: ({bool forceRefresh = false}) async => 'token',
          client: client,
        );

        await expectLater(
          service.evaluateSpeakingResponse(
            const EvaluateSpeakingRequest(
              attemptId: 'sa_1',
              mode: 'conversation',
              promptText: 'Introduce yourself.',
              transcript: 'Hello, I am Naveed.',
              level: LearningLevel.intermediate,
            ),
          ),
          throwsA(isA<AiUnavailableFailure>()),
        );
        await expectLater(
          service.startRoleplaySession(
            const StartRoleplayRequest(
              scenario: AiRoleplayScenario.interview,
              level: LearningLevel.intermediate,
            ),
          ),
          throwsA(isA<AiUnavailableFailure>()),
        );
        await expectLater(
          service.continueRoleplaySession(
            ContinueRoleplayRequest(
              sessionId: 'rp_1',
              scenario: AiRoleplayScenario.interview,
              level: LearningLevel.intermediate,
              userTranscript: 'I build Flutter apps.',
              clientTurnId: 't_1',
            ),
          ),
          throwsA(isA<AiUnavailableFailure>()),
        );
        await expectLater(
          service.completeRoleplaySession(
            CompleteRoleplayRequest(
              sessionId: 'rp_1',
              scenario: AiRoleplayScenario.interview,
              level: LearningLevel.intermediate,
              history: const [
                AiRoleplayTurn(role: 'user', text: 'I build Flutter apps.'),
              ],
            ),
          ),
          throwsA(isA<AiUnavailableFailure>()),
        );

        expect(httpCalls, 0);
      },
    );

    test('requires Firebase ID token when AI is enabled', () async {
      var httpCalls = 0;
      final service = CloudflareAiBackendService(
        config: const AiBackendConfig(
          workerBaseUrl: 'https://example.workers.dev',
          aiEnabled: true,
        ),
        getIdToken: ({bool forceRefresh = false}) async => null,
        client: MockClient((_) async {
          httpCalls++;
          return http.Response('{}', 200);
        }),
      );

      await expectLater(
        service.evaluateSpeakingResponse(
          const EvaluateSpeakingRequest(
            attemptId: 'sa_1',
            mode: 'conversation',
            promptText: 'Introduce yourself.',
            transcript: 'Hello.',
            level: LearningLevel.beginner,
          ),
        ),
        throwsA(isA<AuthFailure>()),
      );
      expect(httpCalls, 0);
    });

    test('parses valid typed response and attaches Bearer token', () async {
      String? authHeader;
      final client = MockClient((request) async {
        authHeader = request.headers['authorization'];
        return http.Response(
          jsonEncode({
            'attemptId': 'sa_1',
            'grammarNotes': ['Clear verb tense.'],
            'vocabularyNotes': ['Good everyday vocabulary.'],
            'sentenceStructure': 'Concise and complete.',
            'relevance': 'Directly answers the prompt.',
            'clarity': 'Easy to follow.',
            'improvedAnswer':
                'Hello, my name is Naveed and I build mobile apps.',
            'learningSuggestions': ['Add one concrete project example.'],
            'limitationsNotice': kAiSpeakingLimitationsNotice,
          }),
          200,
        );
      });

      final service = CloudflareAiBackendService(
        config: const AiBackendConfig(
          workerBaseUrl: 'https://example.workers.dev',
          aiEnabled: true,
        ),
        getIdToken: ({bool forceRefresh = false}) async => 'firebase-id-token',
        client: client,
      );

      final result = await service.evaluateSpeakingResponse(
        const EvaluateSpeakingRequest(
          attemptId: 'sa_1',
          mode: 'conversation',
          promptText: 'Introduce yourself.',
          transcript: 'Hello, I am Naveed.',
          level: LearningLevel.intermediate,
        ),
      );

      expect(authHeader, 'Bearer firebase-id-token');
      expect(result.attemptId, 'sa_1');
      expect(result.limitationsNotice, kAiSpeakingLimitationsNotice);
    });

    test(
      'maps HTTP 429 from Worker to RateLimitFailure with retry-after',
      () async {
        final service = CloudflareAiBackendService(
          config: const AiBackendConfig(
            workerBaseUrl: 'https://example.workers.dev',
            aiEnabled: true,
          ),
          getIdToken: ({bool forceRefresh = false}) async =>
              'firebase-id-token',
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'error': {
                  'code': 'RATE_LIMITED',
                  'message': 'AI usage limit reached.',
                },
              }),
              429,
              headers: {'retry-after': '20'},
            ),
          ),
        );

        try {
          await service.startRoleplaySession(
            const StartRoleplayRequest(
              scenario: AiRoleplayScenario.interview,
              level: LearningLevel.intermediate,
            ),
          );
          fail('Expected RateLimitFailure');
        } on RateLimitFailure catch (error) {
          expect(error.retryAfterSeconds, 20);
          expect(error.message, contains('limit'));
        }
      },
    );

    test(
      'maps HTTP 429 from Worker to RateLimitFailure with retry-after',
      () async {
        final service = CloudflareAiBackendService(
          config: const AiBackendConfig(
            workerBaseUrl: 'https://example.workers.dev',
            aiEnabled: true,
          ),
          getIdToken: ({bool forceRefresh = false}) async =>
              'firebase-id-token',
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'error': {
                  'code': 'RATE_LIMITED',
                  'message': 'AI usage limit reached.',
                },
              }),
              429,
              headers: {'retry-after': '20'},
            ),
          ),
        );

        try {
          await service.startRoleplaySession(
            const StartRoleplayRequest(
              scenario: AiRoleplayScenario.interview,
              level: LearningLevel.intermediate,
            ),
          );
          fail('Expected RateLimitFailure');
        } on RateLimitFailure catch (error) {
          expect(error.retryAfterSeconds, 20);
          expect(error.message, contains('limit'));
        }
      },
    );

    test('retries once with force-refreshed token on HTTP 401 and fails cleanly if still unauthorized', () async {
      final seenTokens = <String?>[];
      final refreshFlags = <bool>[];
      var callCount = 0;

      final service = CloudflareAiBackendService(
        config: const AiBackendConfig(
          workerBaseUrl: kDefaultAiWorkerUrl,
          aiEnabled: true,
        ),
        getIdToken: ({bool forceRefresh = false}) async {
          refreshFlags.add(forceRefresh);
          return forceRefresh ? 'fresh-token' : 'expired-token';
        },
        client: MockClient((request) async {
          callCount++;
          seenTokens.add(request.headers['authorization']);
          if (callCount == 1) {
            return http.Response(
              jsonEncode({
                'error': {'code': 'UNAUTHORIZED', 'message': 'Expired token.'},
              }),
              401,
            );
          }
          return http.Response(
            jsonEncode({
              'sessionId': 'sess_1',
              'scenario': 'interview',
              'openingMessage': 'Welcome to the interview!',
              'objective': 'Answer clearly.',
              'suggestedPrompts': ['Tell me about yourself.'],
              'maxTurns': 6,
            }),
            200,
          );
        }),
      );

      final result = await service.startRoleplaySession(
        const StartRoleplayRequest(
          scenario: AiRoleplayScenario.interview,
          level: LearningLevel.intermediate,
        ),
      );
      expect(result.sessionId, 'sess_1');
      expect(refreshFlags, [false, true]);
      expect(seenTokens, ['Bearer expired-token', 'Bearer fresh-token']);

      // Persistent 401 surfaces clear AuthFailure.
      final failingService = CloudflareAiBackendService(
        config: const AiBackendConfig(
          workerBaseUrl: kDefaultAiWorkerUrl,
          aiEnabled: true,
        ),
        getIdToken: ({bool forceRefresh = false}) async => 'still-bad',
        client: MockClient((_) async => http.Response('{}', 401)),
      );
      await expectLater(
        failingService.startRoleplaySession(
          const StartRoleplayRequest(
            scenario: AiRoleplayScenario.everyday,
            level: LearningLevel.beginner,
          ),
        ),
        throwsA(isA<AuthFailure>()),
      );
    });

    test('maps Worker network failure to user-safe NetworkFailure', () async {
      final service = CloudflareAiBackendService(
        config: const AiBackendConfig(
          workerBaseUrl: kDefaultAiWorkerUrl,
          aiEnabled: true,
        ),
        getIdToken: ({bool forceRefresh = false}) async => 'valid-token',
        client: MockClient((_) async => throw Exception('SocketException')),
      );
      await expectLater(
        service.startRoleplaySession(
          const StartRoleplayRequest(
            scenario: AiRoleplayScenario.meeting,
            level: LearningLevel.advanced,
          ),
        ),
        throwsA(isA<NetworkFailure>()),
      );
    });
  });
}
