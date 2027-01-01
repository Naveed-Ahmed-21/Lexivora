import 'dart:math';

import 'vocabulary_word.dart';

/// Deterministic typo-tolerant search and spelling-suggestion helpers for the
/// local curated vocabulary library.
class VocabularySearch {
  const VocabularySearch._();

  static const int minSuggestionQueryLength = 3;
  static const int defaultMaxSuggestions = 3;

  static final RegExp _letterPattern = RegExp(r'[a-z]');
  static final RegExp _asciiOnlyPattern = RegExp(r"^[a-zA-Z\s'\-]+$");

  /// Returns direct matches for [query], ranked cleanly:
  /// exact word → prefix word → word substring → synonym → definition / POS.
  static List<VocabularyWord> searchDirect(
    List<VocabularyWord> words,
    String query,
  ) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      final sorted = List<VocabularyWord>.from(words)
        ..sort((a, b) => a.normalizedWord.compareTo(b.normalizedWord));
      return List<VocabularyWord>.unmodifiable(sorted);
    }

    final ranked = <(int, VocabularyWord)>[];
    for (final word in words) {
      final rank = _directMatchRank(word, normalizedQuery);
      if (rank != null) {
        ranked.add((rank, word));
      }
    }

    ranked.sort((a, b) {
      final byRank = a.$1.compareTo(b.$1);
      if (byRank != 0) return byRank;
      return a.$2.normalizedWord.compareTo(b.$2.normalizedWord);
    });

    return List<VocabularyWord>.unmodifiable(ranked.map((entry) => entry.$2));
  }

  /// Returns up to [maxSuggestions] credible, deduplicated spelling corrections
  /// for [query] using Damerau-Levenshtein distance with length-based thresholds.
  ///
  /// Returns an empty list for short/ambiguous queries (`< 3` characters),
  /// non-alphabetic input, or unrelated queries below similarity thresholds.
  static List<VocabularyWord> suggestCorrections(
    List<VocabularyWord> words,
    String query, {
    int maxSuggestions = defaultMaxSuggestions,
  }) {
    if (maxSuggestions <= 0) return const [];

    final normalizedQuery = query.trim().toLowerCase();
    // Do not apply English Damerau-Levenshtein fuzzy matching to non-Latin
    // scripts (such as Hindi Devanagari or Tamil).
    if (normalizedQuery.length < minSuggestionQueryLength ||
        !_letterPattern.hasMatch(normalizedQuery) ||
        !_asciiOnlyPattern.hasMatch(normalizedQuery)) {
      return const [];
    }

    final (maxDistance, minSimilarity) = _thresholdsForLength(
      normalizedQuery.length,
    );

    final seenWords = <String>{};
    final candidates = <_ScoredSuggestion>[];

    for (final word in words) {
      if (!word.isPublished) continue;
      final target = word.normalizedWord;
      if (target == normalizedQuery) continue;
      if ((target.length - normalizedQuery.length).abs() > maxDistance) {
        continue;
      }

      final distance = damerauLevenshteinDistance(normalizedQuery, target);
      if (distance == 0 || distance > maxDistance) continue;

      final maxLen = max(normalizedQuery.length, target.length);
      final similarity = 1.0 - (distance / maxLen);
      if (similarity < minSimilarity) continue;

      if (!seenWords.add(target)) continue;

      candidates.add(
        _ScoredSuggestion(
          word: word,
          distance: distance,
          similarity: similarity,
          sameFirstLetter: target.isNotEmpty && target[0] == normalizedQuery[0],
          lengthDiff: (target.length - normalizedQuery.length).abs(),
        ),
      );
    }

    candidates.sort((a, b) {
      final bySimilarity = b.similarity.compareTo(a.similarity);
      if (bySimilarity != 0) return bySimilarity;
      final byDistance = a.distance.compareTo(b.distance);
      if (byDistance != 0) return byDistance;
      if (a.sameFirstLetter != b.sameFirstLetter) {
        return a.sameFirstLetter ? -1 : 1;
      }
      final byLen = a.lengthDiff.compareTo(b.lengthDiff);
      if (byLen != 0) return byLen;
      return a.word.normalizedWord.compareTo(b.word.normalizedWord);
    });

    return List<VocabularyWord>.unmodifiable(
      candidates.take(maxSuggestions).map((entry) => entry.word),
    );
  }

  /// Optimal string alignment (Damerau-Levenshtein) distance handling
  /// insertions, deletions, substitutions, and adjacent transpositions.
  static int damerauLevenshteinDistance(String a, String b) {
    final lenA = a.length;
    final lenB = b.length;
    if (lenA == 0) return lenB;
    if (lenB == 0) return lenA;

    final dp = List.generate(lenA + 1, (_) => List<int>.filled(lenB + 1, 0));

    for (var i = 0; i <= lenA; i++) {
      dp[i][0] = i;
    }
    for (var j = 0; j <= lenB; j++) {
      dp[0][j] = j;
    }

    for (var i = 1; i <= lenA; i++) {
      for (var j = 1; j <= lenB; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var best = min(
          min(dp[i - 1][j] + 1, dp[i][j - 1] + 1),
          dp[i - 1][j - 1] + cost,
        );
        if (i > 1 &&
            j > 1 &&
            a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
            a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
          best = min(best, dp[i - 2][j - 2] + 1);
        }
        dp[i][j] = best;
      }
    }

    return dp[lenA][lenB];
  }

  static int? _directMatchRank(VocabularyWord word, String query) {
    final target = word.normalizedWord;
    if (target == query) return 0;
    if (target.startsWith(query)) return 1;
    if (target.contains(query)) return 2;
    if (word.synonyms.any((s) => s.toLowerCase().contains(query))) return 3;
    if (word.definition.toLowerCase().contains(query) ||
        word.partOfSpeech.toLowerCase().contains(query)) {
      return 4;
    }
    for (final localized in word.localizedMeanings.values) {
      if (localized.meaning.toLowerCase().contains(query)) {
        return 5;
      }
    }
    return null;
  }

  static (int maxDistance, double minSimilarity) _thresholdsForLength(
    int length,
  ) {
    if (length <= 4) return (1, 0.65);
    if (length <= 7) return (2, 0.62);
    return (3, 0.65);
  }
}

class _ScoredSuggestion {
  const _ScoredSuggestion({
    required this.word,
    required this.distance,
    required this.similarity,
    required this.sameFirstLetter,
    required this.lengthDiff,
  });

  final VocabularyWord word;
  final int distance;
  final double similarity;
  final bool sameFirstLetter;
  final int lengthDiff;
}
