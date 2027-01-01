import '../../../core/utils/date_key.dart';
import '../../speaking/domain/speaking_models.dart';
import '../../vocabulary/domain/vocabulary_word.dart';

/// Activity categories tracked by the centralized vocabulary exposure engine.
enum ExposureActivityType {
  dailyVocabulary('daily_vocabulary'),
  flashcards('flashcards'),
  mcq('mcq'),
  matching('matching'),
  sentenceCompletion('sentence_completion'),
  wordPronunciation('word_pronunciation'),
  sentenceSpeaking('sentence_speaking'),
  conversation('conversation');

  const ExposureActivityType(this.key);

  final String key;

  static ExposureActivityType? tryFromKey(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final value in ExposureActivityType.values) {
      if (value.key == normalized) return value;
    }
    return null;
  }
}

/// Outcome of the latest tracked attempt for an item.
enum ExposureOutcome {
  served('served'),
  correct('correct'),
  incorrect('incorrect');

  const ExposureOutcome(this.key);

  final String key;

  static ExposureOutcome fromKey(String? raw) {
    if (raw == null) return ExposureOutcome.served;
    final normalized = raw.trim().toLowerCase();
    for (final value in ExposureOutcome.values) {
      if (value.key == normalized) return value;
    }
    return ExposureOutcome.served;
  }
}

/// Persisted exposure metadata for a single `(itemId, activityType)` pair.
class VocabularyExposureRecord {
  const VocabularyExposureRecord({
    required this.itemId,
    required this.activityType,
    required this.lastExposedAt,
    required this.recentExposureCount,
    this.lastSessionId,
    this.lastCompletedAt,
    this.lastOutcome = ExposureOutcome.served,
  });

  final String itemId;
  final ExposureActivityType activityType;
  final DateTime lastExposedAt;
  final int recentExposureCount;
  final String? lastSessionId;
  final DateTime? lastCompletedAt;
  final ExposureOutcome lastOutcome;

  /// Stable map key unique per `(itemId, activityType)`.
  String get compositeKey => keyFor(itemId, activityType);

  static String keyFor(String itemId, ExposureActivityType activityType) =>
      '${activityType.key}::$itemId';

  VocabularyExposureRecord copyWith({
    DateTime? lastExposedAt,
    int? recentExposureCount,
    String? lastSessionId,
    DateTime? lastCompletedAt,
    ExposureOutcome? lastOutcome,
  }) {
    return VocabularyExposureRecord(
      itemId: itemId,
      activityType: activityType,
      lastExposedAt: lastExposedAt ?? this.lastExposedAt,
      recentExposureCount: recentExposureCount ?? this.recentExposureCount,
      lastSessionId: lastSessionId ?? this.lastSessionId,
      lastCompletedAt: lastCompletedAt ?? this.lastCompletedAt,
      lastOutcome: lastOutcome ?? this.lastOutcome,
    );
  }

  Map<String, Object?> toMap() => {
    'itemId': itemId,
    'activityType': activityType.key,
    'lastExposedAt': lastExposedAt.toIso8601String(),
    'recentExposureCount': recentExposureCount,
    'lastSessionId': lastSessionId,
    'lastCompletedAt': lastCompletedAt?.toIso8601String(),
    'lastOutcome': lastOutcome.key,
  };

  /// Strictly parses a persisted map, returning `null` for malformed records.
  static VocabularyExposureRecord? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawItemId = raw['itemId'];
    if (rawItemId is! String || rawItemId.trim().isEmpty) return null;

    final rawActivity = raw['activityType'];
    if (rawActivity is! String) return null;
    final activityType = ExposureActivityType.tryFromKey(rawActivity);
    if (activityType == null) return null;

    final rawExposed = raw['lastExposedAt'];
    if (rawExposed is! String) return null;
    final lastExposedAt = DateTime.tryParse(rawExposed)?.toLocal();
    if (lastExposedAt == null) return null;

    final rawCount = raw['recentExposureCount'];
    if (rawCount is! int || rawCount < 1) return null;

    final rawSessionId = raw['lastSessionId'];
    final lastSessionId =
        rawSessionId is String && rawSessionId.trim().isNotEmpty
        ? rawSessionId.trim()
        : null;

