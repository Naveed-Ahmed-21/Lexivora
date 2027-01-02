import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/identity/app_identity.dart';
import '../../../core/identity/identity_providers.dart';
import '../../../core/services/preferences_service.dart';
import '../../../shared/providers/app_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_controller.dart';
import '../../onboarding/application/placement_controller.dart';
import '../../practice/application/achievement_providers.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../practice/application/quiz_providers.dart';
import '../../practice/application/review_providers.dart';
import '../../practice/application/streak_challenge_providers.dart';
import '../../practice/application/vocabulary_exposure_providers.dart';
import '../../speaking/application/accent_controller.dart';
import '../../speaking/application/speaking_providers.dart';
import '../../speaking/application/tts_voice_controller.dart';
import '../../vocabulary/application/meaning_language_controller.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../data/firestore_sync_repository.dart';
import '../data/local_snapshot_collector.dart';
import '../domain/sync_conflict_resolver.dart';
import '../domain/sync_models.dart';
import 'account_hydration_controller.dart';
import 'sync_providers.dart';

/// Lightweight state snapshot for background authenticated cloud sync.
class AutoSyncState {
  const AutoSyncState({
    this.isSyncing = false,
    this.hasPendingChanges = false,
    this.lastSyncedAt,
    this.lastError,
  });

  static const AutoSyncState idle = AutoSyncState();

  final bool isSyncing;
  final bool hasPendingChanges;
  final DateTime? lastSyncedAt;
  final String? lastError;

