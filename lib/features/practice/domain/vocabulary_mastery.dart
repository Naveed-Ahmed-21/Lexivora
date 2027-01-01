import '../../vocabulary/domain/vocabulary_word.dart';
import 'review_record.dart';
import 'spaced_repetition_scheduler.dart';

/// Deterministic mastery stage derived strictly from actual spaced-repetition
/// recall history. Opening a word card never promotes a word to Familiar or
/// Mastered.
enum VocabularyMasteryLevel {
  isNew('New', 'Not yet reviewed in flashcards'),
  learning('Learning', 'In active recall or recovering from a lapse'),
  familiar('Familiar', 'Recalled consistently across multiple days'),
  mastered('Mastered', 'Strong long-interval recall confirmed');

  const VocabularyMasteryLevel(this.label, this.description);

  final String label;
  final String description;
}

/// Real mastery breakdown across the published vocabulary catalog.
class VocabularyMasterySummary {
  const VocabularyMasterySummary({
    required this.totalWords,
    required this.newCount,
    required this.learningCount,
    required this.familiarCount,
    required this.masteredCount,
    required this.dueCount,
  });

  static const VocabularyMasterySummary empty = VocabularyMasterySummary(
    totalWords: 0,
    newCount: 0,
    learningCount: 0,
    familiarCount: 0,
    masteredCount: 0,
    dueCount: 0,
  );

  final int totalWords;
  final int newCount;
  final int learningCount;
  final int familiarCount;
  final int masteredCount;
  final int dueCount;

  int get startedCount => learningCount + familiarCount + masteredCount;

  double get masteredRatio =>
      totalWords == 0 ? 0.0 : (masteredCount / totalWords).clamp(0.0, 1.0);
}

/// Pure Dart classifier mapping persisted [ReviewRecord] entries into clear,
/// deterministic [VocabularyMasteryLevel] stages.
class VocabularyMasteryClassifier {
  const VocabularyMasteryClassifier._();

  static const int familiarMinRepetitions = 2;
  static const int familiarMinIntervalDays = 3;
  static const int masteredMinRepetitions = 3;
  static const int masteredMinIntervalDays = 7;
  static const double masteredMinEaseFactor = 2.3;

  /// Classifies a single word strictly from its review history.
  ///
  /// - **New**: never reviewed (`record == null || timesReviewed == 0`).
  /// - **Mastered**: `>= 3` consecutive successful reviews, interval `>= 7`
  ///   days, ease factor `>= 2.3`, and latest rating is not `Again`.
  /// - **Familiar**: `>= 2` consecutive successful reviews, interval `>= 3`
  ///   days, and latest rating is not `Again`.
  /// - **Learning**: reviewed at least once but does not yet meet Familiar
  ///   criteria (including any post-lapse word rated `Again`).
  static VocabularyMasteryLevel classify(ReviewRecord? record) {
    if (record == null || record.timesReviewed == 0) {
      return VocabularyMasteryLevel.isNew;
    }
    if (record.lastRating == ReviewRating.again || record.repetitions == 0) {
      return VocabularyMasteryLevel.learning;
    }
    if (record.repetitions >= masteredMinRepetitions &&
        record.intervalDays >= masteredMinIntervalDays &&
        record.easeFactor >= masteredMinEaseFactor) {
      return VocabularyMasteryLevel.mastered;
    }
    if (record.repetitions >= familiarMinRepetitions &&
        record.intervalDays >= familiarMinIntervalDays) {
      return VocabularyMasteryLevel.familiar;
    }
    return VocabularyMasteryLevel.learning;
  }

  /// Summarizes mastery counts across deduplicated published [words].
  static VocabularyMasterySummary summarize({
    required List<VocabularyWord> words,
    required Map<String, ReviewRecord> records,
    required DateTime now,
    SpacedRepetitionScheduler scheduler = const SpacedRepetitionScheduler(),
  }) {
    final uniqueWords = <String, VocabularyWord>{};
    for (final word in words) {
      if (word.isPublished && word.id.trim().isNotEmpty) {
        uniqueWords.putIfAbsent(word.id, () => word);
      }
    }

    var newCount = 0;
    var learningCount = 0;
    var familiarCount = 0;
    var masteredCount = 0;
    var dueCount = 0;

    for (final word in uniqueWords.values) {
      final record = records[word.id];
      switch (classify(record)) {
        case VocabularyMasteryLevel.isNew:
          newCount++;
        case VocabularyMasteryLevel.learning:
          learningCount++;
        case VocabularyMasteryLevel.familiar:
          familiarCount++;
        case VocabularyMasteryLevel.mastered:
          masteredCount++;
      }

      final dueState = scheduler.classify(record: record, now: now);
      if (dueState == ReviewDueState.due ||
          dueState == ReviewDueState.overdue) {
        dueCount++;
      }
    }

    return VocabularyMasterySummary(
      totalWords: uniqueWords.length,
      newCount: newCount,
      learningCount: learningCount,
      familiarCount: familiarCount,
      masteredCount: masteredCount,
      dueCount: dueCount,
    );
  }
}
