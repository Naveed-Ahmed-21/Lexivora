import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_providers.dart';
import '../domain/learning_level.dart';

/// Manages and persists the learner's selected proficiency level.
///
/// If no explicit selection is persisted yet, returns
/// [LearningLevel.defaultFallback] with `hasExplicitSelection: false`.
class LearningLevelController extends Notifier<LearningLevelState> {
  @override
  LearningLevelState build() {
    final storedKey = ref.watch(preferencesServiceProvider).learningLevelKey;
    final parsed = LearningLevel.tryFromKey(storedKey);
    return LearningLevelState(
      level: parsed ?? LearningLevel.defaultFallback,
      hasExplicitSelection: parsed != null,
    );
  }

  /// Explicitly selects and persists [level].
  Future<void> selectLevel(LearningLevel level) async {
    final prefs = ref.read(preferencesServiceProvider);
    await prefs.saveLearningLevelKey(level.name);
    state = LearningLevelState(level: level, hasExplicitSelection: true);
  }
}

final learningLevelProvider =
    NotifierProvider<LearningLevelController, LearningLevelState>(
      LearningLevelController.new,
    );
