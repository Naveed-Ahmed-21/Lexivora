import 'dart:async';
import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/preferences_service.dart';
import '../domain/vocabulary_exposure.dart';

/// Local repository persisting centralized vocabulary exposure records under
/// `vocabulary_exposure_v1` via [PreferencesService].
///
/// - Writes are serialized in FIFO order to prevent lost updates.
/// - Malformed sibling entries are skipped safely.
/// - Corrupted root JSON throws [StorageFailure] without overwriting original
///   stored data.
class LocalVocabularyExposureRepository {
  LocalVocabularyExposureRepository({
    required PreferencesService preferencesService,
  }) : _preferences = preferencesService;

  final PreferencesService _preferences;
  Future<void> _writeChain = Future<void>.value();

  /// Synchronously parses stored records for immediate session generation.
  /// Throws [StorageFailure] when stored root JSON is corrupt.
  Map<String, VocabularyExposureRecord> readRecordsSync() {
    final rawJson = _preferences.getVocabularyExposureJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return const {};
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const StorageFailure(
        'Saved practice exposure data could not be read. Original data has '
        'been preserved.',
      );
    }

    if (decoded is! List) {
      throw const StorageFailure(
        'Saved practice exposure format is invalid. Original data has been '
        'preserved.',
      );
    }

    final records = <String, VocabularyExposureRecord>{};
    for (final entry in decoded) {
      final parsed = VocabularyExposureRecord.tryFromMap(entry);
      if (parsed == null) continue;
      final existing = records[parsed.compositeKey];
      if (existing == null ||
          parsed.lastExposedAt.isAfter(existing.lastExposedAt)) {
        records[parsed.compositeKey] = parsed;
      }
    }

    return Map<String, VocabularyExposureRecord>.unmodifiable(records);
  }

  /// Asynchronously returns stored exposure records.
  Future<Map<String, VocabularyExposureRecord>> getRecords() async =>
      readRecordsSync();

  /// Serializes recording of exposures for [itemIds] under [activityType].
  Future<Map<String, VocabularyExposureRecord>> recordExposures({
    required Iterable<String> itemIds,
    required ExposureActivityType activityType,
    required DateTime now,
    String? sessionId,
    bool markCompleted = false,
    ExposureOutcome? outcome,
  }) {
    final completer = Completer<Map<String, VocabularyExposureRecord>>();

    _writeChain = _writeChain.then((_) async {
      try {
        final current = readRecordsSync();
        final updated = VocabularyExposurePolicy.applyExposures(
          current: current,
          itemIds: itemIds,
          activityType: activityType,
          now: now,
          sessionId: sessionId,
          markCompleted: markCompleted,
          outcome: outcome,
        );

        final encoded = jsonEncode(
          updated.values.map((record) => record.toMap()).toList(),
        );
        await _preferences.saveVocabularyExposureJson(encoded);
        completer.complete(updated);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }
}
