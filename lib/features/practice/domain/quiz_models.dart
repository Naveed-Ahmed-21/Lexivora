import '../../vocabulary/domain/vocabulary_word.dart';

/// Single answer option inside a multiple-choice question.
class QuizOption {
  const QuizOption({
    required this.id,
    required this.wordId,
    required this.label,
  });

  final String id;
  final String wordId;
  final String label;
}

/// Immutable word-to-meaning multiple-choice question.
class QuizQuestion {
  QuizQuestion({
    required this.id,
    required this.word,
    required List<QuizOption> options,
    required this.correctOptionId,
    required this.explanation,
  }) : options = List<QuizOption>.unmodifiable(options);

  final String id;
  final VocabularyWord word;
  final List<QuizOption> options;
  final String correctOptionId;
  final String explanation;

  QuizOption get correctOption =>
      options.firstWhere((option) => option.id == correctOptionId);
}

/// Recorded answer for a single submitted quiz question.
class QuizAnswer {
  const QuizAnswer({
    required this.questionId,
    required this.wordId,
    required this.word,
    required this.selectedOptionId,
    required this.selectedLabel,
    required this.correctOptionId,
    required this.correctLabel,
    required this.isCorrect,
    required this.explanation,
  });

  final String questionId;
  final String wordId;
  final String word;
  final String selectedOptionId;
  final String selectedLabel;
  final String correctOptionId;
  final String correctLabel;
  final bool isCorrect;
  final String explanation;

  Map<String, Object?> toMap() {
    return {
      'questionId': questionId,
      'wordId': wordId,
      'word': word,
      'selectedOptionId': selectedOptionId,
      'selectedLabel': selectedLabel,
      'correctOptionId': correctOptionId,
      'correctLabel': correctLabel,
      'isCorrect': isCorrect,
      'explanation': explanation,
    };
  }

  static QuizAnswer? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final questionId = _nonEmptyString(raw['questionId']);
    final wordId = _nonEmptyString(raw['wordId']);
    final word = _nonEmptyString(raw['word']);
    final selectedOptionId = _nonEmptyString(raw['selectedOptionId']);
    final selectedLabel = _nonEmptyString(raw['selectedLabel']);
    final correctOptionId = _nonEmptyString(raw['correctOptionId']);
    final correctLabel = _nonEmptyString(raw['correctLabel']);
    final explanation = _nonEmptyString(raw['explanation']);
    final isCorrect = raw['isCorrect'];

    if (questionId == null ||
        wordId == null ||
        word == null ||
        selectedOptionId == null ||
        selectedLabel == null ||
        correctOptionId == null ||
        correctLabel == null ||
        explanation == null ||
        isCorrect is! bool) {
      return null;
    }

    if (isCorrect != (selectedOptionId == correctOptionId)) {
      return null;
    }

    return QuizAnswer(
      questionId: questionId,
      wordId: wordId,
      word: word,
      selectedOptionId: selectedOptionId,
      selectedLabel: selectedLabel,
      correctOptionId: correctOptionId,
      correctLabel: correctLabel,
      isCorrect: isCorrect,
      explanation: explanation,
    );
  }

  static String? _nonEmptyString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Persisted result of a completed multiple-choice quiz session.
class QuizAttempt {
  QuizAttempt({
    required this.attemptId,
    required this.quizId,
    required this.completedAt,
    required this.score,
    required this.totalQuestions,
    required List<QuizAnswer> answers,
  }) : answers = List<QuizAnswer>.unmodifiable(answers);

  final String attemptId;
  final String quizId;
  final DateTime completedAt;
  final int score;
  final int totalQuestions;
  final List<QuizAnswer> answers;

  /// Accuracy ratio in `[0.0, 1.0]`.
  double get accuracy =>
      totalQuestions == 0 ? 0.0 : (score / totalQuestions).clamp(0.0, 1.0);

  /// Rounded percentage in `[0, 100]`.
  int get accuracyPercent => (accuracy * 100).round();

  List<QuizAnswer> get incorrectAnswers =>
      answers.where((answer) => !answer.isCorrect).toList();

  Map<String, Object?> toMap() {
    return {
      'attemptId': attemptId,
      'quizId': quizId,
      'completedAt': completedAt.toIso8601String(),
      'score': score,
      'totalQuestions': totalQuestions,
      'answers': answers.map((answer) => answer.toMap()).toList(),
    };
  }

  static QuizAttempt? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawAttemptId = raw['attemptId'];
    final rawQuizId = raw['quizId'];
    final rawCompletedAt = raw['completedAt'];
    final rawScore = raw['score'];
    final rawTotal = raw['totalQuestions'];
    final rawAnswers = raw['answers'];

    if (rawAttemptId is! String || rawAttemptId.trim().isEmpty) return null;
    if (rawQuizId is! String || rawQuizId.trim().isEmpty) return null;
    if (rawCompletedAt is! String || rawCompletedAt.trim().isEmpty) return null;
    final completedAt = DateTime.tryParse(rawCompletedAt);
    if (completedAt == null) return null;

    if (rawScore is! num || !rawScore.isFinite) return null;
    if (rawTotal is! num || !rawTotal.isFinite) return null;
    final score = rawScore.toInt();
    final total = rawTotal.toInt();
    if (score < 0 || total <= 0 || score > total) return null;
    if (score.toDouble() != rawScore.toDouble() ||
        total.toDouble() != rawTotal.toDouble()) {
      return null;
    }

    if (rawAnswers is! List) return null;
    final answers = <QuizAnswer>[];
    final seenQuestionIds = <String>{};
    for (final item in rawAnswers) {
      final parsed = QuizAnswer.tryFromMap(item);
      if (parsed == null || !seenQuestionIds.add(parsed.questionId)) {
        return null;
      }
      answers.add(parsed);
    }
    if (answers.length != total) return null;

    final actualScore = answers.where((answer) => answer.isCorrect).length;
    if (score != actualScore) return null;

    return QuizAttempt(
      attemptId: rawAttemptId.trim(),
      quizId: rawQuizId.trim(),
      completedAt: completedAt,
      score: score,
      totalQuestions: total,
      answers: answers,
    );
  }
}
