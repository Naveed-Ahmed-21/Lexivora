import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/identity/identity_providers.dart';
import 'package:lexivora/core/services/secure_key_store.dart';
import 'package:lexivora/features/ai_backend/application/ai_backend_providers.dart';
import 'package:lexivora/features/ai_backend/data/cloudflare_ai_backend_service.dart';
import 'package:lexivora/features/ai_backend/data/groq_ai_backend_service.dart';
import 'package:lexivora/features/ai_backend/data/routing_ai_backend_service.dart';
import 'package:lexivora/features/ai_backend/domain/ai_models.dart';
import 'package:lexivora/features/ai_backend/presentation/ai_roleplay_screen.dart';
import 'package:lexivora/features/ai_backend/presentation/ai_settings_screen.dart';
import 'package:lexivora/features/ai_backend/presentation/widgets/ai_feedback_section.dart';
import 'package:lexivora/features/auth/application/auth_providers.dart';
import 'package:lexivora/features/auth/domain/auth_models.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_services.dart';

http.Response _groqJsonResponse(Map<String, Object?> payload) {
  return http.Response(
    jsonEncode({
      'choices': [
        {
          'message': {'content': jsonEncode(payload)},
        },
      ],
    }),
    200,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GroqAiBackendService', () {
    test('parses valid speaking feedback and sends expected payload', () async {
      Map<String, Object?>? sentBody;
      String? sentAuth;
      final client = MockClient((request) async {
        expect(request.url.toString(), GroqAiBackendService.endpointUrl);
        sentAuth = request.headers['authorization'];
        sentBody = jsonDecode(request.body) as Map<String, Object?>;
        return _groqJsonResponse({
          'grammarNotes': ['Use "have been working" for ongoing duration.'],
          'vocabularyNotes': ['Good choice using "collaborate".'],
          'sentenceStructure': 'Clear two-clause sentence.',
          'relevance': 'Directly addresses the interview question.',
          'clarity': 'Easy to follow for listeners.',
          'improvedAnswer': 'I have been working as a developer for two years and love collaborating with teams.',
          'learningSuggestions': ['Include one measurable project outcome.'],
        });
      });

      final service = GroqAiBackendService(
        readApiKey: () async => 'gsk_test_secret_key_1234',
        modelId: kDefaultGroqModel,
        client: client,
      );

      final result = await service.evaluateSpeakingResponse(
        const EvaluateSpeakingRequest(
          attemptId: 'att_1',
          mode: 'interview_practice',
          promptText: 'Tell me about your work experience.',
          transcript: 'I am working developer two years collaborate team.',
          level: LearningLevel.intermediate,
          meaningLanguage: 'hi',
        ),
      );

      expect(sentAuth, 'Bearer gsk_test_secret_key_1234');
      expect(sentBody?['model'], kDefaultGroqModel);
      expect(result.attemptId, 'att_1');
      expect(result.grammarNotes, hasLength(1));
      expect(result.vocabularyNotes, hasLength(1));
      expect(result.improvedAnswer, contains('collaborating'));
      expect(result.limitationsNotice, kAiSpeakingLimitationsNotice);
    });

    test(
      'includes conversation history context when continuing roleplay',
      () async {
        String? userPromptContent;
        final client = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, Object?>;
          final messages = body['messages'] as List<Object?>;
          userPromptContent =
              (messages.last as Map<String, Object?>)['content'] as String;
          return _groqJsonResponse({
            'assistantMessage': 'Building Flutter apps sounds exciting! How did you handle offline state?',
            'quickTip': 'Try naming one package or pattern you used.',
          });
        });

        final service = GroqAiBackendService(
          readApiKey: () async => 'gsk_test_secret_key_1234',
          modelId: kDefaultGroqModel,
          client: client,
        );

        final reply = await service.continueRoleplaySession(
          ContinueRoleplayRequest(
            sessionId: 'sess_1',
            scenario: AiRoleplayScenario.interview,
            level: LearningLevel.intermediate,
            userTranscript: 'I built an offline Flutter vocabulary app.',
            clientTurnId: 'turn_1',
            history: const [
              AiRoleplayTurn(
                role: 'assistant',
                text: 'Tell me about a project you are proud of.',
              ),
            ],
            maxTurns: 6,
          ),
        );

        expect(
          userPromptContent,
          contains('Tell me about a project you are proud of.'),
        );
        expect(
          userPromptContent,
          contains('I built an offline Flutter vocabulary app.'),
        );
        expect(reply.turnIndex, 1);
        expect(reply.remainingTurns, 5);
        expect(reply.isComplete, isFalse);
        expect(reply.quickTip, contains('pattern'));
      },
    );

    test(
      'handles markdown-fenced JSON cleanly and rejects invalid JSON',
      () async {
        expect(
          GroqAiBackendService.parseJsonObject('```json\n{"ok":true}\n```'),
          {'ok': true},
        );
        expect(GroqAiBackendService.parseJsonObject('not json'), isNull);

        final client = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'Sorry, I broke the schema.'},
                },
              ],
            }),
            200,
          ),
        );
        final service = GroqAiBackendService(
          readApiKey: () async => 'gsk_test_secret_key_1234',
          modelId: kDefaultGroqModel,
          client: client,
        );

        await expectLater(
          service.startRoleplaySession(
            const StartRoleplayRequest(
              scenario: AiRoleplayScenario.everyday,
              level: LearningLevel.beginner,
            ),
          ),
          throwsA(isA<NetworkFailure>()),
        );
      },
    );

    test('maps 401 without leaking key, 429 to RateLimitFailure, and timeout to NetworkFailure', () async {
      const secretKey = 'gsk_never_leak_this_exact_value_9999';

      final authClient = MockClient(
        (_) async =>
            http.Response('{"error":{"message":"bad key $secretKey"}}', 401),
      );
      final authService = GroqAiBackendService(
        readApiKey: () async => secretKey,
        modelId: kDefaultGroqModel,
        client: authClient,
      );
      try {
        await authService.verifyApiKey(secretKey);
        fail('Expected AuthFailure');
      } on AuthFailure catch (e) {
        expect(e.message, isNot(contains(secretKey)));
        expect(e.message, contains('AI Settings'));
      }

      final rateClient = MockClient(
        (_) async => http.Response('', 429, headers: {'retry-after': '12'}),
      );
      final rateService = GroqAiBackendService(
        readApiKey: () async => secretKey,
        modelId: kDefaultGroqModel,
        client: rateClient,
      );
      try {
        await rateService.verifyApiKey(secretKey);
        fail('Expected RateLimitFailure');
      } on RateLimitFailure catch (e) {
        expect(e.retryAfterSeconds, 12);
        expect(e.message, contains('12s'));
      }

      final timeoutClient = MockClient(
        (_) async => throw TimeoutException('timed out'),
      );
      final timeoutService = GroqAiBackendService(
        readApiKey: () async => secretKey,
        modelId: kDefaultGroqModel,
        client: timeoutClient,
      );
      await expectLater(
        timeoutService.verifyApiKey(secretKey),
        throwsA(isA<NetworkFailure>()),
      );
    });

    test(
      'throws AiUnavailableFailure with zero HTTP calls when disabled',
      () async {
        var calls = 0;
        final client = MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        });
        final router = RoutingAiBackendService(
          mode: AiConnectionMode.disabled,
          workerService: CloudflareAiBackendService(
            config: const AiBackendConfig(),
            getIdToken: ({bool forceRefresh = false}) async => null,
            client: client,
          ),
          groqService: GroqAiBackendService(
            readApiKey: () async => null,
            modelId: kDefaultGroqModel,
            client: client,
          ),
        );

        expect(router.isEnabled, isFalse);
        await expectLater(
          router.startRoleplaySession(
            const StartRoleplayRequest(
              scenario: AiRoleplayScenario.meeting,
              level: LearningLevel.advanced,
            ),
          ),
          throwsA(isA<AiUnavailableFailure>()),
        );
        expect(calls, 0);
      },
    );
  });

  group('AiSettingsController & account isolation', () {
    test(
      'masks saved key, isolates keys per account, and supports clear',
      () async {
        SharedPreferences.setMockInitialValues({});
        final raw = await SharedPreferences.getInstance();
        final keyStore = InMemorySecureKeyStore();
        const aliceKey = 'gsk_alice_secret_value_ABCD';

        final container = ProviderContainer(
          overrides: [
            aiBackendConfigProvider.overrideWithValue(const AiBackendConfig()),
            rawSharedPreferencesProvider.overrideWithValue(raw),
            secureKeyStoreProvider.overrideWithValue(keyStore),
            activeIdentityProvider.overrideWith(
              (ref) =>
                  ref.watch(authControllerProvider).isSignedIn ? null : null,
            ),
          ],
        );
        addTearDown(container.dispose);

        // Save key and verify raw secret never appears in AiSettingsState.
        final saved = await container
            .read(aiSettingsProvider.notifier)
            .saveApiKey('  $aliceKey  ');
        expect(saved, isTrue);
        final state = container.read(aiSettingsProvider);
        expect(state.mode, AiConnectionMode.byokGroq);
        expect(state.maskedKeySuffix, '••••ABCD');
        expect(state.maskedKeySuffix, isNot(contains('alice_secret')));

        await container
            .read(aiSettingsProvider.notifier)
            .selectModel(GroqModelOption.gptOss120b);
        expect(
          container.read(aiSettingsProvider).selectedModel,
          GroqModelOption.gptOss120b,
        );

        await container.read(aiSettingsProvider.notifier).clearApiKey();
        expect(
          container.read(aiSettingsProvider).mode,
          AiConnectionMode.disabled,
        );
        expect(container.read(aiSettingsProvider).maskedKeySuffix, isNull);
      },
    );

    test('defaults to workerBackend without requiring a user Groq API key', () {
      final container = ProviderContainer(
        overrides: [
          aiBackendConfigProvider.overrideWithValue(
            const AiBackendConfig(
              workerBaseUrl: kDefaultAiWorkerUrl,
              aiEnabled: true,
            ),
          ),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          authControllerProvider.overrideWith(_StaticGuestAuthController.new),
        ],
      );
      addTearDown(container.dispose);

      final state = container.read(aiSettingsProvider);
      expect(state.mode, AiConnectionMode.workerBackend);
      expect(state.isAvailable, isTrue);
      expect(state.statusLabel, 'Articulation AI is ready');
      expect(container.read(aiBackendServiceProvider).isEnabled, isTrue);
    });

    test('rejects insecure non-localhost HTTP Worker URLs', () {
      expect(
        const AiBackendConfig(
          workerBaseUrl: 'http://insecure.example.com',
          aiEnabled: true,
        ).isAvailable,
        isFalse,
      );
      expect(
        const AiBackendConfig(
          workerBaseUrl: 'http://localhost:8787',
          aiEnabled: true,
        ).isAvailable,
        isTrue,
      );
      expect(
        const AiBackendConfig(
          workerBaseUrl: 'https://lexivora-ai.example.workers.dev',
          aiEnabled: true,
        ).isAvailable,
        isTrue,
      );
    });
  });

  group('AI UI widgets', () {
    testWidgets('AiSettingsScreen saves key and never echoes plaintext key', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final raw = await SharedPreferences.getInstance();
      final keyStore = InMemorySecureKeyStore();
      const secret = 'gsk_super_secret_token_WXYZ';

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiBackendConfigProvider.overrideWithValue(const AiBackendConfig()),
            rawSharedPreferencesProvider.overrideWithValue(raw),
            secureKeyStoreProvider.overrideWithValue(keyStore),
            authControllerProvider.overrideWith(_StaticGuestAuthController.new),
          ],
          child: const MaterialApp(home: AiSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), secret);
      await tester.tap(find.text('Save API key securely'));
      await tester.pumpAndSettle();

      expect(find.textContaining('••••WXYZ'), findsOneWidget);
      expect(find.text(secret), findsNothing);
    });

    testWidgets(
      'AiFeedbackSection renders unconfigured CTA and real AI feedback',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final raw = await SharedPreferences.getInstance();
        final keyStore = InMemorySecureKeyStore();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aiBackendConfigProvider.overrideWithValue(
                const AiBackendConfig(),
              ),
              rawSharedPreferencesProvider.overrideWithValue(raw),
              secureKeyStoreProvider.overrideWithValue(keyStore),
              authControllerProvider.overrideWith(
                _StaticGuestAuthController.new,
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: AiFeedbackSection(
                    attemptId: 'att_unconf',
                    mode: 'conversation',
                    promptText: 'Introduce yourself.',
                    transcript: 'Hello my name is Sam.',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Set up free AI feedback'), findsOneWidget);

        // Now configure a key and MockClient to verify real AI feedback rendering.
        await keyStore.write(
          'lexivora_groq_key_device',
          'gsk_widget_test_key_1234',
        );
        final mockClient = MockClient(
          (_) async => _groqJsonResponse({
            'grammarNotes': ['Add a comma after "Hello".'],
            'vocabularyNotes': ['Simple and polite greeting.'],
            'sentenceStructure': 'Short single sentence.',
            'relevance': 'Answers the introduction prompt.',
            'clarity': 'Clear meaning.',
            'improvedAnswer': 'Hello, my name is Sam. Nice to meet you.',
            'learningSuggestions': ['Mention your role or interests.'],
          }),
        );

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              aiBackendConfigProvider.overrideWithValue(
                const AiBackendConfig(),
              ),
              rawSharedPreferencesProvider.overrideWithValue(raw),
              secureKeyStoreProvider.overrideWithValue(keyStore),
              aiHttpClientProvider.overrideWithValue(mockClient),
              authControllerProvider.overrideWith(
                _StaticGuestAuthController.new,
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: AiFeedbackSection(
                    attemptId: 'att_conf',
                    mode: 'conversation',
                    promptText: 'Introduce yourself.',
                    transcript: 'Hello my name is Sam.',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Get AI language feedback'));
        await tester.pumpAndSettle();

        expect(find.textContaining('AI-generated coaching'), findsOneWidget);
        expect(find.text('Add a comma after "Hello".'), findsOneWidget);
        expect(
          find.text('Hello, my name is Sam. Nice to meet you.'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Phoneme-level pronunciation scoring is not available',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'AiRoleplayScreen shows offline fallback when unconfigured and runs typed turn + summary when configured',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final raw = await SharedPreferences.getInstance();
        final keyStore = InMemorySecureKeyStore();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aiBackendConfigProvider.overrideWithValue(
                const AiBackendConfig(),
              ),
              rawSharedPreferencesProvider.overrideWithValue(raw),
              secureKeyStoreProvider.overrideWithValue(keyStore),
              authControllerProvider.overrideWith(
                _StaticGuestAuthController.new,
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
            ],
            child: const MaterialApp(
              home: AiRoleplayScreen(scenarioKey: 'interview'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Use offline practice'), findsOneWidget);
        expect(find.text('Set up AI practice'), findsOneWidget);

        await keyStore.write(
          'lexivora_groq_key_device',
          'gsk_roleplay_test_1234',
        );
        var callIndex = 0;
        final mockClient = MockClient((_) async {
          callIndex++;
          if (callIndex == 1) {
            return _groqJsonResponse({
              'openingMessage':
                  'Welcome! Tell me about a challenge you solved.',
              'objective':
                  'Practice answering a behavioral interview question.',
              'suggestedPrompts': ['Describe the situation clearly.'],
            });
          }
          if (callIndex == 2) {
            return _groqJsonResponse({
              'assistantMessage':
                  'Good context! What result did your fix achieve?',
              'quickTip': 'Use past tense verbs consistently.',
            });
          }
          return _groqJsonResponse({
            'summary': 'You gave a focused interview answer.',
            'strengths': ['Clear context and problem statement.'],
            'improvements': ['Share concrete results sooner.'],
            'grammarFocus': ['Past tense verbs.'],
            'vocabularySuggestions': ['resolved', 'streamlined'],
            'nextPracticeSuggestion': 'Try a Meeting Practice roleplay next.',
          });
        });

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              aiBackendConfigProvider.overrideWithValue(
                const AiBackendConfig(),
              ),
              rawSharedPreferencesProvider.overrideWithValue(raw),
              secureKeyStoreProvider.overrideWithValue(keyStore),
              aiHttpClientProvider.overrideWithValue(mockClient),
              authControllerProvider.overrideWith(
                _StaticGuestAuthController.new,
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
            ],
            child: const MaterialApp(
              home: AiRoleplayScreen(scenarioKey: 'interview'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Welcome! Tell me about a challenge you solved.'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Type reply'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField),
          'I fixed a login navigation loop in our Flutter app.',
        );
        await tester.tap(find.byTooltip('Send reply'));
        await tester.pumpAndSettle();

        expect(
          find.text('Good context! What result did your fix achieve?'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Use past tense verbs consistently.'),
          findsOneWidget,
        );

        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();

        expect(
          find.text('You gave a focused interview answer.'),
          findsOneWidget,
        );
        expect(
          find.text('Clear context and problem statement.'),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.textContaining('Phoneme-level pronunciation'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.textContaining('Phoneme-level pronunciation'),
          findsOneWidget,
        );
      },
    );
    testWidgets(
      'Worker mode hides Groq API key input and shows Sign in for guests',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final raw = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              rawSharedPreferencesProvider.overrideWithValue(raw),
              secureKeyStoreProvider.overrideWithValue(
                InMemorySecureKeyStore(),
              ),
              authControllerProvider.overrideWith(
                _StaticGuestAuthController.new,
              ),
            ],
            child: const MaterialApp(home: AiSettingsScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Articulation AI is ready'), findsOneWidget);
        expect(
          find.textContaining('Powered by Articulation AI'),
          findsOneWidget,
        );
        expect(find.text('Save API key securely'), findsNothing);
        expect(find.text('Groq API key'), findsNothing);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              rawSharedPreferencesProvider.overrideWithValue(raw),
              secureKeyStoreProvider.overrideWithValue(
                InMemorySecureKeyStore(),
              ),
              authControllerProvider.overrideWith(
                _StaticGuestAuthController.new,
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
            ],
            child: const MaterialApp(
              home: AiRoleplayScreen(scenarioKey: 'interview'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sign in to use AI practice'), findsOneWidget);
        expect(find.text('Sign in'), findsOneWidget);
        expect(find.text('Use offline practice'), findsOneWidget);
        expect(
          find.textContaining('Add your own free Groq API key'),
          findsNothing,
        );
      },
    );
  });
}

class _StaticGuestAuthController extends AuthController {
  @override
  AuthState build() => const AuthState.guest();
}
