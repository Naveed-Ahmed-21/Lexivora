import '../../vocabulary/domain/vocabulary_word.dart';

/// Learner-selected English proficiency level.
///
/// Default behavior when no selection has been saved yet:
/// [LearningLevel.intermediate] is used as a documented neutral fallback
/// (rather than assuming every learner starts at beginner level) and marked
/// as unselected until the learner explicitly picks a level.
enum LearningLevel {
  beginner(
    label: 'Beginner',
    description: 'Clear, everyday words for building a strong foundation',
    wordDifficulty: WordDifficulty.beginner,
  ),
  intermediate(
    label: 'Intermediate',
    description: 'Practical vocabulary for study, work, and daily conversation',
    wordDifficulty: WordDifficulty.intermediate,
  ),
  advanced(
    label: 'Advanced',
    description: 'Nuanced, precise language for fluent expression and writing',
    wordDifficulty: WordDifficulty.advanced,
  );

  const LearningLevel({
    required this.label,
    required this.description,
    required this.wordDifficulty,
  });

  final String label;
  final String description;
  final WordDifficulty wordDifficulty;

  /// Parses a stored key, or returns `null` if unset or unrecognized.
  static LearningLevel? tryFromKey(String? key) {
    if (key == null) return null;
    final normalized = key.trim().toLowerCase();
    for (final level in LearningLevel.values) {
      if (level.name == normalized) return level;
    }
    return null;
  }

  /// Parses a stored key, falling back to [defaultFallback] when absent.
  static LearningLevel fromKeyOrDefault(String? key) {
    return tryFromKey(key) ?? defaultFallback;
  }

  /// Documented starting fallback before a learner chooses a level explicitly.
  static const LearningLevel defaultFallback = LearningLevel.intermediate;
}

/// Immutable state exposing both the active level and whether it was chosen
/// explicitly by the learner.
class LearningLevelState {
  const LearningLevelState({
    required this.level,
    required this.hasExplicitSelection,
  });

  final LearningLevel level;
  final bool hasExplicitSelection;
}
