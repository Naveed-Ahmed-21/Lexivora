import 'dart:math';

import 'speaking_models.dart';
import 'transcription_comparator.dart';

/// High-level honest feedback classification for a speaking attempt.
///
/// Reflects speech-to-text transcript coverage only — never phoneme accuracy,
/// word stress, intonation, or speaker confidence.
enum SpeakingFeedbackStatus {
  highMatch('High transcript match'),
  moderateMatch('Partial transcript match'),
  lowMatch('Low transcript match'),
  noSpeech('Speech not recognized'),
  openEnded('Response transcribed');

  const SpeakingFeedbackStatus(this.label);

  final String label;
}

/// Alignment classification for a single token in a deterministic word-sequence
/// comparison.
enum WordAlignmentKind {
  matched('Matched'),
  missing('Missing'),
  substituted('Substituted'),
  extra('Extra');

  const WordAlignmentKind(this.label);

  final String label;
}

/// Single aligned word entry comparing expected and recognized transcripts.
class WordFeedback {
  const WordFeedback({
    required this.kind,
    this.expectedWord,
    this.recognizedWord,
  });

  final WordAlignmentKind kind;
  final String? expectedWord;
  final String? recognizedWord;

  String get semanticDescription => switch (kind) {
    WordAlignmentKind.matched => 'Matched word: ${expectedWord ?? ""}',
    WordAlignmentKind.missing => 'Missing word: ${expectedWord ?? ""}',
    WordAlignmentKind.substituted =>
      'Substituted word: expected ${expectedWord ?? ""}, heard ${recognizedWord ?? ""}',
    WordAlignmentKind.extra => 'Extra word heard: ${recognizedWord ?? ""}',
  };
}

/// Deterministic sequence-aligned comparison between expected and recognized
/// transcripts. Preserves original text alongside normalized tokens and handles
/// repeated words accurately without set-based collapsing.
class TranscriptComparison {
  TranscriptComparison({
    required this.originalExpected,
    required this.originalRecognized,
    required this.normalizedExpected,
    required this.normalizedRecognized,
    required List<WordFeedback> wordFeedback,
    required this.correctCount,
    required this.missingCount,
    required this.substitutedCount,
    required this.extraCount,
    required this.expectedWordCount,
    required this.recognizedWordCount,
    required this.wordMatchPercent,
  }) : wordFeedback = List<WordFeedback>.unmodifiable(wordFeedback);

  final String originalExpected;
  final String originalRecognized;
  final String normalizedExpected;
  final String normalizedRecognized;
  final List<WordFeedback> wordFeedback;
  final int correctCount;
  final int missingCount;
  final int substitutedCount;
  final int extraCount;
  final int expectedWordCount;
  final int recognizedWordCount;

  /// Percentage of expected words matched in sequence (`0..100`), or `null`
  /// when expected text is empty or comparison is inapplicable.
  final int? wordMatchPercent;

  bool get hasDifferences =>
      missingCount > 0 || substitutedCount > 0 || extraCount > 0;

  /// Lists distinct missing expected words preserving first-seen order.
  List<String> get missingWords {
    final result = <String>[];
    final seen = <String>{};
    for (final entry in wordFeedback) {
      if (entry.kind == WordAlignmentKind.missing &&
          entry.expectedWord != null &&
          seen.add(entry.expectedWord!)) {
        result.add(entry.expectedWord!);
      }
    }
    return result;
  }

  /// Lists substituted expected words preserving first-seen order.
  List<String> get substitutedExpectedWords {
    final result = <String>[];
    final seen = <String>{};
    for (final entry in wordFeedback) {
      if (entry.kind == WordAlignmentKind.substituted &&
          entry.expectedWord != null &&
          seen.add(entry.expectedWord!)) {
        result.add(entry.expectedWord!);
      }
    }
    return result;
  }

