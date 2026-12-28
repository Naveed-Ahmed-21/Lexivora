/// Supported English pronunciation accent targets for device TTS playback.
///
/// Actual availability depends on voices installed on the learner's device.
/// Never assume a learner's accent based on geographic location.
enum EnglishAccent {
  india(
    localeTag: 'en-IN',
    label: 'English (India)',
    description:
        'Uses an installed Indian English device voice when available.',
  ),
  unitedKingdom(
    localeTag: 'en-GB',
    label: 'English (United Kingdom)',
    description:
        'Uses an installed British English device voice when available.',
  ),
  unitedStates(
    localeTag: 'en-US',
    label: 'English (United States)',
    description:
        'Uses an installed American English device voice when available.',
  );

  const EnglishAccent({
    required this.localeTag,
    required this.label,
    required this.description,
  });

  final String localeTag;
  final String label;
  final String description;

  /// Normalizes platform locale identifiers (e.g. `en_GB`, `en-gb`) to BCP-47
  /// style lowercase-for-comparison (`en-gb`).
  static String normalizeTag(String raw) =>
      raw.trim().replaceAll('_', '-').toLowerCase();

  /// Parses a stored locale tag into a supported [EnglishAccent], or `null`.
  static EnglishAccent? tryFromLocaleTag(String? raw) {
    if (raw == null) return null;
    final normalized = normalizeTag(raw);
    for (final accent in EnglishAccent.values) {
      if (normalizeTag(accent.localeTag) == normalized) {
        return accent;
      }
    }
    return null;
  }

  /// Resolves the set of supported [EnglishAccent] values present in platform
  /// locale/voice tag strings.
  static List<EnglishAccent> detectAvailable(Iterable<String> platformTags) {
    final normalized = platformTags.map(normalizeTag).toSet();
    final available = <EnglishAccent>[];
    for (final accent in EnglishAccent.values) {
      final target = normalizeTag(accent.localeTag);
      if (normalized.contains(target) ||
          normalized.any((tag) => tag.startsWith('$target-'))) {
        available.add(accent);
      }
    }
    return List<EnglishAccent>.unmodifiable(available);
  }

  /// Deterministic fallback order when a preferred accent is unset or not
  /// available on the current device:
  /// 1. [preferred] if present in [available]
  /// 2. `en-US` if present in [available]
  /// 3. `en-GB` if present in [available]
  /// 4. `en-IN` if present in [available]
  /// 5. `null` (defer to device default voice)
  static AccentResolution resolveEffective({
    required EnglishAccent? preferred,
    required List<EnglishAccent> available,
  }) {
    if (preferred != null && available.contains(preferred)) {
      return AccentResolution(effectiveAccent: preferred, usedFallback: false);
    }

    const fallbackOrder = [
      EnglishAccent.unitedStates,
      EnglishAccent.unitedKingdom,
      EnglishAccent.india,
    ];

    for (final candidate in fallbackOrder) {
      if (available.contains(candidate)) {
        return AccentResolution(
          effectiveAccent: candidate,
          usedFallback: preferred != null,
        );
      }
    }

    return AccentResolution(
      effectiveAccent: null,
      usedFallback: preferred != null,
    );
  }
}

/// Outcome of resolving a learner's accent preference against installed voices.
class AccentResolution {
  const AccentResolution({
    required this.effectiveAccent,
    required this.usedFallback,
  });

  /// The accent locale that will be applied to TTS, or `null` to use the
  /// device default voice.
  final EnglishAccent? effectiveAccent;

  /// `true` when the learner had a saved preference that is unavailable on the
  /// current device.
  final bool usedFallback;
}
