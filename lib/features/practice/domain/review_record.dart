/// Learner recall rating after revealing a flashcard.
enum ReviewRating {
  again('Again'),
  hard('Hard'),
  good('Good'),
  easy('Easy');

  const ReviewRating(this.label);

  final String label;

  static ReviewRating? tryFromKey(Object? key) {
    if (key is! String) return null;
    for (final rating in ReviewRating.values) {
      if (rating.name == key) return rating;
    }
    return null;
  }
}

/// Classification of a word's review schedule relative to the local day.
enum ReviewDueState { isNew, due, overdue, scheduled }

/// Persistent spaced-repetition state for a single vocabulary word.
class ReviewRecord {
  const ReviewRecord({
    required this.wordId,
    this.timesReviewed = 0,
    this.repetitions = 0,
    this.intervalDays = 0,
    this.easeFactor = defaultEaseFactor,
    this.lapses = 0,
    this.lastReviewedAt,
    this.nextReviewAt,
    this.lastRating,
  });

  static const double defaultEaseFactor = 2.5;
  static const double minEaseFactor = 1.3;
  static const double maxEaseFactor = 3.0;

  final String wordId;

  /// Total number of recorded reviews (monotonic across lapses).
  final int timesReviewed;

  /// Consecutive successful reviews (`Hard`, `Good`, or `Easy`).
  /// Reset to `0` on `Again`.
  final int repetitions;

  final int intervalDays;
  final double easeFactor;
  final int lapses;
  final DateTime? lastReviewedAt;
  final DateTime? nextReviewAt;
  final ReviewRating? lastRating;

  Map<String, Object?> toMap() {
    return {
      'wordId': wordId,
      'timesReviewed': timesReviewed,
      'repetitions': repetitions,
      'intervalDays': intervalDays,
      'easeFactor': easeFactor,
      'lapses': lapses,
      'lastReviewedAt': lastReviewedAt?.toIso8601String(),
      'nextReviewAt': nextReviewAt?.toIso8601String(),
      'lastRating': lastRating?.name,
    };
  }

  /// Validates and parses a raw decoded map into a [ReviewRecord].
  ///
  /// Returns `null` when required identifiers are missing/wrongly typed, any
  /// numeric field is non-finite (`NaN`/`Infinity`) or wrongly typed, or a
  /// non-null date/rating field is malformed.
  static ReviewRecord? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawWordId = raw['wordId'];
    if (rawWordId is! String) return null;
    final wordId = rawWordId.trim();
    if (wordId.isEmpty) return null;

    final timesReviewed = _parseNonNegativeInt(raw['timesReviewed']);
    if (timesReviewed == null) return null;

    final repetitions = _parseNonNegativeInt(raw['repetitions']);
    if (repetitions == null) return null;

    final intervalDays = _parseNonNegativeInt(raw['intervalDays']);
    if (intervalDays == null) return null;

    final lapses = _parseNonNegativeInt(raw['lapses']);
    if (lapses == null) return null;

    final easeFactor = _parseEaseFactor(raw['easeFactor']);
    if (easeFactor == null) return null;

    final lastReviewedAt = _parseOptionalDate(raw['lastReviewedAt']);
    if (raw['lastReviewedAt'] != null && lastReviewedAt == null) return null;

    final nextReviewAt = _parseOptionalDate(raw['nextReviewAt']);
    if (raw['nextReviewAt'] != null && nextReviewAt == null) return null;

    final rawRating = raw['lastRating'];
    final lastRating = ReviewRating.tryFromKey(rawRating);
    if (rawRating != null && lastRating == null) return null;

    return ReviewRecord(
      wordId: wordId,
      timesReviewed: timesReviewed,
      repetitions: repetitions,
      intervalDays: intervalDays,
      easeFactor: easeFactor,
      lapses: lapses,
      lastReviewedAt: lastReviewedAt,
      nextReviewAt: nextReviewAt,
      lastRating: lastRating,
    );
  }

  static int? _parseNonNegativeInt(Object? value) {
    if (value == null) return 0;
    if (value is! num || !value.isFinite) return null;
    final intValue = value.toInt();
    if (intValue < 0 || intValue.toDouble() != value.toDouble()) return null;
    return intValue;
  }

  static double? _parseEaseFactor(Object? value) {
    if (value == null) return defaultEaseFactor;
    if (value is! num || !value.isFinite) return null;
    final asDouble = value.toDouble();
    return asDouble.clamp(minEaseFactor, maxEaseFactor);
  }

  static DateTime? _parseOptionalDate(Object? value) {
    if (value == null) return null;
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value);
  }
}
