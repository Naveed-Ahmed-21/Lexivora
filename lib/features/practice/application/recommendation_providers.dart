import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_key.dart';
import '../../../shared/providers/app_providers.dart';
import '../../speaking/application/speaking_providers.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../../vocabulary/domain/daily_session.dart';
import '../domain/learning_recommendations.dart';
import '../domain/progress_analytics.dart';
import '../domain/vocabulary_mastery.dart';
import 'quiz_providers.dart';
import 'review_providers.dart';

/// Live vocabulary mastery breakdown derived strictly from persisted review
/// records and the published vocabulary catalog.
final vocabularyMasterySummaryProvider =
    FutureProvider<VocabularyMasterySummary>((ref) async {
      final words = await ref.watch(allPublishedWordsProvider.future);
      final records = await ref.watch(reviewRecordsProvider.future);
      final scheduler = ref.watch(spacedRepetitionSchedulerProvider);
      final now = ref.watch(clockProvider)();

      return VocabularyMasteryClassifier.summarize(
        words: words,
        records: records,
        now: now,
        scheduler: scheduler,
      );
    });

/// Selected time range for the Progress dashboard analytics card.
class AnalyticsRangeNotifier extends Notifier<AnalyticsRange> {
  @override
  AnalyticsRange build() => AnalyticsRange.sevenDays;

  void select(AnalyticsRange range) {
    state = range;
  }
}

final analyticsRangeProvider =
    NotifierProvider<AnalyticsRangeNotifier, AnalyticsRange>(
      AnalyticsRangeNotifier.new,
    );

/// Computes real windowed analytics for the selected [analyticsRangeProvider].
final windowedAnalyticsProvider = FutureProvider<WindowedAnalyticsSnapshot>((
  ref,
) async {
  final range = ref.watch(analyticsRangeProvider);
  final quizAttempts = await ref.watch(quizAttemptsProvider.future);
  final speakingAttempts = await ref.watch(speakingAttemptsProvider.future);
  final now = ref.watch(clockProvider)();

  return ProgressAnalyticsCalculator.compute(
    range: range,
    now: now,
    quizAttempts: quizAttempts,
    speakingAttempts: speakingAttempts,
  );
});

/// Persists dismissed recommendation IDs locally for today only (so dismissed
/// tips naturally resurface only when relevant on a future calendar day).
class DismissedRecommendationsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final prefs = ref.watch(preferencesServiceProvider);
    final raw = prefs.getDismissedRecommendationsJson();
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const {};
      final todayKey = DateKey.fromLocalDate(ref.read(clockProvider)());
      final active = <String>{};
      for (final item in decoded) {
        if (item is String && item.endsWith('_$todayKey')) {
          active.add(item);
        }
      }
      return Set<String>.unmodifiable(active);
    } on FormatException {
      return const {};
    }
  }

  Future<void> dismiss(String recommendationId) async {
    final updated = Set<String>.from(state)..add(recommendationId);
    state = Set<String>.unmodifiable(updated);
    final prefs = ref.read(preferencesServiceProvider);
    await prefs.saveDismissedRecommendationsJson(
      jsonEncode(updated.toList()..sort()),
    );
  }
}

final dismissedRecommendationsProvider =
    NotifierProvider<DismissedRecommendationsNotifier, Set<String>>(
      DismissedRecommendationsNotifier.new,
    );

/// Generates up to 3 explainable, deterministic offline recommendations from
/// real local learning records.
final learningRecommendationsProvider = Provider<List<LearningRecommendation>>((
  ref,
) {
  final now = ref.watch(clockProvider)();
  final dailySession = ref.watch(dailySessionProvider).asData?.value;
  final reviewSummary = ref.watch(reviewQueueSummaryProvider).asData?.value;
  final reviewRecords =
      ref.watch(reviewRecordsProvider).asData?.value ?? const {};
  final quizAttempts =
      ref.watch(quizAttemptsProvider).asData?.value ?? const [];
  final speakingAttempts =
      ref.watch(speakingAttemptsProvider).asData?.value ?? const [];
  final dismissedIds = ref.watch(dismissedRecommendationsProvider);

  if (reviewSummary == null) {
    return const [];
  }

  return LearningRecommendationEngine.generate(
    now: now,
    todayLearnedCount: dailySession?.completedCount ?? 0,
    dailyTarget: dailySession?.totalCount ?? DailySession.targetWordCount,
    reviewSummary: reviewSummary,
    reviewRecords: reviewRecords,
    quizAttempts: quizAttempts,
    speakingAttempts: speakingAttempts,
    dismissedIds: dismissedIds,
  );
});
