import 'dart:math';

import '../../practice/domain/learning_level.dart';
import '../../practice/domain/vocabulary_exposure.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../data/conversation_prompts.dart';
import '../data/structured_speaking_exercises.dart';
import 'speaking_models.dart';
import 'structured_speaking_mode.dart';

/// Deterministically builds speaking exercises directly from the existing
/// curated vocabulary library and the 10 curated conversation prompts.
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
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Set<String> dueWordIds = const {},
  }) {
    if (maxCount <= 0) return const [];

    final uniqueWords = _deduplicatePublished(words);
    final ordered = exposureRecords.isEmpty && dueWordIds.isEmpty
        ? _orderByLevel(uniqueWords, preferredLevel, seedKey)
        : VocabularyExposurePolicy.rankWords(
            words: uniqueWords,
            activityType: ExposureActivityType.wordPronunciation,
            seedKey: seedKey,
            preferredDifficulty: preferredLevel.wordDifficulty,
            exposureRecords: exposureRecords,
            now: now,
            dueWordIds: dueWordIds,
          );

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
            phonetic: word.displayPhonetic,
            ipa: word.pronunciation?.ipa,
            ipaAlternative: word.pronunciation?.ipaAlternative,
            pronunciationLocale: word.pronunciation?.locale,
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
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Set<String> dueWordIds = const {},
  }) {
    if (maxCount <= 0) return const [];

    final uniqueWords = _deduplicatePublished(words)
        .where((word) => word.examples.any((ex) => ex.trim().isNotEmpty))
        .toList();
    final ordered = exposureRecords.isEmpty && dueWordIds.isEmpty
        ? _orderByLevel(uniqueWords, preferredLevel, seedKey)
        : VocabularyExposurePolicy.rankWords(
            words: uniqueWords,
            activityType: ExposureActivityType.sentenceSpeaking,
            seedKey: seedKey,
            preferredDifficulty: preferredLevel.wordDifficulty,
            exposureRecords: exposureRecords,
            now: now,
            dueWordIds: dueWordIds,
          );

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
          phonetic: word.displayPhonetic,
          ipa: word.pronunciation?.ipa,
          ipaAlternative: word.pronunciation?.ipaAlternative,
          pronunciationLocale: word.pronunciation?.locale,
          partOfSpeech: word.partOfSpeech,
          meaning: word.definition,
          exampleSentence: trimmed,
        ),
      );
    }

    return List<SpeakingExercise>.unmodifiable(exercises);
  }

  /// Returns the curated conversation prompts, prioritizing [preferredLevel]
  /// prompts first and rotating via [exposureRecords] and [seedKey] so the list
  /// never gets stuck at index 0.
  List<SpeakingExercise> getConversationExercises({
    LearningLevel? preferredLevel,
    int? maxCount,
    String seedKey = 'conversation',
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
  }) {
    final prompts = VocabularyExposurePolicy.rankConversationPrompts(
      prompts: kConversationPrompts,
      seedKey: seedKey,
      preferredLevel: preferredLevel,
      exposureRecords: exposureRecords,
      now: now,
    );
    if (maxCount != null && maxCount > 0 && prompts.length > maxCount) {
      return List<SpeakingExercise>.unmodifiable(prompts.take(maxCount));
    }
    return List<SpeakingExercise>.unmodifiable(prompts);
  }

  /// Returns curated exercises for [mode], rotated via the existing
  /// [VocabularyExposurePolicy.rankConversationPrompts] engine to avoid
  /// immediately repeating recently completed prompts or starting at index 0.
  List<SpeakingExercise> getStructuredExercises({
    required StructuredSpeakingMode mode,
    LearningLevel? preferredLevel,
    LearningLevel? levelFilter,
    int? maxCount,
    String? seedKey,
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
  }) {
    final source = structuredExercisesForMode(mode);
    final filtered = levelFilter == null
        ? source
        : source.where((e) => e.difficulty == levelFilter).toList();
    if (filtered.isEmpty) return const [];

    final effectiveSeed = seedKey ?? mode.key;
    final ranked = VocabularyExposurePolicy.rankConversationPrompts(
      prompts: filtered,
      seedKey: effectiveSeed,
      preferredLevel: levelFilter ?? preferredLevel,
      exposureRecords: exposureRecords,
      now: now,
    );

    if (maxCount != null && maxCount > 0 && ranked.length > maxCount) {
      return List<SpeakingExercise>.unmodifiable(ranked.take(maxCount));
    }
    return List<SpeakingExercise>.unmodifiable(ranked);
  }

  /// Lists all browsable exercises for [type], optionally filtered to
  /// [levelFilter].
  List<SpeakingExercise> listExercises({
    required SpeakingExerciseType type,
    required List<VocabularyWord> words,
    LearningLevel? levelFilter,
    String seedKey = 'browse',
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Set<String> dueWordIds = const {},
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
          exposureRecords: exposureRecords,
          now: now,
          dueWordIds: dueWordIds,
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
          exposureRecords: exposureRecords,
          now: now,
          dueWordIds: dueWordIds,
        );
      case SpeakingExerciseType.conversation:
        if (levelFilter == null) {
          return getConversationExercises(
            seedKey: seedKey,
            exposureRecords: exposureRecords,
            now: now,
          );
        }
        final filteredPrompts = kConversationPrompts
            .where((p) => p.difficulty == levelFilter)
            .toList();
        return VocabularyExposurePolicy.rankConversationPrompts(
          prompts: filteredPrompts,
          seedKey: seedKey,
          preferredLevel: levelFilter,
          exposureRecords: exposureRecords,
          now: now,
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
