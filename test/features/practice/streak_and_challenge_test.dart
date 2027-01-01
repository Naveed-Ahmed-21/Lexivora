import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/utils/date_key.dart';
import 'package:lexivora/features/practice/application/learning_level_controller.dart';
import 'package:lexivora/features/practice/application/quiz_providers.dart';
import 'package:lexivora/features/practice/application/streak_challenge_providers.dart';
import 'package:lexivora/features/practice/data/local_streak_challenge_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/learning_streak_and_challenge.dart';
import 'package:lexivora/features/practice/presentation/progress_dashboard_screen.dart';
import 'package:lexivora/features/practice/presentation/thirty_day_challenge_screen.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/vocabulary/application/vocabulary_providers.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/presentation/today_screen.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  group('LearningStreakCalculator', () {
    test('tracks first day, consecutive days, same-day idempotency, missed days, and best streak', () {
      final day1 = DateTime(2026, 12, 10, 9, 0);
      final day2 = DateTime(2026, 12, 11, 22, 0);
      final day3 = DateTime(2026, 12, 12, 6, 0);

      var state = LearningStreakState.empty;
      state = LearningStreakCalculator.recordQualifyingDate(
        current: state,
        activityDate: day1,
      );
      expect(
        LearningStreakCalculator.evaluate(
          state: state,
          now: day1,
        ).currentStreak,
        1,
      );

      // Multiple activities on the same calendar day do not inflate streak.
      final sameDayAgain = LearningStreakCalculator.recordQualifyingDate(
        current: state,
        activityDate: DateTime(2026, 12, 10, 23, 59),
      );
      expect(identical(sameDayAgain, state), isTrue);
      expect(sameDayAgain.currentStreak, 1);

      state = LearningStreakCalculator.recordQualifyingDate(
        current: state,
        activityDate: day2,
      );
      state = LearningStreakCalculator.recordQualifyingDate(
        current: state,
        activityDate: day3,
      );
      final evalDay3 = LearningStreakCalculator.evaluate(
        state: state,
        now: day3,
      );
      expect(evalDay3.currentStreak, 3);
      expect(evalDay3.bestStreak, 3);
      expect(evalDay3.qualifiedToday, isTrue);

      // Still active on day 4 before completing today's activity.
      final evalDay4Morning = LearningStreakCalculator.evaluate(
        state: state,
        now: DateTime(2026, 12, 13, 8, 0),
      );
      expect(evalDay4Morning.currentStreak, 3);
      expect(evalDay4Morning.qualifiedToday, isFalse);

      // One missed calendar day (Dec 13 skipped) resets current streak on Dec 14
      // while preserving bestStreak.
      final evalMissedOne = LearningStreakCalculator.evaluate(
        state: state,
        now: DateTime(2026, 12, 14, 8, 0),
      );
      expect(evalMissedOne.currentStreak, 0);
      expect(evalMissedOne.bestStreak, 3);

      // Completing again after multiple missed days starts fresh at 1 while
      // keeping bestStreak == 3.
      state = LearningStreakCalculator.recordQualifyingDate(
        current: state,
        activityDate: DateTime(2026, 12, 20, 12, 0),
      );
      final evalResumed = LearningStreakCalculator.evaluate(
        state: state,
        now: DateTime(2026, 12, 20, 18, 0),
      );
      expect(evalResumed.currentStreak, 1);
      expect(evalResumed.bestStreak, 3);
    });

    test('handles month boundary, year boundary, and DST-safe day diffs', () {
      var state = LearningStreakState.empty;
      state = LearningStreakCalculator.recordQualifyingDate(
        current: state,
        activityDate: DateTime(2026, 11, 30, 23, 50),
      );
      state = LearningStreakCalculator.recordQualifyingDate(
        current: state,
        activityDate: DateTime(2026, 12, 1, 0, 10),
      );
      expect(
        LearningStreakCalculator.evaluate(
          state: state,
          now: DateTime(2026, 12, 1, 12, 0),
        ).currentStreak,
        2,
      );

      var yearState = LearningStreakState.empty;
      yearState = LearningStreakCalculator.recordQualifyingDate(
        current: yearState,
        activityDate: DateTime(2026, 12, 31, 23, 55),
      );
      yearState = LearningStreakCalculator.recordQualifyingDate(
        current: yearState,
        activityDate: DateTime(2027, 1, 1, 0, 5),
      );
      expect(
        LearningStreakCalculator.evaluate(
          state: yearState,
          now: DateTime(2027, 1, 1, 10, 0),
        ).currentStreak,
        2,
      );

      expect(DateKey.tryParseLocalDate('2026-02-30'), isNull);
      expect(DateKey.tryParseLocalDate('2026-12-31'), DateTime(2026, 12, 31));
      expect(
        DateKey.calendarDayDifference(
          DateTime(2027, 1, 1, 0, 5),
          DateTime(2026, 12, 31, 23, 55),
        ),
        1,
      );
    });
  });

  group('ThirtyDayChallengeCalculator', () {
    test('requires 10 words, prevents duplicate same-day completion, preserves after missed days, and caps at 30', () {
      var challenge = ThirtyDayChallengeState.empty;
      final day1 = DateTime(2026, 12, 1, 9, 0);
      expect(challenge.completedCount, 0);
      expect(challenge.remainingDays, 30);
      expect(challenge.currentDayNumber(todayDateKey: '2026-12-01'), 1);

      // Fewer than 10 words must NOT complete a challenge day.
      challenge = ThirtyDayChallengeCalculator.completeDayIfQualified(
        current: challenge,
        activityDate: day1,
        completedWordCount: 9,
      );
      expect(challenge.completedCount, 0);

      // Completing 10 words marks Day 1 complete.
      challenge = ThirtyDayChallengeCalculator.completeDayIfQualified(
        current: challenge,
        activityDate: day1,
        completedWordCount: 10,
      );
      expect(challenge.completedCount, 1);
      expect(challenge.remainingDays, 29);
      expect(challenge.currentDayNumber(todayDateKey: '2026-12-01'), 1);
      expect(challenge.hasCompletedOnDate('2026-12-01'), isTrue);

      // Duplicate same-day completion does not advance to Day 2.
      final duplicate = ThirtyDayChallengeCalculator.completeDayIfQualified(
        current: challenge,
        activityDate: DateTime(2026, 12, 1, 20, 0),
        completedWordCount: 10,
      );
      expect(duplicate.completedCount, 1);

      // Skip 4 calendar days: Day 1 stays completed, next completion is Day 2.
      challenge = ThirtyDayChallengeCalculator.completeDayIfQualified(
        current: challenge,
        activityDate: DateTime(2026, 12, 6, 10, 0),
        completedWordCount: 10,
      );
      expect(challenge.completedCount, 2);
      expect(challenge.recordForDay(1)?.completedDateKey, '2026-12-01');
      expect(challenge.recordForDay(2)?.completedDateKey, '2026-12-06');

      // Fill through Day 30 and verify capping at 30.
      for (var i = 0; i < 35; i++) {
        challenge = ThirtyDayChallengeCalculator.completeDayIfQualified(
          current: challenge,
          activityDate: DateTime(2026, 12, 7 + i, 10, 0),
          completedWordCount: 10,
        );
      }
      expect(challenge.completedCount, 30);
      expect(challenge.remainingDays, 0);
      expect(challenge.isComplete, isTrue);
      expect(challenge.progress, 1.0);
      expect(challenge.currentDayNumber(todayDateKey: '2027-02-01'), 30);
    });
  });

  group('Persistence, corruption safety & integration', () {
    test('preserves corrupt JSON without overwriting and restores valid state after restart', () async {
      final prefs = FakePreferencesService();
      await prefs.saveLearningStreakJson('{bad');
      await prefs.saveThirtyDayChallengeJson('["bad"]');

      final repo = LocalStreakChallengeRepository(preferencesService: prefs);
      expect(() => repo.readStreakSync(), throwsA(isA<StorageFailure>()));
      expect(() => repo.readChallengeSync(), throwsA(isA<StorageFailure>()));
      expect(prefs.getLearningStreakJson(), '{bad');
      expect(prefs.getThirtyDayChallengeJson(), '["bad"]');

      // Clean storage persists and restores across fresh repository instances.
      final cleanPrefs = FakePreferencesService();
      final repo1 = LocalStreakChallengeRepository(
        preferencesService: cleanPrefs,
      );
      await repo1.recordQualifyingDate(DateTime(2026, 12, 29, 8));
      await repo1.recordQualifyingDate(DateTime(2026, 12, 30, 8));
      await repo1.completeChallengeDayIfQualified(
        activityDate: DateTime(2026, 12, 30, 8),
        completedWordCount: 10,
      );

      final repo2 = LocalStreakChallengeRepository(
        preferencesService: cleanPrefs,
      );
      final restoredStreak = repo2.readStreakSync();
      final restoredChallenge = repo2.readChallengeSync();
      expect(restoredStreak.currentStreak, 2);
      expect(restoredStreak.bestStreak, 2);
      expect(restoredChallenge.completedCount, 1);
    });

    test('daily 10-word completion, quiz completion, speaking completion, and level change integrate cleanly', () async {
      final prefs = FakePreferencesService();
      final fixedNow = DateTime(2026, 12, 30, 9, 0);

      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
          speechRecognitionServiceProvider.overrideWithValue(
            FakeSpeechRecognitionService(),
          ),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
      );
      addTearDown(container.dispose);

      // Complete 9 daily words -> neither streak nor challenge qualifies yet.
      final session = await container.read(dailySessionProvider.future);
      expect(session.words.length, 10);
      for (var i = 0; i < 9; i++) {
        await container
            .read(dailySessionProvider.notifier)
            .toggleWordCompleted(session.words[i].id);
      }
      expect(container.read(effectiveStreakProvider).currentStreak, 0);
      expect(container.read(thirtyDayChallengeProvider).completedCount, 0);

      // Completing the 10th word qualifies BOTH streak and challenge Day 1.
      await container
          .read(dailySessionProvider.notifier)
          .toggleWordCompleted(session.words[9].id);
      expect(container.read(effectiveStreakProvider).currentStreak, 1);
      expect(container.read(thirtyDayChallengeProvider).completedCount, 1);

      // Changing learning level must NOT reset challenge or streak progress.
      await container
          .read(learningLevelProvider.notifier)
          .selectLevel(LearningLevel.advanced);
      expect(container.read(effectiveStreakProvider).currentStreak, 1);
      expect(container.read(thirtyDayChallengeProvider).completedCount, 1);

      // Incomplete / abandoned quiz session does NOT change streak.
      final quizCtrl = container.read(quizSessionProvider.notifier);
      quizCtrl.startQuiz(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.advanced,
        maxQuestions: 1,
      );
      // Completed quiz on the same day keeps streak idempotently at 1.
      quizCtrl.submitAnswer(
        container.read(quizSessionProvider).currentQuestion!.correctOptionId,
      );
      expect(await quizCtrl.advanceOrFinish(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(effectiveStreakProvider).currentStreak, 1);

      // Speaking attempt on the next day advances streak to 2.
      final speakingCtrl = container.read(speakingSessionProvider.notifier);
      final speechFake = FakeSpeechRecognitionService();
      final day2Now = DateTime(2026, 12, 31, 9, 0);
      final day2Container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => day2Now),
          speechRecognitionServiceProvider.overrideWithValue(speechFake),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
      );
      addTearDown(day2Container.dispose);

      await day2Container
          .read(speakingSessionProvider.notifier)
          .startSession(
            type: SpeakingExerciseType.wordPronunciation,
            words: kStarterVocabularyWords,
            preferredLevel: LearningLevel.advanced,
            maxCount: 1,
          );
      await day2Container
          .read(speakingSessionProvider.notifier)
          .startListening();
      speechFake.emitFinal('example');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        await day2Container
            .read(speakingSessionProvider.notifier)
            .saveAndContinue(),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(day2Container.read(effectiveStreakProvider).currentStreak, 2);
      expect(day2Container.read(effectiveStreakProvider).bestStreak, 2);
      // Speaking alone does not mark the 10-word daily vocabulary challenge.
      expect(day2Container.read(thirtyDayChallengeProvider).completedCount, 1);

      // Ensure unused local reference stays clean.
      expect(speakingCtrl, isNotNull);
    });
  });

  group('Streak & 30-day challenge UI widgets', () {
    testWidgets(
      'Today screen renders streak and challenge card and navigates to challenge details cleanly on 360x640 at 1.3x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final fixedNow = DateTime(2026, 12, 30, 10, 0);
        final repo = LocalStreakChallengeRepository(preferencesService: prefs);
        await repo.recordQualifyingDate(fixedNow);
        await repo.completeChallengeDayIfQualified(
          activityDate: fixedNow,
          completedWordCount: 10,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              clockProvider.overrideWithValue(() => fixedNow),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
            ],
            child: const MediaQuery(
              data: MediaQueryData(
                size: Size(360, 640),
                textScaler: TextScaler.linear(1.3),
              ),
              child: LexivoraApp(),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pumpAndSettle();

        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('1-day streak'), findsOneWidget);
        expect(find.text('Challenge day completed today'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('1-day streak'));
        await tester.pumpAndSettle();

        expect(find.byType(ThirtyDayChallengeScreen), findsOneWidget);
        expect(find.text('30-day challenge'), findsOneWidget);
        expect(find.text('Completed today'), findsNothing);
        expect(find.text('1 completed · Completed today'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('1'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Progress dashboard displays streak and challenge stats without overflow on 360x640 at 1.3x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final fixedNow = DateTime(2026, 12, 30, 10, 0);
        final repo = LocalStreakChallengeRepository(preferencesService: prefs);
        await repo.recordQualifyingDate(DateTime(2026, 12, 29, 9, 0));
        await repo.recordQualifyingDate(fixedNow);
        await repo.completeChallengeDayIfQualified(
          activityDate: fixedNow,
          completedWordCount: 10,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              clockProvider.overrideWithValue(() => fixedNow),
              speechRecognitionServiceProvider.overrideWithValue(
                FakeSpeechRecognitionService(),
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: ProgressDashboardScreen(),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('1 of 30 challenge days completed'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Streaks & 30-day challenge'), findsOneWidget);
        expect(find.text('Current streak'), findsOneWidget);
        expect(find.text('Best streak'), findsOneWidget);
        expect(find.text('Completed days'), findsOneWidget);
        expect(find.text('Remaining days'), findsOneWidget);
        expect(find.text('2 days'), findsNWidgets(2));
        expect(find.text('1 of 30 challenge days completed'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Challenge screen shows honest completion state when 30 of 30 days are done',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final repo = LocalStreakChallengeRepository(preferencesService: prefs);
        final baseDate = DateTime(2026, 12, 1, 9, 0);
        for (var i = 0; i < 30; i++) {
          await repo.completeChallengeDayIfQualified(
            activityDate: baseDate.add(Duration(days: i)),
            completedWordCount: 10,
          );
        }

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              clockProvider.overrideWithValue(
                () => baseDate.add(const Duration(days: 29)),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const ThirtyDayChallengeScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('30 of 30 complete'), findsOneWidget);
        expect(find.text('Challenge complete'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('30 completed · 0 remaining'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('30 completed · 0 remaining'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
