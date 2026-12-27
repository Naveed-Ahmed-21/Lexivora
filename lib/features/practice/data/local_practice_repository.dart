import 'dart:async';
import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/preferences_service.dart';
import '../domain/practice_repository.dart';
import '../domain/review_record.dart';

/// Local [PracticeRepository] storing review history as JSON in
/// [PreferencesService].
///
/// - Writes are strictly serialized in FIFO order so overlapping updates never
///   silently overwrite each other.
/// - Malformed individual entries inside a valid JSON object are skipped safely
///   without discarding valid sibling records.
/// - If the entire stored payload is corrupted (invalid JSON or non-object
///   root), the original raw payload is backed up untouched and a
///   [StorageFailure] is thrown so subsequent writes can never silently replace
///   the original data with an empty map.
class LocalPracticeRepository implements PracticeRepository {
  LocalPracticeRepository({required PreferencesService preferencesService})
    : _preferences = preferencesService;

  final PreferencesService _preferences;
  Future<void> _writeChain = Future<void>.value();

  @override
  Future<Map<String, ReviewRecord>> getReviewRecords() async {
    final rawJson = _preferences.getReviewRecordsJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return const {};
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      await _preserveCorruptPayload(rawJson);
      throw const StorageFailure(
        'Saved review history could not be read. Your original data has been '
        'preserved for recovery.',
      );
    }

    if (decoded is! Map) {
      await _preserveCorruptPayload(rawJson);
      throw const StorageFailure(
        'Saved review history format is invalid. Your original data has been '
        'preserved for recovery.',
      );
    }

    final records = <String, ReviewRecord>{};
    for (final entry in decoded.entries) {
      final record = ReviewRecord.tryFromMap(entry.value);
      if (record != null) {
        records[record.wordId] = record;
      }
    }
    return Map<String, ReviewRecord>.unmodifiable(records);
  }

  Future<void> _preserveCorruptPayload(String rawJson) async {
    final existingBackup = _preferences.getCorruptReviewRecordsBackupJson();
    if (existingBackup == null || existingBackup.isEmpty) {
      await _preferences.saveCorruptReviewRecordsBackupJson(rawJson);
    }
  }

  @override
  Future<ReviewRecord?> getReviewRecord(String wordId) async {
    final records = await getReviewRecords();
    return records[wordId];
  }

  @override
  Future<Map<String, ReviewRecord>> saveReviewRecord(ReviewRecord record) {
    final completer = Completer<Map<String, ReviewRecord>>();

    _writeChain = _writeChain.then((_) async {
      try {
        // Throws StorageFailure without modifying stored data if the root
        // JSON payload is completely corrupted.
        final current = Map<String, ReviewRecord>.from(
          await getReviewRecords(),
        );
        current[record.wordId] = record;

        final encoded = jsonEncode({
          for (final entry in current.entries) entry.key: entry.value.toMap(),
        });
        await _preferences.saveReviewRecordsJson(encoded);

        completer.complete(Map<String, ReviewRecord>.unmodifiable(current));
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }
}
