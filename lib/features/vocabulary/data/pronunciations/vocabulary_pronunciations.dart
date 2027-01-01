import '../../domain/vocabulary_word.dart';
import '../../domain/word_pronunciation.dart';
import 'en_us_pronunciations.dart';

/// Attaches verified pronunciation metadata to [words] without mutating or
/// duplicating the canonical seed files.
///
/// Existing curated [VocabularyWord.phonetic] respellings (`word_001`–`word_300`)
/// are always preserved when an entry has no overriding learner-friendly text.
List<VocabularyWord> attachPronunciations(List<VocabularyWord> words) {
  return words
      .map((word) {
        final existing = word.pronunciation;
        if (existing != null && existing.hasAny) {
          return word;
        }
        final entry = kEnUsPronunciations[word.id];
        if (entry == null) {
          if (word.phonetic != null && word.phonetic!.trim().isNotEmpty) {
            return word.copyWith(
              pronunciation: WordPronunciation(
                learnerFriendly: word.phonetic!.trim(),
                source: 'curated',
              ),
            );
          }
          return word;
        }
        final merged =
            (!entry.hasLearnerFriendly &&
                word.phonetic != null &&
                word.phonetic!.trim().isNotEmpty)
            ? WordPronunciation(
                ipa: entry.ipa,
                ipaAlternative: entry.ipaAlternative,
                learnerFriendly: word.phonetic!.trim(),
                locale: entry.locale,
                source: entry.source,
                needsReview: entry.needsReview,
                respellingNeedsReview: false,
              )
            : entry;
        return word.copyWith(pronunciation: merged);
      })
      .toList(growable: false);
}

