import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_progress_indicator.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../shared/providers/app_providers.dart';
import '../../onboarding/application/onboarding_controller.dart';
import '../application/vocabulary_providers.dart';
import '../domain/daily_session.dart';
import 'widgets/word_card.dart';

/// Today screen presenting the learner's stable 10-word daily session.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionAsync = ref.watch(dailySessionProvider);
    final onboarding = ref.watch(onboardingControllerProvider);
    final now = ref.watch(clockProvider)();
    final dateLabel = DateFormat('EEEE, d MMMM').format(now);
    final textTheme = Theme.of(context).textTheme;

    final title = onboarding.displayName.isEmpty
        ? 'Today'
        : 'Today for ${onboarding.displayName}';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: sessionAsync.when(
          loading: () => const AppLoadingView(message: 'Loading daily words'),
          error: (error, _) => AppErrorView(
            message: 'We could not load today’s words. Please try again.',
            onRetry: () => ref.read(dailySessionProvider.notifier).refresh(),
          ),
          data: (session) => RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => ref.read(dailySessionProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.lg,
                AppSpacing.pageHorizontal,
                AppSpacing.xl,
              ),
              children: [
                Text(dateLabel, style: textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                Text(title, style: textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.lg),
                _DailyProgressCard(session: session),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: 'Daily words',
                  subtitle: '${session.totalCount} words selected for today',
                ),
                const SizedBox(height: AppSpacing.md),
                if (session.words.isEmpty)
                  const AppEmptyView(
                    title: 'No words available',
                    message: 'Add vocabulary entries to begin a daily session.',
                  )
                else
                  ...session.words.map(
                    (word) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: WordCard(
                        word: word,
                        isCompleted: session.isWordCompleted(word.id),
                        showAudioButton: true,
                        onTap: () =>
                            context.push(AppRoutes.wordDetailPath(word.id)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyProgressCard extends StatelessWidget {
  const _DailyProgressCard({required this.session});

  final DailySession session;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final remaining = session.totalCount - session.completedCount;
    final statusText = session.isComplete
        ? 'Daily goal complete'
        : remaining == 1
        ? '1 word remaining today'
        : '$remaining words remaining today';

    return LexivoraCard(
      backgroundColor: AppColors.primary,
      borderColor: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                '${session.completedCount}',
                style: textTheme.displayMedium?.copyWith(
                  color: AppColors.surface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'of ${session.totalCount} learned',
                  style: textTheme.bodyLarge?.copyWith(color: AppColors.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraProgressBar(
            value: session.progress,
            height: 8,
            backgroundColor: AppColors.primaryPressed,
            fillColor: AppColors.accent,
            semanticLabel:
                'Daily progress: ${session.completedCount} of ${session.totalCount} words learned',
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            statusText,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.surface),
          ),
        ],
      ),
    );
  }
}
