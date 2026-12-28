import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/english_accent.dart';
import '../../../shared/providers/app_providers.dart';

/// Snapshot of runtime-detected device English accents and the learner's
/// persisted preference.
class AccentSelectionState {
  AccentSelectionState({
    required List<EnglishAccent> availableAccents,
    required this.preferredAccent,
    required this.effectiveAccent,
    required this.usedFallback,
  }) : availableAccents = List<EnglishAccent>.unmodifiable(availableAccents);

  final List<EnglishAccent> availableAccents;
  final EnglishAccent? preferredAccent;
  final EnglishAccent? effectiveAccent;
  final bool usedFallback;

  bool isAvailable(EnglishAccent accent) => availableAccents.contains(accent);

  String get summaryLabel {
    if (effectiveAccent != null) {
      return usedFallback
          ? '${effectiveAccent!.label} (fallback)'
          : effectiveAccent!.label;
    }
    if (availableAccents.isEmpty) {
      return 'System default (no voices detected)';
    }
    return 'System default';
  }
}

/// Loads available device TTS English accents, applies the persisted accent
/// preference immediately to [ttsServiceProvider], and handles fallback cleanly.
class AccentSelectionNotifier extends AsyncNotifier<AccentSelectionState> {
  @override
  Future<AccentSelectionState> build() async {
    final prefs = ref.watch(preferencesServiceProvider);
    final tts = ref.watch(ttsServiceProvider);
    final savedTag = prefs.preferredAccentLocale;
    final preferred = EnglishAccent.tryFromLocaleTag(savedTag);

    final available = await tts.getAvailableEnglishAccents();
    final resolution = EnglishAccent.resolveEffective(
      preferred: preferred,
      available: available,
    );
    await tts.setPreferredLocale(resolution.effectiveAccent?.localeTag);

    return AccentSelectionState(
      availableAccents: available,
      preferredAccent: preferred,
      effectiveAccent: resolution.effectiveAccent,
      usedFallback: resolution.usedFallback,
    );
  }

  /// Saves and immediately applies [accent] if it is available on this device.
  ///
  /// Returns `false` (without saving) when [accent] is unavailable on device.
  Future<bool> selectAccent(EnglishAccent accent) async {
    final current = state.asData?.value ?? await future;
    if (!current.isAvailable(accent)) {
      return false;
    }

    final prefs = ref.read(preferencesServiceProvider);
    final tts = ref.read(ttsServiceProvider);

    await prefs.savePreferredAccentLocale(accent.localeTag);
    await tts.setPreferredLocale(accent.localeTag);

    state = AsyncData(
      AccentSelectionState(
        availableAccents: current.availableAccents,
        preferredAccent: accent,
        effectiveAccent: accent,
        usedFallback: false,
      ),
    );
    return true;
  }

  /// Re-queries device voices and resolves the effective accent again.
  Future<void> refreshAvailableAccents() async {
    ref.invalidateSelf();
    await future;
  }
}

final accentSelectionProvider =
    AsyncNotifierProvider<AccentSelectionNotifier, AccentSelectionState>(
      AccentSelectionNotifier.new,
    );
