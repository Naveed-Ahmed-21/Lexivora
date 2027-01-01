import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/tts_voice_option.dart';
import '../../../shared/providers/app_providers.dart';
import 'accent_controller.dart';

/// Snapshot of real device TTS voice options for the active English accent.
class TtsVoiceSelectionState {
  TtsVoiceSelectionState({
    required List<TtsVoiceOption> options,
    required this.savedVoiceName,
    required this.savedVoiceLocale,
    required this.effectiveVoice,
    required this.usedFallback,
    this.previewingVoiceName,
    this.errorMessage,
  }) : options = List<TtsVoiceOption>.unmodifiable(options);

  final List<TtsVoiceOption> options;
  final String? savedVoiceName;
  final String? savedVoiceLocale;
  final TtsVoiceOption? effectiveVoice;
  final bool usedFallback;
  final String? previewingVoiceName;
  final String? errorMessage;

  TtsVoiceSelectionState copyWith({
    List<TtsVoiceOption>? options,
    String? savedVoiceName,
    bool clearSavedVoice = false,
    String? savedVoiceLocale,
    TtsVoiceOption? effectiveVoice,
    bool? usedFallback,
    String? previewingVoiceName,
    bool clearPreview = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return TtsVoiceSelectionState(
      options: options ?? this.options,
      savedVoiceName: clearSavedVoice
          ? null
          : (savedVoiceName ?? this.savedVoiceName),
      savedVoiceLocale: clearSavedVoice
          ? null
          : (savedVoiceLocale ?? this.savedVoiceLocale),
      effectiveVoice: effectiveVoice ?? this.effectiveVoice,
      usedFallback: usedFallback ?? this.usedFallback,
      previewingVoiceName: clearPreview
          ? null
          : (previewingVoiceName ?? this.previewingVoiceName),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages real device TTS voice enumeration, persistence, fallback, and safe
/// preview playback following the active English accent preference.
class TtsVoiceSelectionNotifier extends AsyncNotifier<TtsVoiceSelectionState> {
  int _previewGeneration = 0;

  @override
  Future<TtsVoiceSelectionState> build() async {
    final prefs = ref.watch(preferencesServiceProvider);
    final tts = ref.watch(ttsServiceProvider);
    final accentState = await ref.watch(accentSelectionProvider.future);
    final localeTag =
        accentState.effectiveAccent?.localeTag ?? prefs.preferredAccentLocale;

    final options = await tts.getAvailableEnglishVoices(localeTag: localeTag);
    final savedName = prefs.preferredTtsVoiceName;
    final savedLocale = prefs.preferredTtsVoiceLocale;
    final resolved = TtsVoiceCurator.resolveEffective(
      options: options,
      savedName: savedName,
      savedLocale: savedLocale,
    );

    await tts.setPreferredVoice(resolved.effective);

    return TtsVoiceSelectionState(
      options: options,
      savedVoiceName: savedName,
      savedVoiceLocale: savedLocale,
      effectiveVoice: resolved.effective,
      usedFallback: resolved.usedFallback,
    );
  }

  /// Selects, persists, and immediately applies [voice] across all TTS playback.
  Future<void> selectVoice(TtsVoiceOption voice) async {
    final current = state.asData?.value ?? await future;
    final prefs = ref.read(preferencesServiceProvider);
    final tts = ref.read(ttsServiceProvider);

    await stopPreview();
    await prefs.savePreferredTtsVoiceName(voice.name);
    await prefs.savePreferredTtsVoiceLocale(voice.normalizedLocale);
    await tts.setPreferredVoice(voice);

    state = AsyncData(
      current.copyWith(
        savedVoiceName: voice.name,
        savedVoiceLocale: voice.normalizedLocale,
        effectiveVoice: voice,
        usedFallback: false,
        clearPreview: true,
        clearError: true,
      ),
    );
  }

  /// Previews [voice] using [TtsVoiceCurator.previewSentence], safely stopping
  /// any previous preview first.
  Future<void> togglePreview(TtsVoiceOption voice) async {
    final current = state.asData?.value ?? await future;
    if (current.previewingVoiceName == voice.name) {
      await stopPreview();
      return;
    }

    final gen = ++_previewGeneration;
    state = AsyncData(
      current.copyWith(previewingVoiceName: voice.name, clearError: true),
    );

    final tts = ref.read(ttsServiceProvider);
    try {
      await tts.previewVoice(voice);
      if (!ref.mounted || gen != _previewGeneration) return;
      final latest = state.asData?.value;
      if (latest != null) {
        state = AsyncData(latest.copyWith(clearPreview: true));
      }
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _previewGeneration) return;
      final latest = state.asData?.value;
      if (latest != null) {
        state = AsyncData(
          latest.copyWith(clearPreview: true, errorMessage: failure.message),
        );
      }
    } catch (_) {
      if (!ref.mounted || gen != _previewGeneration) return;
      final latest = state.asData?.value;
      if (latest != null) {
        state = AsyncData(
          latest.copyWith(
            clearPreview: true,
            errorMessage: 'Unable to preview this voice right now.',
          ),
        );
      }
    }
  }

  Future<void> stopPreview() async {
    _previewGeneration++;
    await ref.read(ttsServiceProvider).stop();
    final current = state.asData?.value;
    if (current != null && current.previewingVoiceName != null) {
      state = AsyncData(current.copyWith(clearPreview: true));
    }
  }
}

final ttsVoiceSelectionProvider =
    AsyncNotifierProvider<TtsVoiceSelectionNotifier, TtsVoiceSelectionState>(
      TtsVoiceSelectionNotifier.new,
    );
