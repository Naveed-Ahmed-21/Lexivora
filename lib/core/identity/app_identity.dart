import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Explicit local ownership category for all user-specific learning data.
enum IdentityType { guest, authenticated }

/// Stable, non-email identity key isolating all local persistence per user.
///
/// Formats:
/// - Guest: `guest:<stable-guest-id>`
/// - Authenticated: `user:<firebase-uid>`
class AppIdentity {
  const AppIdentity._({required this.type, required this.rawId});

  factory AppIdentity.guest(String guestId) {
    final normalized = guestId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(guestId, 'guestId', 'Must not be empty');
    }
    return AppIdentity._(type: IdentityType.guest, rawId: normalized);
  }

  factory AppIdentity.authenticated(String uid) {
    final normalized = uid.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'Must not be empty');
    }
    return AppIdentity._(type: IdentityType.authenticated, rawId: normalized);
  }

  /// Isolated empty scope used when no guest or authenticated session is active
  /// (for example on the authentication entry screen after logout).
  static const String emptyScopePrefix = 'scope__none__';

  final IdentityType type;
  final String rawId;

  bool get isGuest => type == IdentityType.guest;
  bool get isAuthenticated => type == IdentityType.authenticated;

  /// Canonical human/audit key (`guest:<id>` or `user:<uid>`).
  String get key => isGuest ? 'guest:$rawId' : 'user:$rawId';

  /// Safe prefix applied to every SharedPreferences key owned by this identity.
  String get namespacePrefix {
    final safe = rawId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return isGuest ? 'scope__guest_${safe}__' : 'scope__user_${safe}__';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppIdentity && type == other.type && rawId == other.rawId;

  @override
  int get hashCode => Object.hash(type, rawId);

  @override
  String toString() => key;
}

/// Audit record proving a guest identity was claimed once by an account.
class GuestClaimRecord {
  GuestClaimRecord({
    required this.guestId,
    required this.claimedByUid,
    required this.claimedAt,
    required this.verified,
    Map<String, int> recordCounts = const {},
  }) : recordCounts = Map<String, int>.unmodifiable(recordCounts);

  final String guestId;
  final String claimedByUid;
  final DateTime claimedAt;
  final bool verified;
  final Map<String, int> recordCounts;

  Map<String, Object?> toMap() => {
    'guestId': guestId,
    'claimedByUid': claimedByUid,
    'claimedAt': claimedAt.toUtc().toIso8601String(),
    'verified': verified,
    'recordCounts': recordCounts,
  };

  static GuestClaimRecord? tryFromMap(Object? raw) {
    if (raw is! Map) return null;
    final guestId = raw['guestId'];
    final claimedByUid = raw['claimedByUid'];
    final claimedAtRaw = raw['claimedAt'];
    if (guestId is! String || guestId.trim().isEmpty) return null;
    if (claimedByUid is! String || claimedByUid.trim().isEmpty) return null;
    if (claimedAtRaw is! String) return null;
    final claimedAt = DateTime.tryParse(claimedAtRaw);
    if (claimedAt == null) return null;
    final counts = <String, int>{};
    final rawCounts = raw['recordCounts'];
    if (rawCounts is Map) {
      for (final entry in rawCounts.entries) {
        if (entry.key is String && entry.value is int && entry.value >= 0) {
          counts[entry.key as String] = entry.value as int;
        }
      }
    }
    return GuestClaimRecord(
      guestId: guestId.trim(),
      claimedByUid: claimedByUid.trim(),
      claimedAt: claimedAt.toUtc(),
      verified: raw['verified'] == true,
      recordCounts: counts,
    );
  }
}

/// Status of one-time legacy unscoped local-storage migration.
enum LegacyMigrationStatus { none, migrated, quarantined }

/// Persisted metadata summarizing how legacy unscoped keys were handled.
class LegacyMigrationRecord {
  const LegacyMigrationRecord({
    required this.status,
    this.attributedIdentityKey,
    this.backupKeyCount = 0,
    this.migratedAt,
    this.note,
  });

