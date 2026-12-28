import '../../practice/domain/learning_level.dart';

/// Supported speaking practice exercise categories.
enum SpeakingExerciseType {
  wordPronunciation(
    'word_pronunciation',
    'Word pronunciation',
    'Listen and repeat individual vocabulary words.',
  ),
  sentenceSpeaking(
    'sentence_speaking',
    'Sentence speaking',
    'Practice speaking verified vocabulary example sentences.',
  ),
  conversation(
    'conversation',
    'Everyday conversation',
    'Answer practical open-ended speaking prompts in your own words.',
  );

  const SpeakingExerciseType(this.key, this.label, this.description);

  final String key;
  final String label;
  final String description;

  static SpeakingExerciseType? tryFromKey(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final value in SpeakingExerciseType.values) {
      if (value.key == normalized) return value;
    }
    return null;
  }
}

/// Honest outcome of comparing a speech-to-text transcript against expected
/// text. Never represents a phoneme-level or pronunciation quality score.
enum TranscriptionComparisonStatus {
  /// Normalized transcript matches normalized expected text exactly.
  matched,

  /// Transcript contains text that differs from the expected text.
  differs,

  /// Recognition returned no usable words.
  empty,

  /// Open-ended conversation prompt where responses are never marked incorrect.
  openEnded,
}

/// Deterministic comparison result between expected text and transcript.
class TranscriptionComparisonResult {
  TranscriptionComparisonResult({
    required this.status,
    required this.normalizedExpected,
    required this.normalizedRecognized,
    required List<String> expectedTokens,
    required List<String> recognizedTokens,
  }) : expectedTokens = List<String>.unmodifiable(expectedTokens),
       recognizedTokens = List<String>.unmodifiable(recognizedTokens);

  final TranscriptionComparisonStatus status;
  final String normalizedExpected;
  final String normalizedRecognized;
  final List<String> expectedTokens;
  final List<String> recognizedTokens;

  /// `true` for exact normalized match, `false` for mismatch, `null` for
  /// empty recognition or open-ended conversation prompts.
  bool? get transcriptionMatched => switch (status) {
    TranscriptionComparisonStatus.matched => true,
    TranscriptionComparisonStatus.differs => false,
    TranscriptionComparisonStatus.empty => null,
    TranscriptionComparisonStatus.openEnded => null,
  };

  String get headline => switch (status) {
    TranscriptionComparisonStatus.matched => 'Transcription matched',
    TranscriptionComparisonStatus.differs => 'Transcription differs',
    TranscriptionComparisonStatus.empty => 'Speech not recognized',
    TranscriptionComparisonStatus.openEnded => 'Response transcribed',
  };

  String get explanation => switch (status) {
    TranscriptionComparisonStatus.matched =>
      'The speech recognizer heard the same words after normalizing case and '
          'punctuation. This compares text only, not accent or pronunciation quality.',
    TranscriptionComparisonStatus.differs =>
      'Some words in the transcript differ from the target text. Review both '
          'lines below and retry if you want to test recognition again.',
    TranscriptionComparisonStatus.empty =>
      'No words were returned by speech recognition. Try speaking closer to the '
          'microphone in a quieter space.',
    TranscriptionComparisonStatus.openEnded =>
      'Open-ended conversation answers are not marked right or wrong. Review your '
          'transcript or try phrasing your answer another way.',
  };
}

/// Immutable speaking exercise item for words, sentences, or conversations.
class SpeakingExercise {
  const SpeakingExercise({
    required this.id,
    required this.type,
    required this.difficulty,
    required this.title,
    required this.targetText,
    required this.instruction,
    this.wordId,
    this.phonetic,
    this.partOfSpeech,
    this.meaning,
    this.exampleSentence,
    this.sampleResponse,
  });

  final String id;
  final SpeakingExerciseType type;
  final LearningLevel difficulty;
  final String title;

  /// Target word or sentence to speak. For conversation prompts this is the
  /// speaking prompt text shown to the learner.
  final String targetText;
  final String instruction;

  /// Associated vocabulary ID when derived from the 300-word library.
  final String? wordId;
  final String? phonetic;
  final String? partOfSpeech;
  final String? meaning;
  final String? exampleSentence;
  final String? sampleResponse;

