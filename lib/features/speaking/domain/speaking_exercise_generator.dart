import 'dart:math';

import '../../practice/domain/learning_level.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../data/conversation_prompts.dart';
import 'speaking_models.dart';

/// Deterministically builds speaking exercises directly from the existing
/// 300-word vocabulary library and the 10 curated conversation prompts.
class SpeakingExerciseGenerator {
  const SpeakingExerciseGenerator();

  static const int defaultSessionCount = 5;

  /// Generates word-pronunciation exercises without duplicating word IDs.
  ///
  /// Prioritizes [preferredLevel] words first, falling back to other levels
  /// only when fewer than [maxCount] matching words are available.
  List<SpeakingExercise> generateWordExercises({
    required List<VocabularyWord> words,
    required LearningLevel preferredLevel,
    required String seedKey,
    int maxCount = defaultSessionCount,
  }) {
    if (maxCount <= 0) return const [];

    final uniqueWords = _deduplicatePublished(words);
    final ordered = _orderByLevel(uniqueWords, preferredLevel, seedKey);

    return ordered
        .take(maxCount)
        .map(
          (word) => SpeakingExercise(
            id: 'speak_word_${word.id}',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: _difficultyToLevel(word.difficulty),
            title: word.word,
            targetText: word.word,
            instruction: 'Listen to the word, then tap Speak and say it aloud.',
            wordId: word.id,
            phonetic: word.phonetic,
            partOfSpeech: word.partOfSpeech,
            meaning: word.definition,
            exampleSentence: word.examples.isNotEmpty
                ? word.examples.first
                : null,
          ),
        )
        .toList(growable: false);
  }

  /// Generates sentence-speaking exercises exclusively from verified vocabulary
  /// example sentences.
  List<SpeakingExercise> generateSentenceExercises({
    required List<VocabularyWord> words,
    required LearningLevel preferredLevel,
    required String seedKey,
    int maxCount = defaultSessionCount,
  }) {
    if (maxCount <= 0) return const [];

    final uniqueWords = _deduplicatePublished(words)
        .where((word) => word.examples.any((ex) => ex.trim().isNotEmpty))
        .toList();
    final ordered = _orderByLevel(uniqueWords, preferredLevel, seedKey);

    final exercises = <SpeakingExercise>[];
    final seenSentences = <String>{};

    for (final word in ordered) {
      if (exercises.length >= maxCount) break;
      final example = word.examples.firstWhere(
        (ex) => ex.trim().isNotEmpty,
        orElse: () => '',
      );
      final trimmed = example.trim();
      if (trimmed.isEmpty) continue;
      if (!seenSentences.add(trimmed.toLowerCase())) continue;

      exercises.add(
        SpeakingExercise(
          id: 'speak_sentence_${word.id}',
          type: SpeakingExerciseType.sentenceSpeaking,
          difficulty: _difficultyToLevel(word.difficulty),
          title: word.word,
          targetText: trimmed,
          instruction: 'Read the full sentence aloud clearly at a steady pace.',
          wordId: word.id,
          phonetic: word.phonetic,
          partOfSpeech: word.partOfSpeech,
          meaning: word.definition,
          exampleSentence: trimmed,
        ),
      );
    }

    return List<SpeakingExercise>.unmodifiable(exercises);
  }

  /// Returns the 10 curated conversation prompts, optionally prioritizing
  /// [preferredLevel] prompts first.
  List<SpeakingExercise> getConversationExercises({
    LearningLevel? preferredLevel,
    int? maxCount,
  }) {
    final prompts = List<SpeakingExercise>.from(kConversationPrompts);
    if (preferredLevel != null) {
      prompts.sort((a, b) {
        final aMatch = a.difficulty == preferredLevel ? 0 : 1;
        final bMatch = b.difficulty == preferredLevel ? 0 : 1;
        if (aMatch != bMatch) return aMatch.compareTo(bMatch);
        return a.id.compareTo(b.id);
      });
    }
    if (maxCount != null && maxCount > 0 && prompts.length > maxCount) {
      return List<SpeakingExercise>.unmodifiable(prompts.take(maxCount));
    }
    return List<SpeakingExercise>.unmodifiable(prompts);
  }

  /// Lists all browsable exercises for [type], optionally filtered to
  /// [levelFilter].
  List<SpeakingExercise> listExercises({
    required SpeakingExerciseType type,
    required List<VocabularyWord> words,
    LearningLevel? levelFilter,
    String seedKey = 'browse',
  }) {
    switch (type) {
      case SpeakingExerciseType.wordPronunciation:
        final filtered = levelFilter == null
            ? words
            : words
                  .where((w) => _difficultyToLevel(w.difficulty) == levelFilter)
                  .toList();
        return generateWordExercises(
          words: filtered,
          preferredLevel: levelFilter ?? LearningLevel.intermediate,
          seedKey: seedKey,
          maxCount: filtered.length,
        );
      case SpeakingExerciseType.sentenceSpeaking:
        final filtered = levelFilter == null
            ? words
            : words
                  .where((w) => _difficultyToLevel(w.difficulty) == levelFilter)
                  .toList();
        return generateSentenceExercises(
          words: filtered,
          preferredLevel: levelFilter ?? LearningLevel.intermediate,
          seedKey: seedKey,
          maxCount: filtered.length,
        );
      case SpeakingExerciseType.conversation:
        if (levelFilter == null) {
          return getConversationExercises();
        }
        return List<SpeakingExercise>.unmodifiable(
          kConversationPrompts.where((p) => p.difficulty == levelFilter),
        );
    }
  }

  List<VocabularyWord> _deduplicatePublished(List<VocabularyWord> words) {
    final byId = <String, VocabularyWord>{};
    for (final word in words) {
      if (word.isPublished && word.id.trim().isNotEmpty) {
        byId.putIfAbsent(word.id, () => word);
      }
    }
    return byId.values.toList();
  }

  List<VocabularyWord> _orderByLevel(
    List<VocabularyWord> words,
    LearningLevel preferredLevel,
    String seedKey,
  ) {
    final preferred = <VocabularyWord>[];
    final others = <VocabularyWord>[];

    for (final word in words) {
      if (_difficultyToLevel(word.difficulty) == preferredLevel) {
        preferred.add(word);
      } else {
        others.add(word);
      }
    }

    preferred.sort((a, b) => a.id.compareTo(b.id));
    others.sort((a, b) => a.id.compareTo(b.id));

    final random = Random(_stableHash(seedKey));
    preferred.shuffle(random);
    others.shuffle(random);

    return [...preferred, ...others];
  }

  static LearningLevel _difficultyToLevel(WordDifficulty difficulty) {
    return switch (difficulty) {
      WordDifficulty.beginner => LearningLevel.beginner,
      WordDifficulty.intermediate => LearningLevel.intermediate,
      WordDifficulty.advanced => LearningLevel.advanced,
    };
  }

  static int _stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
