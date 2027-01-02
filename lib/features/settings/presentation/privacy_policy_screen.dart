import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/responsive_page.dart';
import '../domain/app_info.dart';
import 'widgets/document_section_card.dart';

/// Transparent Privacy Policy grounded strictly in Lexivora's actual local
/// storage, optional cloud sync, and device speech processing.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const List<LegalDocumentSection> _sections = [
    LegalDocumentSection(
      title: '1. Overview',
      paragraphs: [
        'Articulation is designed as a local-first English vocabulary and '
            'speaking practice app. You can use all core learning features in '
            'guest mode without creating an account. Optional cloud backup '
            'uses Firebase Authentication and Cloud Firestore.',
        'This draft summarizes how the app handles data today. It is not '
            'formal legal advice and does not claim compliance with specific '
            'regional statutes (such as GDPR or CCPA) until formally reviewed.',
      ],
    ),
    LegalDocumentSection(
      title: '2. Guest and account data isolation',
      paragraphs: [
        'Articulation separates local learning records by identity so multiple '
            'learners on the same device do not share progress:',
      ],
      bullets: [
        'Guest mode stores progress locally under an independent guest '
            'identifier (not linked to any email address).',
        'Each signed-in account stores its local cache separately under that '
            'account’s unique user identifier.',
        'Preferences, daily words, spaced-repetition reviews, quizzes, '
            'speaking transcripts, streaks, challenges, achievements, and '
            'placement records are isolated per identity.',
        'Legacy records created before identity isolation are backed up before '
            'migration and are never silently assigned to unrelated accounts.',
      ],
    ),
    LegalDocumentSection(
      title: '3. Authentication and optional guest migration',
      paragraphs: [
        'If you create an account or sign in, Firebase Authentication '
            'processes your email address, password, optional display name, '
            'and an internal user identifier to protect your cloud backup.',
        'Guest progress is never merged automatically when you sign in. When '
            'an unclaimed guest session has learning progress, you are asked '
            'to confirm explicitly before merging it. After verified upload, '
            'that guest session is retired and cannot be claimed by another '
            'account.',
      ],
    ),
    LegalDocumentSection(
      title: '4. Cloud synchronization & logout behavior',
      paragraphs: [
        'When signed in, Articulation syncs and restores your learning '
            'progress and preferences strictly within your own account-scoped '
            'cloud records. Security rules prevent other accounts from reading '
            'or modifying your data.',
        'Logging out clears the active signed-in session and returns you to '
            'the authentication entry screen. Logging out does NOT delete your '
            'cloud backup or erase other local identities on this device.',
      ],
    ),
    LegalDocumentSection(
      title: '5. Speaking practice, speech recognition & text-to-speech',
      paragraphs: [
        'Articulation never records, stores, or uploads raw microphone audio.',
      ],
      bullets: [
        'Text-to-speech (TTS) uses your device’s installed speech engine.',
        'Speech-to-text uses platform speech recognition services provided by '
            'Android or iOS (which may process audio according to the device '
            'vendor’s own policies). Articulation receives only the recognized '
            'text transcript.',
        'For AI conversation practice and AI language feedback, text '
            'transcripts (spoken or typed) may be sent to Articulation’s '
            'authenticated backend (Cloudflare Workers) and Groq to generate '
            'responses and feedback. Raw audio is not uploaded by this AI '
            'workflow. Offline vocabulary, quizzes, flashcards, and scripted '
            'speaking modes remain available without using AI features.',
      ],
    ),
    LegalDocumentSection(
      title: '6. Data retention & deletion',
      paragraphs: [
        'Local learning records stay on your device until you clear app '
            'storage or uninstall Articulation. Cloud backup records remain '
            'stored in your account even after signing out, until deleted upon '
            'request.',
        'In-app automated account and cloud-record deletion is not yet '
            'available. To request deletion, contact ${AppInfo.publisherName} '
            'at ${AppInfo.supportEmail}.',
      ],
    ),
    LegalDocumentSection(
      title: '7. Your choices',
      bullets: [
        'Continue using Articulation completely in offline guest mode.',
        'Edit or clear your display name anytime from Profile.',
        'Sign out at any time; your cloud backup stays intact for future '
            'sign-in.',
        'Deny microphone permission and still use vocabulary, flashcards, '
            'quizzes, and TTS playback.',
        'Enable or disable local study reminders and quiet hours anytime from '
            'Settings > Notifications. Reminder preferences stay scoped to your '
            'active profile on this device.',
      ],
      paragraphs: [],
    ),
    LegalDocumentSection(
      title: '8. Contact information',
      paragraphs: [
        'Owner / Publisher: ${AppInfo.publisherName}',
        'Privacy Contact: ${AppInfo.supportEmail}',
        'Effective date: ${AppInfo.legalEffectiveDate}',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Privacy Policy')),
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
          ],
        ),
      ),
    );
  }
}
