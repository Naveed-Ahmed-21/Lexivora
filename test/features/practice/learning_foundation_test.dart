import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/practice/application/learning_level_controller.dart';
import 'package:lexivora/features/practice/application/review_providers.dart';
import 'package:lexivora/features/practice/data/local_practice_repository.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/practice/domain/spaced_repetition_scheduler.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _FailingWritePreferencesService extends FakePreferencesService {
  bool shouldFailOnSave = false;

  @override
  Future<void> saveReviewRecordsJson(String json) async {
    if (shouldFailOnSave) {
      throw const StorageFailure('Disk full');
    }
    await super.saveReviewRecordsJson(json);
  }
}

void main() {
  const wordA = VocabularyWord(
    id: 'a',
    word: 'alpha',
    normalizedWord: 'alpha',
    partOfSpeech: 'noun',
    definition: 'First letter.',
  );
  const wordB = VocabularyWord(
    id: 'b',
    word: 'beta',
    normalizedWord: 'beta',
    partOfSpeech: 'noun',
    definition: 'Second letter.',
  );
  const wordC = VocabularyWord(
    id: 'c',
    word: 'gamma',
    normalizedWord: 'gamma',
    partOfSpeech: 'noun',
    definition: 'Third letter.',
  );
  const wordD = VocabularyWord(
    id: 'd',
    word: 'delta',
    normalizedWord: 'delta',
    partOfSpeech: 'noun',
    definition: 'Fourth letter.',
  );

  group('LearningLevel', () {
    test(
      'exposes documented fallback when unset and persists explicit choice',
      () async {
        final prefs = FakePreferencesService();
        final container1 = ProviderContainer(
          overrides: [preferencesServiceProvider.overrideWithValue(prefs)],
        );
        addTearDown(container1.dispose);

        final initial = container1.read(learningLevelProvider);
        expect(initial.level, LearningLevel.defaultFallback);
        expect(initial.hasExplicitSelection, isFalse);

        await container1
            .read(learningLevelProvider.notifier)
            .selectLevel(LearningLevel.advanced);

        expect(
          container1.read(learningLevelProvider).level,
          LearningLevel.advanced,
        );
        expect(
          container1.read(learningLevelProvider).hasExplicitSelection,
          isTrue,
        );

        final container2 = ProviderContainer(
          overrides: [preferencesServiceProvider.overrideWithValue(prefs)],
        );
        addTearDown(container2.dispose);

        final restored = container2.read(learningLevelProvider);
        expect(restored.level, LearningLevel.advanced);
        expect(restored.hasExplicitSelection, isTrue);
      },
    );
  });

  group('ReviewRecord.tryFromMap validation', () {
    test(
      'rejects wrong field types, non-finite numbers, and malformed values',
      () {
        expect(ReviewRecord.tryFromMap('not-a-map'), isNull);
        expect(ReviewRecord.tryFromMap({'wordId': 123}), isNull);
        expect(ReviewRecord.tryFromMap({'wordId': '   '}), isNull);
        expect(
          ReviewRecord.tryFromMap({'wordId': 'w1', 'timesReviewed': 'two'}),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({'wordId': 'w1', 'repetitions': -1}),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({'wordId': 'w1', 'intervalDays': 1.5}),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({'wordId': 'w1', 'easeFactor': double.nan}),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({
            'wordId': 'w1',
            'easeFactor': double.infinity,
          }),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({
            'wordId': 'w1',
            'easeFactor': double.negativeInfinity,
          }),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({'wordId': 'w1', 'easeFactor': 'bad'}),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({'wordId': 'w1', 'lastRating': 99}),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({'wordId': 'w1', 'lastRating': 'invalid'}),
          isNull,
        );
        expect(
          ReviewRecord.tryFromMap({
            'wordId': 'w1',
            'nextReviewAt': 'not-a-date',
          }),
          isNull,
        );
      },
    );

    test('preserves valid records when a sibling entry is corrupt', () async {
      final prefs = FakePreferencesService();
      final payload = jsonEncode({
        'valid': ReviewRecord(
          wordId: 'word_001',
          timesReviewed: 2,
          repetitions: 2,
          intervalDays: 3,
          easeFactor: 2.5,
          lastRating: ReviewRating.good,
          nextReviewAt: DateTime(2026, 12, 30),
        ).toMap(),
        'bad_id': {'wordId': 42, 'timesReviewed': 1},
        'bad_rating': {'wordId': 'word_002', 'lastRating': 99},
        'bad_ease': {'wordId': 'word_003', 'easeFactor': 'invalid'},
        'not_a_map': 'corrupt',
      });
      await prefs.saveReviewRecordsJson(payload);

      final repo = LocalPracticeRepository(preferencesService: prefs);
      final records = await repo.getReviewRecords();

      expect(records.keys, ['word_001']);
      expect(records['word_001']!.repetitions, 2);
      expect(records['word_001']!.intervalDays, 3);
    });

    test(
      'preserves corrupt root JSON, backs it up, and blocks destructive writes',
      () async {
        const corruptPayload = '{truncated json';
        final prefs = FakePreferencesService();
        await prefs.saveReviewRecordsJson(corruptPayload);

        final repo = LocalPracticeRepository(preferencesService: prefs);

        await expectLater(
          repo.getReviewRecords(),
          throwsA(isA<StorageFailure>()),
        );
        expect(prefs.getReviewRecordsJson(), corruptPayload);
        expect(prefs.getCorruptReviewRecordsBackupJson(), corruptPayload);

        // Attempting to save must fail rather than overwrite corrupt data.
        await expectLater(
          repo.saveReviewRecord(
            ReviewRecord(
              wordId: 'word_001',
              timesReviewed: 1,
              repetitions: 1,
              intervalDays: 1,
              nextReviewAt: DateTime(2026, 12, 28),
            ),
          ),
          throwsA(isA<StorageFailure>()),
        );
        expect(prefs.getReviewRecordsJson(), corruptPayload);
        expect(prefs.getCorruptReviewRecordsBackupJson(), corruptPayload);
      },
    );

    test(
      'preserves non-object root JSON and throws recoverable StorageFailure',
      () async {
        const badRoot = '["unexpected", "array"]';
        final prefs = FakePreferencesService();
        await prefs.saveReviewRecordsJson(badRoot);

        final repo = LocalPracticeRepository(preferencesService: prefs);

        await expectLater(
          repo.getReviewRecords(),
          throwsA(isA<StorageFailure>()),
        );
        expect(prefs.getReviewRecordsJson(), badRoot);
        expect(prefs.getCorruptReviewRecordsBackupJson(), badRoot);
      },
    );
  });

  group('SpacedRepetitionScheduler', () {
    const scheduler = SpacedRepetitionScheduler();
    final day1 = DateTime(2026, 12, 27, 10, 0);

    test('classifies new, due, overdue, and scheduled records accurately', () {
      expect(scheduler.classify(record: null, now: day1), ReviewDueState.isNew);

      final dueRecord = ReviewRecord(
        wordId: 'a',
        timesReviewed: 1,
        repetitions: 1,
        intervalDays: 1,
        nextReviewAt: DateTime(2026, 12, 27, 0, 0),
      );
      expect(
        scheduler.classify(record: dueRecord, now: day1),
        ReviewDueState.due,
      );

      final overdueRecord = ReviewRecord(
        wordId: 'b',
        timesReviewed: 1,
        repetitions: 1,
        intervalDays: 1,
        nextReviewAt: DateTime(2026, 12, 25, 0, 0),
      );
      expect(
        scheduler.classify(record: overdueRecord, now: day1),
        ReviewDueState.overdue,
      );

      final futureRecord = ReviewRecord(
        wordId: 'c',
        timesReviewed: 1,
        repetitions: 1,
        intervalDays: 2,
        nextReviewAt: DateTime(2026, 12, 29, 0, 0),
      );
      expect(
        scheduler.classify(record: futureRecord, now: day1),
        ReviewDueState.scheduled,
      );
    });

    test('handles post-lapse progression: Good -> Again -> Good -> Good', () {
      final r1 = scheduler.scheduleNext(
        wordId: 'a',
        current: null,
        rating: ReviewRating.good,
        now: day1,
      );
      expect(r1.timesReviewed, 1);
      expect(r1.repetitions, 1);
      expect(r1.intervalDays, 1);
      expect(r1.nextReviewAt, DateTime(2026, 12, 28));

      final r2 = scheduler.scheduleNext(
        wordId: 'a',
        current: r1,
        rating: ReviewRating.again,
        now: DateTime(2026, 12, 28, 9),
      );
      expect(r2.timesReviewed, 2);
      expect(r2.repetitions, 0);
      expect(r2.lapses, 1);
      expect(r2.intervalDays, 0);
      expect(r2.nextReviewAt, DateTime(2026, 12, 28));
      expect(r2.easeFactor, 2.3);

      final r3 = scheduler.scheduleNext(
        wordId: 'a',
        current: r2,
        rating: ReviewRating.good,
        now: DateTime(2026, 12, 28, 12),
      );
      expect(r3.timesReviewed, 3);
      expect(r3.repetitions, 1);
      expect(r3.intervalDays, 1);
      expect(r3.nextReviewAt, DateTime(2026, 12, 29));

      // Because repetitions reset on Again, the second post-lapse Good uses 3d.
      final r4 = scheduler.scheduleNext(
        wordId: 'a',
        current: r3,
        rating: ReviewRating.good,
        now: DateTime(2026, 12, 29, 9),
      );
      expect(r4.timesReviewed, 4);
      expect(r4.repetitions, 2);
      expect(r4.intervalDays, 3);
      expect(r4.nextReviewAt, DateTime(2027, 1, 1));
    });

    test('handles midnight boundary and UTC-to-local date conversion', () {
      final beforeMidnight = DateTime(2026, 12, 27, 23, 59);
      final afterMidnight = DateTime(2026, 12, 28, 0, 1);

      final scheduled = scheduler.scheduleNext(
        wordId: 'a',
        current: null,
        rating: ReviewRating.good,
        now: beforeMidnight,
      );
      expect(scheduled.nextReviewAt, DateTime(2026, 12, 28));
      expect(
        scheduler.classify(record: scheduled, now: beforeMidnight),
        ReviewDueState.scheduled,
      );
      expect(
        scheduler.classify(record: scheduled, now: afterMidnight),
        ReviewDueState.due,
      );

      final utcTime = DateTime.utc(2026, 12, 27, 12, 0);
      expect(
        SpacedRepetitionScheduler.localDay(utcTime),
        SpacedRepetitionScheduler.localDay(utcTime.toLocal()),
      );
    });

    test('clamps easeFactor and recovers safely from non-finite input', () {
      final fromNan = scheduler.scheduleNext(
        wordId: 'a',
        current: const ReviewRecord(
          wordId: 'a',
          timesReviewed: 2,
          repetitions: 2,
          intervalDays: 3,
          easeFactor: double.nan,
        ),
        rating: ReviewRating.good,
        now: day1,
      );
      expect(fromNan.easeFactor.isFinite, isTrue);
      expect(fromNan.easeFactor, ReviewRecord.defaultEaseFactor);

      final minClamped = scheduler.scheduleNext(
        wordId: 'a',
        current: const ReviewRecord(
          wordId: 'a',
          timesReviewed: 2,
          repetitions: 1,
          intervalDays: 1,
          easeFactor: ReviewRecord.minEaseFactor,
        ),
        rating: ReviewRating.again,
        now: day1,
      );
      expect(minClamped.easeFactor, ReviewRecord.minEaseFactor);

      final maxClamped = scheduler.scheduleNext(
        wordId: 'b',
        current: const ReviewRecord(
          wordId: 'b',
          timesReviewed: 2,
          repetitions: 2,
          intervalDays: 4,
          easeFactor: ReviewRecord.maxEaseFactor,
        ),
        rating: ReviewRating.easy,
        now: day1,
      );
      expect(maxClamped.easeFactor, ReviewRecord.maxEaseFactor);
    });

    test('orders queue overdue -> due -> new and omits scheduled words', () {
      final records = <String, ReviewRecord>{
        'a': ReviewRecord(
          wordId: 'a',
          timesReviewed: 1,
          repetitions: 1,
          intervalDays: 1,
          nextReviewAt: DateTime(2026, 12, 27),
        ),
        'b': ReviewRecord(
          wordId: 'b',
          timesReviewed: 1,
          repetitions: 1,
          intervalDays: 1,
          nextReviewAt: DateTime(2026, 12, 25),
        ),
        'c': ReviewRecord(
          wordId: 'c',
          timesReviewed: 1,
          repetitions: 1,
          intervalDays: 3,
          nextReviewAt: DateTime(2026, 12, 30),
        ),
      };

      final queue = scheduler.buildReviewQueue(
        words: const [wordA, wordB, wordC, wordD],
        records: records,
        now: day1,
      );

      expect(queue.map((w) => w.id).toList(), ['b', 'a', 'd']);
    });
  });

  group('Concurrency, persistence failure, and date transitions', () {
    test(
      'serializes concurrent saveReviewRecord writes without losing updates',
      () async {
        final prefs = FakePreferencesService();
        final repo = LocalPracticeRepository(preferencesService: prefs);

        await Future.wait([
          repo.saveReviewRecord(
            ReviewRecord(
              wordId: 'word_001',
              timesReviewed: 1,
              repetitions: 1,
              intervalDays: 1,
              nextReviewAt: DateTime(2026, 12, 28),
            ),
          ),
          repo.saveReviewRecord(
            ReviewRecord(
              wordId: 'word_002',
              timesReviewed: 1,
              repetitions: 1,
              intervalDays: 4,
              nextReviewAt: DateTime(2026, 12, 31),
            ),
          ),
          repo.saveReviewRecord(
            ReviewRecord(
              wordId: 'word_003',
              timesReviewed: 1,
              repetitions: 0,
              intervalDays: 0,
              lapses: 1,
              nextReviewAt: DateTime(2026, 12, 27),
            ),
          ),
        ]);

        final all = await repo.getReviewRecords();
        expect(all.keys.toSet(), {'word_001', 'word_002', 'word_003'});
      },
    );

    test('serializes overlapping recordReview calls for the same word deterministically', () async {
      final prefs = FakePreferencesService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(reviewRecordsProvider.notifier);
      await Future.wait([
        notifier.recordReview(wordId: 'word_001', rating: ReviewRating.good),
        notifier.recordReview(wordId: 'word_001', rating: ReviewRating.good),
        notifier.recordReview(wordId: 'word_002', rating: ReviewRating.easy),
      ]);

      final records = await container.read(reviewRecordsProvider.future);
      expect(records['word_001']!.timesReviewed, 2);
      expect(records['word_001']!.repetitions, 2);
      expect(records['word_001']!.intervalDays, 3);
      expect(records['word_002']!.timesReviewed, 1);
      expect(records['word_002']!.intervalDays, 4);
    });

    test(
      'propagates persistence failure and retains previous valid state',
      () async {
        final prefs = _FailingWritePreferencesService();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 10)),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(reviewRecordsProvider.notifier);
        await notifier.recordReview(
          wordId: 'word_001',
          rating: ReviewRating.good,
        );

        prefs.shouldFailOnSave = true;
        await expectLater(
          notifier.recordReview(wordId: 'word_002', rating: ReviewRating.easy),
          throwsA(isA<StorageFailure>()),
        );

        final stateMap = container.read(reviewRecordsProvider).asData?.value;
        expect(stateMap?.keys, ['word_001']);
      },
    );

    test(
      'transitions word from scheduled -> due -> overdue as clock advances',
      () async {
        final prefs = FakePreferencesService();
        var currentTime = DateTime(2026, 12, 27, 10);

        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(() => currentTime),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(reviewRecordsProvider.notifier)
            .recordReview(wordId: 'word_001', rating: ReviewRating.good);

        // Day 1: scheduled (next review is Dec 28).
        final day1Summary = await container.read(
          reviewQueueSummaryProvider.future,
        );
        expect(day1Summary.scheduledCount, 1);
        expect(day1Summary.dueCount, 0);
        expect(day1Summary.overdueCount, 0);

        // Day 2: due.
        currentTime = DateTime(2026, 12, 28, 9);
        container.invalidate(reviewQueueSummaryProvider);
        final day2Summary = await container.read(
          reviewQueueSummaryProvider.future,
        );
        expect(day2Summary.scheduledCount, 0);
        expect(day2Summary.dueCount, 1);
        expect(day2Summary.overdueCount, 0);

        // Day 3: overdue.
        currentTime = DateTime(2026, 12, 29, 9);
        container.invalidate(reviewQueueSummaryProvider);
        final day3Summary = await container.read(
          reviewQueueSummaryProvider.future,
        );
        expect(day3Summary.scheduledCount, 0);
        expect(day3Summary.dueCount, 0);
        expect(day3Summary.overdueCount, 1);
      },
    );
  });
}
