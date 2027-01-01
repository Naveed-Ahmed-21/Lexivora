import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/state_views.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../practice/domain/learning_level.dart';
import '../application/meaning_language_controller.dart';
import '../application/vocabulary_providers.dart';
import '../domain/localized_meaning.dart';
import '../domain/vocabulary_word.dart';
import 'widgets/localized_meaning_block.dart';
import 'widgets/word_card.dart';

/// Browsable and searchable list of the curated starter vocabulary.
///
/// Layout priority:
/// 1. Search field at the top.
/// 2. Compact matching word results (or ranked spelling suggestions) directly
///    below the search field.
/// 3. Selected word definition/description panel anchored underneath the
///    results list so descriptions never push other matches above the fold.
class VocabularyListScreen extends ConsumerStatefulWidget {
  const VocabularyListScreen({super.key});

  @override
  ConsumerState<VocabularyListScreen> createState() =>
      _VocabularyListScreenState();
}

class _VocabularyListScreenState extends ConsumerState<VocabularyListScreen> {
  late final TextEditingController _searchController;
  String? _selectedWordId;
  LearningLevel? _levelFilter;
  bool _initializedFilter = false;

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
    setState(() => _selectedWordId = null);
    ref.read(vocabularySearchQueryProvider.notifier).clear();
  }

  void _setLevelFilter(LearningLevel? level) {
    setState(() {
      _levelFilter = level;
      _selectedWordId = null;
    });
  }

  VocabularyWord? _resolveSelectedWord(List<VocabularyWord> words) {
    if (words.isEmpty) return null;
    if (_selectedWordId != null) {
      for (final word in words) {
        if (word.id == _selectedWordId) return word;
      }
    }
    return words.first;
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(vocabularySearchQueryProvider);
    final levelState = ref.watch(learningLevelProvider);
    if (!_initializedFilter) {
      _initializedFilter = true;
      _levelFilter = levelState.hasExplicitSelection ? levelState.level : null;
    }

    // React immediately when the learner changes their saved learning level in
    // Preferences without requiring an app restart.
    ref.listen<LearningLevelState>(learningLevelProvider, (previous, next) {
      if (previous?.level != next.level ||
          previous?.hasExplicitSelection != next.hasExplicitSelection) {
        setState(() {
          _levelFilter = next.hasExplicitSelection ? next.level : null;
          _selectedWordId = null;
        });
      }
    });

    final resultsAsync = ref.watch(vocabularySearchResultsProvider);
    final suggestionsAsync = ref.watch(vocabularySearchSuggestionsProvider);
    final dailySession = ref.watch(dailySessionProvider).asData?.value;
    final meaningLanguage = ref.watch(meaningLanguageProvider);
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
                    onChanged: (value) {
                      setState(() => _selectedWordId = null);
                      ref
                          .read(vocabularySearchQueryProvider.notifier)
                          .update(value);
                    },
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
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _LevelFilterChip(
                          label: 'All',
                          selected: _levelFilter == null,
                          onSelected: () => _setLevelFilter(null),
                        ),
                        for (final level in LearningLevel.values) ...[
                          const SizedBox(width: AppSpacing.xs + 2),
                          _LevelFilterChip(
                            label: level.label,
                            selected: _levelFilter == level,
                            onSelected: () => _setLevelFilter(level),
                          ),
                        ],
                      ],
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
                data: (allMatchingWords) {
                  final words = _levelFilter == null
                      ? allMatchingWords
                      : allMatchingWords
                            .where(
                              (w) =>
                                  w.difficulty == _levelFilter!.wordDifficulty,
                            )
                            .toList(growable: false);

                  if (words.isEmpty) {
                    if (allMatchingWords.isNotEmpty && _levelFilter != null) {
                      return Center(
                        child: SingleChildScrollView(
                          child: AppEmptyView(
                            icon: Icons.filter_list_off_rounded,
                            title: 'No ${_levelFilter!.label} matches',
                            message:
                                'Found ${allMatchingWords.length} match${allMatchingWords.length == 1 ? '' : 'es'} in other levels for “${query.trim()}”.',
                            actionLabel: 'Show all levels',
                            onAction: () => _setLevelFilter(null),
                          ),
                        ),
                      );
                    }
                    final suggestions =
                        suggestionsAsync.asData?.value ?? const [];
                    if (suggestions.isNotEmpty) {
                      return _SuggestionsView(
                        query: query.trim(),
                        suggestions: suggestions,
                        onOpenWord: (word) =>
                            context.push(AppRoutes.wordDetailPath(word.id)),
                        onClear: _clearSearch,
                      );
                    }
                    return Center(
                      child: SingleChildScrollView(
                        child: AppEmptyView(
                          icon: Icons.search_off_rounded,
                          title: 'No matching words',
                          message:
                              'No entries matched “${query.trim()}”. Try a different word or meaning.',
                          actionLabel: 'Clear search',
                          onAction: _clearSearch,
                        ),
                      ),
                    );
                  }

                  final selectedWord = _resolveSelectedWord(words);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.pageHorizontal,
                            AppSpacing.sm,
                            AppSpacing.pageHorizontal,
                            AppSpacing.md,
                          ),
                          itemCount: words.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.xs + 2),
                          itemBuilder: (context, index) {
                            final word = words[index];
                            final isSelected = selectedWord?.id == word.id;
                            final isCompleted =
                                dailySession?.isWordCompleted(word.id) ?? false;
                            return WordCard(
                              word: word,
                              isSelected: isSelected,
                              isCompleted: isCompleted,
                              showDefinition: false,
                              onTap: () =>
                                  setState(() => _selectedWordId = word.id),
                            );
                          },
                        ),
                      ),
                      if (selectedWord != null)
                        _SelectedWordDetailPanel(
                          word: selectedWord,
                          meaningLanguage: meaningLanguage,
                          onOpenDetails: () => context.push(
                            AppRoutes.wordDetailPath(selectedWord.id),
                          ),
                        ),
                    ],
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