  /// Text played by device TTS when the learner taps **Listen**.
  String get ttsText {
    if (type == SpeakingExerciseType.conversation &&
        sampleResponse != null &&
        sampleResponse!.trim().isNotEmpty) {
      return sampleResponse!.trim();
    }
    return targetText.trim();
  }
}

/// Persisted record of a completed speaking practice attempt.
///
/// Raw microphone audio is never stored.
class SpeakingAttempt {
  const SpeakingAttempt({
    required this.attemptId,
    required this.exerciseId,
    required this.exerciseType,
    required this.learningLevel,
    required this.expectedText,
    required this.recognizedText,
    required this.timestamp,
    required this.transcriptionMatched,
    required this.completed,
    this.sessionId,
    this.wordId,
    this.retryCount = 0,
  });

  final String attemptId;
  final String exerciseId;
  final SpeakingExerciseType exerciseType;
  final LearningLevel learningLevel;
  final String expectedText;
  final String recognizedText;
  final DateTime timestamp;

  /// `true` if normalized transcript matched expected text, `false` if it
  /// differed, or `null` for open-ended conversation prompts / empty speech.
  final bool? transcriptionMatched;
  final bool completed;

  /// Shared identifier linking attempts completed inside the same session.
  final String? sessionId;

  /// Vocabulary word ID when derived from the 300-word library.
  final String? wordId;
  final int retryCount;

  String get statusLabel {
    if (exerciseType == SpeakingExerciseType.conversation) {
      return recognizedText.trim().isEmpty
          ? 'Speech not recognized'
          : 'Completed';
    }
    if (recognizedText.trim().isEmpty) {
      return 'Speech not recognized';
    }
    if (transcriptionMatched == true) {
      return 'Transcription matched';
    }
    if (transcriptionMatched == false) {
      return 'Transcription differs';
    }
    return 'Completed';
  }

  Map<String, Object?> toMap() {
    return {
      'attemptId': attemptId,
      'exerciseId': exerciseId,
      'exerciseType': exerciseType.key,
      'learningLevel': learningLevel.name,
      'expectedText': expectedText,
      'recognizedText': recognizedText,
      'timestamp': timestamp.toIso8601String(),
      'transcriptionMatched': transcriptionMatched,
      'completed': completed,
      'sessionId': sessionId,
      'wordId': wordId,
      'retryCount': retryCount,
    };
  }

  static SpeakingAttempt? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final attemptId = _nonEmptyString(raw['attemptId']);
    final exerciseId = _nonEmptyString(raw['exerciseId']);
    final exerciseType = SpeakingExerciseType.tryFromKey(
      raw['exerciseType'] is String ? raw['exerciseType'] as String : null,
    );
    final rawLevel = raw['learningLevel'];
    final learningLevel = rawLevel is String
        ? LearningLevel.tryFromKey(rawLevel)
        : null;
    final expectedText = _nonEmptyString(raw['expectedText']);
    final rawRecognized = raw['recognizedText'];
    final rawTimestamp = _nonEmptyString(raw['timestamp']);
    final rawMatched = raw['transcriptionMatched'];
    final rawCompleted = raw['completed'];
    final rawSessionId = raw['sessionId'];
    final rawWordId = raw['wordId'];
    final rawRetryCount = raw['retryCount'] ?? 0;

    if (attemptId == null ||
        exerciseId == null ||
        exerciseType == null ||
        learningLevel == null ||
        expectedText == null ||
        rawRecognized is! String ||
        rawTimestamp == null ||
        rawCompleted is! bool) {
      return null;
    }

    final timestamp = DateTime.tryParse(rawTimestamp);
    if (timestamp == null) return null;

    if (rawMatched != null && rawMatched is! bool) return null;

    // Open-ended conversations are never scored true/false.
    if (exerciseType == SpeakingExerciseType.conversation &&
        rawMatched != null) {
      return null;
    }

    // Empty transcripts cannot be marked matched or mismatched.
    if (rawRecognized.trim().isEmpty && rawMatched != null) {
      return null;
    }