    DateTime? lastCompletedAt;
    final rawCompleted = raw['lastCompletedAt'];
    if (rawCompleted != null) {
      if (rawCompleted is! String) return null;
      lastCompletedAt = DateTime.tryParse(rawCompleted)?.toLocal();
      if (lastCompletedAt == null) return null;
    }

    final rawOutcome = raw['lastOutcome'];
    final lastOutcome = rawOutcome is String
        ? ExposureOutcome.fromKey(rawOutcome)
        : ExposureOutcome.served;

    return VocabularyExposureRecord(
      itemId: rawItemId.trim(),
      activityType: activityType,
      lastExposedAt: lastExposedAt,
      recentExposureCount: rawCount,
      lastSessionId: lastSessionId,
      lastCompletedAt: lastCompletedAt,
      lastOutcome: lastOutcome,
    );
  }
}

/// Pure Dart centralized vocabulary-rotation policy.
///
/// Ranking order (never permanently excludes practiced words or due SR items):
/// 1. Matching target difficulty level first (preserves level personalization).
/// 2. Optional spaced-repetition due/overdue items are prioritized ahead of
///    non-due items inside the same difficulty tier.
/// 3. Freshness tier relative to [now]:
///    - Tier 0: never exposed OR outside both same- and cross-activity cooldowns.
///    - Tier 1: recently exposed only in a *different* activity.
///    - Tier 2: recently exposed in the *same* activity (still reused cleanly
///      when fresher candidates are exhausted).
/// 4. Oldest `lastExposedAt` first (LRU across cooled-down or exhausted items).
/// 5. Lowest rolling 7-day `recentExposureCount` first.
/// 6. Deterministic seeded hash tie-breaker on `(seedKey, itemId)`.
class VocabularyExposurePolicy {
  const VocabularyExposurePolicy._();

  /// Cooldown before repeating the same word in the same activity.
  static const Duration defaultSameActivityCooldown = Duration(hours: 24);

  /// Cooldown before repeating the same word across different activities.
  static const Duration defaultCrossActivityCooldown = Duration(hours: 6);

  /// Cooldown for the curated conversation/structured prompt libraries.
  static const Duration conversationCooldown = Duration(hours: 48);

  /// Shorter spacing before an incorrectly answered item becomes eligible for
  /// revision (still prevents immediate repetition in the same or back-to-back
  /// session).
  static const Duration incorrectRevisionCooldown = Duration(hours: 2);

  /// Rolling window after which `recentExposureCount` resets to 1.
  static const Duration recentWindow = Duration(days: 7);

  /// Ranks [words] for [activityType] while guaranteeing zero duplicate IDs.
  static List<VocabularyWord> rankWords({
    required List<VocabularyWord> words,
    required ExposureActivityType activityType,
    required String seedKey,
    WordDifficulty? preferredDifficulty,
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Set<String> dueWordIds = const {},
    Duration sameActivityCooldown = defaultSameActivityCooldown,
    Duration crossActivityCooldown = defaultCrossActivityCooldown,
  }) {
    if (words.isEmpty) return const [];

    final byId = <String, VocabularyWord>{};
    for (final word in words) {
      if (word.id.trim().isNotEmpty) {
        byId.putIfAbsent(word.id, () => word);
      }
    }
    final unique = byId.values.toList();
    if (exposureRecords.isEmpty) {
      return _legacySeededOrder(
        unique,
        seedKey: seedKey,
        preferredDifficulty: preferredDifficulty,
        dueWordIds: dueWordIds,
      );
    }

    final referenceTime = (now ?? DateTime.now()).toLocal();
    final statsByItem = _aggregateByItem(
      exposureRecords,
      activityType: activityType,
      referenceTime: referenceTime,
    );

    final decorated = unique.map((word) {
      final stats = statsByItem[word.id];
      final levelRank = preferredDifficulty == null
          ? 0
          : (word.difficulty == preferredDifficulty ? 0 : 1);
      final dueRank = dueWordIds.isEmpty
          ? 0
          : (dueWordIds.contains(word.id) ? 0 : 1);
      final freshnessTier = _freshnessTier(
        stats: stats,
        referenceTime: referenceTime,
        sameActivityCooldown: sameActivityCooldown,
        crossActivityCooldown: crossActivityCooldown,
      );
      final tieBreak = DateKey.stableHash('${seedKey}_${word.id}');

      return _RankedItem<VocabularyWord>(
        item: word,
        id: word.id,
        levelRank: levelRank,
        dueRank: dueRank,
        freshnessTier: freshnessTier,
        lastExposedAt: stats?.lastAnyExposedAt,
        recentCount: stats?.recentTotalCount ?? 0,
        tieBreak: tieBreak,
      );
    }).toList();

    decorated.sort(_compareRanked);
    return List<VocabularyWord>.unmodifiable(decorated.map((d) => d.item));
  }