  static const LegacyMigrationRecord none = LegacyMigrationRecord(
    status: LegacyMigrationStatus.none,
  );

  final LegacyMigrationStatus status;
  final String? attributedIdentityKey;
  final int backupKeyCount;
  final DateTime? migratedAt;
  final String? note;

  Map<String, Object?> toMap() => {
    'status': status.name,
    'attributedIdentityKey': attributedIdentityKey,
    'backupKeyCount': backupKeyCount,
    'migratedAt': migratedAt?.toUtc().toIso8601String(),
    'note': note,
  };

  static LegacyMigrationRecord tryFromMap(Object? raw) {
    if (raw is! Map) return LegacyMigrationRecord.none;
    final statusName = raw['status'];
    final status = LegacyMigrationStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => LegacyMigrationStatus.none,
    );
    final countRaw = raw['backupKeyCount'];
    final dateRaw = raw['migratedAt'];
    return LegacyMigrationRecord(
      status: status,
      attributedIdentityKey: raw['attributedIdentityKey'] is String
          ? (raw['attributedIdentityKey'] as String).trim()
          : null,
      backupKeyCount: countRaw is int && countRaw >= 0 ? countRaw : 0,
      migratedAt: dateRaw is String ? DateTime.tryParse(dateRaw) : null,
      note: raw['note'] is String ? (raw['note'] as String).trim() : null,
    );
  }
}

