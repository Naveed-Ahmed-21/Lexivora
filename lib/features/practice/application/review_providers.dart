import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_providers.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../data/local_practice_repository.dart';
import '../domain/practice_repository.dart';
import '../domain/review_record.dart';
import '../domain/spaced_repetition_scheduler.dart';
import 'achievement_providers.dart';
import 'learning_level_controller.dart';

/// Pure spaced-repetition scheduler instance.
final spacedRepetitionSchedulerProvider = Provider<SpacedRepetitionScheduler>(
  (ref) => const SpacedRepetitionScheduler(),
);

/// Provides the active [PracticeRepository].
final practiceRepositoryProvider = Provider<PracticeRepository>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  return LocalPracticeRepository(preferencesService: prefs);
});

/// Loads and updates persisted spaced-repetition review records.
///
/// Calls to [recordReview] are serialized in FIFO order so rapid overlapping
/// ratings always schedule from the latest persisted record and update state
/// deterministically.
class ReviewRecordsNotifier extends AsyncNotifier<Map<String, ReviewRecord>> {
  Future<void> _mutationChain = Future<void>.value();

  @override
  Future<Map<String, ReviewRecord>> build() {
    return ref.watch(practiceRepositoryProvider).getReviewRecords();
  }

  /// Applies [rating] to [wordId] using [clockProvider] and persists the
  /// updated schedule immediately.
  Future<ReviewRecord> recordReview({
    required String wordId,
    required ReviewRating rating,
  }) {
    final completer = Completer<ReviewRecord>();

    _mutationChain = _mutationChain.then((_) async {
      try {
        final repository = ref.read(practiceRepositoryProvider);
        final currentMap = await repository.getReviewRecords();
        final scheduler = ref.read(spacedRepetitionSchedulerProvider);
        final now = ref.read(clockProvider)();

        final updatedRecord = scheduler.scheduleNext(
          wordId: wordId,
          current: currentMap[wordId],
          rating: rating,
          now: now,
        );

        final updatedMap = await repository.saveReviewRecord(updatedRecord);
        state = AsyncData(updatedMap);
        ref.read(unlockedAchievementsProvider.notifier).notifyEvaluate();
        completer.complete(updatedRecord);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }
}

final reviewRecordsProvider =
    AsyncNotifierProvider<ReviewRecordsNotifier, Map<String, ReviewRecord>>(
      ReviewRecordsNotifier.new,
    );

/// Computes the deterministic review queue (overdue -> due -> new) over all
/// published vocabulary, prioritizing the learner's selected learning level
/// within each tier without removing existing due/overdue review records.
final dueReviewQueueProvider = FutureProvider<List<VocabularyWord>>((
  ref,
) async {
  final words = await ref
      .watch(vocabularyRepositoryProvider)
      .getAllPublishedWords();
  final records = await ref.watch(reviewRecordsProvider.future);
  final scheduler = ref.watch(spacedRepetitionSchedulerProvider);
  final level = ref.watch(learningLevelProvider).level;
  final now = ref.watch(clockProvider)();

  return scheduler.buildReviewQueue(
    words: words,
    records: records,
    now: now,
    preferredDifficulty: level.wordDifficulty,
  );
});

/// Computes live counts for new, due, overdue, and scheduled words.
final reviewQueueSummaryProvider = FutureProvider<ReviewQueueSummary>((
  ref,
) async {
  final words = await ref
      .watch(vocabularyRepositoryProvider)
      .getAllPublishedWords();
  final records = await ref.watch(reviewRecordsProvider.future);
  final scheduler = ref.watch(spacedRepetitionSchedulerProvider);
  final now = ref.watch(clockProvider)();

  var newCount = 0;
  var dueCount = 0;
  var overdueCount = 0;
  var scheduledCount = 0;

  for (final word in words) {
    switch (scheduler.classify(record: records[word.id], now: now)) {
      case ReviewDueState.isNew:
        newCount++;
      case ReviewDueState.due:
        dueCount++;
      case ReviewDueState.overdue:
        overdueCount++;
      case ReviewDueState.scheduled:
        scheduledCount++;
    }
  }

  return ReviewQueueSummary(
    newCount: newCount,
    dueCount: dueCount,
    overdueCount: overdueCount,
    scheduledCount: scheduledCount,
  );
});
