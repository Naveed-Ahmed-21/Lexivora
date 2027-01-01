import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_providers.dart';
import '../domain/localized_meaning.dart';

/// Persists and exposes the learner's selected vocabulary meaning language
/// (`en`, `hi`, `ta`). Defaults safely to English and never modifies progress,
/// streaks, challenge state, learning level, or TTS accent preference.
class MeaningLanguageController extends Notifier<MeaningLanguage> {
  @override
  MeaningLanguage build() {
    final storedCode = ref
        .watch(preferencesServiceProvider)
        .getMeaningLanguageCode();
    return MeaningLanguage.fromCodeOrDefault(storedCode);
  }

  Future<void> selectLanguage(MeaningLanguage language) async {
    final prefs = ref.read(preferencesServiceProvider);
    await prefs.saveMeaningLanguageCode(language.code);
    state = language;
  }
}

final meaningLanguageProvider =
    NotifierProvider<MeaningLanguageController, MeaningLanguage>(
      MeaningLanguageController.new,
    );
