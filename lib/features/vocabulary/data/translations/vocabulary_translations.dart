import '../../domain/localized_meaning.dart';
import '../../domain/vocabulary_word.dart';
import 'hi_meanings.dart';
import 'ta_meanings.dart';

/// Registry mapping BCP-47 language codes to local meaning tables.
///
/// Additional regional languages (e.g. `te`, `kn`, `mr`, `ml`, `bn`) can be
/// registered here without restructuring [VocabularyWord].
const Map<String, Map<String, String>> kVocabularyTranslationsByLanguage = {
  'hi': kHindiMeanings,
  'ta': kTamilMeanings,
};

/// Returns [words] enriched with non-empty localized meanings keyed by
/// BCP-47 language code. English remains canonical in `word.definition`.
List<VocabularyWord> attachLocalizedMeanings(List<VocabularyWord> words) {
  return words
      .map((word) {
        final map = <String, LocalizedMeaning>{...word.localizedMeanings};
        for (final entry in kVocabularyTranslationsByLanguage.entries) {
          final raw = entry.value[word.id];
          if (raw == null) continue;
          final trimmed = raw.trim();
          if (trimmed.isEmpty) continue;
          map.putIfAbsent(
            entry.key,
            () => LocalizedMeaning(
              languageCode: entry.key,
              meaning: trimmed,
              reviewStatus: TranslationReviewStatus.needsEditorialReview,
            ),
          );
        }
        return map.isEmpty
            ? word
            : word.copyWith(localizedMeanings: Map.unmodifiable(map));
      })
      .toList(growable: false);
}
