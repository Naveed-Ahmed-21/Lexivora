import '../../../core/errors/app_failure.dart';
import '../data/local_snapshot_collector.dart';
import '../domain/sync_conflict_resolver.dart';
import '../domain/sync_models.dart';

/// Safe, idempotent, checkpointed guest-to-account migration orchestrator.
///
/// Guarantees:
/// - Never deletes local guest data on success or failure.
/// - Resumes from the last incomplete [MigrationEntityGroup] on retry.
/// - Prevents duplicate documents via deterministic Firestore document IDs.
/// - Prevents overlapping migrations for the same or different accounts.
class GuestMigrationService {
  GuestMigrationService({
    required this._localCollector,
    required this._cloudRepository,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final LocalSnapshotCollector _localCollector;
  final CloudSyncRepository _cloudRepository;
  final DateTime Function() _clock;

  bool _inFlight = false;

  MigrationCheckpoint readCheckpoint() => _localCollector.readCheckpoint();

  /// Migrates and merges local guest learning data into `users/{uid}` in
  /// deterministic, resumable entity groups.
  Future<MigrationCheckpoint> migrateForUser({
    required String uid,
    bool forceFullResync = false,
  }) async {
    final normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) {
      throw const AuthFailure('Sign in before syncing progress to the cloud.');
    }
    if (_inFlight) {
      return _localCollector.readCheckpoint();
    }

    _inFlight = true;
    final now = _clock().toUtc();
    var checkpoint = _localCollector.readCheckpoint();

    // Reset progress when migrating to a different account or forcing resync.
    if (forceFullResync ||
        checkpoint.targetUid != normalizedUid ||
        checkpoint.status == MigrationStatus.completed) {
      checkpoint = MigrationCheckpoint(
        version: MigrationCheckpoint.currentVersion,
        targetUid: normalizedUid,
        status: MigrationStatus.inProgress,
        updatedAt: now,
      );
    } else {
      checkpoint = checkpoint.copyWith(
        status: MigrationStatus.inProgress,
        clearError: true,
        updatedAt: now,
      );
    }

    final completedGroups = Set<MigrationEntityGroup>.from(
      checkpoint.completedGroups,
    );
    final counts = Map<String, int>.from(checkpoint.uploadedCounts);

    await _localCollector.saveCheckpoint(checkpoint);

    try {
      final local = await _localCollector.collect();
      final remote = await _cloudRepository.fetchRemoteSnapshot(normalizedUid);
      final merged = SyncConflictResolver.merge(local: local, remote: remote);

      for (final group in MigrationEntityGroup.values) {
        if (completedGroups.contains(group)) continue;

        final writes = _writesForGroup(group, merged);
        if (writes.isNotEmpty) {
          await _cloudRepository.writeBatch(normalizedUid, writes);
        }

        completedGroups.add(group);
        counts[group.key] = writes.length;

        checkpoint = checkpoint.copyWith(
          status: MigrationStatus.inProgress,
          completedGroups: completedGroups,
          uploadedCounts: counts,
          clearError: true,
          updatedAt: _clock().toUtc(),
        );
        await _localCollector.saveCheckpoint(checkpoint);
      }

      // Only update local storage after every cloud batch succeeded; never
      // delete guest data on failure or completion.
      await _localCollector.applyMergedLocally(merged);

      final doneAt = _clock().toUtc();
      checkpoint = checkpoint.copyWith(
        status: MigrationStatus.completed,
        completedGroups: completedGroups,
        uploadedCounts: counts,
        clearError: true,
        updatedAt: doneAt,
        completedAt: doneAt,
      );
      await _localCollector.saveCheckpoint(checkpoint);
      await _cloudRepository.saveRemoteCheckpoint(normalizedUid, checkpoint);
      return checkpoint;
    } on AppFailure catch (failure) {
      final failedCheckpoint = checkpoint.copyWith(
        status: MigrationStatus.failed,
        completedGroups: completedGroups,
        uploadedCounts: counts,
        lastError: failure.message,
        updatedAt: _clock().toUtc(),
      );
      await _localCollector.saveCheckpoint(failedCheckpoint);
      return failedCheckpoint;
    } catch (_) {
      final failedCheckpoint = checkpoint.copyWith(
        status: MigrationStatus.failed,
        completedGroups: completedGroups,
        uploadedCounts: counts,
        lastError:
            'Migration was interrupted. Your local guest progress is safe — '
            'tap retry when you are back online.',
        updatedAt: _clock().toUtc(),
      );
      await _localCollector.saveCheckpoint(failedCheckpoint);
      return failedCheckpoint;
    } finally {
      _inFlight = false;
    }
  }

  List<SyncDocumentWrite> _writesForGroup(
    MigrationEntityGroup group,
    UserSyncSnapshot snapshot,
  ) {
    return switch (group) {
      MigrationEntityGroup.preferences => [
        SyncDocumentWrite(
          relativePath: 'preferences/current',
          data: snapshot.preferences.toMap(),
        ),
      ],
      MigrationEntityGroup.dailySessions => [
        for (final session in snapshot.dailySessions.values)
          SyncDocumentWrite(
            relativePath: 'dailySessions/${_safeDocId(session.dateKey)}',
            data: session.toMap(),
          ),
      ],
      MigrationEntityGroup.reviewRecords => [
        for (final record in snapshot.reviewRecords.values)
          SyncDocumentWrite(
            relativePath: 'wordProgress/${_safeDocId(record.wordId)}',
            data: record.toMap(),
          ),
      ],
      MigrationEntityGroup.quizAttempts => [
        for (final attempt in snapshot.quizAttempts)
          SyncDocumentWrite(
            relativePath: 'quizAttempts/${_safeDocId(attempt.attemptId)}',
            data: attempt.toMap(),
          ),
      ],
      MigrationEntityGroup.speakingAttempts => [
        for (final attempt in snapshot.speakingAttempts)
          SyncDocumentWrite(
            relativePath: 'speakingAttempts/${_safeDocId(attempt.attemptId)}',
            data: attempt.toMap(),
          ),
      ],
      MigrationEntityGroup.exposure => [
        for (final record in snapshot.exposureRecords.values)
          SyncDocumentWrite(
            relativePath: 'exposure/${_safeDocId(record.compositeKey)}',
            data: record.toMap(),
          ),
      ],
      MigrationEntityGroup.streak =>
        snapshot.streak.qualifyingDateKeys.isEmpty &&
                snapshot.streak.bestStreak == 0
            ? const []
            : [
                SyncDocumentWrite(
                  relativePath: 'streak/current',
                  data: snapshot.streak.toMap(),
                ),
              ],
      MigrationEntityGroup.thirtyDayChallenge =>
        snapshot.thirtyDayChallenge.completedDays.isEmpty &&
                snapshot.thirtyDayChallenge.startedDateKey == null
            ? const []
            : [
                SyncDocumentWrite(
                  relativePath: 'challengeProgress/thirty_day',
                  data: snapshot.thirtyDayChallenge.toMap(),
                ),
              ],
      MigrationEntityGroup.weeklyChallenge =>
        snapshot.weeklyChallenge == null
            ? const []
            : [
                SyncDocumentWrite(
                  relativePath: 'challengeProgress/weekly',
                  data: snapshot.weeklyChallenge!.toMap(),
                ),
              ],
      MigrationEntityGroup.achievements => [
        for (final unlocked in snapshot.achievements.values)
          SyncDocumentWrite(
            relativePath: 'achievements/${_safeDocId(unlocked.achievementId)}',
            data: unlocked.toMap(),
          ),
      ],
      MigrationEntityGroup.placementAssessment =>
        snapshot.placementAssessment == null
            ? const []
            : [
                SyncDocumentWrite(
                  relativePath: 'placementAssessments/latest',
                  data: snapshot.placementAssessment!.toMap(),
                ),
                SyncDocumentWrite(
                  relativePath:
                      'placementAssessments/${_safeDocId(snapshot.placementAssessment!.submissionId)}',
                  data: snapshot.placementAssessment!.toMap(),
                ),
              ],
    };
  }

  /// Replaces characters disallowed in Firestore document IDs (such as `/`)
  /// deterministically so retries always target the same document.
  static String _safeDocId(String raw) {
    return raw.trim().replaceAll('/', '_').replaceAll('..', '__');
  }
}
