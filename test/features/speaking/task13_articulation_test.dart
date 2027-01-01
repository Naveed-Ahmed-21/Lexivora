import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/identity/identity_providers.dart';
import 'package:lexivora/core/services/firebase_initializer.dart';
import 'package:lexivora/features/auth/application/auth_providers.dart';
import 'package:lexivora/features/auth/domain/auth_models.dart';
import 'package:lexivora/features/auth/domain/auth_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/application/speaking_session_controller.dart';
import 'package:lexivora/features/speaking/data/structured_speaking_exercises.dart';
import 'package:lexivora/features/speaking/domain/speaking_feedback.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/domain/structured_speaking_mode.dart';
import 'package:lexivora/shared/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_services.dart';

class _TestAuthRepo implements AuthRepository {
  final _ctrl = StreamController<AuthUserProfile?>.broadcast();
  AuthUserProfile? _user;

  void switchTo(AuthUserProfile? user) {
    _user = user;
    _ctrl.add(user);
  }

  @override
  bool get isConfigured => true;

  @override
  AuthUserProfile? get currentUser => _user;

  @override
  Stream<AuthUserProfile?> authStateChanges() => _ctrl.stream;

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async => throw UnimplementedError();

  @override
  Future<AuthUserProfile> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async => throw UnimplementedError();

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async => switchTo(null);

  @override
  Future<AuthUserProfile?> updateDisplayName(String displayName) async => _user;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => null;

  Future<void> dispose() => _ctrl.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Task 13 Speaking Pace Bands & Delivery Metrics', () {
    test('classifies slow, steady, brisk, and very fast WPM accurately', () {
      expect(SpeakingPaceBand.fromWpm(null), isNull);
      expect(SpeakingPaceBand.fromWpm(75), SpeakingPaceBand.verySlow);
      expect(SpeakingPaceBand.fromWpm(120), SpeakingPaceBand.steady);
      expect(SpeakingPaceBand.fromWpm(170), SpeakingPaceBand.brisk);
      expect(SpeakingPaceBand.fromWpm(210), SpeakingPaceBand.veryFast);
    });

    test(
      'withholds WPM and band on short recordings and single-word exercises',
      () {
        final tooShort = SpeakingPace.calculate(
          duration: const Duration(milliseconds: 900),
          recognizedWordCount: 5,
          exerciseType: SpeakingExerciseType.conversation,
        );
        expect(tooShort, isNotNull);
        expect(tooShort!.wordsPerMinute, isNull);
        expect(tooShort.paceBand, isNull);

        final singleWord = SpeakingPace.calculate(
          duration: const Duration(seconds: 3),
          recognizedWordCount: 1,
          exerciseType: SpeakingExerciseType.wordPronunciation,
        );
        expect(singleWord!.wordsPerMinute, isNull);
        expect(singleWord.paceBand, isNull);

        final steady = SpeakingPace.calculate(
          duration: const Duration(seconds: 30),
          recognizedWordCount: 60,
          exerciseType: SpeakingExerciseType.conversation,
        );
        expect(steady!.wordsPerMinute, 120);
        expect(steady.paceBand, SpeakingPaceBand.steady);
      },
    );

