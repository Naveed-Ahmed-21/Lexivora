import 'english_accent.dart';

/// Represents an actual device text-to-speech voice returned by the platform
/// engine. Never invents voices or guarantees gender/quality from the name.
class TtsVoiceOption {
  const TtsVoiceOption({
    required this.name,
    required this.locale,
    required this.displayLabel,
    required this.engineIdentifier,
  });

  final String name;
  final String locale;

  /// Honest preference label such as `Voice 1 — en-IN`.
  final String displayLabel;

  /// Concise engine metadata string so users can distinguish voices honestly.
  final String engineIdentifier;

  String get normalizedLocale => locale.trim().replaceAll('_', '-');

  bool matches(String? savedName, String? savedLocale) {
    if (savedName == null || savedName.trim().isEmpty) return false;
    if (name != savedName.trim()) return false;
    if (savedLocale == null || savedLocale.trim().isEmpty) return true;
    return normalizedLocale.toLowerCase() ==
        savedLocale.trim().replaceAll('_', '-').toLowerCase();
  }

  Map<String, String> toPlatformVoiceMap() => {'name': name, 'locale': locale};

  @override
  bool operator ==(Object other) {
    return other is TtsVoiceOption &&
        other.name == name &&
        other.normalizedLocale.toLowerCase() == normalizedLocale.toLowerCase();
  }

  @override
  int get hashCode => Object.hash(name, normalizedLocale.toLowerCase());
}

/// Curates up to [maxOptions] distinct real English voices from the device TTS
/// engine for the currently selected accent/locale.
class TtsVoiceCurator {
  const TtsVoiceCurator._();

  static const int maxVoiceOptions = 3;

  static const String previewSentence =
      "Hello! Welcome to Articulation. Let's practice English together.";

  /// Extracts unique English voice entries from raw `FlutterTts.getVoices` data
  /// and returns up to [maxOptions] diverse choices prioritizing [targetLocaleTag].
  static List<TtsVoiceOption> selectOptions({
    required Iterable<Object?> rawVoices,
    String? targetLocaleTag,
    int maxOptions = maxVoiceOptions,
  }) {
    if (maxOptions <= 0) return const [];

    final normalizedTarget = targetLocaleTag
        ?.trim()
        .replaceAll('_', '-')
        .toLowerCase();
    final exactLocale = <({String name, String locale})>[];
    final anyEnglish = <({String name, String locale})>[];
    final seenKeys = <String>{};

    for (final raw in rawVoices) {
      if (raw is! Map) continue;
      final rawName = raw['name'];
      final rawLocale = raw['locale'];
      if (rawName is! String || rawLocale is! String) continue;

      final name = rawName.trim();
      final locale = rawLocale.trim().replaceAll('_', '-');
      if (name.isEmpty || locale.isEmpty) continue;

      final lowerLocale = locale.toLowerCase();
      if (!lowerLocale.startsWith('en')) continue;

      final key = '${name.toLowerCase()}::$lowerLocale';
      if (!seenKeys.add(key)) continue;

      if (normalizedTarget != null &&
          normalizedTarget.isNotEmpty &&
          lowerLocale == normalizedTarget) {
        exactLocale.add((name: name, locale: locale));
      } else {
        anyEnglish.add((name: name, locale: locale));
      }
    }

    // Prefer exact accent matches first; fall back to other English voices only
    // when the device has no voices for the requested accent.
    final pool = exactLocale.isNotEmpty ? exactLocale : anyEnglish;
    if (pool.isEmpty) return const [];

    // Deterministic ordering that favors non-network/local standard voices
    // first while keeping diverse Google TTS voice variants visible.
    pool.sort((a, b) {
      final aScore = _voicePriorityScore(a.name);
      final bScore = _voicePriorityScore(b.name);
      if (aScore != bScore) return aScore.compareTo(bScore);
      return a.name.compareTo(b.name);
    });

    final selected = _pickDiverse(pool, maxOptions);
    final options = <TtsVoiceOption>[];
    for (var i = 0; i < selected.length; i++) {
      final entry = selected[i];
      final accent = EnglishAccent.tryFromLocaleTag(entry.locale);
      final localeText = accent?.localeTag ?? entry.locale;
      final suffix = i == 0
          ? 'Primary'
          : i == 1
          ? 'Alternate'
          : 'Option 3';
      options.add(
        TtsVoiceOption(
          name: entry.name,
          locale: entry.locale,
          displayLabel: 'Voice ${i + 1} — $suffix ($localeText)',
          engineIdentifier: _friendlyEngineId(entry.name),
        ),
      );
    }
    return List<TtsVoiceOption>.unmodifiable(options);
  }

  /// Resolves the effective voice from [options] against saved preferences,
  /// reporting honestly when fallback occurred.
  static ({TtsVoiceOption? effective, bool usedFallback}) resolveEffective({
    required List<TtsVoiceOption> options,
    required String? savedName,
    required String? savedLocale,
  }) {
    if (options.isEmpty) {
      return (effective: null, usedFallback: savedName != null);
    }

    if (savedName != null && savedName.trim().isNotEmpty) {
      for (final option in options) {
        if (option.matches(savedName, savedLocale)) {
          return (effective: option, usedFallback: false);
        }
      }
      // Second pass matching by exact voice name if locale formatting differed.
      for (final option in options) {
        if (option.name == savedName.trim()) {
          return (effective: option, usedFallback: false);
        }
      }
      return (effective: options.first, usedFallback: true);
    }

    return (effective: options.first, usedFallback: false);
  }

  static List<({String name, String locale})> _pickDiverse(
    List<({String name, String locale})> sorted,
    int maxOptions,
  ) {
    if (sorted.length <= maxOptions) return sorted;

    // Pick evenly spaced items across the sorted list so users hear distinct
    // voices rather than three near-identical adjacent variants.
    final result = <({String name, String locale})>[];
    final step = (sorted.length - 1) / (maxOptions - 1);
    final usedIndices = <int>{};
    for (var i = 0; i < maxOptions; i++) {
      final index = (i * step).round().clamp(0, sorted.length - 1);
      if (usedIndices.add(index)) {
        result.add(sorted[index]);
      }
    }
    for (var i = 0; i < sorted.length && result.length < maxOptions; i++) {
      if (usedIndices.add(i)) {
        result.add(sorted[i]);
      }
    }
    return result;
  }

  static int _voicePriorityScore(String name) {
    final lower = name.toLowerCase();
    // Prefer local/embedded voices slightly so offline playback works cleanly.
    if (lower.contains('local') || lower.contains('embedded')) return 0;
    if (lower.contains('network')) return 2;
    return 1;
  }

  static String _friendlyEngineId(String rawName) {
    final lower = rawName.toLowerCase();
    if (lower.contains('local') || lower.contains('embedded')) {
      return '$rawName (on-device)';
    }
    if (lower.contains('network')) {
      return '$rawName (network)';
    }
    return rawName;
  }
}
