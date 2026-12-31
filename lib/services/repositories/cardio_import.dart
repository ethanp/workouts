import 'package:clock/clock.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/cardio_import_payload.dart';
import 'package:workouts/models/cardio_workout_fingerprint.dart';
import 'package:workouts/models/workout_history.dart';

import 'cardio_metrics_store.dart';

const _log = ELogger('CardioImporter');
const _uuid = Uuid();
final _workoutIdNamespace = Namespace.url.value;

const _cardioUploadTables = [
  'cardio_route_points',
  'cardio_heart_rate_samples',
  'cardio_best_efforts',
  'cardio_distance_samples',
  'cardio_step_samples',
  'cardio_workout_events',
  'cardio_computed_metrics',
  'cardio_workouts',
];

/// Orchestrates importing HealthKit cardio workouts into the local database.
class CardioImporter(final SqliteQueries _powerSync) {
  Future<void> wipeStoredCardio() async {
    await _wipeLocalCardio();
    await _purgeCardioUploads();
  }

  Future<CardioWorkoutFingerprintIndex> storedAppleHealthFingerprints() async {
    final workoutRows = await _powerSync.execute('''
      SELECT external_workout_id, started_at,
             COALESCE(recorded_ended_at, ended_at) AS ended_at,
             COALESCE(recorded_duration_seconds, duration_seconds)
               AS duration_seconds
      FROM cardio_workouts
      WHERE external_workout_id IS NOT NULL
        AND TRIM(external_workout_id) != ''
      ''');
    return CardioWorkoutFingerprintIndex.fromRows(workoutRows);
  }

  Future<int> deleteAppleHealthWorkoutsMissingFrom(
    Set<String> seenExternalIds,
  ) async {
    if (seenExternalIds.isEmpty) return 0;
    final seen = {for (final id in seenExternalIds) id.toLowerCase()};
    final workoutRows = await _powerSync.execute('''
      SELECT id, external_workout_id
      FROM cardio_workouts
      WHERE external_workout_id IS NOT NULL
        AND TRIM(external_workout_id) != ''
      ''');
    var removed = 0;
    for (final workoutRow in workoutRows) {
      final externalId = (workoutRow['external_workout_id'] as String)
          .toLowerCase();
      if (seen.contains(externalId)) continue;
      await _deleteWorkoutGraph(workoutRow['id'] as String);
      removed++;
    }
    return removed;
  }

  /// Deletes local workouts the server lacks so the next import re-uploads
  /// them from Apple Health. Their fingerprints otherwise match, the import
  /// skips them as unchanged, and their children fail the server FK forever.
  /// Workouts still waiting in the upload queue are left alone.
  Future<int> forgetWorkoutsMissingFromServer(
    Set<String> serverWorkoutIds,
  ) async {
    final workoutRows = await _powerSync.execute('''
      SELECT w.id FROM cardio_workouts w
      WHERE ${CardioMetricsStore.workoutsSinceFirstDayWhere}
        AND w.id NOT IN (
          SELECT json_extract(data, '\$.id') FROM ps_crud
          WHERE json_extract(data, '\$.type') = 'cardio_workouts'
        )
      ''');
    var forgotten = 0;
    for (final workoutRow in workoutRows) {
      final workoutId = workoutRow['id'] as String;
      if (serverWorkoutIds.contains(workoutId)) continue;
      await _deleteWorkoutGraph(workoutId);
      forgotten++;
    }
    return forgotten;
  }

  Future<bool> insertRawWorkout(Map<String, dynamic> payload) async {
    if (payload['skippedUnchanged'] == true) return false;
    final CardioImportPayload? workout = CardioImportPayload.tryParse(payload);
    if (workout == null) {
      _log.warn('Skipping unparseable Apple Health workout.');
      return false;
    }
    if (_startsBeforeFirstConsideredDay(workout)) return false;
    await _insert(workout);
    return true;
  }

  bool _startsBeforeFirstConsideredDay(CardioImportPayload workout) {
    final startedAt = DateTime.tryParse(workout.startedAt);
    if (startedAt == null) return false;
    return WorkoutHistory.startsBeforeFirstDay(startedAt);
  }

