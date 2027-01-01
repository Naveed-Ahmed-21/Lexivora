import 'dart:math';

import '../../../core/utils/date_key.dart';
import '../../practice/domain/learning_level.dart';
import '../../practice/domain/quiz_generator.dart';
import '../../practice/domain/quiz_models.dart';
import '../../vocabulary/domain/vocabulary_word.dart';

/// Daily time commitment selected during learning goal setup.
enum DailyCommitment {
  tenMinutes(minutes: 10, label: '10 min / day'),
  fifteenMinutes(minutes: 15, label: '15 min / day'),
  twentyMinutes(minutes: 20, label: '20 min / day');

  const DailyCommitment({required this.minutes, required this.label});

  final int minutes;
  final String label;

  static DailyCommitment fromMinutes(int? value) {
    for (final item in DailyCommitment.values) {
      if (item.minutes == value) return item;
    }
    return DailyCommitment.tenMinutes;
  }
}

/// Outcome of the optional speaking readiness check (never a pronunciation score).
enum SpeakingCheckStatus {
  notAttempted('not_attempted'),
  completed('completed'),
  skipped('skipped'),
  permissionDenied('permission_denied'),
  unavailable('unavailable');

  const SpeakingCheckStatus(this.key);

  final String key;

  static SpeakingCheckStatus tryFromKey(String? raw) {
    if (raw == null) return SpeakingCheckStatus.notAttempted;
    final normalized = raw.trim().toLowerCase();
    for (final item in SpeakingCheckStatus.values) {
      if (item.key == normalized) return item;
    }
    return SpeakingCheckStatus.notAttempted;
  }
}

/// Score summary for a single difficulty tier inside the placement assessment.
class DifficultyScore {
  const DifficultyScore({required this.correct, required this.total});

  final int correct;
  final int total;

  double get ratio => total == 0 ? 0.0 : correct / total;
}

/// Result produced by the pure Dart [PlacementCalculator].
class PlacementRecommendation {
  const PlacementRecommendation({
    required this.recommendedLevel,
    required this.totalCorrect,
    required this.totalQuestions,
    required this.answeredCount,
    required this.beginner,
    required this.intermediate,
    required this.advanced,
    required this.insufficientEvidence,
    required this.explanation,
  });

  final LearningLevel recommendedLevel;
  final int totalCorrect;
  final int totalQuestions;
  final int answeredCount;
  final DifficultyScore beginner;
  final DifficultyScore intermediate;
  final DifficultyScore advanced;
  final bool insufficientEvidence;
  final String explanation;
}

/// Immutable persisted result of a completed placement assessment & goal setup.
class PlacementAssessmentRecord {
  const PlacementAssessmentRecord({
    required this.submissionId,
    required this.completedAt,
    required this.vocabularyScore,
    required this.vocabularyTotal,
    required this.recommendedLevel,
    required this.confirmedLevel,
    required this.speakingStatus,
    required this.dailyWordTarget,
    required this.dailyCommitmentMinutes,
    this.preferredAccentLocale,
  });

  final String submissionId;
  final DateTime completedAt;
  final int vocabularyScore;
  final int vocabularyTotal;
  final LearningLevel recommendedLevel;
  final LearningLevel confirmedLevel;
  final SpeakingCheckStatus speakingStatus;
  final int dailyWordTarget;
  final int dailyCommitmentMinutes;
  final String? preferredAccentLocale;

  bool get levelWasOverridden => recommendedLevel != confirmedLevel;

  Map<String, Object?> toMap() => {
    'submissionId': submissionId,
    'completedAt': completedAt.toIso8601String(),
    'vocabularyScore': vocabularyScore,
    'vocabularyTotal': vocabularyTotal,
    'recommendedLevel': recommendedLevel.name,
    'confirmedLevel': confirmedLevel.name,
    'speakingStatus': speakingStatus.key,
    'dailyWordTarget': dailyWordTarget,
    'dailyCommitmentMinutes': dailyCommitmentMinutes,
    'preferredAccentLocale': preferredAccentLocale,
  };

  /// Strictly parses a persisted JSON map, returning `null` if invalid.
  static PlacementAssessmentRecord? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawId = raw['submissionId'];
    if (rawId is! String || rawId.trim().isEmpty) return null;

    final rawDate = raw['completedAt'];
    if (rawDate is! String) return null;
    final completedAt = DateTime.tryParse(rawDate)?.toLocal();
    if (completedAt == null) return null;

