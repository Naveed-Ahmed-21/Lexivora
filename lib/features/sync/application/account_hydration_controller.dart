import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/identity/app_identity.dart';
import '../../../core/identity/identity_providers.dart';
import '../../../core/services/preferences_service.dart';
import '../../../shared/providers/app_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../data/local_snapshot_collector.dart';
import '../domain/sync_conflict_resolver.dart';
import '../domain/sync_models.dart';
import 'auto_sync_controller.dart';
import 'sync_providers.dart';

/// Explicit hydration states separating auth resolution from cloud data
/// restoration so stale or misleading empty progress is never displayed.
enum HydrationStatus {
  /// No authenticated account requires cloud hydration (guest or auth entry).
  idle,

  /// Authentication state is still resolving.
  authLoading,

  /// Authenticated account's cloud records are being loaded and merged with
  /// that account's own UID-scoped local cache.
  dataLoading,

  /// Active identity's data is ready to display.
  ready,

  /// Cloud restoration failed; retry is available and no other identity's
  /// progress is substituted.
  failed,
}

/// Immutable state exposed by [accountHydrationProvider].
class AccountHydrationState {
  const AccountHydrationState({
    required this.status,
    this.uid,
    this.errorMessage,
    this.hasCloudData = false,
    this.hasLocalData = false,
    this.isSyncingInBackground = false,
    this.syncWarningMessage,
    this.hasUnsyncedLocalDelta = false,
    this.initialSyncedDigest,
  });

  static const AccountHydrationState idle = AccountHydrationState(
    status: HydrationStatus.idle,
  );

  final HydrationStatus status;
  final String? uid;
  final String? errorMessage;
  final bool hasCloudData;
  final bool hasLocalData;
  final bool isSyncingInBackground;
  final String? syncWarningMessage;
  final bool hasUnsyncedLocalDelta;
  final String? initialSyncedDigest;

  bool get isBlocking =>
      status == HydrationStatus.authLoading ||
      status == HydrationStatus.dataLoading;
}

/// Result of an explicit one-time guest-to-account migration attempt.
class GuestClaimMigrationResult {
  const GuestClaimMigrationResult({
    required this.success,
    this.message,
    this.recordCounts = const {},
  });

  final bool success;
  final String? message;
  final Map<String, int> recordCounts;
}

/// Coordinates UID-scoped cloud data restoration and explicit, idempotent,
/// verified one-time guest-to-account migration.
class AccountHydrationController extends Notifier<AccountHydrationState> {
  int _generation = 0;

  @override
  AccountHydrationState build() {
    ref.onDispose(() => _generation++);
    final authSlice = ref.watch(
      authControllerProvider.select(
        (s) => (
          isSignedIn: s.isSignedIn,
          uid: s.user?.uid,
          isAuthLoading: s.isBusy && !s.isSignedIn,
        ),
      ),
    );
    final cloudRepo = ref.watch(cloudSyncRepositoryProvider);
    final rawPrefs = ref.watch(rawSharedPreferencesProvider);

    if (authSlice.isAuthLoading) {
      return const AccountHydrationState(status: HydrationStatus.authLoading);
    }
    if (!authSlice.isSignedIn || authSlice.uid == null || rawPrefs == null) {
      return AccountHydrationState.idle;
    }

    final uid = authSlice.uid!;
    final gen = ++_generation;

    // Inspect strictly this UID's isolated local cache. When valid local data
    // already exists on-device, display it immediately and sync cloud progress
    // in the background instead of blocking every cold launch with a full-screen
    // restoration spinner.
    final userPrefs = SharedPreferencesService(
      rawPrefs,
      namespace: AppIdentity.authenticated(uid).namespacePrefix,
    );
    final hasLocal = userPrefs.hasMeaningfulLearningData;

    Future<void>.microtask(
      () => _hydrateForUid(
        uid: uid,
        gen: gen,
        cloudRepo: cloudRepo,
        isBackground: hasLocal,
      ),
    );

    if (hasLocal) {
      return AccountHydrationState(
        status: HydrationStatus.ready,
        uid: uid,
        hasLocalData: true,
        isSyncingInBackground: true,
      );
    }

    return AccountHydrationState(status: HydrationStatus.dataLoading, uid: uid);
  }

