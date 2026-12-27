import 'review_record.dart';

/// Repository contract isolating spaced-repetition review persistence from
/// application controllers and UI widgets.
abstract interface class PracticeRepository {
  /// Returns all persisted review records keyed by `wordId`.
  Future<Map<String, ReviewRecord>> getReviewRecords();

  /// Returns the review record for [wordId], or `null` if never reviewed.
  Future<ReviewRecord?> getReviewRecord(String wordId);

  /// Persists [record] and returns the updated map of all records.
  Future<Map<String, ReviewRecord>> saveReviewRecord(ReviewRecord record);
}
