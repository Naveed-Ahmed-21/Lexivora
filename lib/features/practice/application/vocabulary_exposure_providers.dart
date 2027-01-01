import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../shared/providers/app_providers.dart';
import '../data/local_vocabulary_exposure_repository.dart';
import '../domain/review_record.dart';
import '../domain/vocabulary_exposure.dart';
import 'review_providers.dart';

/// Provides the local FIFO-serialized vocabulary exposure repository.
final vocabularyExposureRepositoryProvider =
    Provider<LocalVocabularyExposureRepository>((ref) {
      final prefs = ref.watch(preferencesServiceProvider);
      return LocalVocabularyExposureRepository(preferencesService: prefs);
    });

/// Synchronous-read, asynchronously persisted centralized exposure tracker.
///
/// Reading exposure synchronously in [build] allows quiz, matching, sentence
/// completion, and speaking session starters to rotate immediately without
/// breaking synchronous API signatures.
class VocabularyExposureNotifier
    extends Notifier<Map<String, VocabularyExposureRecord>> {
  bool _storageCorrupt = false;

  @override
  Map<String, VocabularyExposureRecord> build() {
    _storageCorrupt = false;
    final repo = ref.watch(vocabularyExposureRepositoryProvider);
    try {
      return repo.readRecordsSync();
    } on StorageFailure {
      // Never wipe corrupt stored payloads; fall back safely in memory so
      // learners can still practice without crashing.
      _storageCorrupt = true;
      return const {};
    }
  }

  /// Records that [itemIds] were served at session start. Updates in-memory
  /// state immediately so back-to-back sessions rotate right away, then
  /// persists asynchronously through the FIFO-serialized repository.
  void recordSessionStarted({
    required Iterable<String> itemIds,
    required ExposureActivityType activityType,
    required DateTime now,
    String? sessionId,
  }) {
    final ids = itemIds.where((id) => id.trim().isNotEmpty).toList();
    if (ids.isEmpty) return;

    state = VocabularyExposurePolicy.applyExposures(
      current: state,
      itemIds: ids,
      activityType: activityType,
      now: now,
      sessionId: sessionId,
      markCompleted: false,
    );

    if (_storageCorrupt) return;

    final repo = ref.read(vocabularyExposureRepositoryProvider);
    unawaited(
      repo
          .recordExposures(
            itemIds: ids,
            activityType: activityType,
            now: now,
            sessionId: sessionId,
            markCompleted: false,
          )
          .catchError((_) => state),
    );
  }

  /// Marks [itemIds] as completed for [sessionId] without double-counting
  /// exposures already recorded at session start.
  void recordSessionCompleted({
    required Iterable<String> itemIds,
    required ExposureActivityType activityType,
    required DateTime now,
    String? sessionId,
    ExposureOutcome? outcome,
  }) {
    final ids = itemIds.where((id) => id.trim().isNotEmpty).toList();
    if (ids.isEmpty) return;

    state = VocabularyExposurePolicy.applyExposures(
      current: state,
      itemIds: ids,
      activityType: activityType,
      now: now,
      sessionId: sessionId,
      markCompleted: true,
      outcome: outcome,
    );

    if (_storageCorrupt) return;

    final repo = ref.read(vocabularyExposureRepositoryProvider);
    unawaited(
      repo
          .recordExposures(
            itemIds: ids,
            activityType: activityType,
            now: now,
            sessionId: sessionId,
            markCompleted: true,
            outcome: outcome,
          )
          .catchError((_) => state),
    );
  }

  /// Returns currently due or overdue spaced-repetition word IDs without
  /// blocking synchronous callers.
  Set<String> readDueOrOverdueWordIds() {
    final records = ref.read(reviewRecordsProvider).asData?.value;
    if (records == null || records.isEmpty) return const {};

    final scheduler = ref.read(spacedRepetitionSchedulerProvider);
    final now = ref.read(clockProvider)();
    final dueIds = <String>{};

    for (final entry in records.entries) {
      final dueState = scheduler.classify(record: entry.value, now: now);
      if (dueState == ReviewDueState.due ||
          dueState == ReviewDueState.overdue) {
        dueIds.add(entry.key);
      }
    }
    return Set<String>.unmodifiable(dueIds);
  }
}

final vocabularyExposureProvider =
    NotifierProvider<
      VocabularyExposureNotifier,
      Map<String, VocabularyExposureRecord>
    >(VocabularyExposureNotifier.new);