  Future<int> replaceAll(
    List<Map<String, dynamic>> payloads, {
    void Function(int done, int total)? onProgress,
  }) async {
    _log.log('Replacing cardio with ${payloads.length} Apple Health workouts.');
    await wipeStoredCardio();
    var inserted = 0;
    Object? firstImportError;
    StackTrace? firstImportStack;
    for (var payloadIndex = 0; payloadIndex < payloads.length; payloadIndex++) {
      final CardioImportPayload? workout = CardioImportPayload.tryParse(
        payloads[payloadIndex],
      );
      if (workout != null) {
        if (_startsBeforeFirstConsideredDay(workout)) continue;
        try {
          await _insert(workout);
          inserted++;
        } catch (error, stackTrace) {
          _log.error(
            'Failed to import workout ${workout.externalWorkoutId}.',
            error,
            stackTrace,
          );
          firstImportError ??= error;
          firstImportStack ??= stackTrace;
        }
      } else {
        _log.warn(
          'Skipping unparseable workout payload at index $payloadIndex.',
        );
      }
      onProgress?.call(payloadIndex + 1, payloads.length);
    }
    _log.log('Import complete: $inserted workouts written.');
    if (firstImportError != null) {
      Error.throwWithStackTrace(firstImportError, firstImportStack!);
    }
    return inserted;
  }

  Future<void> _wipeLocalCardio() async {
    await _powerSync.writeTransaction((transaction) async {
      for (final table in _cardioUploadTables) {
        if (table == 'cardio_workouts') continue;
        await transaction.execute('DELETE FROM $table');
      }
      await transaction.execute('DELETE FROM cardio_workouts');
    });
  }

  Future<void> _purgeCardioUploads() async {
    final tableList = _cardioUploadTables.map((table) => "'$table'").join(', ');
    await _powerSync.execute(
      "DELETE FROM ps_crud WHERE json_extract(data, '\$.type') IN ($tableList)",
    );
  }

  Future<void> _insert(CardioImportPayload workout) async {
    final String workoutId = await _resolveWorkoutId(workout.externalWorkoutId);
    final String now = clock.now().toIso8601String();
    _log.fine('Inserting workout ${workout.externalWorkoutId}.');
    final existingWorkout = await _powerSync.getOptional(
      'SELECT id FROM cardio_workouts WHERE id = ?',
      [workoutId],
    );
    if (existingWorkout == null) {
      await _saveWorkout(workoutId, workout, createdAt: now, updatedAt: now);
    } else {
      await _updateWorkout(workoutId, workout, updatedAt: now);
    }
    if (workout.events.isNotEmpty) {
      await _powerSync.execute(
        'DELETE FROM cardio_workout_events WHERE workout_id = ?',
        [workoutId],
      );
      await _saveEvents(workoutId, workout.events, now: now);
    }
  }

  Future<void> _saveWorkout(
    String workoutId,
    CardioImportPayload workout, {
    required String createdAt,
    required String updatedAt,
  }) => _powerSync.execute(
    '''
    INSERT INTO cardio_workouts (
      id, external_workout_id, activity_type, started_at, ended_at,
      duration_seconds, distance_meters, energy_kcal, avg_heart_rate_bpm,
      max_heart_rate_bpm, route_available, source_name, source_bundle_id,
      device_model, device_name, elevation_ascended_meters, recovery_bpm,
      effort_score, estimated_effort_score, machine_linked, average_mets,
      fitness_machine_duration_seconds, cross_trainer_distance_meters,
      indoor_bike_distance_meters, average_cycling_cadence_rpm,
      average_cycling_power_watts, average_cycling_speed_meters_per_second,
      basal_energy_kcal, step_count, flights_climbed, min_heart_rate_bpm,
      created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''',
    _workoutValues(
      workoutId,
      workout,
      createdAt: createdAt,
      updatedAt: updatedAt,
    ),
  );