    final rawScore = raw['vocabularyScore'];
    final rawTotal = raw['vocabularyTotal'];
    if (rawScore is! int || rawScore < 0) return null;
    if (rawTotal is! int || rawTotal < 0 || rawScore > rawTotal) return null;

    final recommendedLevel = LearningLevel.tryFromKey(
      raw['recommendedLevel'] as String?,
    );
    final confirmedLevel = LearningLevel.tryFromKey(
      raw['confirmedLevel'] as String?,
    );
    if (recommendedLevel == null || confirmedLevel == null) return null;

    final rawSpeaking = raw['speakingStatus'];
    if (rawSpeaking is! String) return null;
    final speakingStatus = SpeakingCheckStatus.tryFromKey(rawSpeaking);

    final rawTarget = raw['dailyWordTarget'];
    if (rawTarget is! int || rawTarget < 1 || rawTarget > 100) return null;

    final rawMinutes = raw['dailyCommitmentMinutes'];
    if (rawMinutes is! int || rawMinutes < 5 || rawMinutes > 120) return null;

    final rawAccent = raw['preferredAccentLocale'];
    final accent = rawAccent is String && rawAccent.trim().isNotEmpty
        ? rawAccent.trim()
        : null;

    return PlacementAssessmentRecord(
      submissionId: rawId.trim(),
      completedAt: completedAt,
      vocabularyScore: rawScore,
      vocabularyTotal: rawTotal,
      recommendedLevel: recommendedLevel,
      confirmedLevel: confirmedLevel,
      speakingStatus: speakingStatus,
      dailyWordTarget: rawTarget,
      dailyCommitmentMinutes: rawMinutes,
      preferredAccentLocale: accent,
    );
  }
}

/// Curated generator producing a short 9-question placement check (3 Beginner,
/// 3 Intermediate, 3 Advanced) exclusively from existing vocabulary entries.
class PlacementQuestionGenerator {
  const PlacementQuestionGenerator();

  static const int questionsPerLevel = 3;
  static const int totalQuestions = questionsPerLevel * 3;
  static const int minEvidenceAnswers = 6;

  /// Generates up to 9 distinct vocabulary questions distributed evenly across
  /// Beginner, Intermediate, and Advanced.
  List<QuizQuestion> generate({
    required List<VocabularyWord> words,
    String seedKey = 'lexivora_placement_v1',
    QuizGenerator quizGenerator = const QuizGenerator(),
  }) {
    final usedWordIds = <String>{};
    final result = <QuizQuestion>[];

    for (final level in LearningLevel.values) {
      final levelWords = words
          .where(
            (w) =>
                w.isPublished &&
                w.difficulty == level.wordDifficulty &&
                !usedWordIds.contains(w.id),
          )
          .toList();

      // Build distractors from full published pool (via quizGenerator) while
      // restricting target questions strictly to this level.
      final generated = quizGenerator.generateWordToMeaningQuiz(
        words: [
          ...levelWords,
          ...words.where((w) => !usedWordIds.contains(w.id)),
        ],
        seedKey: '${seedKey}_${level.name}',
        preferredLevel: level,
        maxQuestions: questionsPerLevel,
      );

      for (final q in generated) {
        if (q.word.difficulty != level.wordDifficulty) continue;
        if (!usedWordIds.add(q.word.id)) continue;
        result.add(q);
        if (result
                .where((x) => x.word.difficulty == level.wordDifficulty)
                .length >=
            questionsPerLevel) {
          break;
        }
      }
    }

    return List<QuizQuestion>.unmodifiable(result);
  }
}

/// Pure Dart transparent placement calculator.
///
/// Rules:
/// - **Insufficient evidence (`answeredCount < 6`):** recommends `Beginner`
///   with an explicit disclosure note.
/// - **Advanced:** requires `totalCorrect >= 7` (out of 9), `beginner >= 2`,
///   `intermediate >= 2`, and `advanced >= 2`. Prevents lucky guesses from
///   inflating placement.
/// - **Intermediate:** requires `totalCorrect >= 5`, `beginner >= 2`, and
///   either `intermediate >= 2` or (`beginner == 3` and `totalCorrect >= 5`).
/// - **Beginner:** all other cases.
class PlacementCalculator {
  const PlacementCalculator._();

