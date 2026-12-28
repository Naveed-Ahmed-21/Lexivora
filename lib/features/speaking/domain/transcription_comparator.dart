import 'speaking_models.dart';

/// Pure deterministic text normalizer and transcript comparator.
///
/// Normalizes capitalization, whitespace, curly apostrophes, and basic
/// punctuation while preserving every meaningful word difference.
class TranscriptionComparator {
  const TranscriptionComparator();

  static final RegExp _punctuationPattern = RegExp(
    r'[.,!?;:"()\[\]{}\-–—/\\]+',
  );
  static final RegExp _edgeSingleQuotePattern = RegExp(r"(^|\s)'+|'+(\s|$)");
  static final RegExp _whitespacePattern = RegExp(r'\s+');

  /// Normalizes [input] for exact word-sequence comparison.
  static String normalize(String input) {
    final unifiedQuotes = input
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"');
    final stripped = unifiedQuotes
        .replaceAll(_punctuationPattern, ' ')
        .replaceAll(_edgeSingleQuotePattern, ' ');
    return stripped.toLowerCase().replaceAll(_whitespacePattern, ' ').trim();
  }

  /// Splits normalized text into non-empty word tokens.
  static List<String> tokenize(String input) {
    final normalized = normalize(input);
    if (normalized.isEmpty) return const [];
    return normalized.split(' ');
  }

  /// Compares [recognized] against [expected] according to [type].
  ///
  /// Never claims semantic equivalence or pronunciation quality.
  TranscriptionComparisonResult compare({
    required String expected,
    required String recognized,
    required SpeakingExerciseType type,
  }) {
    final normalizedExpected = normalize(expected);
    final normalizedRecognized = normalize(recognized);
    final expectedTokens = normalizedExpected.isEmpty
        ? const <String>[]
        : normalizedExpected.split(' ');
    final recognizedTokens = normalizedRecognized.isEmpty
        ? const <String>[]
        : normalizedRecognized.split(' ');

    if (normalizedRecognized.isEmpty) {
      return TranscriptionComparisonResult(
        status: TranscriptionComparisonStatus.empty,
        normalizedExpected: normalizedExpected,
        normalizedRecognized: normalizedRecognized,
        expectedTokens: expectedTokens,
        recognizedTokens: recognizedTokens,
      );
    }

    if (type == SpeakingExerciseType.conversation) {
      return TranscriptionComparisonResult(
        status: TranscriptionComparisonStatus.openEnded,
        normalizedExpected: normalizedExpected,
        normalizedRecognized: normalizedRecognized,
        expectedTokens: expectedTokens,
        recognizedTokens: recognizedTokens,
      );
    }

    final matched =
        normalizedExpected.isNotEmpty &&
        normalizedExpected == normalizedRecognized;

    return TranscriptionComparisonResult(
      status: matched
          ? TranscriptionComparisonStatus.matched
          : TranscriptionComparisonStatus.differs,
      normalizedExpected: normalizedExpected,
      normalizedRecognized: normalizedRecognized,
      expectedTokens: expectedTokens,
      recognizedTokens: recognizedTokens,
    );
  }
}