  /// Ranks speaking conversation prompts cleanly using the same exposure rules.
  static List<SpeakingExercise> rankConversationPrompts({
    required List<SpeakingExercise> prompts,
    required String seedKey,
    dynamic preferredLevel,
    Map<String, VocabularyExposureRecord> exposureRecords = const {},
    DateTime? now,
    Duration sameActivityCooldown = conversationCooldown,
    Duration crossActivityCooldown = defaultCrossActivityCooldown,
  }) {
    if (prompts.isEmpty) return const [];

    final byId = <String, SpeakingExercise>{};
    for (final prompt in prompts) {
      if (prompt.id.trim().isNotEmpty) {
        byId.putIfAbsent(prompt.id, () => prompt);
      }
    }
    final unique = byId.values.toList();
    final referenceTime = (now ?? DateTime.now()).toLocal();
    final statsByItem = _aggregateByItem(
      exposureRecords,
      activityType: ExposureActivityType.conversation,
      referenceTime: referenceTime,
    );

    final decorated = unique.map((prompt) {
      final stats = statsByItem[prompt.id];
      final levelRank = preferredLevel == null
          ? 0
          : (prompt.difficulty == preferredLevel ? 0 : 1);
      final freshnessTier = _freshnessTier(
        stats: stats,
        referenceTime: referenceTime,
        sameActivityCooldown: sameActivityCooldown,
        crossActivityCooldown: crossActivityCooldown,
      );
      final tieBreak = DateKey.stableHash('${seedKey}_${prompt.id}');

      return _RankedItem<SpeakingExercise>(
        item: prompt,
        id: prompt.id,
        levelRank: levelRank,
        dueRank: 0,
        freshnessTier: freshnessTier,
        lastExposedAt: stats?.lastAnyExposedAt,
        recentCount: stats?.recentTotalCount ?? 0,
        tieBreak: tieBreak,
      );
    }).toList();

    decorated.sort(_compareConversationRanked);
    return List<SpeakingExercise>.unmodifiable(decorated.map((d) => d.item));
  }

  /// Returns an updated exposure map recording [itemIds] for [activityType].
  static Map<String, VocabularyExposureRecord> applyExposures({
    required Map<String, VocabularyExposureRecord> current,
    required Iterable<String> itemIds,
    required ExposureActivityType activityType,
    required DateTime now,
    String? sessionId,
    bool markCompleted = false,
    ExposureOutcome? outcome,
  }) {
    final localNow = now.toLocal();
    final next = Map<String, VocabularyExposureRecord>.from(current);
    final seen = <String>{};

    for (final rawId in itemIds) {
      final itemId = rawId.trim();
      if (itemId.isEmpty || !seen.add(itemId)) continue;

      final key = VocabularyExposureRecord.keyFor(itemId, activityType);
      final existing = next[key];
      if (existing == null) {
        next[key] = VocabularyExposureRecord(
          itemId: itemId,
          activityType: activityType,
          lastExposedAt: localNow,
          recentExposureCount: 1,
          lastSessionId: sessionId,
          lastCompletedAt: markCompleted ? localNow : null,
          lastOutcome: outcome ?? ExposureOutcome.served,
        );
        continue;
      }

      // If this call marks completion for the exact same session, do not
      // double-increment recentExposureCount.
      final sameSession =
          sessionId != null &&
          sessionId.isNotEmpty &&
          existing.lastSessionId == sessionId;
      if (sameSession && markCompleted) {
        next[key] = existing.copyWith(
          lastCompletedAt: localNow,
          lastOutcome: outcome ?? existing.lastOutcome,
        );
        continue;
      }
      if (sameSession) {
        continue;
      }

      final windowExpired =
          localNow.difference(existing.lastExposedAt) > recentWindow;
      final nextCount = windowExpired ? 1 : existing.recentExposureCount + 1;

      next[key] = VocabularyExposureRecord(
        itemId: itemId,
        activityType: activityType,
        lastExposedAt: localNow,
        recentExposureCount: nextCount,
        lastSessionId: sessionId ?? existing.lastSessionId,
        lastCompletedAt: markCompleted ? localNow : existing.lastCompletedAt,
        lastOutcome: outcome ?? existing.lastOutcome,
      );
    }

    return Map<String, VocabularyExposureRecord>.unmodifiable(next);
  }