  static PlacementRecommendation evaluate({
    required List<QuizQuestion> questions,
    required Map<String, String> submittedOptionByQuestionId,
  }) {
    var bCorrect = 0, bTotal = 0;
    var iCorrect = 0, iTotal = 0;
    var aCorrect = 0, aTotal = 0;
    var answeredCount = 0;

    for (final q in questions) {
      final selectedOptionId = submittedOptionByQuestionId[q.id];
      final validOption =
          selectedOptionId != null &&
          q.options.any((opt) => opt.id == selectedOptionId);
      if (validOption) {
        answeredCount++;
      }
      final isCorrect = validOption && selectedOptionId == q.correctOptionId;

      switch (q.word.difficulty) {
        case WordDifficulty.beginner:
          bTotal++;
          if (isCorrect) bCorrect++;
        case WordDifficulty.intermediate:
          iTotal++;
          if (isCorrect) iCorrect++;
        case WordDifficulty.advanced:
          aTotal++;
          if (isCorrect) aCorrect++;
      }
    }

    final totalQuestions = questions.length;
    final totalCorrect = bCorrect + iCorrect + aCorrect;
    final beginner = DifficultyScore(correct: bCorrect, total: bTotal);
    final intermediate = DifficultyScore(correct: iCorrect, total: iTotal);
    final advanced = DifficultyScore(correct: aCorrect, total: aTotal);

    if (totalQuestions < PlacementQuestionGenerator.minEvidenceAnswers ||
        answeredCount < PlacementQuestionGenerator.minEvidenceAnswers) {
      return PlacementRecommendation(
        recommendedLevel: LearningLevel.beginner,
        totalCorrect: totalCorrect,
        totalQuestions: totalQuestions,
        answeredCount: answeredCount,
        beginner: beginner,
        intermediate: intermediate,
        advanced: advanced,
        insufficientEvidence: true,
        explanation:
            'Fewer than ${PlacementQuestionGenerator.minEvidenceAnswers} questions were answered, so we recommend starting with Beginner. You can switch levels anytime.',
      );
    }

    final meetsAdvanced =
        bTotal >= 2 &&
        iTotal >= 2 &&
        aTotal >= 2 &&
        totalCorrect >= 7 &&
        bCorrect >= 2 &&
        iCorrect >= 2 &&
        aCorrect >= 2;
    if (meetsAdvanced) {
      return PlacementRecommendation(
        recommendedLevel: LearningLevel.advanced,
        totalCorrect: totalCorrect,
        totalQuestions: totalQuestions,
        answeredCount: answeredCount,
        beginner: beginner,
        intermediate: intermediate,
        advanced: advanced,
        insufficientEvidence: false,
        explanation:
            'You scored strongly across Beginner, Intermediate, and Advanced words ($totalCorrect/$totalQuestions). We recommend Advanced vocabulary.',
      );
    }

    final meetsIntermediate =
        bTotal >= 2 &&
        totalCorrect >= 5 &&
        bCorrect >= 2 &&
        (iCorrect >= 2 || (bCorrect == bTotal && totalCorrect >= 5));
    if (meetsIntermediate) {
      return PlacementRecommendation(
        recommendedLevel: LearningLevel.intermediate,
        totalCorrect: totalCorrect,
        totalQuestions: totalQuestions,
        answeredCount: answeredCount,
        beginner: beginner,
        intermediate: intermediate,
        advanced: advanced,
        insufficientEvidence: false,
        explanation:
            'You showed solid command of core words with room to grow on advanced nuance ($totalCorrect/$totalQuestions). We recommend Intermediate.',
      );
    }

    return PlacementRecommendation(
      recommendedLevel: LearningLevel.beginner,
      totalCorrect: totalCorrect,
      totalQuestions: totalQuestions,
      answeredCount: answeredCount,
      beginner: beginner,
      intermediate: intermediate,
      advanced: advanced,
      insufficientEvidence: false,
      explanation:
          'Starting with Beginner builds a strong everyday foundation first ($totalCorrect/$totalQuestions). You can adjust your level anytime.',
    );
  }

  static final Random _secureRandom = Random.secure();

  /// Generates a unique submission identifier tied to the assessment timestamp
  /// plus random entropy so retakes under the same clock never collide.
  static String buildSubmissionId(DateTime now) {
    final dateKey = DateKey.compactFromLocalDate(now);
    final suffix = _secureRandom
        .nextInt(1 << 24)
        .toRadixString(16)
        .padLeft(6, '0');
    return 'placement_${dateKey}_${now.microsecondsSinceEpoch}_$suffix';
  }
}