  /// Runs deterministic Wagner–Fischer (Levenshtein) dynamic-programming
  /// alignment with fixed tie-breaking (`match/substitute` -> `delete` ->
  /// `insert`) so repeated words align accurately and deterministically.
  ///
  /// Uses [TranscriptionComparator.normalize] so capitalization and punctuation
  /// differences are not treated as word errors, while preserving Unicode word
  /// characters and internal apostrophes.
  static TranscriptComparison align({
    required String expected,
    required String recognized,
  }) {
    final normExpected = _normalizeForAlignment(expected);
    final normRecognized = _normalizeForAlignment(recognized);
    final expTokens = normExpected.isEmpty
        ? const <String>[]
        : normExpected.split(' ');
    final recTokens = normRecognized.isEmpty
        ? const <String>[]
        : normRecognized.split(' ');

    final m = expTokens.length;
    final n = recTokens.length;

    if (m == 0 && n == 0) {
      return TranscriptComparison(
        originalExpected: expected,
        originalRecognized: recognized,
        normalizedExpected: normExpected,
        normalizedRecognized: normRecognized,
        wordFeedback: const [],
        correctCount: 0,
        missingCount: 0,
        substitutedCount: 0,
        extraCount: 0,
        expectedWordCount: 0,
        recognizedWordCount: 0,
        wordMatchPercent: null,
      );
    }

    if (n == 0) {
      return TranscriptComparison(
        originalExpected: expected,
        originalRecognized: recognized,
        normalizedExpected: normExpected,
        normalizedRecognized: normRecognized,
        wordFeedback: expTokens
            .map(
              (word) => WordFeedback(
                kind: WordAlignmentKind.missing,
                expectedWord: word,
              ),
            )
            .toList(),
        correctCount: 0,
        missingCount: m,
        substitutedCount: 0,
        extraCount: 0,
        expectedWordCount: m,
        recognizedWordCount: 0,
        wordMatchPercent: 0,
      );
    }

    if (m == 0) {
      return TranscriptComparison(
        originalExpected: expected,
        originalRecognized: recognized,
        normalizedExpected: normExpected,
        normalizedRecognized: normRecognized,
        wordFeedback: recTokens
            .map(
              (word) => WordFeedback(
                kind: WordAlignmentKind.extra,
                recognizedWord: word,
              ),
            )
            .toList(),
        correctCount: 0,
        missingCount: 0,
        substitutedCount: 0,
        extraCount: n,
        expectedWordCount: 0,
        recognizedWordCount: n,
        wordMatchPercent: null,
      );
    }

    // DP cost matrix: dp[i][j] = edit distance between expTokens[0..i) and recTokens[0..j).
    final dp = List<List<int>>.generate(
      m + 1,
      (_) => List<int>.filled(n + 1, 0),
    );
    for (var i = 0; i <= m; i++) {
      dp[i][0] = i;
    }
    for (var j = 0; j <= n; j++) {
      dp[0][j] = j;
    }

    for (var i = 1; i <= m; i++) {
      for (var j = 1; j <= n; j++) {
        final subCost = expTokens[i - 1] == recTokens[j - 1] ? 0 : 1;
        final diag = dp[i - 1][j - 1] + subCost;
        final del = dp[i - 1][j] + 1;
        final ins = dp[i][j - 1] + 1;
        dp[i][j] = min(diag, min(del, ins));
      }
    }

    // Deterministic traceback prioritizing exact match/diagonal, then missing, then extra.
    final reversed = <WordFeedback>[];
    var i = m;
    var j = n;
    var correct = 0;
    var missing = 0;
    var substituted = 0;
    var extra = 0;

    while (i > 0 || j > 0) {
      if (i > 0 && j > 0) {
        final same = expTokens[i - 1] == recTokens[j - 1];
        final cost = same ? 0 : 1;
        if (dp[i][j] == dp[i - 1][j - 1] + cost) {
          if (same) {
            reversed.add(
              WordFeedback(
                kind: WordAlignmentKind.matched,
                expectedWord: expTokens[i - 1],
                recognizedWord: recTokens[j - 1],
              ),
            );
            correct++;
          } else {
            reversed.add(
              WordFeedback(
                kind: WordAlignmentKind.substituted,
                expectedWord: expTokens[i - 1],
                recognizedWord: recTokens[j - 1],
              ),
            );
            substituted++;
          }
          i--;
          j--;
          continue;
        }
      }
      if (i > 0 && dp[i][j] == dp[i - 1][j] + 1) {
        reversed.add(
          WordFeedback(
            kind: WordAlignmentKind.missing,
            expectedWord: expTokens[i - 1],
          ),
        );
        missing++;
        i--;
      } else {
        reversed.add(
          WordFeedback(
            kind: WordAlignmentKind.extra,
            recognizedWord: recTokens[j - 1],
          ),
        );
        extra++;
        j--;
      }
    }

    final percent = ((correct / m) * 100).round().clamp(0, 100);
    return TranscriptComparison(
      originalExpected: expected,
      originalRecognized: recognized,
      normalizedExpected: normExpected,
      normalizedRecognized: normRecognized,
      wordFeedback: reversed.reversed.toList(),
      correctCount: correct,
      missingCount: missing,
      substitutedCount: substituted,
      extraCount: extra,
      expectedWordCount: m,
      recognizedWordCount: n,
      wordMatchPercent: percent,
    );
  }

