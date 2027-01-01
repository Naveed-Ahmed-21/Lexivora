import 'dart:async';
import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/preferences_service.dart';
import '../domain/placement_assessment.dart';

/// FIFO-serialized local repository persisting placement assessment results
/// under `placement_assessment_v1` via [PreferencesService].
///
/// - Corrupt stored payloads throw [StorageFailure] without overwriting.
/// - Duplicate `submissionId` saves are safe no-ops.
class LocalPlacementAssessmentRepository {
  LocalPlacementAssessmentRepository({
    required PreferencesService preferencesService,
  }) : _preferences = preferencesService;

  final PreferencesService _preferences;
  Future<void> _writeChain = Future<void>.value();

  PlacementAssessmentRecord? readRecordSync() {
    final rawJson = _preferences.getPlacementAssessmentJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return null;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const StorageFailure(
        'Saved placement assessment could not be read. Original data has been '
        'preserved.',
      );
    }

    final parsed = PlacementAssessmentRecord.tryFromMap(decoded);
    if (parsed == null) {
      throw const StorageFailure(
        'Saved placement assessment format is invalid. Original data has been '
        'preserved.',
      );
    }
    return parsed;
  }

  Future<PlacementAssessmentRecord> saveRecord(
    PlacementAssessmentRecord record,
  ) {
    final completer = Completer<PlacementAssessmentRecord>();

    _writeChain = _writeChain.then((_) async {
      try {
        final existing = readRecordSync();
        // Idempotent submission: never overwrite an already-saved submission
        // sharing the same submissionId.
        if (existing != null && existing.submissionId == record.submissionId) {
          completer.complete(existing);
          return;
        }

        await _preferences.savePlacementAssessmentJson(
          jsonEncode(record.toMap()),
        );
        completer.complete(record);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }
}
