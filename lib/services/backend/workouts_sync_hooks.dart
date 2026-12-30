import 'dart:convert';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:powersync/powersync.dart';

const _log = ELogger('WorkoutsSync');

/// Resolves the workouts-specific PostgREST 409 conflicts: re-homing exercises
/// by name after a reinstall, recovering cardio rows whose `external_workout_id`
/// collides, and discarding orphaned child rows.
class const WorkoutsConflictResolver() extends ConflictResolver {
  static const _childTables = {
    'cardio_route_points',
    'cardio_heart_rate_samples',
    'cardio_best_efforts',
    'cardio_distance_samples',
    'cardio_step_samples',
    'cardio_workout_events',
    'cardio_computed_metrics',
    'workout_blocks',
    'workout_block_exercises',
    'session_blocks',
    'session_block_exercises',
    'session_set_logs',
    'session_notes',
    'background_notes',
    'heart_rate_samples',
  };

  @override
  Future<ConflictOutcome> resolve(PostgrestConflict conflict) async {
    final table = conflict.op.table;

    if (table == 'exercises' &&
        (conflict.isUniqueViolation || conflict.isForeignKeyViolation)) {
      await _patchExerciseByName(conflict);
      return ConflictOutcome.resolved;
    }

    if (table == 'cardio_workouts' && conflict.isUniqueViolation) {
      await _reinsertCardioWorkout(conflict);
      return ConflictOutcome.resolved;
    }

    if (conflict.isForeignKeyViolation && _childTables.contains(table)) {
      _log.warn('Discarding orphaned $table row ${conflict.op.id}');
      return ConflictOutcome.discarded;
    }

    throw Exception('PostgREST PUT conflict: 409 ${conflict.responseBody}');
  }

  /// Patches the existing server exercise matched by name, leaving its ID
  /// untouched so FK references stay valid. Needed after reinstall (new UUIDs,
  /// same names).
  Future<void> _patchExerciseByName(PostgrestConflict conflict) async {
    final name = conflict.data?['name'] as String?;
    if (name == null) return;
    _log.log('Exercise "$name" exists with different ID, patching by name');
    final response = await conflict.client.patch(
      Uri.parse(
        '${conflict.postgrestUrl}/exercises?name=eq.${Uri.encodeComponent(name)}',
      ),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode(conflict.data),
    );
    _requireOk(response, 'PATCH exercise by name');
  }

  /// Deletes the server row whose `external_workout_id` collides, then
  /// re-inserts with the local UUID. Needed after reinstall when the source ID
  /// is the same but the local UUID changed.
  Future<void> _reinsertCardioWorkout(PostgrestConflict conflict) async {
    final externalId = conflict.data?['external_workout_id'] as String?;
    if (externalId == null) return;
    final table = conflict.op.table;
    await conflict.client.delete(
      Uri.parse(
        '${conflict.postgrestUrl}/$table?external_workout_id=eq.$externalId',
      ),
      headers: const {'Content-Type': 'application/json'},
    );
    final response = await conflict.client.post(
      Uri.parse('${conflict.postgrestUrl}/$table'),
      headers: const {
        'Content-Type': 'application/json',
        'Prefer': 'resolution=merge-duplicates',
      },
      body: jsonEncode({...?conflict.data, 'id': conflict.op.id}),
    );
    _requireOk(response, 'PUT retry');
  }

  static void _requireOk(http.Response response, String verb) {
    if (response.statusCode >= 400) {
      throw Exception(
        'PostgREST $verb error: ${response.statusCode} ${response.body}',
      );
    }
  }
}

const workoutsSyncStartupHooks = <Future<void> Function(PowerSyncDatabase)>[
  _purgeCardioSeriesUploads,
  _purgeOrphanedCardioChildCrudEntries,
  if (kDebugMode) _logDownloadedTables,
];

/// GPS / HR / distance / step samples stay in Apple Health. Drop leftover
/// upload-queue rows so a crashed import cannot replay them. Do not DELETE
/// the local series tables here — that is hundreds of thousands of rows
/// and jetsams the app on launch.
Future<void> _purgeCardioSeriesUploads(PowerSyncDatabase database) async {
  const seriesTables = [
    'cardio_route_points',
    'cardio_heart_rate_samples',
    'cardio_distance_samples',
    'cardio_step_samples',
  ];
  final tableList = seriesTables.map((table) => "'$table'").join(', ');
  try {
    final countRows = await database.execute(
      "SELECT COUNT(*) AS cnt FROM ps_crud WHERE json_extract(data, '\$.type') IN ($tableList)",
    );
    final queuedCount = countRows.first['cnt'] as int? ?? 0;
    if (queuedCount == 0) return;
    await database.execute(
      "DELETE FROM ps_crud WHERE json_extract(data, '\$.type') IN ($tableList)",
    );
    _log.log('Removed $queuedCount leftover cardio series upload rows.');
  } catch (error) {
    _log.warn('Could not drop leftover cardio series upload rows: $error');
  }
}

/// Bulk-removes CRUD queue entries for cardio child tables whose `workout_id`
/// no longer exists locally, so a deleted cardio workout doesn't leave
/// un-uploadable orphans wedged in the queue.
Future<void> _purgeOrphanedCardioChildCrudEntries(
  PowerSyncDatabase database,
) async {
  const orphanFilter = '''
    (
      json_extract(data, '\$.type') IN (
        'cardio_route_points',
        'cardio_heart_rate_samples',
        'cardio_best_efforts',
        'cardio_distance_samples',
        'cardio_step_samples',
        'cardio_workout_events'
      )
      AND (
        json_extract(data, '\$.data.workout_id') IS NULL
        OR json_extract(data, '\$.data.workout_id') NOT IN (SELECT id FROM cardio_workouts)
      )
    )
    OR (
      json_extract(data, '\$.type') = 'cardio_computed_metrics'
      AND json_extract(data, '\$.id') NOT IN (SELECT id FROM cardio_workouts)
    )
  ''';
  try {
    final countRows = await database.execute(
      'SELECT COUNT(*) AS cnt FROM ps_crud WHERE $orphanFilter',
    );
    final orphanCount = countRows.first['cnt'] as int? ?? 0;
    if (orphanCount == 0) return;
    await database.execute('DELETE FROM ps_crud WHERE $orphanFilter');
    _log.log(
      'Removed $orphanCount stale upload entries for deleted cardio workouts.',
    );
  } catch (error) {
    _log.warn('Could not purge orphaned cardio CRUD entries: $error');
  }
}

/// Logs which tables each download cycle writes — the signal that a server
/// record is overwriting a local delete.
Future<void> _logDownloadedTables(PowerSyncDatabase database) async {
  final tablesInDownload = <String>{};
  var wasDownloading = false;

  database.updates.listen((notification) {
    if (wasDownloading) tablesInDownload.addAll(notification.tables);
  });

  database.statusStream.listen((status) {
    if (status.downloading && !wasDownloading) {
      tablesInDownload.clear();
      wasDownloading = true;
    } else if (!status.downloading && wasDownloading) {
      wasDownloading = false;
      if (tablesInDownload.isEmpty) {
        _log.log('⬇️ Sync complete (no data written)');
      } else {
        final sorted = tablesInDownload.toList()..sort();
        _log.log('⬇️ Synced tables: ${sorted.join(', ')}');
      }
      tablesInDownload.clear();
    }
  });
}
