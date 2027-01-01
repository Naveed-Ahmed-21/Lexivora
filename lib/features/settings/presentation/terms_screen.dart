import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../domain/app_info.dart';
import 'widgets/document_section_card.dart';

/// Readable Terms and Conditions with publisher and clickable contact email.
class TermsScreen extends StatefulWidget {
  const TermsScreen({super.key});

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  late final TapGestureRecognizer _emailRecognizer;

  static const List<LegalDocumentSection> _sections = [
    LegalDocumentSection(
      title: '1. Notice',
      paragraphs: [
        'These Terms and Conditions describe the terms for using Articulation '
            'for personal English learning. They are a project document and do '
            'not constitute formal legal advice or claim unverified statutory '
            'certifications.',
      ],
    ),
    LegalDocumentSection(
      title: '2. Acceptable use & user responsibilities',
      paragraphs: [
        'Use Articulation solely for lawful personal English learning. You '
            'agree not to misuse the app, attempt unauthorized access to other '
            'users’ cloud records, disrupt service availability, or '
            'reverse-engineer security controls.',
      ],
    ),
    LegalDocumentSection(
      title: '3. Account responsibilities',
      paragraphs: [
        'Creating an account is optional. Each authenticated account maintains '
            'its own isolated local and cloud progress. You are responsible '
            'for maintaining the confidentiality of your password and all '
            'activity performed under your account.',
      ],
    ),
    LegalDocumentSection(
      title: '4. Educational content disclaimer',
      paragraphs: [
        'Articulation’s vocabulary list is a curated starter library of 1,000 '
            'entries with Hindi and Tamil meanings, not an exhaustive or '
            'authoritative dictionary. Speech-to-text feedback compares text '
            'transcripts only and does not evaluate phoneme-level '
            'pronunciation, accent, stress, or intonation.',
      ],
    ),
    LegalDocumentSection(
      title: '5. Service availability',
      paragraphs: [
        'Core offline learning runs locally on your device. Optional cloud '
            'sync relies on third-party cloud infrastructure and may be '
            'unavailable temporarily due to maintenance, quotas, or network '
            'conditions.',
      ],
    ),
    LegalDocumentSection(
      title: '6. Third-party services',
      paragraphs: [
        'Optional authentication and cloud sync use Google Firebase '
            '(Authentication and Cloud Firestore). Speech recognition and '
            'text-to-speech depend on your device’s operating system services. '
            'Each third-party service is governed by its own terms and privacy '
            'policies.',
      ],
    ),
    LegalDocumentSection(
      title: '7. Intellectual property',
      paragraphs: [
        'Application source code, branding, and original curated content are '
            'held by the project publisher unless otherwise credited in the '
            'Legal notices screen.',
      ],
    ),
    LegalDocumentSection(
      title: '8. Limitation of liability',
      paragraphs: [
        'To the extent permitted by applicable law, Articulation is provided '
            '"as is" without warranties of any kind. The publisher is not '
            'liable for indirect or consequential losses resulting from use of '
            'the app or temporary cloud sync interruptions.',
      ],
    ),
    LegalDocumentSection(
      title: '9. Changes to these terms',
      paragraphs: [
        'These terms may be updated as Articulation evolves. The updated date '
            'at the top of this screen reflects the latest revision.',
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _emailRecognizer = TapGestureRecognizer()..onTap = _copySupportEmail;
  }

  @override
  void dispose() {
    _emailRecognizer.dispose();
    super.dispose();
  }

  Future<void> _copySupportEmail() async {
    await Clipboard.setData(const ClipboardData(text: AppInfo.supportEmail));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Email copied: ${AppInfo.supportEmail}')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Terms and Conditions')),
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.sm,
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
          ),
          children: [
            Text(
              'Last updated: ${AppInfo.legalEffectiveDate}',
              style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            for (final section in _sections) ...[
              DocumentSectionCard(section: section),
              const SizedBox(height: AppSpacing.sm),
            ],
            LexivoraCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('10. Contact information', style: textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Publisher: ${AppInfo.publisherName}',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text.rich(
                    TextSpan(
                      style: textTheme.bodyMedium,
                      children: [
                        const TextSpan(text: 'Email: '),
                        TextSpan(
                          text: AppInfo.supportEmail,
                          recognizer: _emailRecognizer,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Effective date: ${AppInfo.legalEffectiveDate}',
                    style: textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