  /// Retries cloud restoration for the currently authenticated user.
  Future<void> retryHydration() async {
    final user = ref.read(currentAuthUserProvider);
    final rawPrefs = ref.read(rawSharedPreferencesProvider);
    if (user == null || rawPrefs == null) return;
    final cloudRepo = ref.read(cloudSyncRepositoryProvider);
    final gen = ++_generation;
    final hasLocal = SharedPreferencesService(
      rawPrefs,
      namespace: AppIdentity.authenticated(user.uid).namespacePrefix,
    ).hasMeaningfulLearningData;

    state = hasLocal
        ? AccountHydrationState(
            status: HydrationStatus.ready,
            uid: user.uid,
            hasLocalData: true,
            isSyncingInBackground: true,
          )
        : AccountHydrationState(
            status: HydrationStatus.dataLoading,
            uid: user.uid,
          );
    await _hydrateForUid(
      uid: user.uid,
      gen: gen,
      cloudRepo: cloudRepo,
      isBackground: hasLocal,
    );
  }

  Future<void> _hydrateForUid({
    required String uid,
    required int gen,
    required CloudSyncRepository cloudRepo,
    bool isBackground = false,
  }) async {
    final rawPrefs = ref.read(rawSharedPreferencesProvider);
    if (rawPrefs == null) return;

    final userPrefs = SharedPreferencesService(
      rawPrefs,
      namespace: AppIdentity.authenticated(uid).namespacePrefix,
    );
    final collector = LocalSnapshotCollector(preferencesService: userPrefs);

    try {
      final remote = await cloudRepo.fetchRemoteSnapshot(uid);
      if (!ref.mounted ||
          gen != _generation ||
          ref.read(currentAuthUserProvider)?.uid != uid) {
        return;
      }

      final local = await collector.collect();
      final remoteHasData = _snapshotHasMeaningfulData(remote);
      final localHasData = _snapshotHasMeaningfulData(local);
      final remoteDigest = AutoSyncController.computeSnapshotDigest(remote);
      var hasUnsyncedDelta = false;
      String? syncedDigest;

      if (remoteHasData || localHasData) {
        final merged = SyncConflictResolver.merge(local: local, remote: remote);
        await collector.applyMergedLocally(merged);
        final mergedDigest = AutoSyncController.computeSnapshotDigest(merged);
        hasUnsyncedDelta = mergedDigest != remoteDigest;
        if (!hasUnsyncedDelta) {
          syncedDigest = mergedDigest;
        }
      } else {
        syncedDigest = remoteDigest;
      }

      if (!ref.mounted ||
          gen != _generation ||
          ref.read(currentAuthUserProvider)?.uid != uid) {
        return;
      }

      // Only reload user-scoped providers when remote data merged in or during
      // blocking initial restore, avoiding needless rebuild flashes on startup.
      if (!isBackground || remoteHasData) {
        ref.invalidate(preferencesServiceProvider);
      }
      state = AccountHydrationState(
        status: HydrationStatus.ready,
        uid: uid,
        hasCloudData: remoteHasData,
        hasLocalData: localHasData || remoteHasData,
        isSyncingInBackground: false,
        hasUnsyncedLocalDelta: hasUnsyncedDelta,
        initialSyncedDigest: syncedDigest,
      );
    } on AppFailure catch (failure) {
      if (!ref.mounted ||
          gen != _generation ||
          ref.read(currentAuthUserProvider)?.uid != uid) {
        return;
      }
      state = isBackground
          ? AccountHydrationState(
              status: HydrationStatus.ready,
              uid: uid,
              hasLocalData: true,
              isSyncingInBackground: false,
              syncWarningMessage: failure.message,
            )
          : AccountHydrationState(
              status: HydrationStatus.failed,
              uid: uid,
              errorMessage: failure.message,
            );
    } catch (_) {
      if (!ref.mounted ||
          gen != _generation ||
          ref.read(currentAuthUserProvider)?.uid != uid) {
        return;
      }
      const message =
          'Could not restore your cloud progress right now. Please check your '
          'connection and retry.';
      state = isBackground
          ? AccountHydrationState(
              status: HydrationStatus.ready,
              uid: uid,
              hasLocalData: true,
              isSyncingInBackground: false,
              syncWarningMessage: message,
            )
          : AccountHydrationState(
              status: HydrationStatus.failed,
              uid: uid,
              errorMessage: message,
            );
    }
  }

