import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/services/english_accent.dart';
import 'package:lexivora/features/practice/application/flashcard_session_controller.dart';
import 'package:lexivora/features/practice/application/learning_level_controller.dart';
import 'package:lexivora/features/practice/application/review_providers.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/practice/domain/spaced_repetition_scheduler.dart';
import 'package:lexivora/features/speaking/application/accent_controller.dart';
import 'package:lexivora/features/vocabulary/application/vocabulary_providers.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 30, 10, 0);

  group('Learning level persistence & reactive content', () {
    test(
      'persists Beginner, Intermediate, and Advanced across restarts',
      () async {
        final prefs = FakePreferencesService();

        for (final level in LearningLevel.values) {
          final container = ProviderContainer(
            overrides: [preferencesServiceProvider.overrideWithValue(prefs)],
          );
          await container
              .read(learningLevelProvider.notifier)
              .selectLevel(level);
          expect(container.read(learningLevelProvider).level, level);
          expect(
            container.read(learningLevelProvider).hasExplicitSelection,
            isTrue,
          );
          container.dispose();

          // Simulate app restart with a fresh container reading the same prefs.
          final restarted = ProviderContainer(
            overrides: [preferencesServiceProvider.overrideWithValue(prefs)],
          );
          expect(restarted.read(learningLevelProvider).level, level);
          expect(
            restarted.read(learningLevelProvider).hasExplicitSelection,
            isTrue,
          );
          restarted.dispose();
        }
      },
    );

    test('changing level updates Today daily words while preserving completed progress', () async {
      final prefs = FakePreferencesService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(learningLevelProvider.notifier)
          .selectLevel(LearningLevel.beginner);
      final beginnerSession = await container.read(dailySessionProvider.future);
      expect(beginnerSession.words.length, 10);
      expect(
        beginnerSession.words.every(
          (w) => w.difficulty == WordDifficulty.beginner,
        ),
        isTrue,
      );

      // Complete one Beginner word.
      final learnedWordId = beginnerSession.words.first.id;
      await container
          .read(dailySessionProvider.notifier)
          .toggleWordCompleted(learnedWordId);
      expect(
        container
            .read(dailySessionProvider)
            .requireValue
            .isWordCompleted(learnedWordId),
        isTrue,
      );

      // Switch to Advanced -> Today immediately serves 10 Advanced words.
      await container
          .read(learningLevelProvider.notifier)
          .selectLevel(LearningLevel.advanced);
      final advancedSession = await container.read(dailySessionProvider.future);
      expect(advancedSession.words.length, 10);
      expect(
        advancedSession.words.every(
          (w) => w.difficulty == WordDifficulty.advanced,
        ),
        isTrue,
      );

      // Switch back to Beginner -> completed Beginner progress is still intact.
      await container
          .read(learningLevelProvider.notifier)
          .selectLevel(LearningLevel.beginner);
      final restoredBeginner = await container.read(
        dailySessionProvider.future,
      );
      expect(restoredBeginner.isWordCompleted(learnedWordId), isTrue);
    });

    test('changing level reprioritizes due review queue without deleting records or corrupting active sessions', () async {
      final prefs = FakePreferencesService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container.dispose);

      final advancedWord = kStarterVocabularyWords.firstWhere(
        (w) => w.difficulty == WordDifficulty.advanced,
      );
      await container
          .read(reviewRecordsProvider.notifier)
          .recordReview(wordId: advancedWord.id, rating: ReviewRating.again);

      await container
          .read(learningLevelProvider.notifier)
          .selectLevel(LearningLevel.beginner);
      final beginnerQueue = await container.read(dueReviewQueueProvider.future);
      // Existing due review record is preserved even when level changes.
      expect(beginnerQueue.first.id, advancedWord.id);
      // New words immediately follow with Beginner words first.
      final firstNew = beginnerQueue.skip(1).take(10).toList();
      expect(
        firstNew.every((w) => w.difficulty == WordDifficulty.beginner),
        isTrue,
      );

      // Start a flashcard session snapshot, then change level mid-session.
      final flashController = container.read(flashcardSessionProvider.notifier);
      flashController.startSession(beginnerQueue, maxCards: 5);
      final initialSnapshotIds = container
          .read(flashcardSessionProvider)
          .cards
          .map((c) => c.id)
          .toList();

      await container
          .read(learningLevelProvider.notifier)
          .selectLevel(LearningLevel.advanced);
      await container.read(dueReviewQueueProvider.future);

      // Active session snapshot remains intact and uncorrupted.
      expect(
        container
            .read(flashcardSessionProvider)
            .cards
            .map((c) => c.id)
            .toList(),
        initialSnapshotIds,
      );

      // Newly computed queue puts Advanced new words first.
      final advancedQueue = await container.read(dueReviewQueueProvider.future);
      expect(
        advancedQueue
            .skip(1)
            .take(10)
            .every((w) => w.difficulty == WordDifficulty.advanced),
        isTrue,
      );
    });

    test('SpacedRepetitionScheduler keeps all due records while prioritizing difficulty', () {
      const scheduler = SpacedRepetitionScheduler();
      final beginner = kStarterVocabularyWords.firstWhere(
        (w) => w.difficulty == WordDifficulty.beginner,
      );
      final advanced = kStarterVocabularyWords.firstWhere(
        (w) => w.difficulty == WordDifficulty.advanced,
      );
      final queue = scheduler.buildReviewQueue(
        words: [advanced, beginner],
        records: const {},
        now: fixedNow,
        preferredDifficulty: WordDifficulty.beginner,
      );
      expect(queue.map((w) => w.id).toList(), [beginner.id, advanced.id]);
    });
  });

  group('Pronunciation accent persistence & shared TTS wiring', () {
    test('persists Indian, British, and American English preferences and updates TTS', () async {
      final prefs = FakePreferencesService();
      final tts = FakeTtsService(
        availableAccents: const [
          EnglishAccent.india,
          EnglishAccent.unitedKingdom,
          EnglishAccent.unitedStates,
        ],
      );

      for (final accent in EnglishAccent.values) {
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            ttsServiceProvider.overrideWithValue(tts),
          ],
        );
        await container.read(accentSelectionProvider.future);
        final applied = await container
            .read(accentSelectionProvider.notifier)
            .selectAccent(accent);
        expect(applied, isTrue);
        expect(prefs.preferredAccentLocale, accent.localeTag);
        expect(tts.activeLocale, accent.localeTag);
        container.dispose();
      }
    });

    test('falls back honestly without overwriting saved preference when accent unavailable', () async {
      final prefs = FakePreferencesService();
      await prefs.savePreferredAccentLocale(EnglishAccent.india.localeTag);
      final tts = FakeTtsService(
        availableAccents: const [EnglishAccent.unitedKingdom],
      );
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      final resolved = await container.read(accentSelectionProvider.future);
      expect(resolved.preferredAccent, EnglishAccent.india);
      expect(resolved.effectiveAccent, EnglishAccent.unitedKingdom);
      expect(resolved.usedFallback, isTrue);
      expect(tts.activeLocale, EnglishAccent.unitedKingdom.localeTag);
      // Saved preference must NOT be overwritten.
      expect(prefs.preferredAccentLocale, EnglishAccent.india.localeTag);
    });

    test('ttsPlaybackProvider shares accentSelectionProvider and applies changes live', () async {
      final prefs = FakePreferencesService();
      final tts = FakeTtsService(
        availableAccents: const [
          EnglishAccent.india,
          EnglishAccent.unitedKingdom,
          EnglishAccent.unitedStates,
        ],
      );
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      final sample = kStarterVocabularyWords.first;
      await container.read(ttsPlaybackProvider.notifier).toggleSpeak(sample);
      await container.read(accentSelectionProvider.future);

      await container
          .read(accentSelectionProvider.notifier)
          .selectAccent(EnglishAccent.india);
      expect(tts.activeLocale, 'en-IN');

      await container.read(ttsPlaybackProvider.notifier).toggleSpeak(sample);
      expect(tts.activeLocale, 'en-IN');
      expect(tts.spokenTexts.length, 2);
    });
  });

  group('Preferences UI integration', () {
    testWidgets(
      'changing Learning Level updates Today badge and Vocabulary filter immediately',
      (tester) async {
        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Asha',
        );
        final tts = FakeTtsService();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(tts),
              clockProvider.overrideWithValue(() => fixedNow),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        // Scroll to and tap the level chip on Today -> open Learning Level screen.
        await tester.scrollUntilVisible(
          find.byType(ActionChip),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(ActionChip));
        await tester.pumpAndSettle();
        expect(find.text('Learning level'), findsOneWidget);

        await tester.tap(find.text('Beginner'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Learning level set to Beginner. New sessions will prioritize Beginner words.',
          ),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        // Today immediately reflects Beginner level.
        await tester.scrollUntilVisible(
          find.byType(ActionChip),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Beginner'), findsWidgets);

        // Vocabulary tab automatically applies the saved Beginner filter.
        await tester.tap(find.text('Vocabulary'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'nuance');
        await tester.pumpAndSettle();
        expect(find.text('No Beginner matches'), findsOneWidget);
        expect(find.text('Show all levels'), findsOneWidget);

        await tester.tap(find.text('Show all levels'));
        await tester.pumpAndSettle();
        expect(find.text('nuance'), findsOneWidget);
      },
    );

    testWidgets(
      'AccentSelectionScreen shows fallback warning and TTS-vs-STT disclosure',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        await prefs.savePreferredAccentLocale(EnglishAccent.india.localeTag);
        final tts = FakeTtsService(
          availableAccents: const [
            EnglishAccent.unitedKingdom,
            EnglishAccent.unitedStates,
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(tts),
              clockProvider.overrideWithValue(() => fixedNow),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Pronunciation accent'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pronunciation accent'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'Your saved preference (English (India)) is unavailable',
          ),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.textContaining(
            'does not change your device’s speech recognition language',
          ),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        expect(
          find.textContaining(
            'does not change your device’s speech recognition language',
          ),
          findsOneWidget,
        );

        // Selecting an available accent updates preference and shows feedback.
        await tester.scrollUntilVisible(
          find.text('English (United Kingdom)'),
          -150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.text('English (United Kingdom)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('English (United Kingdom)'));
        await tester.pumpAndSettle();
        expect(prefs.preferredAccentLocale, 'en-GB');
        expect(
          find.text('Pronunciation accent set to English (United Kingdom).'),
          findsOneWidget,
        );
      },
    );
  });
}
