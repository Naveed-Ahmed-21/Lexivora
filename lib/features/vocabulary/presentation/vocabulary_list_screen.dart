import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../application/vocabulary_providers.dart';
import 'widgets/word_card.dart';

/// Browsable and searchable list of the curated starter vocabulary.
class VocabularyListScreen extends ConsumerStatefulWidget {
  const VocabularyListScreen({super.key});

  @override
  ConsumerState<VocabularyListScreen> createState() =>
      _VocabularyListScreenState();
}

class _VocabularyListScreenState extends ConsumerState<VocabularyListScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(vocabularySearchQueryProvider),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(vocabularySearchQueryProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(vocabularySearchQueryProvider);
    final resultsAsync = ref.watch(vocabularySearchResultsProvider);
    final dailySession = ref.watch(dailySessionProvider).asData?.value;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.lg,
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Vocabulary', style: textTheme.headlineMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Curated starter dataset, not a complete dictionary.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) => ref
                        .read(vocabularySearchQueryProvider.notifier)
                        .update(value),
                    decoration: InputDecoration(
                      hintText: 'Search words, meanings, or synonyms',
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.textMuted,
                      ),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              onPressed: _clearSearch,
                              tooltip: 'Clear search',
                              icon: const Icon(
                                Icons.close_rounded,
                                color: AppColors.textSecondary,
                              ),
                            )
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: resultsAsync.when(
                loading: () =>
                    const AppLoadingView(message: 'Searching vocabulary'),
                error: (_, _) => AppErrorView(
                  message: 'Could not load the vocabulary list.',
                  onRetry: () =>
                      ref.invalidate(vocabularySearchResultsProvider),
                ),
                data: (words) {
                  if (words.isEmpty) {
                    return AppEmptyView(
                      icon: Icons.search_off_rounded,
                      title: 'No matching words',
                      message:
                          'No entries matched “${query.trim()}”. Try a different word or meaning.',
                      actionLabel: 'Clear search',
                      onAction: _clearSearch,
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      AppSpacing.sm,
                      AppSpacing.pageHorizontal,
                      AppSpacing.xl,
                    ),
                    itemCount: words.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final word = words[index];
                      return WordCard(
                        word: word,
                        isCompleted:
                            dailySession?.isWordCompleted(word.id) ?? false,
                        onTap: () =>
                            context.push(AppRoutes.wordDetailPath(word.id)),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
