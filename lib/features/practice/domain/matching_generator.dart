import 'dart:math';

import '../../../core/utils/date_key.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import 'learning_level.dart';
import 'vocabulary_exposure.dart';

/// Single word/definition item in a word-to-meaning matching round.
class MatchingItem {
  const MatchingItem({
    required this.wordId,
    required this.word,
    required this.partOfSpeech,
    required this.definition,
  });

  final String wordId;
  final String word;
  final String partOfSpeech;
  final String definition;
}

/// Deterministic matching round with independently shuffled word and meaning
/// lists so items never align trivially and every definition is unique.
class MatchingRound {
  MatchingRound({
    required List<MatchingItem> items,
    required List<MatchingItem> shuffledWords,
    required List<MatchingItem> shuffledMeanings,
  }) : items = List<MatchingItem>.unmodifiable(items),
       shuffledWords = List<MatchingItem>.unmodifiable(shuffledWords),
       shuffledMeanings = List<MatchingItem>.unmodifiable(shuffledMeanings);

  static final MatchingRound empty = MatchingRound(
    items: const [],
    shuffledWords: const [],
    shuffledMeanings: const [],
  );

  final List<MatchingItem> items;
  final List<MatchingItem> shuffledWords;
  final List<MatchingItem> shuffledMeanings;

  int get pairCount => items.length;
  bool get isEmpty => items.isEmpty;

  MatchingItem? itemByWordId(String wordId) {
    for (final item in items) {
      if (item.wordId == wordId) return item;
    }
    return null;
  }
}

/// Pure Dart deterministic generator for word-to-meaning matching rounds.
class MatchingGenerator {
  const MatchingGenerator();

  static const int minPairCount = 2;
  static const int defaultPairCount = 5;

  /// Generates a deterministic [MatchingRound] with up to [pairCount] unique,
  /// unambiguous pairs. Returns [MatchingRound.empty] when fewer than
  /// [minPairCount] valid unique pairs exist.
  MatchingRound generateRound({
    required List<VocabularyWord> words,
    required String seedKey,
    LearningLevel? preferredLevel,
    int pairCount = defaultPairCount,
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Set<String> dueWordIds = const {},
  }) {
    if (words.isEmpty || pairCount < minPairCount) {
      return MatchingRound.empty;
    }

    final seenIds = <String>{};
    final valid = <VocabularyWord>[];
    for (final word in words) {
      if (!word.isPublished ||
          word.id.trim().isEmpty ||
          word.word.trim().isEmpty ||
          word.definition.trim().isEmpty) {
        continue;
      }
      if (seenIds.add(word.id)) {
        valid.add(word);
      }
    }

    valid.sort((a, b) => a.id.compareTo(b.id));
    final random = Random(DateKey.stableHash(seedKey));

    List<VocabularyWord> shuffleCopy(List<VocabularyWord> source) {
      final copy = List<VocabularyWord>.from(source);
      for (var i = copy.length - 1; i > 0; i--) {
        final j = random.nextInt(i + 1);
        final temp = copy[i];
        copy[i] = copy[j];
        copy[j] = temp;
      }
      return copy;
    }

    final candidates = exposureRecords.isEmpty && dueWordIds.isEmpty
        ? (preferredLevel == null
              ? shuffleCopy(valid)
              : [
                  ...shuffleCopy(
                    valid
                        .where(
                          (w) => w.difficulty == preferredLevel.wordDifficulty,
                        )
                        .toList(),
                  ),
                  ...shuffleCopy(
                    valid
                        .where(
                          (w) => w.difficulty != preferredLevel.wordDifficulty,
                        )
                        .toList(),
                  ),
                ])
        : VocabularyExposurePolicy.rankWords(
            words: valid,
            activityType: ExposureActivityType.matching,
            seedKey: seedKey,
            preferredDifficulty: preferredLevel?.wordDifficulty,
            exposureRecords: exposureRecords,
            now: now,
            dueWordIds: dueWordIds,
          );

    final usedWords = <String>{};
    final usedDefinitions = <String>{};
    final selected = <MatchingItem>[];

    for (final entry in candidates) {
      if (selected.length >= pairCount) break;
      final wordKey = entry.word.trim().toLowerCase();
      final defKey = entry.definition.trim().toLowerCase();
      if (usedWords.contains(wordKey) || usedDefinitions.contains(defKey)) {
        continue;
      }
      usedWords.add(wordKey);
      usedDefinitions.add(defKey);
      selected.add(
        MatchingItem(
          wordId: entry.id,
          word: entry.word.trim(),
          partOfSpeech: entry.partOfSpeech.trim(),
          definition: entry.definition.trim(),
        ),
      );
    }

    if (selected.length < minPairCount) {
      return MatchingRound.empty;
    }

    List<MatchingItem> shuffleItems(List<MatchingItem> source, Random rng) {
      final copy = List<MatchingItem>.from(source);
      for (var i = copy.length - 1; i > 0; i--) {
        final j = rng.nextInt(i + 1);
        final temp = copy[i];
        copy[i] = copy[j];
        copy[j] = temp;
      }
      return copy;
    }

    final wordOrder = shuffleItems(
      selected,
      Random(DateKey.stableHash('${seedKey}_words')),
    );
    var meaningOrder = shuffleItems(
      selected,
      Random(DateKey.stableHash('${seedKey}_meanings')),
    );

    // Avoid identical word/meaning alignment when possible.
    if (meaningOrder.length >= 2 && _ordersMatch(wordOrder, meaningOrder)) {
      meaningOrder = [...meaningOrder.sublist(1), meaningOrder.first];
    }

    return MatchingRound(
      items: selected,
      shuffledWords: wordOrder,
      shuffledMeanings: meaningOrder,
    );
  }

  static bool _ordersMatch(List<MatchingItem> a, List<MatchingItem> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].wordId != b[i].wordId) return false;
    }
    return true;
  }
}