class _LevelFilterChip extends StatelessWidget {
  const _LevelFilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: AppColors.primaryTint,
      backgroundColor: AppColors.surface,
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: selected ? AppColors.primary : AppColors.textPrimary,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
    );
  }
}

class _SelectedWordDetailPanel extends StatelessWidget {
  const _SelectedWordDetailPanel({
    required this.word,
    required this.meaningLanguage,
    required this.onOpenDetails,
  });

  final VocabularyWord word;
  final MeaningLanguage meaningLanguage;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const Key('selected_word_detail_panel'),
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.sm + 4,
        AppSpacing.pageHorizontal,
        AppSpacing.sm + 4,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 164),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Definition · ${word.partOfSpeech}',
                      style: textTheme.labelMedium?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onOpenDetails,
                    child: const Text('View details'),
                  ),
                ],
              ),
              Text(word.definition, style: textTheme.bodyMedium),
              LocalizedMeaningBlock(
                word: word,
                language: meaningLanguage,
                compact: true,
              ),
              if (word.examples.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs + 2),
                Text(
                  word.examples.first,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionsView extends StatelessWidget {
  const _SuggestionsView({
    required this.query,
    required this.suggestions,
    required this.onOpenWord,
    required this.onClear,
  });

  final String query;
  final List<VocabularyWord> suggestions;
  final ValueChanged<VocabularyWord> onOpenWord;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final top = suggestions.first;
    final alternatives = suggestions.skip(1).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.md,
        AppSpacing.pageHorizontal,
        AppSpacing.xl,
      ),
      children: [
        Text(
          'No direct matches for “$query”.',
          style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        LexivoraCard(
          onTap: () => onOpenWord(top),
          padding: const EdgeInsets.all(AppSpacing.md),
          backgroundColor: AppColors.primaryTint,
          borderColor: AppColors.primary,
          semanticLabel: 'Did you mean ${top.word}? Tap to open definition.',
          child: Row(
            children: [
              const Icon(
                Icons.auto_fix_high_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Did you mean ${top.word}?',
                      style: textTheme.titleSmall?.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      top.definition,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
            ],
          ),
        ),
        if (alternatives.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Other close matches', style: textTheme.labelMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final option in alternatives)
                ActionChip(
                  label: Text(option.word),
                  onPressed: () => onOpenWord(option),
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.border),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillBorder,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: onClear,
            child: const Text('Clear search'),
          ),
        ),
      ],
    );
  }
}
