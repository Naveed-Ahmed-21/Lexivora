import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_logo.dart';
import '../../../core/widgets/responsive_page.dart';
import '../domain/app_info.dart';
import 'widgets/document_section_card.dart';

/// Minimal, factual About screen with zero fabricated ratings, downloads, or
/// testimonials.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('About Articulation')),
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.md,
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
          ),
          children: [
            LexivoraCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const LexivoraMark(size: 64),
                  const SizedBox(height: AppSpacing.md),
                  Text(AppInfo.appName, style: textTheme.headlineMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    AppInfo.tagline,
                    style: textTheme.bodyLarge?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Version ${AppInfo.versionLabel}',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const DocumentSectionCard(
              section: LegalDocumentSection(
                title: 'Mission',
                paragraphs: [
                  'Articulation helps students, job seekers, professionals, '
                      'and everyday English learners build lasting vocabulary '
                      'and practical speaking confidence through short, '
                      'consistent daily sessions.',
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const DocumentSectionCard(
              section: LegalDocumentSection(
                title: 'Core learning features',
                paragraphs: [],
                bullets: [
                  '10-word daily vocabulary sessions across Beginner, '
                      'Intermediate, and Advanced levels.',
                  'Curated 1,000-word library with English, Hindi, and Tamil '
                      'meanings.',
                  'Spaced-repetition flashcards, multiple-choice quizzes, word '
                      'matching, and sentence completion.',
                  'Speaking practice with device text-to-speech, selectable '
                      'accents/voices, and speech-to-text transcripts.',
                  'Progress tracking, streaks, achievements, weekly goals, and '
                      'a 30-day learning challenge.',
                  'Optional local study reminders with quiet hours and '
                      'timezone-aware scheduling.',
                  'Offline-first guest mode with optional cloud backup.',
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const DocumentSectionCard(
              section: LegalDocumentSection(
                title: 'Technology',
                paragraphs: [
                  'Built with Flutter, Dart, Riverpod 3, GoRouter, '
                      'SharedPreferences, Firebase Authentication, Cloud '
                      'Firestore, device text-to-speech, and speech-to-text.',
                  'Publisher: ${AppInfo.contactPlaceholder}',
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