    test('SpeakingStats sums total duration and recognized word count', () {
      final stats = SpeakingStats.fromAttempts([
        SpeakingAttempt(
          attemptId: 's1',
          exerciseId: 'om_028',
          exerciseType: SpeakingExerciseType.conversation,
          learningLevel: LearningLevel.beginner,
          expectedText: 'Introduce yourself',
          recognizedText: 'Hello my name is Asha',
          timestamp: DateTime.utc(2027, 1, 1, 10),
          transcriptionMatched: null,
          completed: true,
          durationMs: 60000,
          wordsPerMinute: 110,
          sessionId: 'sess_1',
        ),
        SpeakingAttempt(
          attemptId: 's2',
          exerciseId: 'om_029',
          exerciseType: SpeakingExerciseType.conversation,
          learningLevel: LearningLevel.beginner,
          expectedText: 'Describe your routine',
          recognizedText: 'I wake up early',
          timestamp: DateTime.utc(2027, 1, 1, 10, 5),
          transcriptionMatched: null,
          completed: true,
          durationMs: 15000,
          sessionId: 'sess_2',
        ),
      ]);
      expect(stats.completedSessions, 2);
      expect(stats.totalDurationMs, 75000);
      expect(stats.formattedTotalDuration, '1m 15s');
      expect(stats.totalRecognizedWordCount, 9);
    });
  });

  group('Task 13 One-Minute Topics & Typed Roleplay Flow', () {
    test('catalog includes all 6 requested topics balanced across levels', () {
      final oneMin = structuredExercisesForMode(
        StructuredSpeakingMode.oneMinuteSpeaking,
      );
      expect(oneMin.length, 33);
      expect(kAllStructuredSpeakingExercises.length, 105);

      final titles = oneMin.map((e) => e.title.toLowerCase()).toSet();
      expect(titles, contains('introduce yourself'));
      expect(titles, contains('describe your daily routine'));
      expect(titles, contains('describe your favourite book'));
      expect(titles, contains('talk about your career goals'));
      expect(titles, contains('explain why communication matters'));
      expect(titles, contains('describe a memorable experience'));
    });

    test(
      'typed roleplay response skips fake WPM, saves, and completes session',
      () async {
        SharedPreferences.setMockInitialValues({});
        final raw = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [
            rawSharedPreferencesProvider.overrideWithValue(raw),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            speechRecognitionServiceProvider.overrideWithValue(
              FakeSpeechRecognitionService(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container.read(guestSessionProvider.notifier).continueAsGuest();
        final exercise = kDailyConversationExercises.first;
        final notifier = container.read(speakingSessionProvider.notifier);
        await notifier.startSingleExercise(exercise);

        notifier.submitTypedResponse('Hello, I just moved in next door.');
        final resultState = container.read(speakingSessionProvider);
        expect(resultState.phase, SpeakingSessionPhase.resultAvailable);
        expect(
          resultState.finalTranscription,
          'Hello, I just moved in next door.',
        );
        expect(resultState.listeningDuration, isNull);
        expect(resultState.feedback?.wordsPerMinute, isNull);

        final saved = await notifier.saveAndContinue();
        expect(saved, isTrue);
        expect(
          container.read(speakingSessionProvider).phase,
          SpeakingSessionPhase.completed,
        );

        final attempts = await container.read(speakingAttemptsProvider.future);
        expect(attempts.length, 1);
        expect(
          attempts.first.recognizedText,
          'Hello, I just moved in next door.',
        );
        expect(attempts.first.durationMs, isNull);
      },
    );

    test('handles permission denied and unavailable STT cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final raw = await SharedPreferences.getInstance();
      final speech = FakeSpeechRecognitionService(
        available: true,
        permissionGranted: false,
      );
      final container = ProviderContainer(
        overrides: [
          rawSharedPreferencesProvider.overrideWithValue(raw),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
          speechRecognitionServiceProvider.overrideWithValue(speech),
        ],
      );
      addTearDown(container.dispose);

      await container.read(guestSessionProvider.notifier).continueAsGuest();
      final notifier = container.read(speakingSessionProvider.notifier);
      await notifier.startSingleExercise(kOneMinuteSpeakingExercises.last);
      await notifier.startListening();
      expect(
        container.read(speakingSessionProvider).phase,
        SpeakingSessionPhase.permissionDenied,
      );

      speech.permissionGranted = true;
      speech.startFailure = const SpeechRecognitionFailure(
        'Engine unavailable',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
      await notifier.startListening();
      expect(
        container.read(speakingSessionProvider).phase,
        SpeakingSessionPhase.recognitionUnavailable,
      );
    });

    test(
      'isolates speaking history cleanly between User A and User B',
      () async {
        SharedPreferences.setMockInitialValues({});
        final raw = await SharedPreferences.getInstance();
        final authRepo = _TestAuthRepo();
        addTearDown(authRepo.dispose);

        final container = ProviderContainer(
          overrides: [
            rawSharedPreferencesProvider.overrideWithValue(raw),
            firebaseStatusProvider.overrideWithValue(
              const FirebaseInitStatus(state: FirebaseInitState.configured),
            ),
            authRepositoryProvider.overrideWithValue(authRepo),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            speechRecognitionServiceProvider.overrideWithValue(
              FakeSpeechRecognitionService(),
            ),
          ],
        );
        addTearDown(container.dispose);

        authRepo.switchTo(
          const AuthUserProfile(uid: 'uid_A', email: 'a@example.com'),
        );
        await Future<void>.delayed(Duration.zero);

        final notifier = container.read(speakingSessionProvider.notifier);
        await notifier.startSingleExercise(kOneMinuteSpeakingExercises.last);
        notifier.submitTypedResponse('User A memorable story');
        await notifier.saveAndContinue();

        expect(
          (await container.read(speakingAttemptsProvider.future)).length,
          1,
        );

        // Switch to User B -> must see 0 speaking attempts.
        authRepo.switchTo(
          const AuthUserProfile(uid: 'uid_B', email: 'b@example.com'),
        );
        await Future<void>.delayed(Duration.zero);
        expect(await container.read(speakingAttemptsProvider.future), isEmpty);

        // Switch back to User A -> User A's attempt persists.
        authRepo.switchTo(
          const AuthUserProfile(uid: 'uid_A', email: 'a@example.com'),
        );
        await Future<void>.delayed(Duration.zero);
        final restored = await container.read(speakingAttemptsProvider.future);
        expect(restored.length, 1);
        expect(restored.first.recognizedText, 'User A memorable story');
      },
    );
  });
}