    if (rawSessionId != null &&
        (rawSessionId is! String || rawSessionId.trim().isEmpty)) {
      return null;
    }
    if (rawWordId != null &&
        (rawWordId is! String || rawWordId.trim().isEmpty)) {
      return null;
    }

    if (rawRetryCount is! num || !rawRetryCount.isFinite) return null;
    final retryCount = rawRetryCount.toInt();
    if (retryCount < 0 || retryCount.toDouble() != rawRetryCount.toDouble()) {
      return null;
    }

    return SpeakingAttempt(
      attemptId: attemptId,
      exerciseId: exerciseId,
      exerciseType: exerciseType,
      learningLevel: learningLevel,
      expectedText: expectedText,
      recognizedText: rawRecognized.trim(),
      timestamp: timestamp,
      transcriptionMatched: rawMatched as bool?,
      completed: rawCompleted,
      sessionId: (rawSessionId as String?)?.trim(),
      wordId: (rawWordId as String?)?.trim(),
      retryCount: retryCount,
    );
  }

  static String? _nonEmptyString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Real speaking practice summary derived strictly from persisted attempts.
///
/// [transcriptionMatchRate] compares speech-to-text transcripts only; it must
/// never be presented as pronunciation accuracy.
class SpeakingStats {
  const SpeakingStats({
    required this.completedSessions,
    required this.totalAttempts,
    required this.wordsPracticedCount,
    required this.comparedAttemptCount,
    required this.matchedAttemptCount,
  });

  static const SpeakingStats empty = SpeakingStats(
    completedSessions: 0,
    totalAttempts: 0,
    wordsPracticedCount: 0,
    comparedAttemptCount: 0,
    matchedAttemptCount: 0,
  );

  final int completedSessions;
  final int totalAttempts;
  final int wordsPracticedCount;
  final int comparedAttemptCount;
  final int matchedAttemptCount;

  /// Ratio of exact normalized transcription matches over compared word and
  /// sentence attempts, or `null` when none have been recorded yet.
  double? get transcriptionMatchRate => comparedAttemptCount == 0
      ? null
      : (matchedAttemptCount / comparedAttemptCount).clamp(0.0, 1.0);

  /// Rounded percentage `[0, 100]`, or `null` when [comparedAttemptCount] is `0`.
  int? get transcriptionMatchPercent => transcriptionMatchRate == null
      ? null
      : (transcriptionMatchRate! * 100).round();

  /// Computes honest speaking statistics strictly from completed, deduplicated
  /// [attempts]. Open-ended conversations and empty transcripts are excluded
  /// from [transcriptionMatchRate].
  static SpeakingStats fromAttempts(List<SpeakingAttempt> attempts) {
    if (attempts.isEmpty) return SpeakingStats.empty;

    final uniqueById = <String, SpeakingAttempt>{};
    for (final attempt in attempts) {
      if (!attempt.completed) continue;
      uniqueById.putIfAbsent(attempt.attemptId, () => attempt);
    }

    if (uniqueById.isEmpty) return SpeakingStats.empty;

    final sessionKeys = <String>{};
    final wordIds = <String>{};
    var comparedCount = 0;
    var matchedCount = 0;

    for (final attempt in uniqueById.values) {
      final sessionKey =
          (attempt.sessionId != null && attempt.sessionId!.trim().isNotEmpty)
          ? attempt.sessionId!.trim()
          : attempt.attemptId;
      sessionKeys.add(sessionKey);

      if (attempt.wordId != null && attempt.wordId!.trim().isNotEmpty) {
        wordIds.add(attempt.wordId!.trim());
      }

      if (attempt.exerciseType != SpeakingExerciseType.conversation &&
          attempt.transcriptionMatched != null) {
        comparedCount++;
        if (attempt.transcriptionMatched == true) {
          matchedCount++;
        }
      }
    }

    return SpeakingStats(
      completedSessions: sessionKeys.length,
      totalAttempts: uniqueById.length,
      wordsPracticedCount: wordIds.length,
      comparedAttemptCount: comparedCount,
      matchedAttemptCount: matchedCount,
    );
  }
}
