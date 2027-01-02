import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/features/ai_backend/application/ai_backend_providers.dart';
import 'package:lexivora/features/ai_backend/application/ai_roleplay_controller.dart';
import 'package:lexivora/features/ai_backend/domain/ai_backend_service.dart';
import 'package:lexivora/features/ai_backend/domain/ai_models.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/application/speaking_session_controller.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/domain/structured_speaking_mode.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _MultiSegmentSpeechService implements SpeechRecognitionService {
  int startCalls = 0;
  int cancelCalls = 0;
  int stopCalls = 0;
  final List<Duration> listenForHistory = [];
  final List<Duration> pauseForHistory = [];
  final List<bool> dictationHistory = [];

  SpeechResultCallback? _onResult;
  SpeechErrorCallback? _onError;
  SpeechStatusCallback? _onStatus;

  @override
  bool get isAvailable => true;

  @override
  bool get isListening => _onResult != null;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<void> startListening({
    required SpeechResultCallback onResult,
    required SpeechErrorCallback onError,
    required SpeechStatusCallback onStatus,
    Duration listenFor = const Duration(seconds: 15),
    Duration pauseFor = const Duration(seconds: 3),
    String? localeId,
    bool useDictationMode = false,
  }) async {
    startCalls++;
    listenForHistory.add(listenFor);
    pauseForHistory.add(pauseFor);
    dictationHistory.add(useDictationMode);
    _onResult = onResult;
    _onError = onError;
    _onStatus = onStatus;
    onStatus(SpeechRecognitionStatus.listening);
  }

  void emitPartial(String text) => _onResult?.call(
    SpeechRecognitionResultEvent(recognizedWords: text, isFinal: false),
  );

  void emitFinal(String text) => _onResult?.call(
    SpeechRecognitionResultEvent(recognizedWords: text, isFinal: true),
  );

  void emitError(SpeechRecognitionErrorKind kind, String message) =>
      _onError?.call(SpeechRecognitionErrorEvent(kind: kind, message: message));

  void emitStatus(SpeechRecognitionStatus status) => _onStatus?.call(status);

  @override
  Future<void> stopListening() async {
    stopCalls++;
  }

  @override
  Future<void> cancelListening() async {
    cancelCalls++;
    _onResult = null;
    _onError = null;
    _onStatus = null;
  }

  @override
  Future<void> dispose() async {
    await cancelListening();
  }
}

class _StubAiBackendService implements AiBackendService {
  String? lastUserTranscript;

  @override
  bool get isEnabled => true;

  @override
  Future<EvaluateSpeakingResponse> evaluateSpeakingResponse(
    EvaluateSpeakingRequest request,
  ) async => throw UnimplementedError();

  @override
  Future<StartRoleplayResponse> startRoleplaySession(
    StartRoleplayRequest request,
  ) async => StartRoleplayResponse(
    sessionId: 'rp_1',
    scenario: request.scenario,
    openingMessage: 'Hello, tell me about your day.',
    objective: 'Practice daily speaking',
    maxTurns: 4,
  );

  @override
  Future<ContinueRoleplayResponse> continueRoleplaySession(
    ContinueRoleplayRequest request,
  ) async {
    lastUserTranscript = request.userTranscript;
    return ContinueRoleplayResponse(
      sessionId: request.sessionId,
      turnIndex: 1,
      assistantMessage: 'That sounds great!',
      quickTip: 'Keep speaking naturally.',
      isComplete: false,
      remainingTurns: 3,
    );
  }

  @override
  Future<CompleteRoleplayResponse> completeRoleplaySession(
    CompleteRoleplayRequest request,
  ) async => CompleteRoleplayResponse(
    sessionId: 'rp_1',
    summary: 'Nice conversation.',
    nextPracticeSuggestion: 'Try another scenario.',
  );
}

