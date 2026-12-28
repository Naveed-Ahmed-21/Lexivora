import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/practice/application/flashcard_session_controller.dart';
import 'package:lexivora/features/practice/application/review_providers.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _DelayedFailingPrefs extends FakePreferencesService {
  bool shouldFail = false;
  Completer<void>? saveGate;

  @override
  Future<void> saveReviewRecordsJson(String json) async {
    final gate = saveGate;
    if (gate != null) {
      await gate.future;
    }
    if (shouldFail) {
      throw const StorageFailure('Could not persist rating.');
    }
    await super.saveReviewRecordsJson(json);
  }
}

Widget _buildApp({
  FakePreferencesService? prefs,
  FakeTtsService? tts,
  DateTime? now,
}) {
  final fixedNow = now ?? DateTime(2026, 12, 27, 10, 0);
  return ProviderScope(
    overrides: [
      preferencesServiceProvider.overrideWithValue(
        prefs ??
            FakePreferencesService(
              hasCompletedOnboarding: true,
              displayName: 'Asha',
            ),
      ),
      ttsServiceProvider.overrideWithValue(tts ?? FakeTtsService()),
      clockProvider.overrideWithValue(() => fixedNow),
    ],
    child: const LexivoraApp(),
  );
}

void main() {
  const sampleWords = [
    VocabularyWord(
      id: 'word_001',
      word: 'articulate',
      normalizedWord: 'articulate',
      partOfSpeech: 'verb',
      definition: 'To express an idea clearly.',
      phonetic: 'ar-TIK-yuh-layt',
      examples: ['She can articulate ideas clearly.'],
      synonyms: ['express'],
    ),
    VocabularyWord(
      id: 'word_002',
      word: 'concise',
      normalizedWord: 'concise',
      partOfSpeech: 'adjective',
      definition: 'Giving clear information in few words.',
      phonetic: 'kun-SYSE',
      examples: ['Keep your summary concise.'],
    ),
  ];

  group('FlashcardSessionController', () {
    test(
      'persists ratings immediately, blocks double taps, and completes',
      () async {
        final prefs = _DelayedFailingPrefs();
        final fixedNow = DateTime(2026, 12, 27, 10);
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(flashcardSessionProvider.notifier);
        controller.startSession(sampleWords);

        // Cannot rate before revealing answer.
        expect(await controller.submitRating(ReviewRating.good), isFalse);

        controller.revealAnswer();

        // Simulate slow save and confirm concurrent double-tap is ignored.
        prefs.saveGate = Completer<void>();
        final firstAttempt = controller.submitRating(ReviewRating.good);
        final duplicateAttempt = controller.submitRating(ReviewRating.easy);
        expect(await duplicateAttempt, isFalse);

        prefs.saveGate!.complete();
        prefs.saveGate = null;
        expect(await firstAttempt, isTrue);

        // First card persisted and advanced to card 2.
        final afterFirst = await container.read(reviewRecordsProvider.future);
        expect(afterFirst['word_001']!.lastRating, ReviewRating.good);
        expect(container.read(flashcardSessionProvider).currentIndex, 1);

        // Failure leaves card active and surfaces safe message.
        controller.revealAnswer();
        prefs.shouldFail = true;
        expect(await controller.submitRating(ReviewRating.again), isFalse);
        expect(
          container.read(flashcardSessionProvider).errorMessage,
          'Could not persist rating.',
        );
        expect(container.read(flashcardSessionProvider).isComplete, isFalse);

        // Retry succeeds and finishes the session.
        prefs.shouldFail = false;
        expect(await controller.submitRating(ReviewRating.again), isTrue);

        final finished = container.read(flashcardSessionProvider);
        expect(finished.isComplete, isTrue);
        expect(finished.reviewedCount, 2);
        expect(finished.countForRating(ReviewRating.good), 1);
        expect(finished.countForRating(ReviewRating.again), 1);
        expect(finished.dueAgainTodayCount(fixedNow), 1);
        expect(
          finished.earliestFutureReviewDate(fixedNow),
          DateTime(2026, 12, 28),
        );
      },
    );

    test('formatIntervalLabel formats day counts cleanly', () {
      expect(FlashcardSessionController.formatIntervalLabel(0), 'Today');
      expect(FlashcardSessionController.formatIntervalLabel(1), '1 day');
      expect(FlashcardSessionController.formatIntervalLabel(4), '4 days');
    });
  });

  group('Phase 03B Practice & Flashcards UI', () {
    testWidgets('selects and persists learning level from Practice Home', (
      tester,
    ) async {
      final prefs = FakePreferencesService(
        hasCompletedOnboarding: true,
        displayName: 'Asha',
      );
      await tester.pumpWidget(_buildApp(prefs: prefs));
      await tester.pump(AppMotion.splashDelay);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Practice'));
      await tester.pumpAndSettle();

      expect(
        find.text('${kStarterVocabularyWords.length}'),
        findsOneWidget,
      ); // real catalog new word count

      await tester.scrollUntilVisible(
        find.text('Learning level'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Intermediate (default — tap to choose)'),
        findsOneWidget,
      );

      await tester.tap(find.text('Learning level'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Advanced'));
      await tester.pumpAndSettle();
      expect(prefs.learningLevelKey, 'advanced');

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Advanced'), findsOneWidget);
    });

    testWidgets(
      'runs flashcard reveal, rate, completion, and updates live counts',
      (tester) async {
        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Asha',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
              dueReviewQueueProvider.overrideWith((ref) async => sampleWords),
            ],
            child: const LexivoraApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start flashcards'));
        await tester.pumpAndSettle();

        expect(find.text('Card 1 of 2'), findsOneWidget);
        expect(find.text('articulate'), findsOneWidget);
        expect(find.text('Show answer'), findsOneWidget);

        await tester.tap(find.text('Show answer'));
        await tester.pumpAndSettle();
        expect(find.text('To express an idea clearly.'), findsOneWidget);
        expect(find.text('Again'), findsOneWidget);
        expect(find.text('Good'), findsOneWidget);
        expect(find.text('Easy'), findsOneWidget);

        await tester.tap(find.text('Easy'));
        await tester.pumpAndSettle();
        expect(find.text('Card 2 of 2'), findsOneWidget);
        expect(find.text('concise'), findsOneWidget);

        await tester.tap(find.text('Show answer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Again'));
        await tester.pumpAndSettle();

        expect(find.text('Session complete'), findsOneWidget);
        expect(
          find.text('You reviewed 2 words. Your schedule is updated.'),
          findsOneWidget,
        );
        expect(
          find.text('Earliest next review: Thursday, 31 Dec'),
          findsOneWidget,
        );
        expect(
          find.text('1 word rated Again is due again today.'),
          findsOneWidget,
        );

        await tester.tap(find.text('Back to Practice'));
        await tester.pumpAndSettle();
        expect(find.text('Practice'), findsWidgets);
        expect(
          find.text(
            '2 of ${kStarterVocabularyWords.length} words reviewed at least once',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'surfaces recoverable StorageFailure when stored review JSON is corrupt',
      (tester) async {
        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          displayName: 'Asha',
        );
        await prefs.saveReviewRecordsJson('{corrupt');

        await tester.pumpWidget(_buildApp(prefs: prefs));
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Saved review history could not be read.'),
          findsOneWidget,
        );
        expect(prefs.getCorruptReviewRecordsBackupJson(), '{corrupt');
      },
    );

    testWidgets(
      'renders Practice, Level, and Flashcards cleanly on 360x640 at 1.3x text',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: _buildApp(),
          ),
        );
        await tester.pump(AppMotion.splashDelay);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('Learning level'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Learning level'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Start flashcards'),
          -200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start flashcards'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Show answer'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