/// Device-level metadata store managing stable guest IDs, active guest flag,
/// one-time guest claims, and legacy migration records.
///
/// Never stores learner vocabulary/progress content itself.
class AppIdentityStore {
  AppIdentityStore(this._prefs, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final SharedPreferences _prefs;
  final DateTime Function() _clock;

  static const String activeGuestIdKey = 'lexivora_meta_active_guest_id_v1';
  static const String guestSessionActiveKey =
      'lexivora_meta_guest_session_active_v1';
  static const String guestClaimsKey = 'lexivora_meta_guest_claims_v1';
  static const String legacyMigrationKey = 'lexivora_meta_legacy_migration_v1';
  static const String legacyBackupKey = 'lexivora_meta_legacy_backup_v1';

  /// Generates a stable, unique guest ID without requiring extra packages.
  static String generateGuestId({DateTime? now}) {
    final ts = (now ?? DateTime.now()).toUtc().microsecondsSinceEpoch;
    final rng = Random.secure();
    final a = rng.nextInt(1 << 30).toRadixString(36);
    final b = rng.nextInt(1 << 30).toRadixString(36);
    return 'g_${ts.toRadixString(36)}_${a}_$b';
  }

  String? get activeGuestId {
    final raw = _prefs.getString(activeGuestIdKey)?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  bool get isGuestSessionActive =>
      _prefs.getBool(guestSessionActiveKey) ?? false;

  /// Returns the current unclaimed guest ID if one exists, otherwise `null`.
  String? get unclaimedGuestId {
    final id = activeGuestId;
    if (id == null) return null;
    if (isGuestClaimed(id)) return null;
    return id;
  }

  /// Creates or restores the stable unclaimed guest identity and marks guest
  /// mode active. Never reuses a guest ID that has already been claimed.
  Future<String> startOrResumeGuestSession() async {
    final existing = unclaimedGuestId;
    if (existing != null) {
      await _prefs.setBool(guestSessionActiveKey, true);
      return existing;
    }
    final fresh = generateGuestId(now: _clock());
    await _prefs.setString(activeGuestIdKey, fresh);
    await _prefs.setBool(guestSessionActiveKey, true);
    return fresh;
  }

  /// Leaves active guest mode (for example on logout or returning to the auth
  /// entry screen) while keeping the guest ID and local data intact until
  /// explicitly claimed or replaced.
  Future<void> deactivateGuestSession() async {
    await _prefs.setBool(guestSessionActiveKey, false);
  }

  Map<String, GuestClaimRecord> readClaims() {
    final raw = _prefs.getString(guestClaimsKey);
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final claims = <String, GuestClaimRecord>{};
      for (final entry in decoded.entries) {
        if (entry.key is! String) continue;
        final parsed = GuestClaimRecord.tryFromMap(entry.value);
        if (parsed != null) claims[entry.key as String] = parsed;
      }
      return Map<String, GuestClaimRecord>.unmodifiable(claims);
    } on FormatException {
      return const {};
    }
  }

  bool isGuestClaimed(String guestId) => readClaims().containsKey(guestId);

  String? claimedByUid(String guestId) => readClaims()[guestId]?.claimedByUid;

  /// Permanently marks [guestId] as claimed by [claimedByUid] after migration
  /// has been verified. Throws [StateError] if already claimed by a different
  /// account.
  Future<GuestClaimRecord> markGuestClaimed({
    required String guestId,
    required String claimedByUid,
    Map<String, int> recordCounts = const {},
  }) async {
    final existing = readClaims()[guestId];
    if (existing != null && existing.claimedByUid != claimedByUid) {
      throw StateError(
        'Guest identity $guestId has already been claimed by another account.',
      );
    }
    final record =
        existing ??
        GuestClaimRecord(
          guestId: guestId,
          claimedByUid: claimedByUid,
          claimedAt: _clock().toUtc(),
          verified: true,
          recordCounts: recordCounts,
        );
    final updated = <String, Object?>{
      for (final entry in readClaims().entries) entry.key: entry.value.toMap(),
      guestId: record.toMap(),
    };
    await _prefs.setString(guestClaimsKey, jsonEncode(updated));
    if (activeGuestId == guestId) {
      await _prefs.remove(activeGuestIdKey);
      await _prefs.setBool(guestSessionActiveKey, false);
    }
    return record;
  }

  LegacyMigrationRecord readLegacyMigration() {
    final raw = _prefs.getString(legacyMigrationKey);
    if (raw == null || raw.trim().isEmpty) return LegacyMigrationRecord.none;
    try {
      return LegacyMigrationRecord.tryFromMap(jsonDecode(raw));
    } on FormatException {
      return LegacyMigrationRecord.none;
    }
  }

  Future<void> saveLegacyMigration(LegacyMigrationRecord record) async {
    await _prefs.setString(legacyMigrationKey, jsonEncode(record.toMap()));
  }

  Future<void> saveLegacyBackup(Map<String, Object?> backup) async {
    await _prefs.setString(legacyBackupKey, jsonEncode(backup));
  }

  String? readLegacyBackupJson() => _prefs.getString(legacyBackupKey);
}

/// Safely migrates unscoped local keys written by earlier app versions into a
/// single owning identity namespace without deleting original keys or leaking
/// data across unrelated accounts.
class LegacyDataMigrationService {
  const LegacyDataMigrationService._();

  static const Set<String> _knownExactKeys = {
    'onboarding_complete',
    'learner_display_name',
    'learner_focus',
    'learner_level',
    'preferred_accent_locale',
    'preferred_tts_voice_name',
    'preferred_tts_voice_locale',
    'practice_review_records_v1',
    'practice_review_records_corrupt_backup_v1',
    'practice_attempts_v1',
    'speaking_attempts_v1',
    'vocabulary_exposure_v1',
    'learning_streak_v1',
    'thirty_day_challenge_v1',
    'placement_assessment_v1',
    'preferred_meaning_language',
    'achievements_v1',
    'weekly_challenge_v1',
    'cloud_migration_state_v1',
    'preferences_updated_at_v1',
    'dismissed_recommendations_v1',
  };

  static bool isLegacyUserKey(String key) {
    if (key.startsWith('scope__') || key.startsWith('lexivora_meta_')) {
      return false;
    }
    return _knownExactKeys.contains(key) ||
        key.startsWith('daily_words_') ||
        key.startsWith('daily_completed_');
  }