  static List<VocabularyWord> _legacySeededOrder(
    List<VocabularyWord> unique, {
    required String seedKey,
    WordDifficulty? preferredDifficulty,
    Set<String> dueWordIds = const {},
  }) {
    final decorated = unique.map((word) {
      final levelRank = preferredDifficulty == null
          ? 0
          : (word.difficulty == preferredDifficulty ? 0 : 1);
      final dueRank = dueWordIds.isEmpty
          ? 0
          : (dueWordIds.contains(word.id) ? 0 : 1);
      return _RankedItem<VocabularyWord>(
        item: word,
        id: word.id,
        levelRank: levelRank,
        dueRank: dueRank,
        freshnessTier: 0,
        lastExposedAt: null,
        recentCount: 0,
        tieBreak: DateKey.stableHash('${seedKey}_${word.id}'),
      );
    }).toList();

    decorated.sort(_compareRanked);
    return List<VocabularyWord>.unmodifiable(decorated.map((d) => d.item));
  }

  static Map<String, _AggregatedExposure> _aggregateByItem(
    Map<String, VocabularyExposureRecord> records, {
    required ExposureActivityType activityType,
    required DateTime referenceTime,
  }) {
    final map = <String, _AggregatedExposure>{};

    for (final record in records.values) {
      final prev = map[record.itemId];
      final isSameActivity = record.activityType == activityType;
      final withinWindow =
          referenceTime.difference(record.lastExposedAt) <= recentWindow;
      final countContribution = withinWindow ? record.recentExposureCount : 0;

      if (prev == null) {
        map[record.itemId] = _AggregatedExposure(
          lastSameActivityAt: isSameActivity ? record.lastExposedAt : null,
          lastSameActivityOutcome: isSameActivity ? record.lastOutcome : null,
          lastAnyExposedAt: record.lastExposedAt,
          recentTotalCount: countContribution,
        );
      } else {
        final shouldReplaceSame =
            isSameActivity &&
            (prev.lastSameActivityAt == null ||
                record.lastExposedAt.isAfter(prev.lastSameActivityAt!));
        final nextSame = shouldReplaceSame
            ? record.lastExposedAt
            : prev.lastSameActivityAt;
        final nextSameOutcome = shouldReplaceSame
            ? record.lastOutcome
            : prev.lastSameActivityOutcome;
        final nextAny =
            prev.lastAnyExposedAt == null ||
                record.lastExposedAt.isAfter(prev.lastAnyExposedAt!)
            ? record.lastExposedAt
            : prev.lastAnyExposedAt;
        map[record.itemId] = _AggregatedExposure(
          lastSameActivityAt: nextSame,
          lastSameActivityOutcome: nextSameOutcome,
          lastAnyExposedAt: nextAny,
          recentTotalCount: prev.recentTotalCount + countContribution,
        );
      }
    }

    return map;
  }

