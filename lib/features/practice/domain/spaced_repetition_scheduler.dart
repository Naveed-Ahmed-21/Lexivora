import 'dart:math';

import '../../vocabulary/domain/vocabulary_word.dart';
import 'review_record.dart';

/// Pure Dart spaced-repetition scheduler for Lexivora.
///
/// This is a simplified adaptive interval scheduler inspired by SM-2 (not a
/// strict SuperMemo-2 implementation). Exact transitions:
///
/// - **Again**: `intervalDays = 0` (due again today), `repetitions = 0`,
///   `lapses += 1`, `easeFactor -= 0.20`.
/// - **Hard**: `repetitions += 1`, `easeFactor -= 0.15`; first/post-lapse
///   review -> `1` day, otherwise `max(1, round(interval * 1.2))`.
/// - **Good**: `repetitions += 1`, `easeFactor` unchanged; `repetitions`
///   transition `0 -> 1d`, `1 -> 3d`, `2+ -> max(1, round(interval * ease))`.
/// - **Easy**: `repetitions += 1`, `easeFactor += 0.15`; first/post-lapse
///   review -> `4` days, otherwise
///   `max(interval + 1, round(interval * ease * 1.3))`.
///
/// `timesReviewed` always increments by 1 on every review. All due/overdue
/// comparisons use **local calendar days** so time-of-day shifts never distort
/// queue state.
class SpacedRepetitionScheduler {
  const SpacedRepetitionScheduler();

  /// Normalizes [dateTime] to midnight of its local calendar day.
  static DateTime localDay(DateTime dateTime) {
    final local = dateTime.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  /// Classifies [record] relative to [now]'s local calendar day.
  ReviewDueState classify({
    required ReviewRecord? record,
    required DateTime now,
  }) {
    if (record == null ||
        record.timesReviewed == 0 ||
        record.nextReviewAt == null) {
      return ReviewDueState.isNew;
    }

    final today = localDay(now);
    final dueDay = localDay(record.nextReviewAt!);

    if (dueDay.isBefore(today)) return ReviewDueState.overdue;
    if (dueDay.isAtSameMomentAs(today)) return ReviewDueState.due;
    return ReviewDueState.scheduled;
  }

  /// Returns an updated [ReviewRecord] after applying [rating] at [now].
  ReviewRecord scheduleNext({
    required String wordId,
    required ReviewRecord? current,
    required ReviewRating rating,
    required DateTime now,
  }) {
    final previous = current ?? ReviewRecord(wordId: wordId);
    final today = localDay(now);

    var nextEase = previous.easeFactor.isFinite
        ? previous.easeFactor
        : ReviewRecord.defaultEaseFactor;
    var nextLapses = previous.lapses;
    var nextRepetitions = previous.repetitions;
    late final int nextIntervalDays;

    switch (rating) {
      case ReviewRating.again:
        nextIntervalDays = 0;
        nextRepetitions = 0;
        nextLapses += 1;
        nextEase -= 0.20;
      case ReviewRating.hard:
        if (previous.repetitions == 0 || previous.intervalDays == 0) {
          nextIntervalDays = 1;
        } else {
          nextIntervalDays = max(1, (previous.intervalDays * 1.2).round());
        }
        nextRepetitions += 1;
        nextEase -= 0.15;
      case ReviewRating.good:
        if (previous.repetitions == 0 || previous.intervalDays == 0) {
          nextIntervalDays = 1;
        } else if (previous.repetitions == 1) {
          nextIntervalDays = 3;
        } else {
          nextIntervalDays = max(1, (previous.intervalDays * nextEase).round());
        }
        nextRepetitions += 1;
      case ReviewRating.easy:
        if (previous.repetitions == 0 || previous.intervalDays == 0) {
          nextIntervalDays = 4;
        } else {
          nextIntervalDays = max(
            previous.intervalDays + 1,
            (previous.intervalDays * nextEase * 1.3).round(),
          );
        }
        nextRepetitions += 1;
        nextEase += 0.15;
    }

    final clampedEase = double.parse(
      nextEase
          .clamp(ReviewRecord.minEaseFactor, ReviewRecord.maxEaseFactor)
          .toStringAsFixed(2),
    );

    final nextReviewDate = DateTime(
      today.year,
      today.month,
      today.day + nextIntervalDays,
    );

    return ReviewRecord(
      wordId: wordId,
      timesReviewed: previous.timesReviewed + 1,
      repetitions: nextRepetitions,
      intervalDays: nextIntervalDays,
      easeFactor: clampedEase,
      lapses: nextLapses,
      lastReviewedAt: now.toLocal(),
      nextReviewAt: nextReviewDate,
      lastRating: rating,
    );
  }

  /// Builds a deterministic review queue ordered: overdue -> due -> new.
  ///
  /// Words whose `nextReviewAt` is in the future ([ReviewDueState.scheduled])
  /// are omitted.
  List<VocabularyWord> buildReviewQueue({
    required List<VocabularyWord> words,
    required Map<String, ReviewRecord> records,
    required DateTime now,
  }) {
    final overdue = <VocabularyWord>[];
    final due = <VocabularyWord>[];
    final fresh = <VocabularyWord>[];

    for (final word in words) {
      final state = classify(record: records[word.id], now: now);
      switch (state) {
        case ReviewDueState.overdue:
          overdue.add(word);
        case ReviewDueState.due:
          due.add(word);
        case ReviewDueState.isNew:
          fresh.add(word);
        case ReviewDueState.scheduled:
          break;
      }
    }

    int compareWords(VocabularyWord a, VocabularyWord b) {
      final cmp = a.normalizedWord.compareTo(b.normalizedWord);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    }

    overdue.sort((a, b) {
      final aDate = localDay(records[a.id]!.nextReviewAt!);
      final bDate = localDay(records[b.id]!.nextReviewAt!);
      final cmp = aDate.compareTo(bDate);
      return cmp != 0 ? cmp : compareWords(a, b);
    });
    due.sort(compareWords);
    fresh.sort(compareWords);

    return List<VocabularyWord>.unmodifiable([...overdue, ...due, ...fresh]);
  }
}

/// Summary counts derived strictly from real review records.
class ReviewQueueSummary {
  const ReviewQueueSummary({
    required this.newCount,
    required this.dueCount,
    required this.overdueCount,
    required this.scheduledCount,
  });

  final int newCount;
  final int dueCount;
  final int overdueCount;
  final int scheduledCount;

  int get actionableCount => overdueCount + dueCount + newCount;
  int get totalReviewedWords => overdueCount + dueCount + scheduledCount;
}