  AutoSyncState copyWith({
    bool? isSyncing,
    bool? hasPendingChanges,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return AutoSyncState(
      isSyncing: isSyncing ?? this.isSyncing,
      hasPendingChanges: hasPendingChanges ?? this.hasPendingChanges,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Automatically synchronises authenticated account progress and synced
/// settings to Firestore Spark without ever touching guest accounts.
///
/// Guarantees:
/// - Strictly UID-scoped (`users/{uid}/...`); guests are completely excluded.
/// - Never automatically merges unclaimed guest data into another account.
/// - Debounces rapid mutations (`3s`) to stay well within Firebase free quota.
/// - Merges deterministically via [SyncConflictResolver.merge] so simultaneous
///   changes on two devices never overwrite newer progress or duplicate rows.
/// - Preserves offline changes and retries automatically on resume or next edit.
/// - Clears timers and in-flight state immediately on logout or account switch.
class AutoSyncController extends Notifier<AutoSyncState> {
  static const Duration defaultDebounce = Duration(seconds: 3);

  Timer? _debounceTimer;
  int _syncGen = 0;
  String? _activeUid;
  String? _lastSyncedDigest;
  bool _inFlight = false;
  bool _pendingWhileInFlight = false;

  @override
  AutoSyncState build() {
    ref.onDispose(() {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _syncGen++;
    });

    final uid = ref.watch(currentAuthUserProvider.select((u) => u?.uid));
    final cloudRepo = ref.watch(cloudSyncRepositoryProvider);
    final hydration = ref.watch(accountHydrationProvider);

    if (uid != _activeUid) {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _syncGen++;
      _activeUid = uid;
      _lastSyncedDigest = null;
      _pendingWhileInFlight = false;
    }

    final canSync =
        uid != null &&
        cloudRepo is! UnconfiguredCloudSyncRepository &&
        hydration.status == HydrationStatus.ready &&
        hydration.uid == uid;

    if (!canSync) {
      return AutoSyncState.idle;
    }

    void onAsyncChange<T>(AsyncValue<T>? prev, AsyncValue<T> next) {
      // Skip initial loading -> data hydration transitions so signing in or
      // launching never schedules a bogus upload timer for unchanged data.
      if (prev is! AsyncData<T> || next is! AsyncData<T>) return;
      scheduleSync();
    }

    void onSyncChange<T>(T? prev, T next) {
      if (prev == next) return;
      scheduleSync();
    }

    // Watch all authenticated progress & settings providers matching the
    // deployed Firestore rules schema (notification prefs stay local-only
    // until updated firestore.rules are deployed).
    ref.listen(dailySessionProvider, onAsyncChange);
    ref.listen(reviewRecordsProvider, onAsyncChange);
    ref.listen(quizAttemptsProvider, onAsyncChange);
    ref.listen(speakingAttemptsProvider, onAsyncChange);
    ref.listen(vocabularyExposureProvider, onSyncChange);
    ref.listen(learningStreakProvider, onSyncChange);
    ref.listen(thirtyDayChallengeProvider, onSyncChange);
    ref.listen(weeklyChallengeProvider, onSyncChange);
    ref.listen(unlockedAchievementsProvider, onSyncChange);
    ref.listen(learningLevelProvider, onSyncChange);
    ref.listen(meaningLanguageProvider, onSyncChange);
    ref.listen(accentSelectionProvider, onAsyncChange);
    ref.listen(ttsVoiceSelectionProvider, onAsyncChange);
    ref.listen(onboardingControllerProvider, onSyncChange);
    ref.listen(savedPlacementRecordProvider, onSyncChange);

    // Avoid a redundant second Firestore read immediately after hydration
    // already verified local == remote; push only when local has unsynced
    // deltas (e.g. offline edits recorded before closing the app).
    if (!hydration.hasUnsyncedLocalDelta &&
        hydration.initialSyncedDigest != null) {
      _lastSyncedDigest = hydration.initialSyncedDigest;
    } else if (hydration.hasUnsyncedLocalDelta) {
      Future<void>.microtask(() {
        if (!ref.mounted || _activeUid != uid) return;
        unawaited(syncNow(skipIfClean: true));
      });
    }

    return const AutoSyncState();
  }

  /// Clears all timers, pending flags, and cached digests on sign-out.
  void resetForSignOut() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _syncGen++;
    _activeUid = null;
    _lastSyncedDigest = null;
    _pendingWhileInFlight = false;
    state = AutoSyncState.idle;
  }

  /// Schedules a debounced cloud merge-upload for the currently authenticated
  /// user. Safe no-op in guest mode or before hydration finishes.
  void scheduleSync({Duration delay = defaultDebounce}) {
    final uid = _activeUid;
    final cloudRepo = ref.read(cloudSyncRepositoryProvider);
    final hydration = ref.read(accountHydrationProvider);
    if (uid == null ||
        cloudRepo is UnconfiguredCloudSyncRepository ||
        hydration.status != HydrationStatus.ready ||
        hydration.uid != uid) {
      return;
    }

    state = state.copyWith(hasPendingChanges: true, clearError: true);
    _debounceTimer?.cancel();
    final scheduledGen = _syncGen;
    _debounceTimer = Timer(delay, () {
      _debounceTimer = null;
      if (!ref.mounted || scheduledGen != _syncGen) return;
      unawaited(syncNow());
    });
  }

  /// Flushes any pending debounced sync immediately (e.g. on app pause).
  Future<void> flushPendingSync() async {
    if (_debounceTimer != null) {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      await syncNow();
      return;
    }
    if (state.hasPendingChanges) {
      await syncNow();
    }
  }

  /// Retries sync when the app resumes if changes are pending.
  Future<void> syncOnResume() async {
    if (state.hasPendingChanges) {
      await syncNow();
    }
  }

  /// Performs a conflict-safe merge (`local` + `remote`) and writes strictly
  /// changed documents back under `users/{uid}/...`.
  Future<void> syncNow({bool skipIfClean = false}) async {
    final uid = ref.read(currentAuthUserProvider)?.uid;
    final rawPrefs = ref.read(rawSharedPreferencesProvider);
    final cloudRepo = ref.read(cloudSyncRepositoryProvider);
    final hydration = ref.read(accountHydrationProvider);

    if (uid == null ||
        rawPrefs == null ||
        cloudRepo is UnconfiguredCloudSyncRepository ||
        hydration.status != HydrationStatus.ready ||
        hydration.uid != uid) {
      return;
    }

    if (_inFlight) {
      _pendingWhileInFlight = true;
      return;
    }

    _inFlight = true;
    final gen = _syncGen;
    final userPrefs = SharedPreferencesService(
      rawPrefs,
      namespace: AppIdentity.authenticated(uid).namespacePrefix,
    );
    final collector = LocalSnapshotCollector(preferencesService: userPrefs);

    try {
      final local = await collector.collect();
      final localDigest = computeSnapshotDigest(local);
      if (skipIfClean &&
          _lastSyncedDigest == null &&
          !_hasMeaningfulData(local)) {
        _lastSyncedDigest = localDigest;
        return;
      }
      if (skipIfClean &&
          !state.hasPendingChanges &&
          localDigest == _lastSyncedDigest) {
        return;
      }

      if (ref.mounted && gen == _syncGen) {
        state = state.copyWith(isSyncing: true, clearError: true);
      }

      final remote = await cloudRepo.fetchRemoteSnapshot(uid);
      if (!ref.mounted ||
          gen != _syncGen ||
          ref.read(currentAuthUserProvider)?.uid != uid) {
        return;
      }

      final merged = SyncConflictResolver.merge(local: local, remote: remote);
      final writes = buildDiffWrites(remote: remote, merged: merged);

      if (writes.isNotEmpty) {
        await cloudRepo.writeBatch(uid, writes);
      }

      if (!ref.mounted ||
          gen != _syncGen ||
          ref.read(currentAuthUserProvider)?.uid != uid) {
        return;
      }

      final remoteDigest = computeSnapshotDigest(remote);
      final mergedDigest = computeSnapshotDigest(merged);
      if (mergedDigest != localDigest && remoteDigest != localDigest) {
        await collector.applyMergedLocally(merged);
        if (ref.mounted && gen == _syncGen) {
          ref.invalidate(preferencesServiceProvider);
        }
      }

      _lastSyncedDigest = mergedDigest;
      state = state.copyWith(
        isSyncing: false,
        hasPendingChanges: false,
        lastSyncedAt: ref.read(clockProvider)().toUtc(),
        clearError: true,
      );
    } catch (_) {
      if (ref.mounted && gen == _syncGen) {
        state = state.copyWith(
          isSyncing: false,
          hasPendingChanges: true,
          lastError:
              'Offline — changes are saved on this device and will sync later.',
        );
      }
    } finally {
      _inFlight = false;
      if (_pendingWhileInFlight) {
        _pendingWhileInFlight = false;
        if (ref.mounted && gen == _syncGen) {
          scheduleSync(delay: const Duration(milliseconds: 500));
        }
      }
    }
  }

  /// Computes a deterministic digest over all synced entity groups.
  static String computeSnapshotDigest(UserSyncSnapshot snapshot) {
    final map = <String, Object?>{
      'p': snapshot.preferences.toMap(),
      'd': {
        for (final k in snapshot.dailySessions.keys.toList()..sort())
          k: snapshot.dailySessions[k]!.toMap(),
      },
      'r': {
        for (final k in snapshot.reviewRecords.keys.toList()..sort())
          k: snapshot.reviewRecords[k]!.toMap(),
      },
      'q': [
        for (final a in [
          ...snapshot.quizAttempts,
        ]..sort((a, b) => a.attemptId.compareTo(b.attemptId)))
          a.toMap(),
      ],
      's': [
        for (final a in [
          ...snapshot.speakingAttempts,
        ]..sort((a, b) => a.attemptId.compareTo(b.attemptId)))
          a.toMap(),
      ],
      'e': {
        for (final k in snapshot.exposureRecords.keys.toList()..sort())
          k: snapshot.exposureRecords[k]!.toMap(),
      },
      'st': snapshot.streak.toMap(),
      'c30': snapshot.thirtyDayChallenge.toMap(),
      'cw': snapshot.weeklyChallenge?.toMap(),
      'a': {
        for (final k in snapshot.achievements.keys.toList()..sort())
          k: snapshot.achievements[k]!.toMap(),
      },
      'pl': snapshot.placementAssessment?.toMap(),
    };
    return jsonEncode(map);
  }

  /// Computes strictly the Firestore document writes that differ between
  /// [remote] and [merged], minimizing write quota usage.
  static List<SyncDocumentWrite> buildDiffWrites({
    required UserSyncSnapshot remote,
    required UserSyncSnapshot merged,
  }) {
    final writes = <SyncDocumentWrite>[];

    if (jsonEncode(merged.preferences.toMap()) !=
            jsonEncode(remote.preferences.toMap()) &&
        (merged.preferences.hasCompletedOnboarding ||
            merged.preferences.displayName.isNotEmpty ||
            merged.preferences.learningLevelKey != null ||
            merged.preferences.preferredAccentLocale != null ||
            merged.preferences.preferredTtsVoiceName != null ||
            merged.preferences.preferredMeaningLanguage != null)) {
      writes.add(
        SyncDocumentWrite(
          relativePath: 'preferences/current',
          data: merged.preferences.toMap(),
        ),
      );
    }

    for (final entry in merged.dailySessions.entries) {
      final prev = remote.dailySessions[entry.key];
      if (prev == null ||
          jsonEncode(entry.value.toMap()) != jsonEncode(prev.toMap())) {
        writes.add(
          SyncDocumentWrite(
            relativePath: 'dailySessions/${_safeDocId(entry.key)}',
            data: entry.value.toMap(),
          ),
        );
      }
    }

    for (final entry in merged.reviewRecords.entries) {
      final prev = remote.reviewRecords[entry.key];
      if (prev == null ||
          jsonEncode(entry.value.toMap()) != jsonEncode(prev.toMap())) {
        writes.add(
          SyncDocumentWrite(
            relativePath: 'wordProgress/${_safeDocId(entry.key)}',
            data: entry.value.toMap(),
          ),
        );
      }
    }

    final remoteQuizById = {
      for (final q in remote.quizAttempts) q.attemptId: jsonEncode(q.toMap()),
    };
    for (final q in merged.quizAttempts) {
      final encoded = jsonEncode(q.toMap());
      if (remoteQuizById[q.attemptId] != encoded) {
        writes.add(
          SyncDocumentWrite(
            relativePath: 'quizAttempts/${_safeDocId(q.attemptId)}',
            data: q.toMap(),
          ),
        );
      }
    }

    final remoteSpeakingById = {
      for (final s in remote.speakingAttempts)
        s.attemptId: jsonEncode(s.toMap()),
    };
    for (final s in merged.speakingAttempts) {
      final encoded = jsonEncode(s.toMap());
      if (remoteSpeakingById[s.attemptId] != encoded) {
        writes.add(
          SyncDocumentWrite(
            relativePath: 'speakingAttempts/${_safeDocId(s.attemptId)}',
            data: s.toMap(),
          ),
        );
      }
    }

    for (final entry in merged.exposureRecords.entries) {
      final prev = remote.exposureRecords[entry.key];
      if (prev == null ||
          jsonEncode(entry.value.toMap()) != jsonEncode(prev.toMap())) {
        writes.add(
          SyncDocumentWrite(
            relativePath: 'exposure/${_safeDocId(entry.key)}',
            data: entry.value.toMap(),
          ),
        );
      }
    }

    if ((merged.streak.qualifyingDateKeys.isNotEmpty ||
            merged.streak.bestStreak > 0) &&
        jsonEncode(merged.streak.toMap()) !=
            jsonEncode(remote.streak.toMap())) {
      writes.add(
        SyncDocumentWrite(
          relativePath: 'streak/current',
          data: merged.streak.toMap(),
        ),
      );
    }

    if ((merged.thirtyDayChallenge.completedDays.isNotEmpty ||
            merged.thirtyDayChallenge.startedDateKey != null) &&
        jsonEncode(merged.thirtyDayChallenge.toMap()) !=
            jsonEncode(remote.thirtyDayChallenge.toMap())) {
      writes.add(
        SyncDocumentWrite(
          relativePath: 'challengeProgress/thirty_day',
          data: merged.thirtyDayChallenge.toMap(),
        ),
      );
    }

    if (merged.weeklyChallenge != null &&
        jsonEncode(merged.weeklyChallenge!.toMap()) !=
            jsonEncode(remote.weeklyChallenge?.toMap())) {
      writes.add(
        SyncDocumentWrite(
          relativePath: 'challengeProgress/weekly',
          data: merged.weeklyChallenge!.toMap(),
        ),
      );
    }

    for (final entry in merged.achievements.entries) {
      final prev = remote.achievements[entry.key];
      if (prev == null ||
          jsonEncode(entry.value.toMap()) != jsonEncode(prev.toMap())) {
        writes.add(
          SyncDocumentWrite(
            relativePath: 'achievements/${_safeDocId(entry.key)}',
            data: entry.value.toMap(),
          ),
        );
      }
    }

    if (merged.placementAssessment != null &&
        jsonEncode(merged.placementAssessment!.toMap()) !=
            jsonEncode(remote.placementAssessment?.toMap())) {
      writes.add(
        SyncDocumentWrite(
          relativePath: 'placementAssessments/latest',
          data: merged.placementAssessment!.toMap(),
        ),
      );
      writes.add(
        SyncDocumentWrite(
          relativePath:
              'placementAssessments/${_safeDocId(merged.placementAssessment!.submissionId)}',
          data: merged.placementAssessment!.toMap(),
        ),
      );
    }

    return writes;
  }

  static bool _hasMeaningfulData(UserSyncSnapshot snapshot) {
    return snapshot.preferences.hasCompletedOnboarding ||
        snapshot.dailySessions.isNotEmpty ||
        snapshot.reviewRecords.isNotEmpty ||
        snapshot.quizAttempts.isNotEmpty ||
        snapshot.speakingAttempts.isNotEmpty ||
        snapshot.streak.qualifyingDateKeys.isNotEmpty ||
        snapshot.thirtyDayChallenge.completedDays.isNotEmpty ||
        snapshot.weeklyChallenge != null ||
        snapshot.achievements.isNotEmpty ||
        snapshot.placementAssessment != null;
  }

  static String _safeDocId(String raw) {
    return raw.trim().replaceAll('/', '_').replaceAll('..', '__');
  }
}

final autoSyncProvider = NotifierProvider<AutoSyncController, AutoSyncState>(
  AutoSyncController.new,
);
