import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/lexivora_card.dart';

/// Structured document section used by Privacy Policy and Terms screens.
class LegalDocumentSection {
  const LegalDocumentSection({
    required this.title,
    required this.paragraphs,
    this.bullets = const [],
  });

  final String title;
  final List<String> paragraphs;
  final List<String> bullets;
}

/// Renders a readable, accessible legal/informational section card.
class DocumentSectionCard extends StatelessWidget {
  const DocumentSectionCard({super.key, required this.section});

  final LegalDocumentSection section;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(section.title, style: textTheme.titleSmall),
          for (final paragraph in section.paragraphs) ...[
            const SizedBox(height: AppSpacing.xs + 2),
            Text(paragraph, style: textTheme.bodyMedium),
          ],
          if (section.bullets.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs + 2),
            for (final bullet in section.bullets)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(bullet, style: textTheme.bodyMedium)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