  /// Normalizes punctuation/casing while keeping Unicode letters/digits and
  /// internal apostrophes (e.g. `don't`, `café`).
  static String _normalizeForAlignment(String input) {
    final base = TranscriptionComparator.normalize(input);
    if (base.isEmpty) return '';
    // Strip remaining symbols/punctuation outside Unicode letters, numbers,
    // spaces, and apostrophes.
    final cleaned = base.replaceAll(
      RegExp(r"[^\p{L}\p{N}\s']", unicode: true),
      ' ',
    );
    return cleaned
        .replaceAll(RegExp(r"(^|\s)'+|'+(\s|$)"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

/// Understandable qualitative band for estimated words-per-minute pace.
///
/// Always derived from active listening duration and recognized word count;
/// never presented as a fluency, pronunciation, or stress score.
enum SpeakingPaceBand {
  verySlow(
    'Slow / deliberate',
    'Your pace is quite slow. Pausing is natural — try linking short phrases together as you grow comfortable.',
  ),
  steady(
    'Steady pace',
    'Comfortable estimated pace for clear everyday English.',
  ),
  brisk(
    'Brisk pace',
    'Slightly fast estimated pace. Brief pauses between ideas can help clarity.',
  ),
  veryFast(
    'Very fast',
    'Very fast estimated pace. Slowing slightly and pausing after key points makes answers easier to follow.',
  );

  const SpeakingPaceBand(this.label, this.guidance);

  final String label;
  final String guidance;

  static SpeakingPaceBand? fromWpm(int? wpm) {
    if (wpm == null || wpm < 0) return null;
    if (wpm < 90) return SpeakingPaceBand.verySlow;
    if (wpm <= 155) return SpeakingPaceBand.steady;
    if (wpm <= 185) return SpeakingPaceBand.brisk;
    return SpeakingPaceBand.veryFast;
  }
}

/// Honest speaking pace measurement calculated strictly from reliable active
/// listening duration and recognized word count.
///
/// Formula: `WPM = recognizedWordCount / (durationMs / 60000.0)`
class SpeakingPace {
  const SpeakingPace({
    required this.duration,
    required this.recognizedWordCount,
    required this.wordsPerMinute,
  });

  /// Minimum duration required before computing a WPM value so brief taps or
  /// near-instant utterances do not emit misleading pace spikes.
  static const Duration minDurationForWpm = Duration(milliseconds: 1500);

  /// Active listening duration recorded between start and stop/finalization.
  final Duration duration;
  final int recognizedWordCount;

  /// Rounded words per minute, or `null` when duration is invalid/too short,
  /// transcript is empty, or pace is inapplicable (e.g. single-word exercises).
  final int? wordsPerMinute;

  /// Qualitative pace band derived from [wordsPerMinute], or `null` when WPM
  /// was withheld due to short duration or single-word exercises.
  SpeakingPaceBand? get paceBand => SpeakingPaceBand.fromWpm(wordsPerMinute);

  /// Formats [duration] compactly (e.g. `4.2s` or `1m 12s`).
  String get formattedDuration {
    final totalMs = duration.inMilliseconds;
    if (totalMs <= 0) return '0.0s';
    final seconds = totalMs / 1000.0;
    if (seconds < 60) {
      return '${seconds.toStringAsFixed(1)}s';
    }
    final mins = duration.inMinutes;
    final remSeconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '${mins}m ${remSeconds}s';
  }

  /// Calculates speaking pace only when [duration] is positive and valid.
  /// Returns `null` when duration is null, zero, or negative.
  static SpeakingPace? calculate({
    required Duration? duration,
    required int recognizedWordCount,
    required SpeakingExerciseType exerciseType,
  }) {
    if (duration == null || duration <= Duration.zero) {
      return null;
    }

    final safeWordCount = max(0, recognizedWordCount);
    final allowWpm =
        exerciseType != SpeakingExerciseType.wordPronunciation &&
        safeWordCount > 0 &&
        duration >= minDurationForWpm;

    int? wpm;
    if (allowWpm) {
      final minutes = duration.inMilliseconds / 60000.0;
      if (minutes > 0 && minutes.isFinite) {
        final rawWpm = safeWordCount / minutes;
        if (rawWpm.isFinite && rawWpm >= 0) {
          wpm = rawWpm.round();
        }
      }
    }

    return SpeakingPace(
      duration: duration,
      recognizedWordCount: safeWordCount,
      wordsPerMinute: wpm,
    );
  }
}

/// Complete, honest feedback summary produced after a speaking exercise.
class SpeakingFeedback {
  SpeakingFeedback({
    required this.status,
    required this.exerciseType,
    required this.headline,
    required this.summary,
    required this.limitationNote,
    required List<String> suggestions,
    required this.isCompleted,
    required this.speechRecognized,
    required this.sufficientForComparison,
    required this.shouldSuggestRetry,
    this.comparison,
    this.pace,
  }) : suggestions = List<String>.unmodifiable(suggestions);

  final SpeakingFeedbackStatus status;
  final SpeakingExerciseType exerciseType;
  final String headline;
  final String summary;
  final String limitationNote;
  final List<String> suggestions;
  final bool isCompleted;
  final bool speechRecognized;
  final bool sufficientForComparison;
  final bool shouldSuggestRetry;

  /// Populated for word and sentence exercises when expected text is non-empty
  /// and recognition produced text. `null` for open-ended conversations.
  final TranscriptComparison? comparison;

  /// Populated when reliable listening duration was recorded.
  final SpeakingPace? pace;

  int? get wordMatchPercent => comparison?.wordMatchPercent;
  int? get durationMs => pace?.duration.inMilliseconds;
  int? get wordsPerMinute => pace?.wordsPerMinute;
}

/// Configurable, deterministic evaluator converting transcripts and reliable
/// session duration into honest [SpeakingFeedback].
class SpeakingFeedbackEvaluator {
  const SpeakingFeedbackEvaluator({
    this.highMatchThreshold = defaultHighMatchThreshold,
    this.moderateMatchThreshold = defaultModerateMatchThreshold,
  }) : assert(highMatchThreshold >= moderateMatchThreshold),
       assert(moderateMatchThreshold >= 0),
       assert(highMatchThreshold <= 100);

  /// Minimum recognized-word coverage (%) classified as [SpeakingFeedbackStatus.highMatch].
  static const int defaultHighMatchThreshold = 85;

  /// Minimum recognized-word coverage (%) classified as [SpeakingFeedbackStatus.moderateMatch].
  static const int defaultModerateMatchThreshold = 50;

  static const String defaultLimitationNote =
      'Speech-to-text measures recognized words only — not phoneme accuracy, '
      'word stress, intonation, or speaker confidence. Microphone conditions and '
      'recognition errors can affect transcripts.';

  final int highMatchThreshold;
  final int moderateMatchThreshold;

  SpeakingFeedback evaluate({
    required SpeakingExerciseType type,
    required String expectedText,
    required String recognizedText,
    Duration? listeningDuration,
    bool usedPartialFallback = false,
  }) {
    final trimmedRecognized = recognizedText.trim();
    final trimmedExpected = expectedText.trim();
    final recTokens = TranscriptComparison.align(
      expected: '',
      recognized: trimmedRecognized,
    ).recognizedWordCount;
    final pace = SpeakingPace.calculate(
      duration: listeningDuration,
      recognizedWordCount: recTokens,
      exerciseType: type,
    );

    if (trimmedRecognized.isEmpty) {
      return SpeakingFeedback(
        status: SpeakingFeedbackStatus.noSpeech,
        exerciseType: type,
        headline: 'Speech not recognized',
        summary:
            'No usable words were returned by speech recognition. No score was '
            'assigned.',
        limitationNote: defaultLimitationNote,
        suggestions: const [
          'Move slightly closer to your microphone in a quieter room.',
          'Wait a moment after tapping Speak before saying the text.',
          'Retry speaking at a steady, natural volume.',
        ],
        isCompleted: true,
        speechRecognized: false,
        sufficientForComparison: false,
        shouldSuggestRetry: true,
        pace: pace,
      );
    }

    if (type == SpeakingExerciseType.conversation) {
      final suggestions = <String>[
        'Try answering again in your own words with one extra detail.',
        if (pace?.wordsPerMinute != null)
          'Notice how comfortable your pace felt while answering aloud.',
      ];
      return SpeakingFeedback(
        status: SpeakingFeedbackStatus.openEnded,
        exerciseType: type,
        headline: 'Response transcribed',
        summary:
            'Open-ended conversation responses are not checked for exact word '
            'matches. Review your transcript below.',
        limitationNote: defaultLimitationNote,
        suggestions: suggestions,
        isCompleted: true,
        speechRecognized: true,
        sufficientForComparison: false,
        shouldSuggestRetry: false,
        pace: pace,
      );
    }

    if (trimmedExpected.isEmpty) {
      return SpeakingFeedback(
        status: SpeakingFeedbackStatus.openEnded,
        exerciseType: type,
        headline: 'Response transcribed',
        summary:
            'No target sentence was provided for comparison, so only the '
            'recognized transcript is shown.',
        limitationNote: defaultLimitationNote,
        suggestions: const ['Retry if you want to test recognition again.'],
        isCompleted: true,
        speechRecognized: true,
        sufficientForComparison: false,
        shouldSuggestRetry: false,
        pace: pace,
      );
    }

    final comparison = TranscriptComparison.align(
      expected: trimmedExpected,
      recognized: trimmedRecognized,
    );
    final matchPercent = comparison.wordMatchPercent ?? 0;

    if (matchPercent >= highMatchThreshold && !comparison.hasDifferences) {
      return SpeakingFeedback(
        status: SpeakingFeedbackStatus.highMatch,
        exerciseType: type,
        headline: 'High transcript match',
        summary:
            'All expected words were recognized in sequence. Listen again or '
            'retry with natural delivery if you want more practice.',
        limitationNote: defaultLimitationNote,
        suggestions: [
          'Try speaking once more at your natural conversational delivery.',
          if (usedPartialFallback) 'Result was recovered from the live transcript; retry if it looks cut off.',
        ],
        isCompleted: true,
        speechRecognized: true,
        sufficientForComparison: true,
        shouldSuggestRetry: false,
        comparison: comparison,
        pace: pace,
      );
    }

    if (matchPercent >= highMatchThreshold) {
      return SpeakingFeedback(
        status: SpeakingFeedbackStatus.highMatch,
        exerciseType: type,
        headline: 'High transcript match',
        summary:
            'Most expected words were recognized ($matchPercent% recognized-word coverage). '
            'Review the minor word differences below.',
        limitationNote: defaultLimitationNote,
        suggestions: _buildTargetedSuggestions(
          comparison,
          usedPartialFallback: usedPartialFallback,
          fallbackTip: 'Retry to capture any missing or extra words cleanly.',
        ),
        isCompleted: true,
        speechRecognized: true,
        sufficientForComparison: true,
        shouldSuggestRetry: false,
        comparison: comparison,
        pace: pace,
      );
    }

    if (matchPercent >= moderateMatchThreshold) {
      return SpeakingFeedback(
        status: SpeakingFeedbackStatus.moderateMatch,
        exerciseType: type,
        headline: 'Partial transcript match',
        summary:
            'Some words were missing or substituted ($matchPercent% recognized-word coverage). '
            'Check the highlighted differences below.',
        limitationNote: defaultLimitationNote,
        suggestions: _buildTargetedSuggestions(
          comparison,
          usedPartialFallback: usedPartialFallback,
          fallbackTip: 'Listen to the device TTS example once, then retry speaking clearly.',
        ),
        isCompleted: true,
        speechRecognized: true,
        sufficientForComparison: true,
        shouldSuggestRetry: true,
        comparison: comparison,
        pace: pace,
      );
    }

    return SpeakingFeedback(
      status: SpeakingFeedbackStatus.lowMatch,
      exerciseType: type,
      headline: 'Low transcript match',
      summary:
          'The recognized transcript differs substantially from the target text '
          '($matchPercent% recognized-word coverage).',
      limitationNote: defaultLimitationNote,
      suggestions: _buildTargetedSuggestions(
        comparison,
        usedPartialFallback: usedPartialFallback,
        fallbackTip:
            'Try retrying more slowly and clearly in a quieter environment.',
      ),
      isCompleted: true,
      speechRecognized: true,
      sufficientForComparison: true,
      shouldSuggestRetry: true,
      comparison: comparison,
      pace: pace,
    );
  }

  static List<String> _buildTargetedSuggestions(
    TranscriptComparison comparison, {
    required bool usedPartialFallback,
    required String fallbackTip,
  }) {
    final tips = <String>[];
    final missing = comparison.missingWords;
    if (missing.isNotEmpty) {
      final preview = missing.take(4).join(', ');
      tips.add('Missing words not heard: $preview.');
    }
    final substituted = comparison.substitutedExpectedWords;
    if (substituted.isNotEmpty) {
      final preview = substituted.take(4).join(', ');
      tips.add('Words heard differently: $preview.');
    }
    if (comparison.extraCount > 0) {
      tips.add(
        comparison.extraCount == 1
            ? '1 extra word appeared in the transcript.'
            : '${comparison.extraCount} extra words appeared in the transcript.',
      );
    }
    if (usedPartialFallback) {
      tips.add(
        'Recovered from the live transcript because no final result arrived.',
      );
    }
    tips.add(fallbackTip);
    return tips;
  }
}