  /// Freshness tier (lower is picked sooner):
  /// - `0`: never exposed (truly fresh).
  /// - `1`: previously missed (`incorrect`) and past [incorrectRevisionCooldown].
  /// - `2`: previously exposed/completed and outside both cooldowns (LRU).
  /// - `3`: recently exposed only in a *different* activity.
  /// - `4`: recently completed/served in the *same* activity, or missed within
  ///        [incorrectRevisionCooldown] (never repeated immediately).
  static int _freshnessTier({
    required _AggregatedExposure? stats,
    required DateTime referenceTime,
    required Duration sameActivityCooldown,
    required Duration crossActivityCooldown,
  }) {
    if (stats == null || stats.lastAnyExposedAt == null) return 0;

    final lastSame = stats.lastSameActivityAt;
    if (lastSame != null) {
      final sameAge = referenceTime.difference(lastSame);
      if (stats.lastSameActivityOutcome == ExposureOutcome.incorrect) {
        if (sameAge >= Duration.zero && sameAge < incorrectRevisionCooldown) {
          return 4;
        }
        return 1;
      }
      if (sameAge >= Duration.zero && sameAge < sameActivityCooldown) {
        return 4;
      }
    }

    final anyAge = referenceTime.difference(stats.lastAnyExposedAt!);
    if (anyAge >= Duration.zero && anyAge < crossActivityCooldown) {
      return 3;
    }

    return 2;
  }

  static int _compareConversationRanked<T>(_RankedItem<T> a, _RankedItem<T> b) {
    // Rotate unseen/revision-due/cooled-down prompts ahead of recently served
    // prompts across consecutive sessions while preferring target level.
    final byFreshness = a.freshnessTier.compareTo(b.freshnessTier);
    if (byFreshness != 0) return byFreshness;

    final byLevel = a.levelRank.compareTo(b.levelRank);
    if (byLevel != 0) return byLevel;

    if (a.freshnessTier > 0) {
      if (a.lastExposedAt != null && b.lastExposedAt != null) {
        final byAge = a.lastExposedAt!.compareTo(b.lastExposedAt!);
        if (byAge != 0) return byAge;
      }
      final byCount = a.recentCount.compareTo(b.recentCount);
      if (byCount != 0) return byCount;
    }

    final byTie = a.tieBreak.compareTo(b.tieBreak);
    if (byTie != 0) return byTie;

    return a.id.compareTo(b.id);
  }

  static int _compareRanked<T>(_RankedItem<T> a, _RankedItem<T> b) {
    final byLevel = a.levelRank.compareTo(b.levelRank);
    if (byLevel != 0) return byLevel;

    final byDue = a.dueRank.compareTo(b.dueRank);
    if (byDue != 0) return byDue;

    final byFreshness = a.freshnessTier.compareTo(b.freshnessTier);
    if (byFreshness != 0) return byFreshness;

    // For previously exposed items (tiers 1..4), prefer least recently seen
    // first so older items rotate back fairly before newer ones.
    if (a.freshnessTier > 0) {
      if (a.lastExposedAt != null && b.lastExposedAt != null) {
        final byAge = a.lastExposedAt!.compareTo(b.lastExposedAt!);
        if (byAge != 0) return byAge;
      }
      final byCount = a.recentCount.compareTo(b.recentCount);
      if (byCount != 0) return byCount;
    }

    final byTie = a.tieBreak.compareTo(b.tieBreak);
    if (byTie != 0) return byTie;

    return a.id.compareTo(b.id);
  }
}

class _AggregatedExposure {
  const _AggregatedExposure({
    required this.lastSameActivityAt,
    required this.lastSameActivityOutcome,
    required this.lastAnyExposedAt,
    required this.recentTotalCount,
  });

  final DateTime? lastSameActivityAt;
  final ExposureOutcome? lastSameActivityOutcome;
  final DateTime? lastAnyExposedAt;
  final int recentTotalCount;
}

class _RankedItem<T> {
  const _RankedItem({
    required this.item,
    required this.id,
    required this.levelRank,
    required this.dueRank,
    required this.freshnessTier,
    required this.lastExposedAt,
    required this.recentCount,
    required this.tieBreak,
  });

  final T item;
  final String id;
  final int levelRank;
  final int dueRank;
  final int freshnessTier;
  final DateTime? lastExposedAt;
  final int recentCount;
  final int tieBreak;
}
