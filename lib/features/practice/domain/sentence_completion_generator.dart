import 'dart:math';

import '../../../core/utils/date_key.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import 'learning_level.dart';
import 'quiz_models.dart';
import 'vocabulary_exposure.dart';

/// Immutable fill-in-the-blank question built strictly from an existing
/// verified example sentence.
class SentenceCompletionQuestion {
  SentenceCompletionQuestion({
    required this.id,
    required this.word,
    required this.maskedSentence,
    required this.originalSentence,
    required List<QuizOption> options,
    required this.correctOptionId,
    required this.explanation,
  }) : options = List<QuizOption>.unmodifiable(options);

  final String id;
  final VocabularyWord word;
  final String maskedSentence;
  final String originalSentence;
  final List<QuizOption> options;
  final String correctOptionId;
  final String explanation;

  QuizOption get correctOption =>
      options.firstWhere((option) => option.id == correctOptionId);
}

/// Pure Dart deterministic sentence-completion generator.
///
/// Only uses verified `word.examples` sentences where the target word appears
/// **exactly once** as a standalone whole word (case-insensitive). Sentences
/// that contain zero or multiple matches are skipped cleanly so grammar and
/// meaning are never altered or fabricated.
class SentenceCompletionGenerator {
  const SentenceCompletionGenerator();

  static const String blankPlaceholder = '_____';
  static const int optionCount = 4;
  static const int distractorCount = 3;
  static const List<String> _optionIds = ['a', 'b', 'c', 'd'];

  /// Masks a single unambiguous whole-word occurrence of [targetWord] inside
  /// [sentence], preserving all surrounding punctuation and capitalization.
  ///
  /// Rejects occurrences attached to letters, digits, hyphens (compound words
  /// such as `self-clarify`), or possessive/contraction suffixes (such as
  /// `clarify's`), as well as zero or multiple matches.
  static String? maskTargetWord({
    required String sentence,
    required String targetWord,
  }) {
    final trimmedSentence = sentence.trim();
    final trimmedTarget = targetWord.trim();
    if (trimmedSentence.isEmpty || trimmedTarget.isEmpty) return null;

    final pattern = RegExp(
      r'(?<![A-Za-z0-9\-])' +
          RegExp.escape(trimmedTarget) +
          r"(?![A-Za-z0-9\-])(?![’'][A-Za-z])",
      caseSensitive: false,
    );
    final matches = pattern.allMatches(trimmedSentence).toList();
    if (matches.length != 1) return null;

    final match = matches.single;
    return '${trimmedSentence.substring(0, match.start)}'
        '$blankPlaceholder'
        '${trimmedSentence.substring(match.end)}';
  }

  /// Generates up to [maxQuestions] deterministic sentence-completion
  /// questions from [words].
  List<SentenceCompletionQuestion> generateQuestions({
    required List<VocabularyWord> words,
    required String seedKey,
    LearningLevel? preferredLevel,
    int maxQuestions = 8,
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Set<String> dueWordIds = const {},
  }) {
    if (words.isEmpty || maxQuestions <= 0) return const [];

    final seenIds = <String>{};
    final published = <VocabularyWord>[];
    for (final word in words) {
      if (!word.isPublished ||
          word.id.trim().isEmpty ||
          word.word.trim().isEmpty ||
          word.definition.trim().isEmpty) {
        continue;
      }
      if (seenIds.add(word.id)) {
        published.add(word);
      }
    }

    if (published.length < optionCount) return const [];

    published.sort((a, b) => a.id.compareTo(b.id));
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
              ? shuffleCopy(published)
              : [
                  ...shuffleCopy(
                    published
                        .where(
                          (w) => w.difficulty == preferredLevel.wordDifficulty,
                        )
                        .toList(),
                  ),
                  ...shuffleCopy(
                    published
                        .where(
                          (w) => w.difficulty != preferredLevel.wordDifficulty,
                        )
                        .toList(),
                  ),
                ])
        : VocabularyExposurePolicy.rankWords(
            words: published,
            activityType: ExposureActivityType.sentenceCompletion,
            seedKey: seedKey,
            preferredDifficulty: preferredLevel?.wordDifficulty,
            exposureRecords: exposureRecords,
            now: now,
            dueWordIds: dueWordIds,
          );

    final questions = <SentenceCompletionQuestion>[];
    for (final target in candidates) {
      if (questions.length >= maxQuestions) break;

      final question = _buildQuestion(
        target: target,
        pool: published,
        seedKey: '${seedKey}_${target.id}',
      );
      if (question != null) {
        questions.add(question);
      }
    }

    return List<SentenceCompletionQuestion>.unmodifiable(questions);
  }

  SentenceCompletionQuestion? _buildQuestion({
    required VocabularyWord target,
    required List<VocabularyWord> pool,
    required String seedKey,
  }) {
    String? chosenOriginal;
    String? chosenMasked;

    for (final example in target.examples) {
      final masked = maskTargetWord(sentence: example, targetWord: target.word);
      if (masked != null) {
        chosenOriginal = example.trim();
        chosenMasked = masked;
        break;
      }
    }

    if (chosenOriginal == null || chosenMasked == null) return null;

    final targetKey = _normalize(target.word);
    final random = Random(DateKey.stableHash(seedKey));

    final samePos = <VocabularyWord>[];
    final otherPos = <VocabularyWord>[];

    for (final candidate in pool) {
      if (candidate.id == target.id) continue;
      if (_normalize(candidate.word) == targetKey) continue;
      if (_normalize(candidate.partOfSpeech) ==
          _normalize(target.partOfSpeech)) {
        samePos.add(candidate);
      } else {
        otherPos.add(candidate);
      }
    }

    void shuffleDeterministic(List<VocabularyWord> list) {
      list.sort((a, b) => a.id.compareTo(b.id));
      for (var i = list.length - 1; i > 0; i--) {
        final j = random.nextInt(i + 1);
        final temp = list[i];
        list[i] = list[j];
        list[j] = temp;
      }
    }

    shuffleDeterministic(samePos);
    shuffleDeterministic(otherPos);

    final usedWords = <String>{targetKey};
    final distractors = <VocabularyWord>[];
    for (final candidate in [...samePos, ...otherPos]) {
      if (distractors.length >= distractorCount) break;
      if (usedWords.add(_normalize(candidate.word))) {
        distractors.add(candidate);
      }
    }

    if (distractors.length < distractorCount) return null;

    final rawOptions = [target, ...distractors];
    for (var i = rawOptions.length - 1; i > 0; i--) {
      final j = random.nextInt(i + 1);
      final temp = rawOptions[i];
      rawOptions[i] = rawOptions[j];
      rawOptions[j] = temp;
    }

    final options = <QuizOption>[];
    late final String correctOptionId;
    for (var i = 0; i < rawOptions.length; i++) {
      final optionId = _optionIds[i];
      final entry = rawOptions[i];
      if (entry.id == target.id) {
        correctOptionId = optionId;
      }
      options.add(
        QuizOption(id: optionId, wordId: entry.id, label: entry.word.trim()),
      );
    }

    final explanation =
        '${target.word} (${target.partOfSpeech}): ${target.definition} Full sentence: “$chosenOriginal”';

    return SentenceCompletionQuestion(
      id: 'sc_${target.id}',
      word: target,
      maskedSentence: chosenMasked,
      originalSentence: chosenOriginal,
      options: options,
      correctOptionId: correctOptionId,
      explanation: explanation,
    );
  }

  static String _normalize(String text) => text.trim().toLowerCase();
}
