import 'dart:math';

import '../../../core/utils/date_key.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import 'learning_level.dart';
import 'quiz_models.dart';
import 'vocabulary_exposure.dart';

/// Pure Dart deterministic word-to-meaning multiple-choice quiz generator.
///
/// Guarantees:
/// - Exactly 4 distinct options (distinct trimmed case-insensitive definitions).
/// - Exactly 1 correct option per question.
/// - Zero fabricated definitions or distractors: words without 3 valid
///   distractors are skipped safely.
class QuizGenerator {
  const QuizGenerator();

  static const int optionCount = 4;
  static const int distractorCount = 3;
  static const List<String> _optionIds = ['a', 'b', 'c', 'd'];

  /// Generates up to [maxQuestions] deterministic questions from [words].
  ///
  /// When [preferredLevel] is supplied, words matching that difficulty appear
  /// earlier in the candidate list while keeping deterministic ordering.
  List<QuizQuestion> generateWordToMeaningQuiz({
    required List<VocabularyWord> words,
    required String seedKey,
    LearningLevel? preferredLevel,
    int maxQuestions = 10,
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Set<String> dueWordIds = const {},
  }) {
    if (words.isEmpty || maxQuestions <= 0) return const [];

    final seenIds = <String>{};
    final published = <VocabularyWord>[];
    for (final w in words) {
      if (!w.isPublished ||
          w.id.trim().isEmpty ||
          w.word.trim().isEmpty ||
          w.definition.trim().isEmpty) {
        continue;
      }
      if (seenIds.add(w.id)) {
        published.add(w);
      }
    }

    if (published.length < optionCount) return const [];

    final random = Random(DateKey.stableHash(seedKey));

    // Stable base ordering before seeded shuffle so identical inputs always
    // yield identical quizzes.
    published.sort((a, b) => a.id.compareTo(b.id));

    List<VocabularyWord> shuffledCopy(List<VocabularyWord> source) {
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
              ? shuffledCopy(published)
              : [
                  ...shuffledCopy(
                    published
                        .where(
                          (w) => w.difficulty == preferredLevel.wordDifficulty,
                        )
                        .toList(),
                  ),
                  ...shuffledCopy(
                    published
                        .where(
                          (w) => w.difficulty != preferredLevel.wordDifficulty,
                        )
                        .toList(),
                  ),
                ])
        : VocabularyExposurePolicy.rankWords(
            words: published,
            activityType: ExposureActivityType.mcq,
            seedKey: seedKey,
            preferredDifficulty: preferredLevel?.wordDifficulty,
            exposureRecords: exposureRecords,
            now: now,
            dueWordIds: dueWordIds,
          );

    final questions = <QuizQuestion>[];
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

    return List<QuizQuestion>.unmodifiable(questions);
  }

  QuizQuestion? _buildQuestion({
    required VocabularyWord target,
    required List<VocabularyWord> pool,
    required String seedKey,
  }) {
    final targetDefKey = _normalize(target.definition);
    final random = Random(DateKey.stableHash(seedKey));

    final samePos = <VocabularyWord>[];
    final otherPos = <VocabularyWord>[];

    for (final candidate in pool) {
      if (candidate.id == target.id) continue;
      if (_normalize(candidate.definition) == targetDefKey) continue;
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

    final usedDefinitions = <String>{targetDefKey};
    final distractors = <VocabularyWord>[];

    for (final candidate in [...samePos, ...otherPos]) {
      if (distractors.length >= distractorCount) break;
      final defKey = _normalize(candidate.definition);
      if (usedDefinitions.add(defKey)) {
        distractors.add(candidate);
      }
    }

    if (distractors.length < distractorCount) {
      return null;
    }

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
        QuizOption(
          id: optionId,
          wordId: entry.id,
          label: entry.definition.trim(),
        ),
      );
    }

    final explanation = target.examples.isNotEmpty
        ? '${target.word} (${target.partOfSpeech}): ${target.definition} Example: “${target.examples.first}”'
        : '${target.word} (${target.partOfSpeech}): ${target.definition}';

    return QuizQuestion(
      id: 'q_${target.id}',
      word: target,
      options: options,
      correctOptionId: correctOptionId,
      explanation: explanation,
    );
  }

  /// Computes a [QuizAttempt] strictly from submitted [answers].
  QuizAttempt buildAttempt({
    required String attemptId,
    required String quizId,
    required List<QuizAnswer> answers,
    required DateTime completedAt,
  }) {
    final score = answers.where((answer) => answer.isCorrect).length;
    return QuizAttempt(
      attemptId: attemptId,
      quizId: quizId,
      completedAt: completedAt.toLocal(),
      score: score,
      totalQuestions: answers.length,
      answers: answers,
    );
  }

  static String _normalize(String text) => text.trim().toLowerCase();
}
