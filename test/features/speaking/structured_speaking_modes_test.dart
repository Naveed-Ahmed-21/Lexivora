import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lexivora/app/router.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/features/practice/application/learning_level_controller.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/vocabulary_exposure.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/application/speaking_session_controller.dart';
import 'package:lexivora/features/speaking/data/local_speaking_repository.dart';
import 'package:lexivora/features/speaking/data/structured_speaking_exercises.dart';
import 'package:lexivora/features/speaking/domain/speaking_exercise_generator.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/domain/structured_speaking_mode.dart';
import 'package:lexivora/features/speaking/presentation/speaking_exercise_selection_screen.dart';
import 'package:lexivora/features/speaking/presentation/speaking_history_screen.dart';
import 'package:lexivora/features/speaking/presentation/speaking_home_screen.dart';
import 'package:lexivora/features/speaking/presentation/speaking_session_screen.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  group('Structured speaking exercise catalog', () {
    test('meets minimum counts, unique IDs, valid difficulties, and mode assignments', () {
      expect(kDailyConversationExercises.length, greaterThanOrEqualTo(15));
      expect(kInterviewPracticeExercises.length, greaterThanOrEqualTo(15));
      expect(kMeetingPracticeExercises.length, greaterThanOrEqualTo(15));
      expect(kOneMinuteSpeakingExercises.length, greaterThanOrEqualTo(20));
      expect(kAllStructuredSpeakingExercises.length, greaterThanOrEqualTo(65));

      final ids = <String>{};
      for (final mode in StructuredSpeakingMode.values) {
        final items = structuredExercisesForMode(mode);
        expect(items, isNotEmpty);
        expect(StructuredSpeakingMode.tryFromKey(mode.key), mode);

        final levelsSeen = <LearningLevel>{};
        for (final item in items) {
          expect(ids.add(item.id), isTrue, reason: 'Duplicate ID: ${item.id}');
          expect(item.structuredMode, mode);
          expect(item.type, SpeakingExerciseType.conversation);
          expect(item.title.trim(), isNotEmpty);
          expect(item.targetText.trim(), isNotEmpty);
          expect(item.instruction.trim(), isNotEmpty);
          expect(item.scenario?.trim(), isNotEmpty);
          expect(item.targetDurationSeconds, isNotNull);
          expect(item.targetDurationSeconds!, greaterThan(0));
          levelsSeen.add(item.difficulty);

          if (mode == StructuredSpeakingMode.interviewPractice) {
            expect(
              item.sampleResponse,
              isNull,
              reason:
                  'Interview prompts should not encourage memorized scripts.',
            );
            expect(item.talkingPoints, isNotEmpty);
          }
          if (mode == StructuredSpeakingMode.oneMinuteSpeaking) {
            expect(item.targetDurationSeconds, 60);
          }
        }
        expect(
          levelsSeen,
          equals({
            LearningLevel.beginner,
            LearningLevel.intermediate,
            LearningLevel.advanced,
          }),
        );
      }
      expect(StructuredSpeakingMode.tryFromKey('invalid_mode'), isNull);
    });

    test(
      'rotates recently completed exercises to the back using exposure records',
      () {
        const generator = SpeakingExerciseGenerator();
        final now = DateTime(2026, 12, 31, 12, 0);
        final allDaily = generator.getStructuredExercises(
          mode: StructuredSpeakingMode.dailyConversation,
          levelFilter: LearningLevel.beginner,
        );
        expect(allDaily.length, 8);
        final firstId = allDaily.first.id;

        final exposures = {
          VocabularyExposureRecord.keyFor(
            firstId,
            ExposureActivityType.conversation,
          ): VocabularyExposureRecord(
            itemId: firstId,
            activityType: ExposureActivityType.conversation,
            lastExposedAt: now.subtract(const Duration(minutes: 5)),
            lastCompletedAt: now.subtract(const Duration(minutes: 5)),
            recentExposureCount: 1,
          ),
        };

        final rotated = generator.getStructuredExercises(
          mode: StructuredSpeakingMode.dailyConversation,
          levelFilter: LearningLevel.beginner,
          exposureRecords: exposures,
          now: now,
        );
        expect(rotated.first.id, isNot(firstId));
        expect(rotated.last.id, firstId);
      },
    );
  });

  group('Structured speaking persistence compatibility', () {
    test('round-trips structured fields, loads legacy records, and rejects malformed values', () async {
      final prefs = FakePreferencesService();
      final legacy = {
        'attemptId': 'legacy_conv_1',
        'exerciseId': 'conv_001',
        'exerciseType': 'conversation',
        'learningLevel': 'beginner',
        'expectedText': 'Introduce yourself.',
        'recognizedText': 'Hello I am Maya.',
        'timestamp': DateTime(2026, 12, 20, 9, 0).toIso8601String(),
        'transcriptionMatched': null,
        'completed': true,
        'retryCount': 0,
      };
      final badMode = {
        ...legacy,
        'attemptId': 'bad_mode',
        'structuredMode': 'ai_roleplay',
      };
      final badTarget = {
        ...legacy,
        'attemptId': 'bad_target',
        'targetDurationSeconds': 0,
      };
      final badReached = {
        ...legacy,
        'attemptId': 'bad_reached',
        'reachedTargetDuration': 'yes',
      };
      await prefs.saveSpeakingAttemptsJson(
        jsonEncode([legacy, badMode, badTarget, badReached]),
      );

      final repo1 = LocalSpeakingRepository(preferencesService: prefs);
      final initial = await repo1.getAttempts();
      expect(initial.length, 1);
      expect(initial.first.structuredMode, isNull);
      expect(initial.first.exerciseTitle, isNull);
      expect(initial.first.targetDurationSeconds, isNull);
      expect(initial.first.reachedTargetDuration, isNull);

      final structured = SpeakingAttempt(
        attemptId: 'om_attempt_1',
        exerciseId: 'om_001',
        exerciseType: SpeakingExerciseType.conversation,
        learningLevel: LearningLevel.beginner,
        expectedText: 'Talk about a quiet place.',
        recognizedText: 'My favorite place is the park near home.',
        timestamp: DateTime(2026, 12, 31, 12, 0),
        transcriptionMatched: null,
        completed: true,
        sessionId: 'ss_one_minute_1',
        durationMs: 62000,
        wordsPerMinute: 90,
        structuredMode: StructuredSpeakingMode.oneMinuteSpeaking,
        exerciseTitle: 'My favorite place to relax',
        targetDurationSeconds: 60,
        reachedTargetDuration: true,
      );
      await repo1.saveAttempt(structured);

      final repo2 = LocalSpeakingRepository(preferencesService: prefs);
      final reloaded = await repo2.getAttempts();
      expect(reloaded.length, 2);
      final saved = reloaded.firstWhere((a) => a.attemptId == 'om_attempt_1');
      expect(saved.structuredMode, StructuredSpeakingMode.oneMinuteSpeaking);
      expect(saved.exerciseTitle, 'My favorite place to relax');
      expect(saved.targetDurationSeconds, 60);
      expect(saved.reachedTargetDuration, isTrue);
    });
  });

  group('One-minute timer & session controller integration', () {
    test('tracks early stop, target reached, retry reset, and single persisted attempt', () async {
      var clock = DateTime(2026, 12, 31, 12, 0, 0);
      final prefs = FakePreferencesService(
        learningLevelKey: LearningLevel.beginner.name,
      );
      final speech = FakeSpeechRecognitionService();
      final tts = FakeTtsService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => clock),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(speakingSessionProvider.notifier);
      await controller.startStructuredSession(
        mode: StructuredSpeakingMode.oneMinuteSpeaking,
        preferredLevel: LearningLevel.beginner,
        maxCount: 1,
      );

      var state = container.read(speakingSessionProvider);
      expect(state.structuredMode, StructuredSpeakingMode.oneMinuteSpeaking);
      expect(state.isTimedOneMinuteExercise, isTrue);
      expect(state.remainingTargetSeconds, 60);

      // Early stop at 25 seconds.
      await controller.startListening();
      clock = clock.add(const Duration(seconds: 25));
      await controller.stopListening();
      speech.emitFinal('My favorite quiet place is the garden behind my home');

      state = container.read(speakingSessionProvider);
      expect(state.phase, SpeakingSessionPhase.resultAvailable);
      expect(state.targetReached, isFalse);
      expect(state.feedback?.comparison, isNull); // open-ended, no exact match

      // Retry must clear timer, duration, and transcript cleanly.
      await controller.retryCurrent();
      state = container.read(speakingSessionProvider);
      expect(state.elapsedListeningSeconds, 0);
      expect(state.listeningDuration, isNull);
      expect(state.targetReached, isFalse);
      expect(state.retryCount, 1);

      // Second try reaches 61 seconds.
      await controller.startListening();
      clock = clock.add(const Duration(seconds: 61));
      await controller.stopListening();
      speech.emitFinal(
        'I enjoy visiting the peaceful park near the lake every weekend morning',
      );

      state = container.read(speakingSessionProvider);
      expect(state.targetReached, isTrue);
      expect(state.elapsedListeningSeconds, 61);

      // Save twice must not duplicate attempts.
      await controller.saveAndContinue();
      final attempts = await container.read(speakingAttemptsProvider.future);
      expect(attempts.length, 1);
      expect(
        attempts.first.structuredMode,
        StructuredSpeakingMode.oneMinuteSpeaking,
      );
      expect(attempts.first.reachedTargetDuration, isTrue);
      expect(attempts.first.targetDurationSeconds, 60);
      expect(attempts.first.transcriptionMatched, isNull);
      expect(attempts.first.wordMatchPercent, isNull);
    });
  });

  group('Structured speaking modes UI', () {
    Widget buildRoutedApp({
      required FakePreferencesService prefs,
      required FakeSpeechRecognitionService speech,
      String initialLocation = AppRoutes.speaking,
    }) {
      final router = GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: AppRoutes.speaking,
            builder: (_, _) => const SpeakingHomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.speakingExercises,
            builder: (_, state) => SpeakingExerciseSelectionScreen(
              exerciseTypeKey: state.pathParameters['type'] ?? '',
            ),
          ),
          GoRoute(
            path: AppRoutes.speakingSession,
            builder: (_, _) => const SpeakingSessionScreen(),
          ),
          GoRoute(
            path: AppRoutes.speakingHistory,
            builder: (_, _) => const SpeakingHistoryScreen(),
          ),
        ],
      );

      return ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      );
    }

    testWidgets(
      'displays all four structured modes on compact screen at 1.3x scale and filters without changing global level',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          learningLevelKey: LearningLevel.beginner.name,
        );
        final speech = FakeSpeechRecognitionService();

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: buildRoutedApp(prefs: prefs, speech: speech),
          ),
        );
        await tester.pumpAndSettle();

        final scrollable = find.byType(Scrollable).first;
        for (final mode in StructuredSpeakingMode.values) {
          await tester.scrollUntilVisible(
            find.text(mode.label),
            200,
            scrollable: scrollable,
          );
          expect(find.text(mode.label), findsOneWidget);
        }
        expect(tester.takeException(), isNull);

        // Open Interview Practice and switch filter to Advanced without
        // changing the learner's persisted global Beginner preference.
        await tester.scrollUntilVisible(
          find.text('Interview Practice'),
          -200,
          scrollable: scrollable,
        );
        await tester.ensureVisible(find.text('Interview Practice'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Interview Practice'));
        await tester.pumpAndSettle();

        expect(find.byType(SpeakingExerciseSelectionScreen), findsOneWidget);
        final selScrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('8 exercises available'),
          150,
          scrollable: selScrollable,
        );
        expect(find.text('8 exercises available'), findsOneWidget);
        await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Advanced'));
        await tester.tap(find.widgetWithText(ChoiceChip, 'Advanced'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Resolving team disagreement'),
          150,
          scrollable: selScrollable,
        );
        expect(find.text('Resolving team disagreement'), findsOneWidget);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SpeakingExerciseSelectionScreen)),
        );
        expect(
          container.read(learningLevelProvider).level,
          LearningLevel.beginner,
        );

        // Start an exercise and confirm open-ended guidance renders cleanly.
        await tester.ensureVisible(find.text('Resolving team disagreement'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Resolving team disagreement'));
        await tester.pumpAndSettle();

        expect(find.text('Suggested talking points'), findsOneWidget);
        expect(find.text('Show sample response'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows structured mode title and target chip in SpeakingHistoryScreen',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        await prefs.saveSpeakingAttemptsJson(
          jsonEncode([
            SpeakingAttempt(
              attemptId: 'hist_om_1',
              exerciseId: 'om_001',
              exerciseType: SpeakingExerciseType.conversation,
              learningLevel: LearningLevel.beginner,
              expectedText: 'Talk about a quiet place.',
              recognizedText: 'I relax at the library.',
              timestamp: DateTime(2026, 12, 31, 10, 0),
              transcriptionMatched: null,
              completed: true,
              durationMs: 60000,
              wordsPerMinute: 70,
              structuredMode: StructuredSpeakingMode.oneMinuteSpeaking,
              exerciseTitle: 'My favorite place to relax',
              targetDurationSeconds: 60,
              reachedTargetDuration: true,
            ).toMap(),
          ]),
        );

        await tester.pumpWidget(
          buildRoutedApp(
            prefs: prefs,
            speech: FakeSpeechRecognitionService(),
            initialLocation: AppRoutes.speakingHistory,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('One-Minute Speaking'), findsOneWidget);
        expect(find.text('My favorite place to relax'), findsOneWidget);
        expect(find.text('60s target reached'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
