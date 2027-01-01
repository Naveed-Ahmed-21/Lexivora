/// Verification status for a localized vocabulary meaning.
enum TranslationReviewStatus {
  draft('draft'),
  needsEditorialReview('needs_editorial_review'),
  verified('verified');

  const TranslationReviewStatus(this.key);

  final String key;

  static TranslationReviewStatus fromKey(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final status in TranslationReviewStatus.values) {
      if (status.key == normalized) return status;
    }
    return TranslationReviewStatus.needsEditorialReview;
  }
}

/// Supported vocabulary meaning languages (English remains canonical).
///
/// Additional regional languages (for example `te`, `kn`, `mr`, `ml`, `bn`) can
/// be added here and in `vocabulary_translations.dart` without altering
/// [VocabularyWord] structure.
enum MeaningLanguage {
  english(code: 'en', englishLabel: 'English', nativeLabel: 'English'),
  hindi(code: 'hi', englishLabel: 'Hindi', nativeLabel: 'हिन्दी'),
  tamil(code: 'ta', englishLabel: 'Tamil', nativeLabel: 'தமிழ்');

  const MeaningLanguage({
    required this.code,
    required this.englishLabel,
    required this.nativeLabel,
  });

  final String code;
  final String englishLabel;
  final String nativeLabel;

  /// Parses a stored BCP-47 language code, defaulting safely to English.
  static MeaningLanguage fromCodeOrDefault(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final language in MeaningLanguage.values) {
      if (language.code == normalized) return language;
    }
    return MeaningLanguage.english;
  }

  /// Display chip label (`HI`, `TA`, etc.) when non-English.
  String get shortCode => code.toUpperCase();
}

/// Immutable localized meaning entry keyed by BCP-47 [languageCode].
class LocalizedMeaning {
  const LocalizedMeaning({
    required this.languageCode,
    required this.meaning,
    this.reviewStatus = TranslationReviewStatus.needsEditorialReview,
  });

  final String languageCode;
  final String meaning;
  final TranslationReviewStatus reviewStatus;

  Map<String, Object?> toMap() => {
    'languageCode': languageCode,
    'meaning': meaning,
    'reviewStatus': reviewStatus.key,
  };

  /// Strictly parses a serialized meaning map, returning `null` if blank or
  /// malformed.
  static LocalizedMeaning? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawCode = raw['languageCode'];
    if (rawCode is! String || rawCode.trim().isEmpty) return null;

    final rawMeaning = raw['meaning'];
    if (rawMeaning is! String || rawMeaning.trim().isEmpty) return null;

    final rawStatus = raw['reviewStatus'];
    final status = rawStatus is String
        ? TranslationReviewStatus.fromKey(rawStatus)
        : TranslationReviewStatus.needsEditorialReview;

    return LocalizedMeaning(
      languageCode: rawCode.trim().toLowerCase(),
      meaning: rawMeaning.trim(),
      reviewStatus: status,
    );
  }
}