void main() {
  group('appendTranscriptSegment', () {
    test('joins distinct segments and deduplicates cumulative prefixes', () {
      expect(appendTranscriptSegment('', 'hello world'), 'hello world');
      expect(
        appendTranscriptSegment('hello world', 'how are you'),
        'hello world how are you',
      );
      expect(
        appendTranscriptSegment('hello world', 'hello world how are you'),
        'hello world how are you',
      );
      expect(
        appendTranscriptSegment('hello world', 'hello world'),
        'hello world',
      );
    });
  });

  group('Task 29 — SpeakingSessionController continuous listening', () {
    test('auto-restarts across Android segment cuts for conversation/structured modes and preserves full transcript', () async {
      final speech = _MultiSegmentSpeechService();
      final prefs = FakePreferencesService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 10, 0)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(speakingSessionProvider.notifier);
      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'conv_1',
          type: SpeakingExerciseType.conversation,
          structuredMode: StructuredSpeakingMode.interviewPractice,
          difficulty: LearningLevel.intermediate,
          title: 'Tell me about a challenge',
          targetText: 'Describe a challenge you solved.',
          instruction: 'Answer aloud.',
        ),
      );

      await controller.startListening();
      expect(speech.listenForHistory.single, const Duration(seconds: 60));
      expect(speech.pauseForHistory.single, const Duration(seconds: 6));
      expect(speech.dictationHistory.single, isTrue);

      // Segment 1 cuts off prematurely after the user speaks sentence 1.
      speech.emitPartial('In my last project');
      speech.emitFinal('In my last project I improved build reliability.');
      await Future<void>.delayed(const Duration(milliseconds: 350));

      expect(speech.startCalls, 2);
      expect(
        container.read(speakingSessionProvider).phase,
        SpeakingSessionPhase.listening,
      );
      expect(
        container.read(speakingSessionProvider).partialTranscription,
        'In my last project I improved build reliability.',
      );

      // Segment 2 captures sentence 2 before the user taps Stop.
      speech.emitPartial('We added automated tests.');
      await controller.stopListening();
      speech.emitFinal('We added automated tests.');

      final result = container.read(speakingSessionProvider);
      expect(result.phase, SpeakingSessionPhase.resultAvailable);
      expect(
        result.finalTranscription,
        'In my last project I improved build reliability. We added automated tests.',
      );
    });

    test('stops restarting after consecutive empty segments to prevent infinite loops', () async {
      final speech = _MultiSegmentSpeechService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 10, 0)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(speakingSessionProvider.notifier);
      await controller.startSingleExercise(
        const SpeakingExercise(
          id: 'sent_1',
          type: SpeakingExerciseType.sentenceSpeaking,
          difficulty: LearningLevel.intermediate,
          title: 'articulate',
          targetText: 'She can articulate her ideas clearly.',
          instruction: 'Read aloud.',
        ),
      );

      await controller.startListening();
      expect(speech.listenForHistory.single, const Duration(seconds: 45));
      expect(speech.pauseForHistory.single, const Duration(seconds: 5));

      // First segment captures partial then hits noSpeech -> restarts once.
      speech.emitPartial('She can articulate');
      speech.emitError(SpeechRecognitionErrorKind.noSpeech, 'No speech.');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(speech.startCalls, 2);

      // Two consecutive empty noSpeech errors stop cleanly instead of looping.
      speech.emitError(SpeechRecognitionErrorKind.noSpeech, 'No speech.');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(speech.startCalls, 3);
      speech.emitError(SpeechRecognitionErrorKind.noSpeech, 'No speech.');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(speech.startCalls, 3);

      final result = container.read(speakingSessionProvider);
      expect(result.phase, SpeakingSessionPhase.resultAvailable);
      expect(result.finalTranscription, 'She can articulate');
    });
  });

  group('Task 29 — AiRoleplayController continuous listening', () {
    test('preserves multi-segment speech across Android cutoffs and submits combined text on Stop', () async {
      final speech = _MultiSegmentSpeechService();
      final aiBackend = _StubAiBackendService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
          aiBackendServiceProvider.overrideWithValue(aiBackend),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 10, 0)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(aiRoleplayControllerProvider.notifier);
      await controller.startSession(
        scenario: AiRoleplayScenario.everyday,
        level: LearningLevel.intermediate,
      );
      await controller.startListening();

      expect(speech.listenForHistory.single, const Duration(seconds: 60));
      expect(speech.pauseForHistory.single, const Duration(seconds: 6));

      // Segment 1 ends prematurely -> must NOT auto-submit yet!
      speech.emitFinal('Hi, I would like to book a table');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(aiBackend.lastUserTranscript, isNull);
      expect(speech.startCalls, 2);
      expect(
        container.read(aiRoleplayControllerProvider).status,
        AiRoleplayStatus.listening,
      );

      // Segment 2 finishes user thought -> tapping Stop sends combined reply.
      speech.emitPartial('for two people at seven.');
      await controller.stopListening();

      expect(
        aiBackend.lastUserTranscript,
        'Hi, I would like to book a table for two people at seven.',
      );
    });
  });
}
