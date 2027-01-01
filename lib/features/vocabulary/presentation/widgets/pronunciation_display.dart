import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/word_pronunciation.dart';

/// Reusable pronunciation block showing only the learner-friendly phonetic
/// respelling.
///
/// Underlying IPA metadata and locale tags remain preserved in the domain model
/// and lexical registry, but are intentionally omitted from user-facing UI.
/// Displays an honest pending-review note in expanded views when no
/// learner-friendly pronunciation is available yet.
class PronunciationDisplay extends StatelessWidget {
  const PronunciationDisplay({
    super.key,
    this.ipa,
    this.learnerFriendly,
    this.ipaAlternative,
    this.locale,
    this.compact = false,
    this.showMissingFallback = false,
    this.showAlternative = false,
  });

  factory PronunciationDisplay.fromPronunciation({
    Key? key,
    required WordPronunciation? pronunciation,
    String? fallbackPhonetic,
    bool compact = false,
    bool showMissingFallback = false,
    bool showAlternative = false,
  }) {
    final structured = pronunciation?.learnerFriendly?.trim();
    final fallback = fallbackPhonetic?.trim();
    return PronunciationDisplay(
      key: key,
      learnerFriendly: (structured != null && structured.isNotEmpty)
          ? structured
          : fallback,
      compact: compact,
      showMissingFallback: showMissingFallback,
    );
  }

  /// Retained for source compatibility; never rendered in the UI.
  final String? ipa;

  /// Learner-friendly phonetic respelling shown as the primary pronunciation.
  final String? learnerFriendly;

  /// Retained for source compatibility; never rendered in the UI.
  final String? ipaAlternative;

  /// Retained for source compatibility; never rendered in the UI.
  final String? locale;

  final bool compact;
  final bool showMissingFallback;

  /// Retained for source compatibility; never rendered in the UI.
  final bool showAlternative;

  @override
  Widget build(BuildContext context) {
    final cleanResp = learnerFriendly?.trim();
    final hasResp = cleanResp != null && cleanResp.isNotEmpty;

    if (!hasResp) {
      if (!showMissingFallback) return const SizedBox.shrink();
      return Text(
        'Pronunciation pending review',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.textMuted, fontStyle: FontStyle.italic),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final respStyle = (compact ? textTheme.bodySmall : textTheme.titleSmall)
        ?.copyWith(
          color: AppColors.textSecondary,
          fontWeight: compact ? FontWeight.w400 : FontWeight.w500,
        );

    return Text(
      cleanResp,
      style: respStyle,
      maxLines: compact ? 1 : null,
      overflow: compact ? TextOverflow.ellipsis : null,
    );
  }
}
