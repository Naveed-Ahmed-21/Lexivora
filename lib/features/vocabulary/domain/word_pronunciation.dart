/// Verified pronunciation metadata attached to a vocabulary entry.
///
/// Never fabricate IPA from spelling. When reliable lexical data is
/// unavailable for an entry, leave [ipa] and [learnerFriendly] null and set
/// [needsReview] to `true`.
class WordPronunciation {
  const WordPronunciation({
    this.ipa,
    this.ipaAlternative,
    this.learnerFriendly,
    this.locale = 'en-US',
    this.source = 'ipa-dict (MIT / CMUdict-IPA)',
    this.needsReview = false,
    this.respellingNeedsReview = false,
  });

  /// Primary standard IPA transcription (for example `'/ˌæbəˈreɪʃən/'`).
  final String? ipa;

  /// Optional accepted alternative IPA transcription (for example noun/verb
  /// stress or regional variant).
  final String? ipaAlternative;

  /// Learner-friendly syllable-separated phonetic respelling with primary
  /// stress in UPPERCASE (for example `'ab-uh-RAY-shun'`).
  final String? learnerFriendly;

  /// BCP-47 locale tag describing the primary IPA variant (e.g. `'en-US'`).
  final String locale;

  /// Attribution label identifying the lexical data source.
  final String source;

  /// `true` when verified IPA data is not yet available for this word.
  final bool needsReview;

  /// `true` when [learnerFriendly] was deterministically derived from
  /// verified IPA and awaits human editorial polish.
  final bool respellingNeedsReview;

  bool get hasIpa => ipa != null && ipa!.trim().isNotEmpty;
  bool get hasAlternativeIpa =>
      ipaAlternative != null && ipaAlternative!.trim().isNotEmpty;
  bool get hasLearnerFriendly =>
      learnerFriendly != null && learnerFriendly!.trim().isNotEmpty;
  bool get hasAny => hasIpa || hasLearnerFriendly;

  /// Safe parser that accepts partial/older serialized maps without failing.
  static WordPronunciation? tryFromMap(Object? value) {
    if (value is! Map) return null;
    final ipa = _optionalTrimmed(value['ipa']);
    final ipaAlternative = _optionalTrimmed(value['ipaAlternative']);
    final learnerFriendly = _optionalTrimmed(value['learnerFriendly']);
    final locale = _optionalTrimmed(value['locale']) ?? 'en-US';
    final source = _optionalTrimmed(value['source']) ?? 'unverified';
    final needsReview = value['needsReview'] is bool
        ? value['needsReview'] as bool
        : false;
    final respellingNeedsReview = value['respellingNeedsReview'] is bool
        ? value['respellingNeedsReview'] as bool
        : false;

    if (ipa == null && learnerFriendly == null && !needsReview) {
      return null;
    }

    return WordPronunciation(
      ipa: ipa,
      ipaAlternative: ipaAlternative,
      learnerFriendly: learnerFriendly,
      locale: locale,
      source: source,
      needsReview: needsReview,
      respellingNeedsReview: respellingNeedsReview,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (ipa != null) 'ipa': ipa,
      if (ipaAlternative != null) 'ipaAlternative': ipaAlternative,
      if (learnerFriendly != null) 'learnerFriendly': learnerFriendly,
      'locale': locale,
      'source': source,
      if (needsReview) 'needsReview': needsReview,
      if (respellingNeedsReview) 'respellingNeedsReview': respellingNeedsReview,
    };
  }

  static String? _optionalTrimmed(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