  List<Object?> _workoutValues(
    String workoutId,
    CardioImportPayload workout, {
    required String createdAt,
    required String updatedAt,
  }) => [
    workoutId,
    workout.externalWorkoutId,
    workout.activityType.dbKey,
    workout.startedAt,
    workout.endedAt,
    workout.durationSeconds,
    workout.distanceMeters,
    workout.energyKcal,
    workout.avgHeartRateBpm,
    workout.maxHeartRateBpm,
    workout.routeAvailable ? 1 : 0,
    workout.sourceName,
    workout.sourceBundleId,
    workout.deviceModel,
    workout.deviceName,
    workout.elevationAscendedMeters,
    workout.recoveryBpm,
    workout.effortScore,
    workout.estimatedEffortScore,
    workout.machineLinked ? 1 : 0,
    workout.averageMets,
    workout.fitnessMachineDurationSeconds,
    workout.crossTrainerDistanceMeters,
    workout.indoorBikeDistanceMeters,
    workout.averageCyclingCadenceRpm,
    workout.averageCyclingPowerWatts,
    workout.averageCyclingSpeedMetersPerSecond,
    workout.basalEnergyKcal,
    workout.stepCount,
    workout.flightsClimbed,
    workout.minHeartRateBpm,
    createdAt,
    updatedAt,
  ];

  Future<void> _saveEvents(
    String workoutId,
    List<WorkoutEventPayload> events, {
    required String now,
  }) async {
    if (events.isEmpty) return;
    await _powerSync.writeTransaction((transaction) async {
      for (final WorkoutEventPayload event in events) {
        await transaction.execute(
          'INSERT INTO cardio_workout_events'
          '  (id, workout_id, event_type, occurred_at, ended_at, created_at, updated_at)'
          ' VALUES (?, ?, ?, ?, ?, ?, ?)',
          [
            _uuid.v4(),
            workoutId,
            event.eventType,
            event.occurredAt,
            event.endedAt,
            now,
            now,
          ],
        );
      }
    });
  }

  Future<String> _resolveWorkoutId(String externalWorkoutId) async {
    final String deterministicId = _uuid.v5(
      _workoutIdNamespace,
      'apple-health-cardio:$externalWorkoutId',
    );
    final List<Map<String, dynamic>> staleRows = await _powerSync.execute(
      'SELECT id FROM cardio_workouts WHERE external_workout_id = ? AND id != ?',
      [externalWorkoutId, deterministicId],
    );
    for (final staleRow in staleRows) {
      await _deleteWorkoutGraph(staleRow['id'] as String);
    }
    return deterministicId;
  }

  Future<void> _updateWorkout(
    String workoutId,
    CardioImportPayload workout, {
    required String updatedAt,
  }) {
    final values = _workoutValues(
      workoutId,
      workout,
      createdAt: updatedAt,
      updatedAt: updatedAt,
    );
    return _powerSync.execute(
      '''
      UPDATE cardio_workouts SET
        external_workout_id = ?, activity_type = ?, started_at = ?, ended_at = ?,
        duration_seconds = ?, distance_meters = ?, energy_kcal = ?,
        avg_heart_rate_bpm = ?, max_heart_rate_bpm = ?, route_available = ?,
        source_name = ?, source_bundle_id = ?, device_model = ?, device_name = ?,
        elevation_ascended_meters = ?, recovery_bpm = ?, effort_score = ?,
        estimated_effort_score = ?, machine_linked = ?, average_mets = ?,
        fitness_machine_duration_seconds = ?, cross_trainer_distance_meters = ?,
        indoor_bike_distance_meters = ?, average_cycling_cadence_rpm = ?,
        average_cycling_power_watts = ?, average_cycling_speed_meters_per_second = ?,
        basal_energy_kcal = ?, step_count = ?, flights_climbed = ?,
        min_heart_rate_bpm = ?, recorded_ended_at = NULL,
        recorded_duration_seconds = NULL, updated_at = ?
      WHERE id = ?
      ''',
      [...values.sublist(1, values.length - 2), updatedAt, workoutId],
    );
  }

  Future<void> _deleteWorkoutChildren(String workoutId) {
    return _powerSync.writeTransaction((transaction) async {
      for (final table in ['cardio_best_efforts', 'cardio_workout_events']) {
        await transaction.execute('DELETE FROM $table WHERE workout_id = ?', [
          workoutId,
        ]);
      }
      await transaction.execute(
        'DELETE FROM cardio_computed_metrics WHERE id = ?',
        [workoutId],
      );
    });
  }

  Future<void> _deleteWorkoutGraph(String workoutId) async {
    await _deleteWorkoutChildren(workoutId);
    await _powerSync.execute('DELETE FROM cardio_workouts WHERE id = ?', [
      workoutId,
    ]);
  }
}