  /// Runs idempotently on app launch.
  ///
  /// Ownership rule:
  /// - If legacy `cloud_migration_state_v1` names a valid `targetUid`, copy
  ///   legacy data strictly into `user:<targetUid>` (never into guest or any
  ///   other user).
  /// - If no `targetUid` exists, copy legacy data into a stable unclaimed guest
  ///   identity (`guest:<id>`).
  /// - Always preserves a recoverable JSON backup under
  ///   `lexivora_meta_legacy_backup_v1` and never deletes original legacy keys.
  /// - If ownership cannot be safely parsed or copy fails, marks status as
  ///   `quarantined` without assigning the data to an arbitrary account.
  static Future<LegacyMigrationRecord> migrateIfNeeded({
    required SharedPreferences prefs,
    required AppIdentityStore identityStore,
    DateTime Function()? clock,
  }) async {
    final existing = identityStore.readLegacyMigration();
    if (existing.status == LegacyMigrationStatus.migrated ||
        existing.status == LegacyMigrationStatus.quarantined) {
      return existing;
    }

    final legacyKeys = prefs.getKeys().where(isLegacyUserKey).toList()..sort();
    if (legacyKeys.isEmpty) {
      final noneRecord = const LegacyMigrationRecord(
        status: LegacyMigrationStatus.none,
      );
      return noneRecord;
    }

    final now = (clock ?? DateTime.now)().toUtc();
    final backup = <String, Object?>{};
    for (final key in legacyKeys) {
      backup[key] = prefs.get(key);
    }

    try {
      await identityStore.saveLegacyBackup(backup);

      // Determine safe ownership from legacy migration checkpoint if present.
      final checkpointRaw = prefs.getString('cloud_migration_state_v1');
      String? owningUid;
      if (checkpointRaw != null && checkpointRaw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(checkpointRaw);
          if (decoded is Map) {
            final uid = decoded['targetUid'];
            if (uid is String && uid.trim().isNotEmpty) {
              owningUid = uid.trim();
            }
          }
        } on FormatException {
          // Ambiguous corrupt checkpoint: quarantine rather than guessing.
          final quarantined = LegacyMigrationRecord(
            status: LegacyMigrationStatus.quarantined,
            backupKeyCount: legacyKeys.length,
            migratedAt: now,
            note: 'Legacy checkpoint JSON was corrupt; backup preserved.',
          );
          await identityStore.saveLegacyMigration(quarantined);
          return quarantined;
        }
      }

      final AppIdentity target;
      if (owningUid != null) {
        target = AppIdentity.authenticated(owningUid);
      } else {
        final guestId = await identityStore.startOrResumeGuestSession();
        target = AppIdentity.guest(guestId);
      }

      final prefix = target.namespacePrefix;
      for (final key in legacyKeys) {
        final scopedKey = '$prefix$key';
        // Never overwrite an already-populated scoped key on retry.
        if (prefs.containsKey(scopedKey)) continue;
        final value = prefs.get(key);
        if (value is bool) {
          await prefs.setBool(scopedKey, value);
        } else if (value is int) {
          await prefs.setInt(scopedKey, value);
        } else if (value is double) {
          await prefs.setDouble(scopedKey, value);
        } else if (value is String) {
          await prefs.setString(scopedKey, value);
        } else if (value is List<String>) {
          await prefs.setStringList(scopedKey, List<String>.from(value));
        }
      }

      final record = LegacyMigrationRecord(
        status: LegacyMigrationStatus.migrated,
        attributedIdentityKey: target.key,
        backupKeyCount: legacyKeys.length,
        migratedAt: now,
        note: owningUid != null
            ? 'Copied legacy device data to its previously synced account.'
            : 'Copied legacy local-only data to the unclaimed guest identity.',
      );
      await identityStore.saveLegacyMigration(record);
      return record;
    } catch (_) {
      final quarantined = LegacyMigrationRecord(
        status: LegacyMigrationStatus.quarantined,
        backupKeyCount: legacyKeys.length,
        migratedAt: now,
        note: 'Legacy migration interrupted; recoverable backup preserved.',
      );
      await identityStore.saveLegacyMigration(quarantined);
      return quarantined;
    }
  }
}