  /// Returns `true` when an unclaimed guest identity exists with actual
  /// learning progress eligible for explicit one-time migration.
  bool hasEligibleGuestToMigrate() {
    final store = ref.read(identityStoreProvider);
    final rawPrefs = ref.read(rawSharedPreferencesProvider);
    if (store == null || rawPrefs == null) return false;
    final guestId = store.unclaimedGuestId;
    if (guestId == null) return false;
    final guestPrefs = SharedPreferencesService(
      rawPrefs,
      namespace: AppIdentity.guest(guestId).namespacePrefix,
    );
    return guestPrefs.hasMeaningfulLearningData;
  }

  /// Explicitly migrates [guestId] into the signed-in account [uid] ONCE.
  ///
  /// Safety guarantees:
  /// - Refuses if [guestId] was already claimed by another account.
  /// - Merges deterministically without duplicate reviews/sessions/attempts.
  /// - Verifies cloud upload and remote checkpoint write before marking the
  ///   guest claimed.
  /// - Preserves source guest data on both failure and success (retired, never
  ///   physically deleted before verification).
  Future<GuestClaimMigrationResult> migrateGuestToAccount({
    required String guestId,
    required String uid,
  }) async {
    final store = ref.read(identityStoreProvider);
    final rawPrefs = ref.read(rawSharedPreferencesProvider);
    final cloudRepo = ref.read(cloudSyncRepositoryProvider);
    final clock = ref.read(clockProvider);

    if (store == null || rawPrefs == null) {
      return const GuestClaimMigrationResult(
        success: false,
        message: 'Local storage is unavailable right now.',
      );
    }

    final existingClaim = store.claimedByUid(guestId);
    if (existingClaim != null && existingClaim != uid) {
      return const GuestClaimMigrationResult(
        success: false,
        message:
            'This guest learning session has already been connected to another '
            'account and cannot be imported again.',
      );
    }
    if (existingClaim == uid) {
      return const GuestClaimMigrationResult(
        success: true,
        message: 'This guest session was already merged into your account.',
      );
    }

    final guestPrefs = SharedPreferencesService(
      rawPrefs,
      namespace: AppIdentity.guest(guestId).namespacePrefix,
    );
    final userPrefs = SharedPreferencesService(
      rawPrefs,
      namespace: AppIdentity.authenticated(uid).namespacePrefix,
    );

    final guestCollector = LocalSnapshotCollector(
      preferencesService: guestPrefs,
    );
    final userCollector = LocalSnapshotCollector(preferencesService: userPrefs);

    try {
      final guestSnapshot = await guestCollector.collect();
      final userLocalSnapshot = await userCollector.collect();
      final remoteSnapshot = await cloudRepo.fetchRemoteSnapshot(uid);

      // Merge order: guest -> user local -> remote, deterministically deduplicating
      // all IDs and preserving latest timestamps / unioned progress.
      final combinedLocal = SyncConflictResolver.merge(
        local: guestSnapshot,
        remote: userLocalSnapshot,
      );
      final merged = SyncConflictResolver.merge(
        local: combinedLocal,
        remote: remoteSnapshot,
      );

      final counts = <String, int>{};
      final writes = <SyncDocumentWrite>[];
      void addWrites(MigrationEntityGroup group, List<SyncDocumentWrite> list) {
        if (list.isNotEmpty) {
          writes.addAll(list);
          counts[group.key] = list.length;
        }
      }

      addWrites(MigrationEntityGroup.preferences, [
        SyncDocumentWrite(
          relativePath: 'preferences/current',
          data: merged.preferences.toMap(),
        ),
      ]);
      addWrites(MigrationEntityGroup.dailySessions, [
        for (final s in merged.dailySessions.values)
          SyncDocumentWrite(
            relativePath: 'dailySessions/${_safeDocId(s.dateKey)}',
            data: s.toMap(),
          ),
      ]);
      addWrites(MigrationEntityGroup.reviewRecords, [
        for (final r in merged.reviewRecords.values)
          SyncDocumentWrite(
            relativePath: 'wordProgress/${_safeDocId(r.wordId)}',
            data: r.toMap(),
          ),
      ]);
      addWrites(MigrationEntityGroup.quizAttempts, [
        for (final q in merged.quizAttempts)
          SyncDocumentWrite(
            relativePath: 'quizAttempts/${_safeDocId(q.attemptId)}',
            data: q.toMap(),
          ),
      ]);
      addWrites(MigrationEntityGroup.speakingAttempts, [
        for (final s in merged.speakingAttempts)
          SyncDocumentWrite(
            relativePath: 'speakingAttempts/${_safeDocId(s.attemptId)}',
            data: s.toMap(),
          ),
      ]);
      addWrites(MigrationEntityGroup.exposure, [
        for (final e in merged.exposureRecords.values)
          SyncDocumentWrite(
            relativePath: 'exposure/${_safeDocId(e.compositeKey)}',
            data: e.toMap(),
          ),
      ]);
      if (merged.streak.qualifyingDateKeys.isNotEmpty ||
          merged.streak.bestStreak > 0) {
        addWrites(MigrationEntityGroup.streak, [
          SyncDocumentWrite(
            relativePath: 'streak/current',
            data: merged.streak.toMap(),
          ),
        ]);
      }
      if (merged.thirtyDayChallenge.completedDays.isNotEmpty ||
          merged.thirtyDayChallenge.startedDateKey != null) {
        addWrites(MigrationEntityGroup.thirtyDayChallenge, [
          SyncDocumentWrite(
            relativePath: 'challengeProgress/thirty_day',
            data: merged.thirtyDayChallenge.toMap(),
          ),
        ]);
      }
      if (merged.weeklyChallenge != null) {
        addWrites(MigrationEntityGroup.weeklyChallenge, [
          SyncDocumentWrite(
            relativePath: 'challengeProgress/weekly',
            data: merged.weeklyChallenge!.toMap(),
          ),
        ]);
      }
      addWrites(MigrationEntityGroup.achievements, [
        for (final a in merged.achievements.values)
          SyncDocumentWrite(
            relativePath: 'achievements/${_safeDocId(a.achievementId)}',
            data: a.toMap(),
          ),
      ]);
      if (merged.placementAssessment != null) {
        addWrites(MigrationEntityGroup.placementAssessment, [
          SyncDocumentWrite(
            relativePath: 'placementAssessments/latest',
            data: merged.placementAssessment!.toMap(),
          ),
          SyncDocumentWrite(
            relativePath:
                'placementAssessments/${_safeDocId(merged.placementAssessment!.submissionId)}',
            data: merged.placementAssessment!.toMap(),
          ),
        ]);
      }

      if (writes.isNotEmpty) {
        await cloudRepo.writeBatch(uid, writes);
      }

      final doneAt = clock().toUtc();
      final checkpoint = MigrationCheckpoint(
        version: MigrationCheckpoint.currentVersion,
        targetUid: uid,
        status: MigrationStatus.completed,
        completedGroups: MigrationEntityGroup.values.toSet(),
        uploadedCounts: counts,
        updatedAt: doneAt,
        completedAt: doneAt,
      );
      await cloudRepo.saveRemoteCheckpoint(uid, checkpoint);
      final verifiedRemote = await cloudRepo.fetchRemoteCheckpoint(uid);
      if (verifiedRemote == null || verifiedRemote.targetUid != uid) {
        return const GuestClaimMigrationResult(
          success: false,
          message:
              'Migration could not be verified yet. Your guest progress is safe '
              '— please retry.',
        );
      }

      await userCollector.applyMergedLocally(merged);
      await userCollector.saveCheckpoint(checkpoint);

      // Mark guest permanently claimed ONLY after cloud upload + read-back
      // verification succeeded. Source guest data remains intact for audit.
      await store.markGuestClaimed(
        guestId: guestId,
        claimedByUid: uid,
        recordCounts: counts,
      );

      if (ref.mounted) {
        ref.read(guestSessionProvider.notifier).refresh();
        ref.invalidate(preferencesServiceProvider);
        ref.invalidate(migrationControllerProvider);
      }

      return GuestClaimMigrationResult(
        success: true,
        message: 'Guest learning progress has been merged into your account.',
        recordCounts: counts,
      );
    } on AppFailure catch (failure) {
      return GuestClaimMigrationResult(
        success: false,
        message: failure.message,
      );
    } catch (_) {
      return const GuestClaimMigrationResult(
        success: false,
        message:
            'Migration failed. Your guest data is preserved — please retry.',
      );
    }
  }

  static bool _snapshotHasMeaningfulData(UserSyncSnapshot snapshot) {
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

final accountHydrationProvider =
    NotifierProvider<AccountHydrationController, AccountHydrationState>(
      AccountHydrationController.new,
    );
